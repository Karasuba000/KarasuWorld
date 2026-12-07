# -*- coding: utf-8 -*-
"""生成魔王曲的静态曲绘：黑底 + 红色描边的独立方块，多层覆盖。

静态形态按用户设定做成“很多块盖在上面”，不是只有一块。
动态形态在游戏里由 CorruptCover 控件实时生成。
"""
from pathlib import Path
import random
from PIL import Image, ImageDraw

W, H = 1242, 931
RED = (255, 48, 64)
BG = (0, 0, 0)
COUNT = 520
OUT = Path(r"E:\乌羽世界\乌羽世界-godot\content\songs\_black_wings_src\cover.jpg")
PREVIEW = Path(r"E:\乌羽世界\乌羽世界-godot\content\songs\_black_wings_src\cover_preview.png")

rng = random.Random(20261202)
img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)

cx, cy = W * 0.5, H * 0.5
for i in range(COUNT):
    # 前几层大块做骨架，后面越叠越小；偶尔再压一块大的，形成“新块覆盖旧块”
    t = i / max(1, COUNT - 1)
    base = 360 * (1.0 - t * 0.78)
    if i < 18:
        base = rng.uniform(180, 430)
    if i % 41 == 0:
        base = rng.uniform(260, 480)
    size = max(9, int(base * rng.uniform(0.72, 1.18)))
    if size >= W:
        size = W - 8
    if size >= H:
        size = H - 8
    # 中央团块，越大的块越靠近中心
    spread = (0.30 if size > 240 else 0.36) * min(W, H)
    x = int(rng.gauss(cx, spread) - size / 2)
    y = int(rng.gauss(cy, spread * 0.92) - size / 2)
    # 留一点边距，但不强制完全在画内，允许被裁切，更像系统绘图
    x = max(-size // 5, min(W - size * 4 // 5, x))
    y = max(-size // 5, min(H - size * 4 // 5, y))
    d.rectangle([x, y, x + size, y + size], fill=BG, outline=RED, width=2)

img.save(OUT, quality=93, subsampling=0)
img.save(PREVIEW)
print("out", OUT, OUT.stat().st_size)
print("preview", PREVIEW, PREVIEW.stat().st_size)
