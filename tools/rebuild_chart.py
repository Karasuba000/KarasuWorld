# -*- coding: utf-8 -*-
"""按 4K 谱面规则重写一个 karazip 的三难度（起音对齐 + 图案化，不是随机铺点）

用法:
  python tools/rebuild_chart.py --pack songs/heishan.karazip --bpm 160 --phase 0.26 --dry-run
  python tools/rebuild_chart.py --pack songs/heishan.karazip --bpm 160 --phase 0.26
      （先备份原包到 <pack>.bak，再就地重写 ez/hd/in 三张谱面，音频与曲绘原样保留）

规则（对应 osu!mania 排名标准的通用条款）:
  * 同一时刻同一轨只能有一个音符；四条轨都要用上，左右手密度均衡
  * 音符只落在真实起音上（spectral flux，1/8 网格检测），按档位量化到 1/4（IN 允许短 1/8 爆发）
  * 同轨相邻音符 ≥ 本档 lane_gap（≥ 判定 Good 窗口 140ms 的余量），避免一次按键抢两个音
  * 长条只在持续音上出现，同轨不重叠，长度 ≥ 1/4 拍
  * 黄键（catch）前后同轨留 ≥1/2 拍空档（它只看"是否按住"，不能和 tap 抢同一轨）
  * 每小节按能量分层：层数越高越密、越容易出现双押/三押
"""
import argparse
import json
import os
import shutil
import zipfile
from collections import Counter

import numpy as np

try:
    import soundfile as sf
except ImportError:
    sf = None

LANES = 4
CHART_FORMAT = "karazip-chart"
VERSION = 1

DIFFS = {
    # per_bar: 每小节平均落几个"起音位置"（4/4 拍）
    "ez": dict(per_bar=3.3, min_gap=0.17, lane_gap=0.32, chord=0.0, max_chord=1, allow18=False,
               ln_beats=(2.0, 3.0), ln_max=4, catch=0.05, floor=0.10, level=5),
    "hd": dict(per_bar=7.4, min_gap=0.085, lane_gap=0.20, chord=0.55, max_chord=2, allow18=False,
               ln_beats=(1.0, 2.0), ln_max=6, catch=0.07, floor=0.09, level=12),
    "in": dict(per_bar=12.5, min_gap=0.045, lane_gap=0.16, chord=0.70, max_chord=3, allow18=True,
               ln_beats=(0.5, 1.5), ln_max=8, catch=0.09, floor=0.07, level=15),
}


# ---------------- 音频 ----------------

def decode(raw):
    import io
    y, sr = sf.read(io.BytesIO(raw), dtype="float32", always_2d=False)
    if y.ndim > 1:
        y = y.mean(axis=1)
    return y, sr


def spectral_flux(y, sr, win=1024, hop=256):
    n = 1 + (len(y) - win) // hop
    idx = np.arange(win)[None, :] + hop * np.arange(n)[:, None]
    frames = y[idx] * np.hanning(win)[None, :]
    spec = np.abs(np.fft.rfft(frames, axis=1))
    flux = np.concatenate([[0.0], np.maximum(0.0, np.diff(spec, axis=0)).sum(axis=1)])
    if flux.max() > 0:
        flux /= flux.max()
    times = (np.arange(n) * hop + win / 2.0) / sr
    return times, flux


def strength(times, flux, t, half=0.03):
    lo = np.searchsorted(times, t - half)
    hi = np.searchsorted(times, t + half)
    return float(flux[lo:hi].max()) if hi > lo else 0.0


# ---------------- 谱面 ----------------

