# -*- coding: utf-8 -*-
"""直接给发布目录打 zip，作为 rar 之外的备用交付。"""
import zipfile
from pathlib import Path

src = Path(r"E:\乌羽世界\乌羽世界-发布版")
out = Path(r"E:\乌羽世界\乌羽世界-发布版-0.6.4.zip")
if out.exists():
    out.unlink()
with zipfile.ZipFile(out, "w", zipfile.ZIP_STORED) as z:
    for p in sorted(src.rglob("*")):
        if p.is_file():
            z.write(p, p.relative_to(src).as_posix())
print(out, out.stat().st_size)
