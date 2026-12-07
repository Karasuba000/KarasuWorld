# -*- coding: utf-8 -*-
"""生成隐藏假魔王谱 _rude_scorpion.karazip（186 BPM / 4K 拍砖 / 1/4→1/8→1/16）"""
import json
import zipfile
from pathlib import Path

ROOT = Path(r"E:\乌羽世界\乌羽世界-godot")
SONGS = ROOT / "content" / "songs"
AUDIO = SONGS / "_rude_scorpion_src" / "audio" / "rude_scorpion.ogg"
COVER = SONGS / "_black_wings_src" / "cover.jpg"
OUT = SONGS / "_rude_scorpion.karazip"

BPM = 186.0
BEAT = 60.0 / BPM
DURATION = 41.353288
NOTES = []


def chord(t: float) -> None:
    """一拍四键：4K 拍砖的核心，四轨同一时刻全押。"""
    for lane in range(4):
        NOTES.append({"t": round(t, 5), "lane": lane, "type": "tap"})


def grid(t0: float, t1: float, div: int) -> None:
    """div=1 每拍一下；2=每半拍；4=每 1/16 拍。"""
    step = BEAT / float(div)
    t = t0
    while t < t1 - 1e-6:
        chord(t)
        t += step


bar = 4.0 * BEAT
end = DURATION - 1.0
# 前 2 小节：1/4，先让玩家看清“四键同押”的形状
grid(0.0, 2.0 * bar, 1)
# 3~4 小节：1/8
grid(2.0 * bar, 4.0 * bar, 2)
# 5~8 小节：1/8 主干，尾端开始压成 1/16
grid(4.0 * bar, 7.0 * bar, 2)
grid(7.0 * bar, 8.0 * bar, 4)
# 9 小节之后：连续 1/16 四押铺底，中间再插 1/32 爆发（约 24 次/秒的四押）
grid(8.0 * bar, end, 4)
for b in range(16, 32, 4):
    t0 = b * bar
    if t0 >= end:
        break
    burst0 = t0 + 1.0 * bar
    burst1 = min(burst0 + 2.0 * BEAT, end)
    # 只在每两个 1/16 之间补一颗 1/32，避免同轨同一时刻重复落键
    step = BEAT / 8.0
    t = burst0 + step
    while t < burst1 - 1e-6:
        chord(t)
        t += 2.0 * step
# 末尾补齐到音频结束前
last = max((n["t"] for n in NOTES), default=0.0)
if last < end:
    grid(last + BEAT / 4.0, end, 4)

NOTES.sort(key=lambda n: (n["t"], n["lane"]))

song = {
    "id": "rude_scorpion",
    "title": "Rude Scorpion",
    "artist": "SYSTEM",
    "bpm": BPM,
    "duration": DURATION,
    "approach": 1.15,
    "audio": "audio/rude_scorpion.ogg",
    "cover": "cover.jpg",
    "levels": {"ez": 9, "hd": 13, "in": 16, "ex": 18},
    "difficulties": {
        "ez": {"chart": "charts/fake.json", "level": 9},
        "hd": {"chart": "charts/fake.json", "level": 13},
        "in": {"chart": "charts/fake.json", "level": 16},
        "ex": {"chart": "charts/fake.json", "level": 18},
    },
    "fake_boss": True,
    "fake_fail_misses": 2,
    "next_song_id": "black_wings",
    "boss": False,
    "redact": False,
}

chart = {
    "format": "karazip-chart",
    "version": 1,
    "bpm": BPM,
    "offset": 0.0,
    "notes": NOTES,
    "effects": [],
}

manifest = {
    "format": "karazip",
    "version": 1,
    "created_by": "tools/make_fake_pack.py",
    "remark": "隐藏假魔王：186 BPM 4K 拍砖，1/4→1/8→1/16，2 Miss 假失败",
    "song": song,
}

OUT.parent.mkdir(parents=True, exist_ok=True)
tmp = OUT.with_suffix(".tmp")
with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
    z.writestr("charts/fake.json", json.dumps(chart, ensure_ascii=False, indent=1))
    z.write(AUDIO, "audio/rude_scorpion.ogg")
    z.write(COVER, "cover.jpg")
tmp.replace(OUT)
print("written", OUT, OUT.stat().st_size, "notes", len(NOTES), "last", NOTES[-1]["t"])