class Writer:
    def __init__(self, bpm, cfg, phase, times, flux, dur):
        self.beat = 60.0 / bpm
        self.cfg = cfg
        self.phase = phase
        self.times = times
        self.flux = flux
        self.dur = dur
        self.notes = []
        self.holds = []
        self.lane_free = [0.0] * LANES
        self.lane_used = [0] * LANES
        self.last_lane = 1
        self.last_note_t = -10.0

    def busy(self, lane, t0, t1):
        for (l, a, b) in self.holds:
            if l == lane and a < t1 and b > t0:
                return True
        return False

    def lane_ok(self, lane, t):
        return self.lane_free[lane] + self.cfg["lane_gap"] <= t and not self.busy(lane, t - 0.001, t + 0.001)

    def pick_lane(self, t):
        cands = [l for l in range(LANES) if self.lane_ok(l, t)]
        if not cands:
            return -1

        def score(l):
            d = abs(l - self.last_lane)
            stair = 0 if d == 1 else (3 if d == 2 else (9 if d == 0 else 2))
            return self.lane_used[l] * 2.0 + stair

        return min(cands, key=score)

    def add(self, t, lane, kind="tap", end=None):
        if lane < 0 or lane >= LANES:
            return False
        # 全局最小间隔（不同轨也要）：EZ 不许出现连续 1/4，HD/IN 允许 1/4、IN 允许 1/8
        if 0.0001 < t - self.last_note_t < self.cfg["min_gap"]:
            return False
        if self.busy(lane, t - 0.001, (end if end is not None else t) + 0.001):
            return False
        for n in self.notes:
            if n["lane"] == lane and abs(float(n["t"]) - t) < 0.03:
                return False
        note = {"t": round(t, 3), "lane": lane, "type": kind}
        if kind == "hold":
            note["end"] = round(end, 3)
            self.holds.append((lane, t, end))
        self.notes.append(note)
        self.lane_free[lane] = end if end is not None else t
        self.lane_used[lane] += 1
        self.last_lane = lane
        self.last_note_t = max(self.last_note_t, t)
        return True


def build(diff, bpm, phase, times, flux, dur, energies, emax):
    cfg = DIFFS[diff]
    w = Writer(bpm, cfg, phase, times, flux, dur)
    beat = w.beat
    rng = np.random.default_rng(0xC0FFEE + sum(ord(c) for c in diff) + int(bpm * 7))
    bars = len(energies)
    content_bars = max(1, sum(1 for v in energies if v / emax >= 0.06 if emax > 0))

    for bar in range(bars):
        e = energies[bar] / emax if emax > 0 else 0.0
        if e < 0.06:              # 静音段（这首曲子后面有一大段空白）直接跳过
            continue
        layer = 0 if e < 0.55 else (1 if e < 0.8 else (2 if e < 1.02 else 3))
        t0 = phase + bar * 4 * beat
        slots = []
        for i in range(16):
            t = t0 + i * beat / 4.0
            if t >= dur - 0.3:
                break
            slots.append((t, strength(times, flux, t), False))
        if cfg["allow18"]:
            for i in range(16):
                t = t0 + i * beat / 4.0 + beat / 8.0
                if t >= dur - 0.3:
                    break
                s = strength(times, flux, t)
                if s > 0.50:
                    slots.append((t, s, True))
        slots = [x for x in slots if x[1] >= cfg["floor"]]
        if not slots:
            continue
        ramp = 0.72 + 0.55 * (bar / float(max(1, content_bars - 1)))
        want = max(1, int(round(cfg["per_bar"] * ramp * (0.85 + 0.10 * layer))))
        want = min(want, len(slots))
        strengths = np.array([x[1] for x in slots])
        thr = float(np.quantile(strengths, max(0.0, 1.0 - want / float(len(slots)))))
        chosen = [x for x in slots if x[1] >= thr][:want + 2]
        chosen.sort(key=lambda x: x[0])

        for (t, s, is8) in chosen:
            if is8 and any(abs(t - float(n["t"])) < beat / 8.0 - 1e-6 for n in w.notes):
                continue
            lane = w.pick_lane(t)
            if lane < 0:
                continue
            kind, end = "tap", None
            on_bar = abs((t - t0) / beat - round((t - t0) / beat)) < 1e-6
            if on_bar and layer >= 1 and s > 0.55 and len(w.holds) < cfg["ln_max"]:
                ln = cfg["ln_beats"][0] + (cfg["ln_beats"][1] - cfg["ln_beats"][0]) * rng.random()
                cand_end = t + ln * beat
                if cand_end < dur - 0.5 and not w.busy(lane, t, cand_end + 0.2):
                    kind, end = "hold", cand_end
            if not w.add(t, lane, kind, end):
                continue
            n_chord = 1
            if layer >= 2 and s > 0.72:
                n_chord = 2
            if layer >= 3 and s > 0.90 and cfg["max_chord"] >= 3:
                n_chord = 3
            n_chord = min(n_chord, cfg["max_chord"])
            if n_chord > 1 and rng.random() > cfg["chord"]:
                n_chord = 1
            if n_chord > 1:
                mirror = LANES - 1 - lane
                if w.lane_ok(mirror, t):
                    w.add(t, mirror)
                    if n_chord > 2:
                        third = [l for l in range(LANES) if l not in (lane, mirror)][0]
                        if w.lane_ok(third, t):
                            w.add(t, third)

    # 黄键：挑前后 0.5s 同轨都空的位置
    limit = max(2, int(len(w.notes) * cfg["catch"]))
    cand = [n for n in w.notes if n["type"] == "tap" and n["t"] > phase + 2 * beat]
    rng.shuffle(cand)
    made = 0
    for n in cand:
        if made >= limit:
            break
        t = float(n["t"])
        if any(m is not n and m["lane"] == n["lane"] and abs(float(m["t"]) - t) < 0.5 for m in w.notes):
            continue
        n["type"] = "catch"
        made += 1

    w.notes.sort(key=lambda n: (n["t"], n["lane"]))
    return w.notes, cfg["level"]


