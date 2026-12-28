# -*- coding: utf-8 -*-
import glob
import json
import zipfile

paths = glob.glob(r"E:\乌羽世界\乌羽世界-godot\content\songs\**\*.karazip", recursive=True)
print("id | chapter | order | boss | chapter_final | title")
print("---")
for p in sorted(paths):
    with zipfile.ZipFile(p) as z:
        song = json.loads(z.read("manifest.json"))["song"]
    print(
        f"{song.get('id')} | {song.get('chapter')} | {song.get('order')} | "
        f"{song.get('boss')} | {song.get('chapter_final')} | {song.get('title')}"
    )
