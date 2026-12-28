# -*- coding: utf-8 -*-
"""生成魔王曲的基础包（音频 + 静态曲绘 + 空谱），随后交给 rechart_4k 生成三档。"""
from pathlib import Path
import json
import zipfile

ROOT = Path(r"E:\乌羽世界\乌羽世界-godot\content\songs\_black_wings_src")
OUT = Path(r"E:\乌羽世界\乌羽世界-godot\content\songs\_black_wings_src\black_wings_base.karazip")

song = {
    "id": "black_wings",
    "title": "Black Wings",
    "artist": "SYSTEM",
    "bpm": 128.0,
    "duration": 175.473,
    "approach": 1.2,
    "audio": "audio/black_wings.ogg",
    "judge": {"perfect_ms": 55.0, "good_ms": 115.0},
    "difficulties": {
        "ez": {"chart": "charts/ez.json", "level": 6},
        "hd": {"chart": "charts/hd.json", "level": 10},
        "in": {"chart": "charts/in.json", "level": 14},
    },
    "cover": "cover.jpg",
    "boss": True,
    "system_default": True,
    "order": 5,
    "gate": {
        "songs": ["everything", "foolish", "hanshuang", "heishan"],
        "grade": "A",
    },
    "unlock_chain": {"ez": "gate", "hd": "gate", "in": "hd", "ex": "in"},
}

for d in ("ez", "hd", "in"):
    chart = {
        "format": "karazip-chart",
        "version": 1,
        "bpm": 128.0,
        "offset": 0.0,
        "notes": [],
        "effects": [],
    }
    p = ROOT / "charts" / f"{d}.json"
    p.write_text(json.dumps(chart, ensure_ascii=False, indent=2), encoding="utf-8")

manifest = {"format": "karazip", "version": 1, "created_by": "black_wings builder", "song": song}
with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2))
    for d in ("ez", "hd", "in"):
        z.write(ROOT / "charts" / f"{d}.json", f"charts/{d}.json")
    z.write(ROOT / "audio" / "black_wings.ogg", "audio/black_wings.ogg")
    z.write(ROOT / "cover.jpg", "cover.jpg")
print(OUT, OUT.stat().st_size)

