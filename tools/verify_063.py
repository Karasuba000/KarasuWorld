# -*- coding: utf-8 -*-
"""0.6.3 交付自检：真魔王谱、假魔王包、PC pck、APK 内容。"""
import hashlib
import json
import zipfile
from pathlib import Path

ROOT = Path(r"E:\乌羽世界")
PROJ = ROOT / "乌羽世界-godot"
SONGS = PROJ / "content" / "songs"
PCK = ROOT / "乌羽世界-发布版" / "乌羽世界.pck"
APK = ROOT / "乌羽世界-安卓版" / "乌羽世界.apk"


def sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def pack_info(p: Path) -> None:
    with zipfile.ZipFile(p) as z:
        man = json.loads(z.read("manifest.json").decode("utf-8-sig"))
        song = man["song"]
        charts = {}
        for d, cfg in song.get("difficulties", {}).items():
            try:
                notes = json.loads(z.read(cfg["chart"]).decode("utf-8-sig"))["notes"]
            except KeyError:
                notes = []
            charts[d] = len(notes)
        print(p.name, p.stat().st_size, "bytes", "id=", song.get("id"),
              "bpm=", song.get("bpm"), "charts=", charts, "sha=", sha(p)[:16])
        print("   flags:", {k: song.get(k) for k in ("boss", "fake_boss", "fake_fail_misses", "next_song_id")})


print("== 曲包 ==")
pack_info(SONGS / "black_wings.karazip")
pack_info(SONGS / "_rude_scorpion.karazip")

print("== PC 发布包 ==")
data = PCK.read_bytes()
print("pck", len(data), "bytes")
for bad in (b"content/songs", b"songs/_source", b"tests/smoke_run", b"authoring.flag"):
    print("  ban", bad.decode(), "=", bad in data)
for need in (b"songs/heishan.karazip", b"songs/black_wings.karazip", b"songs/_rude_scorpion.karazip", b"scripts/boot.gd", b"SecretZone"):
    print("  need", need.decode(), "=", need in data)

print("== APK ==")
with zipfile.ZipFile(APK) as z:
    names = z.namelist()
    hits = [n for n in names if "rude_scorpion" in n or "save.json" in n or "authoring.flag" in n]
    print("apk", APK.stat().st_size, "bytes", "entries", len(names), "hits", hits[:10])
    print("  has lib arm64", any(n.startswith("lib/arm64-v8a/") for n in names))
