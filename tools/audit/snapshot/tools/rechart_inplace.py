# -*- coding: utf-8 -*-
"""把 rechart_4k 重制的谱面“就地装进原曲包”，manifest 一个字不改

与原曲包的关系：
  * 只替换 charts/<diff>.json 的 notes（和该档的 effects 原样保留）
  * manifest（id / 标题 / 作者 / 难度名 / 定级 / 音频 / 曲绘）完全不动
    → 打包后仍然按原曲显示（内置），不会被认成“自制”
  * 原包先备份到 --backup 目录

用法：
  python tools/rechart_inplace.py --pack content/songs/hanshuang.karazip --diffs ez,hd,in
  python tools/rechart_inplace.py --pack content/songs/everything.karazip --diffs hd,in
"""
import argparse
import json
import os
import shutil
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rechart_4k as R  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pack", required=True)
    ap.add_argument("--diffs", default="hd,in")
    ap.add_argument("--backup", default=r"E:\乌羽世界\build\_origin")
    ap.add_argument("--dry", action="store_true")
    args = ap.parse_args()

    diffs = [d.strip() for d in args.diffs.split(",") if d.strip()]
    pack = args.pack
    with zipfile.ZipFile(pack) as z:
        names = z.namelist()
        manifest = json.loads(z.read("manifest.json").decode("utf-8-sig"))
        audio = z.read(manifest["song"]["audio"])
        cover = {n: z.read(n) for n in names if n.startswith("cover")}
        charts_raw = {}
        for d in ("ez", "hd", "in"):
            entry = manifest["song"]["difficulties"].get(d, {}).get("chart", "charts/%s.json" % d)
            try:
                charts_raw[d] = json.loads(z.read(entry).decode("utf-8-sig"))
            except KeyError:
                charts_raw[d] = {"notes": [], "effects": []}
        others = {n: z.read(n) for n in names
                  if n not in ("manifest.json", manifest["song"]["audio"])
                  and not n.startswith("cover")
                  and not n.startswith("charts/")}

    song = manifest["song"]
    bpm = float(song["bpm"])
    beat = 60.0 / bpm
    y, sr = R.decode(audio)
    dur = len(y) / float(sr)
    times, total, bands = R.band_flux(y, sr)
    phase, align = R.find_phase(times, total, bpm, dur)
    bars, levels, emax = R.bar_levels(times, total, bands["low"], bands["high"], bpm, phase, dur)

    def sustain(t):
        n = 0.0
        while n < 4.0:
            if R.sample_at(times, total, t + n * beat, half=0.05) < 0.05:
                break
            n += 0.25
        return n

    def burst_fn(t0, bar, beat_):
        best, bt = -1, None
        for k in range(8):
            t = t0 + k * beat_ / 2.0
            s = R.sample_at(times, total, t)
            if s > best:
                best, bt = s, t
        if bt is None or best < 0.55:
            return []
        return [(bt, 4 if best >= 0.8 else 3)]

    out = {}
    for d in diffs:
        if d not in chart_raw_keys(charts_raw):
            continue
        notes = R.build(d, song, times, total, bands["low"], bands["high"], bands["mid"],
                        levels, phase, beat, dur, sustain, burst_fn)
        problems, peak = R.lint(notes, bpm, dur, d, levels)
        old_notes = charts_raw.get(d, {}).get("notes", [])
        print(json.dumps({
            "pack": os.path.basename(pack), "diff": d,
            "old": {"notes": len(old_notes), "nps": round(len(old_notes) / dur, 2)},
            "new": R.metrics(notes, bpm, dur),
            "problems": problems, "peak": peak,
            "phase": round(phase, 4), "levels": sorted(set(levels)),
        }, ensure_ascii=False))
        if problems:
            print("[警告] %s 有 %d 个问题，仍按原样写入（可 --dry 先看）" % (d, len(problems)))
        out[d] = notes

    if args.dry or not out:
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
            notes = out.get(d, charts_raw.get(d, {}).get("notes", []))
            chart = {
                "format": R.CHART_FORMAT, "version": R.VERSION,
                "bpm": bpm, "offset": float(charts_raw.get(d, {}).get("offset", 0.0)),
                "notes": [dict(t=n["t"], lane=n["lane"], type=n["type"],
                               **({"end": n["end"]} if n["type"] == "hold" else {}))
                          for n in notes],
                "effects": charts_raw.get(d, {}).get("effects", []) or [],
            }
            z.writestr(entry, json.dumps(chart, ensure_ascii=False, indent=1))
        z.writestr(song["audio"], audio)
        for name, data in cover.items():
            z.writestr(name, data)
        for name, data in others.items():
            z.writestr(name, data)
    os.replace(tmp, pack)
    print("[装好] %s → %s" % (os.path.basename(pack), ",".join(out.keys())))


def chart_raw_keys(charts_raw):
    return [d for d in ("ez", "hd", "in") if d in charts_raw]


if __name__ == "__main__":
    main()
