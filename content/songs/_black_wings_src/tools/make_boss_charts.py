# -*- coding: utf-8 -*-
"""从音频构建 Black Wings 的四档谱面。

复用 tools/rechart_4k.py 的音频分析、走位与图案引擎：
- EZ / HD / IN 用原有工艺
- EX 临时替换 IN 的密度配置生成，再按 ex 写回
- 特效按段落与强度插入，不做全曲随机闪
"""
from pathlib import Path
import importlib.util
import json
import sys
import zipfile

import numpy as np
import soundfile as sf

PROJECT = Path(r"E:\乌羽世界\乌羽世界-godot")
SRC = PROJECT / "content" / "songs" / "_black_wings_src"
BASE = SRC / "black_wings_base.karazip"
OUT = PROJECT / "content" / "songs" / "black_wings.karazip"
FIXED_IN = SRC / "charts" / "in_fixed.json"

# 导入现成引擎
spec = importlib.util.spec_from_file_location("rechart_4k", PROJECT / "tools" / "rechart_4k.py")
r = importlib.util.module_from_spec(spec)
sys.modules["rechart_4k"] = r
spec.loader.exec_module(r)

manifest, audio, cover, old, names = r.read_pack(str(BASE))
song = manifest["song"]
bpm = float(song["bpm"])
beat = 60.0 / bpm
y, sr = r.decode(audio)
dur = len(y) / float(sr)

times, total, bands = r.band_flux(y, sr)
phase, align = r.find_phase(times, total, bpm, dur)
bars, levels, emax = r.bar_levels(times, total, bands["low"], bands["high"], bpm, phase, dur)

def sustain(t, span=0.55):
    n = 0.0
    while n < 4.0:
        s = r.sample_at(times, total, t + n * beat, half=0.05)
        if s < 0.05:
            break
        n += 0.25
    return n

def burst_fn(t0, bar, beat):
    best, best_t = -1, None
    for k in range(8):
        t = t0 + k * beat / 2.0
        s = r.sample_at(times, total, t)
        if s > best:
            best, best_t = s, t
    if best_t is None or best < 0.55:
        return []
    return [(best_t, 4)]

charts = {}
for diff in ("ez", "hd", "in"):
    charts[diff] = r.build(diff, song, times, total, bands["low"], bands["high"], bands["mid"],
                            levels, phase, beat, dur, sustain, burst_fn)

# EX：用更高的格子密度与和弦预算，借 IN 的工艺路径生成
ex_cfg = dict(grid=4, lane_gap=0.078, floor=0.065,
              slots_by_level={0: 0, 1: 6, 2: 10, 3: 13, 4: 16},
              chord=0.85, max_chord=3, jack=True, burst=True, level=17)
old_in_cfg = r.DIFFS["in"]
r.DIFFS["in"] = ex_cfg
try:
    charts["ex"] = r.build("in", song, times, total, bands["low"], bands["high"], bands["mid"],
                            levels, phase, beat, dur, sustain, burst_fn)
finally:
    r.DIFFS["in"] = old_in_cfg

