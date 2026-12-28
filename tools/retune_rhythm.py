# -*- coding: utf-8 -*-
"""按真实起音重校一张曲包的谱面（用于“对不上节奏”的曲目）

做三件事：
  1. 全谱统一提前一个实测毫秒偏移，让音符落在起音（响度上升最陡处）上，
     而不是落在 STFT 窗口中心造成的 10~15ms 滞后位置；
  2. 删掉落在无起音/极弱起音上的填充音符（IN 的 8 分网格填满时尤其多）；
  3. 弱拍上的双押/三押降级为单点；IN 的 1/32 造出来的爆发串一并清掉。

用法：
  python tools/retune_rhythm.py --pack content/songs/chapter3/huanmeng_lvtu.karazip --shift -0.010 --diffs ez,hd,in
"""
import argparse
import io
import json
import os
import shutil
import sys
import zipfile
from collections import Counter

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rechart_4k as R  # noqa: E402


def onset_envelope_hi(y, sr, win=512, hop=64):
    n = (len(y) - win) // hop
    idx = np.arange(win)[None, :] + hop * np.arange(n)[:, None]
    e = np.sqrt(np.mean(y[idx] ** 2, axis=1))
    d = np.maximum(0.0, e[2:] - e[:-2])
    d = np.concatenate([[0.0, 0.0], d])
    p99 = np.percentile(d, 99.0) or 1.0
    d = d / p99
    t = (np.arange(n) * hop + win / 2.0) / sr
    return t, d


def peak_strength(t, d, x, half=0.040):
    i0 = np.searchsorted(t, x - half)
    i1 = np.searchsorted(t, x + half)
    if i1 <= i0:
        return 0.0, x
    j = i0 + int(np.argmax(d[i0:i1]))
    return float(d[j]), float(t[j])