# ---------------- 自检 ----------------

def lint(notes, bpm, dur, diff):
    beat = 60.0 / bpm
    problems = []
    by_lane = {i: [] for i in range(LANES)}
    for n in notes:
        by_lane[n["lane"]].append(float(n["t"]))
    seen = set()
    for n in notes:
        key = (n["lane"], round(float(n["t"]), 3))
        if key in seen:
            problems.append("同轨同刻重复 %s" % (key,))
        seen.add(key)
    min_gap = {"ez": 0.26, "hd": 0.16, "in": 0.11}[diff]
    for lane, ts in by_lane.items():
        ts.sort()
        for a, b in zip(ts, ts[1:]):
            if b - a < min_gap:
                problems.append("轨%d 间隔 %.3fs @%.2f" % (lane, b - a, b))
    for n in notes:
        if n["type"] == "hold":
            ln = float(n["end"]) - float(n["t"])
            if ln < beat / 4.0 - 1e-6:
                problems.append("长条过短 %.3fs" % ln)
            for m in notes:
                if m is n or m["lane"] != n["lane"]:
                    continue
                if float(n["t"]) < float(m["t"]) < float(n["end"]):
                    problems.append("长条期间同轨还有音符 @%.2f" % float(m["t"]))
    counts = [len(by_lane[i]) for i in range(LANES)]
    if min(counts) == 0:
        problems.append("有轨道是空的 %s" % counts)
    elif max(counts) > min(counts) * 1.9:
        problems.append("轨道密度不均衡 %s" % counts)
    if notes:
        if float(notes[0]["t"]) < 0.2:
            problems.append("第一个音符太靠前 %.2f" % float(notes[0]["t"]))
        if float(notes[-1]["t"]) > dur - 0.4:
            problems.append("最后一个音符贴到曲尾 %.2f" % float(notes[-1]["t"]))
    cnt = Counter(round(float(n["t"]), 2) for n in notes)
    if cnt and max(cnt.values()) > DIFFS[diff]["max_chord"]:
        problems.append("和弦过大 %d" % max(cnt.values()))
    return problems, counts


# ---------------- 打包 ----------------