def effects_for(diff):
    """按段落和强度给特效，不抢谱面。"""
    ev = []
    mult = {"ez": 0.42, "hd": 0.62, "in": 0.8, "ex": 1.0}[diff]
    count = {"ez": 5, "hd": 9, "in": 14, "ex": 22}[diff]
    # 强段起点优先，其次按固定间隔
    candidates = []
    for i, lv in enumerate(levels):
        if i == 0:
            continue
        t0 = phase + i * beat * 4
        if 0.4 < t0 < dur - 0.5:
            if lv >= 3:
                candidates.append((t0, lv))
    for bar_i in range(4, len(levels), max(4, len(levels) // 10)):
        t0 = phase + bar_i * beat * 4
        if 0.4 < t0 < dur - 0.5:
            candidates.append((t0, levels[bar_i]))
    # 去重并按时间排序，按预算均匀取
    seen = set()
    clean = []
    for t0, lv in sorted(candidates):
        key = round(t0, 2)
        if key in seen:
            continue
        seen.add(key)
        clean.append((t0, lv))
    if not clean:
        return []
    step = max(1, len(clean) // count)
    picked = clean[::step][:count]
    for idx, (t0, lv) in enumerate(picked):
        kinds = ["glitch", "flash", "shake", "zoom", "vignette", "blackout", "invert"]
        typ = kinds[idx % len(kinds)]
        if diff == "ez":
            typ = "flash" if idx % 2 == 0 else "shake"
        ev.append({
            "t": round(t0, 3),
            "type": typ,
            "strength": round(max(0.15, min(0.85, (lv + 1) / 5.0 * mult)), 3),
            "duration": round({"blackout": 0.5, "vignette": 1.0, "glitch": 0.28, "flash": 0.18}.get(typ, 0.3), 3),
        })
    # 开头一次定位闪，结尾一次收束
    ev.insert(0, {"t": 0.9, "type": "flash", "strength": round(0.35 * mult, 3), "duration": 0.2})
    ev.append({"t": round(max(0.5, dur - 4.0), 3), "type": "vignette", "strength": round(0.55 * mult, 3), "duration": 1.4})
    # 同刻去重
    seen2 = set()
    out = []
    for e in sorted(ev, key=lambda x: x["t"]):
        k = (round(e["t"], 2), e["type"])
        if k in seen2:
            continue
        seen2.add(k)
        out.append(e)
    return out

for diff in ("ez", "hd", "in", "ex"):
    problems, peak = r.lint(charts[diff], bpm, dur, "in" if diff == "ex" else diff, levels)
    print(diff, "notes", len(charts[diff]), "peak1s", peak, "problems", problems[:4])

new_song = dict(song)
new_song["id"] = "black_wings"
new_song["title"] = "Black Wings"
new_song["artist"] = "SYSTEM"
new_song["bpm"] = bpm
new_song["duration"] = round(dur, 3)
new_song["difficulties"] = {
    "ez": {"chart": "charts/ez.json", "level": 6, "name": "EZ 封锁"},
    "hd": {"chart": "charts/hd.json", "level": 10, "name": "HD 侵蚀"},
    "in": {"chart": "charts/in.json", "level": 14, "name": "IN 崩坏"},
    "ex": {"chart": "charts/ex.json", "level": 17, "name": "EX 黑翼"},
}
new_song["cover"] = "cover.jpg"
new_song["boss"] = True
new_song["system_default"] = True
new_song["order"] = 5
new_song["gate"] = {"songs": ["everything", "foolish", "hanshuang", "heishan"], "grade": "A"}
new_song["unlock_chain"] = {"ez": "gate", "hd": "gate", "in": "hd", "ex": "in"}

final_manifest = {"format": "karazip", "version": 1,
                  "created_by": "black_wings builder",
                  "remark": "第一章魔王曲；曲绘/锁定态使用红框方块腐蚀层",
                  "song": new_song}

fixed_in_chart = None
if FIXED_IN.exists():
    fixed_in_chart = json.loads(FIXED_IN.read_text(encoding="utf-8"))
    print("use fixed IN chart", len(fixed_in_chart.get("notes", [])), "notes")

OUT.parent.mkdir(parents=True, exist_ok=True)
tmp = OUT.with_suffix(".karazip.tmp")
with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("manifest.json", json.dumps(final_manifest, ensure_ascii=False, indent=2))
    for diff in ("ez", "hd", "in", "ex"):
        if diff == "in" and fixed_in_chart is not None:
            z.writestr("charts/in.json", json.dumps(fixed_in_chart, ensure_ascii=False, indent=1))
            continue
        chart = {
            "format": "karazip-chart", "version": 1,
            "bpm": bpm, "offset": 0.0,
            "notes": [
                dict(t=n["t"], lane=n["lane"], type=n["type"],
                     **({"end": n["end"]} if n["type"] == "hold" else {}))
                for n in charts[diff]
            ],
            "effects": effects_for(diff),
        }
        z.writestr(f"charts/{diff}.json", json.dumps(chart, ensure_ascii=False, indent=1))
    z.writestr("audio/black_wings.ogg", audio)
    for name, data in cover.items():
        z.writestr(name, data)
tmp.replace(OUT)
print("written", OUT, OUT.stat().st_size)
print("phase", round(phase, 4), "bars", len(levels), "levels", {i: levels.count(i) for i in range(5)})
