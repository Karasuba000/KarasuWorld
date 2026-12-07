"""把编辑器自动保存的 IN 谱面固定进工程。

用法：python tools/freeze_editor_draft.py
- 备份整份自动保存草稿到 content/songs/_black_wings_src/editor_draft_fixed.karazip
- 抽出 charts/in.json 存为 _black_wings_src/charts/in_fixed.json
- 用草稿里的 IN 谱面替换最终黑翼曲包里的 charts/in.json，manifest 与其他难度保持不动
"""
from __future__ import annotations

import json
import shutil
import zipfile
from pathlib import Path

ROOT = Path(r"E:\乌羽世界\乌羽世界-godot")
DRAFT = Path(r"C:\Users\Administrator\AppData\Roaming\Godot\app_userdata\乌羽世界\_editor_draft.karazip")
FINAL = ROOT / "content/songs/black_wings.karazip"
SRC = ROOT / "content/songs/_black_wings_src"
STABLE = SRC / "editor_draft_fixed.karazip"
IN_FIXED = SRC / "charts/in_fixed.json"


def note_count(z: zipfile.ZipFile, name: str) -> int:
    return len(json.loads(z.read(name).decode("utf-8")).get("notes", []))


def main() -> None:
    if not DRAFT.exists():
        raise SystemExit(f"缺少自动保存草稿: {DRAFT}")
    if not FINAL.exists():
        raise SystemExit(f"缺少最终曲包: {FINAL}")

    SRC.mkdir(parents=True, exist_ok=True)
    shutil.copy2(DRAFT, STABLE)

    with zipfile.ZipFile(DRAFT) as d:
        in_bytes = d.read("charts/in.json")
        in_data = json.loads(in_bytes.decode("utf-8"))
    IN_FIXED.write_bytes(in_bytes)
    print("草稿 IN 音符:", len(in_data.get("notes", [])))
    print("草稿备份:", STABLE)

    tmp = FINAL.with_suffix(".tmp")
    with zipfile.ZipFile(FINAL) as src, zipfile.ZipFile(tmp, "w") as out:
        for item in src.infolist():
            data = src.read(item.filename)
            if item.filename == "charts/in.json":
                data = in_bytes
            out.writestr(item, data)
    tmp.replace(FINAL)

    with zipfile.ZipFile(FINAL) as z:
        print("最终包 IN 音符:", note_count(z, "charts/in.json"))
        print("最终包 EZ/HD/EX:", note_count(z, "charts/ez.json"), note_count(z, "charts/hd.json"), note_count(z, "charts/ex.json"))
        print("最终包大小:", FINAL.stat().st_size)


if __name__ == "__main__":
    main()