def keep_lane_of_chord(items, lane_gap):
    """时间相同的一组音符里，保留轨道更空的那一个（前后同轨间隔更大）"""
    if len(items) == 1:
        return items[0]
    # 用一个简单的评分：保留最外侧（0/3 优先），其次轨道序号小的
    order = {0: 0, 3: 1, 1: 2, 2: 3}
    return sorted(items, key=lambda n: order.get(n["lane"], 9))[0]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pack", required=True)
    ap.add_argument("--diffs", default="ez,hd,in")
    ap.add_argument("--shift", type=float, default=-0.010,
                    help="全谱时间平移（秒），负值=提前")
    ap.add_argument("--backup", default=r"E:\乌羽世界\build\_origin")
    ap.add_argument("--dry", action="store_true")
    args = ap.parse_args()

    pack = args.pack
    diffs = [d.strip() for d in args.diffs.split(",") if d.strip()]
    with zipfile.ZipFile(pack) as z:
        names = z.namelist()
        manifest = json.loads(z.read("manifest.json").decode("utf-8-sig"))
        song = manifest["song"]
        audio_name = song["audio"]
        audio = z.read(audio_name)
        cover = {n: z.read(n) for n in names if n.startswith("cover")}
        charts_raw = {}
        for d in ("ez", "hd", "in"):
            entry = song["difficulties"].get(d, {}).get("chart", "charts/%s.json" % d)
            try:
                charts_raw[d] = json.loads(z.read(entry).decode("utf-8-sig"))
            except KeyError:
                charts_raw[d] = {"notes": [], "effects": []}
        others = {n: z.read(n) for n in names
                  if n not in ("manifest.json", audio_name)
                  and not n.startswith("cover")
                  and n not in [song["difficulties"].get(d, {}).get("chart", "charts/%s.json" % d) for d in ("ez", "hd", "in")]}

    bpm = float(song["bpm"])
    beat = 60.0 / bpm
    y, sr = R.decode(audio)
    dur = len(y) / float(sr)
    t, d = onset_envelope_hi(y, sr)

    # 原网格相位（由现有谱面反推）：取 HD 或 IN 中所有落在 1/8 网格上的音符
    # 这里沿用已知的节拍分析值，同时由谱面时间校准。
    ref_notes = None
    for cand in ("hd", "in", "ez"):
        if cand in charts_raw and charts_raw[cand].get("notes"):
            ref_notes = charts_raw[cand]["notes"]
            break
    base_phase = 0.1908
    if ref_notes:
        ts = np.array(sorted(set(round(float(n["t"]), 4) for n in ref_notes)))
        pos = (ts - base_phase) / (beat / 2.0)
        resid = pos - np.round(pos)
        base_phase += float(np.median(resid)) * (beat / 2.0)
    grid_phase = base_phase + args.shift
    grid8 = beat / 2.0

    thresholds = {
        # diff: (tap_onbeat, tap_offbeat, hold, chord_single_below, offgrid_min)
        "ez": dict(on=0.26, off=0.26, hold=0.20, chord_chop=1.01, offgrid=1.01),
        "hd": dict(on=0.26, off=0.30, hold=0.20, chord_chop=0.52, offgrid=1.01),
        "in": dict(on=0.28, off=0.36, hold=0.22, chord_chop=0.55, offgrid=0.55),
    }

    out_notes = {}
    report = {}
    for diff in diffs:
        ns = charts_raw[diff].get("notes", [])
        th = thresholds.get(diff, thresholds["in"])
        # group by shifted time
        groups = {}
        for n in ns:
            nn = dict(n)
            nn["t"] = round(float(n["t"]) + args.shift, 3)
            if nn.get("type") == "hold" and nn.get("end") is not None:
                nn["end"] = round(float(n["end"]) + args.shift, 3)
            groups.setdefault(nn["t"], []).append(nn)

        kept = []
        dropped_weak = dropped_offgrid = chopped = 0
        for gt in sorted(groups):
            items = groups[gt]
            s, peak_t = peak_strength(t, d, gt, 0.040)
            pos = (gt - grid_phase) / grid8
            on_grid = abs(pos - round(pos)) * grid8 < 0.012
            on_beat = on_grid and (int(round(pos)) % 2 == 0)
            is_hold = any(n.get("type") == "hold" for n in items)
            if not on_grid:
                if s < th["offgrid"]:
                    dropped_offgrid += len(items)
                    continue
            if is_hold:
                if s < th["hold"]:
                    dropped_weak += len(items)
                    continue
            else:
                lim = th["on"] if on_beat else th["off"]
                if s < lim:
                    dropped_weak += len(items)
                    continue
            # chords on weak accents get chopped to a single note
            if len(items) > 1 and s < th["chord_chop"]:
                keep = keep_lane_of_chord(items, 0.0)
                chopped += len(items) - 1
                items = [keep]
            kept.extend(items)

        kept.sort(key=lambda n: (n["t"], n["lane"]))
        # list of dots for format
        out = [dict(t=n["t"], lane=int(n["lane"]), type=n["type"],
                    **({"end": n["end"]} if n.get("type") == "hold" and n.get("end") is not None else {}))
               for n in kept]
        out_notes[diff] = out

        # stats
        strengths = []
        resids = []
        for gt in sorted(set(n["t"] for n in out)):
            s, pt = peak_strength(t, d, gt, 0.040)
            strengths.append(s)
            resids.append((gt - pt) * 1000.0)
        c = Counter(n["t"] for n in out)
        report[diff] = dict(
            old=len(ns), new=len(out), dropped_weak=dropped_weak,
            dropped_offgrid=dropped_offgrid, chopped_chords=chopped,
            nps=round(len(out) / dur, 2),
            weak_lt_03=int(sum(1 for s in strengths if s < 0.3)),
            residual_ms_median=round(float(np.median(resids)), 1),
            chords2=sum(1 for v in c.values() if v == 2),
            chords3=sum(1 for v in c.values() if v == 3),
        )
        problems, peak = R.lint(out, bpm, dur, diff, [1] * int(dur / (4 * beat) + 2))
        report[diff]["lint"] = problems
        report[diff]["peak_1s"] = peak

    print(json.dumps(dict(pack=os.path.basename(pack), shift=args.shift,
                          grid_phase=round(grid_phase, 4), report=report),
                     ensure_ascii=False, indent=1))
    if args.dry:
        return

    os.makedirs(args.backup, exist_ok=True)
    bak = os.path.join(args.backup, os.path.basename(pack))
    if not os.path.exists(bak):
        shutil.copy2(pack, bak)

    tmp = pack + ".tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
        for d in ("ez", "hd", "in"):
            entry = song["difficulties"].get(d, {}).get("chart", "charts/%s.json" % d)
            if d in out_notes:
                chart = dict(charts_raw[d])
                chart["notes"] = out_notes[d]
                z.writestr(entry, json.dumps(chart, ensure_ascii=False, indent=1))
            elif entry in charts_raw:
                z.writestr(entry, json.dumps(charts_raw[d], ensure_ascii=False, indent=1))
            else:
                pass
        z.writestr(audio_name, audio)
        for name, data in cover.items():
            z.writestr(name, data)
        for name, data in others.items():
            z.writestr(name, data)
    os.replace(tmp, pack)
    print("[装好]", os.path.basename(pack))


if __name__ == "__main__":
    main()