def rebuild(pack, bpm, phase, dry, out_path, backup):
    with zipfile.ZipFile(pack) as zin:
        names = zin.namelist()
        manifest = json.loads(zin.read("manifest.json").decode("utf-8-sig"))
        song = manifest["song"]
        audio_entry = song.get("audio", "audio/song.ogg")
        cover = [n for n in names if n.startswith("cover")]
        audio_bytes = zin.read(audio_entry)
        cover_bytes = {n: zin.read(n) for n in cover}
        old_fx = {}
        for d in ("ez", "hd", "in"):
            try:
                ch = json.loads(zin.read("charts/%s.json" % d).decode("utf-8-sig"))
                old_fx[d] = ch.get("effects", []) or []
            except KeyError:
                old_fx[d] = []
    y, sr = decode(audio_bytes)
    dur = len(y) / sr
    times, flux = spectral_flux(y, sr)
    beat = 60.0 / bpm
    bars = int(np.ceil((dur - phase) / (4 * beat)))
    energies = [float(np.mean([strength(times, flux, phase + b * 4 * beat + i * beat / 4.0)
                               for i in range(16)])) for b in range(bars)]
    emax = max(energies) if energies else 1.0

    charts, levels, report = {}, {}, {}
    for diff in ("ez", "hd", "in"):
        notes, level = build(diff, bpm, phase, times, flux, dur, energies, emax)
        problems, counts = lint(notes, bpm, dur, diff)
        charts[diff] = notes
        levels[diff] = level
        cnt = Counter(round(float(n["t"]), 2) for n in notes)
        report[diff] = dict(
            notes=len(notes), nps=round(len(notes) / max(dur - 0.6, 1.0), 2), lanes=counts,
            holds=sum(1 for n in notes if n["type"] == "hold"),
            catches=sum(1 for n in notes if n["type"] == "catch"),
            chords=sum(1 for v in cnt.values() if v >= 2),
            problems=problems)

    print(json.dumps({"dur": round(dur, 2), "bars": bars, "levels": levels, "report": report},
                     ensure_ascii=False, indent=1))
    if dry:
        return report

    if backup:
        shutil.copy2(pack, backup)
    content_end = phase + max(1, sum(1 for v in energies if emax > 0 and v / emax >= 0.06)) * 4 * beat
    kept_fx = {}
    for d in ("ez", "hd", "in"):
        kept = []
        for e in old_fx.get(d, []):
            t = float(e.get("t", 0.0))
            if t >= content_end - 0.3:
                continue          # 曲子已经没了，特效不再触发
            e = dict(e)
            e["duration"] = min(float(e.get("duration", 0.4)), max(0.1, content_end - t))
            kept.append(e)
        kept_fx[d] = kept
    for d in ("ez", "hd", "in"):
        song["difficulties"][d]["level"] = levels[d]
    manifest["created_by"] = "tools/rebuild_chart.py"
    tmp_out = out_path + ".tmp"
    with zipfile.ZipFile(tmp_out, "w", zipfile.ZIP_DEFLATED) as out:
        out.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
        for d in ("ez", "hd", "in"):
            chart = {"format": CHART_FORMAT, "version": VERSION, "bpm": bpm, "offset": 0.0,
                     "notes": charts[d], "effects": kept_fx[d]}
            out.writestr("charts/%s.json" % d, json.dumps(chart, ensure_ascii=False, indent=1))
        out.writestr(audio_entry, audio_bytes)
        for c in cover:
            out.writestr(c, cover_bytes[c])
    os.replace(tmp_out, out_path)
    print("written:", out_path)
    return report


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pack", required=True)
    ap.add_argument("--bpm", type=float, required=True)
    ap.add_argument("--phase", type=float, required=True)
    ap.add_argument("--out", default="")
    ap.add_argument("--backup", default="")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    rebuild(args.pack, args.bpm, args.phase, args.dry_run, args.out or args.pack,
            args.backup or (args.pack + ".bak"))


if __name__ == "__main__":
    main()
