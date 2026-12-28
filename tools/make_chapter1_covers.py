# -*- coding: utf-8 -*-
"""生成第一章缺失曲绘：If Everything Is False / Foolish Alpaca。
风格对齐同章 寒霜 / 氦闪：纯黑底、细线错位矩形、大字 + 小号标题。
用法：python tools/make_chapter1_covers.py
"""
from pathlib import Path
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "tools" / "_covers_tmp"
OUT.mkdir(parents=True, exist_ok=True)
SIZE = 900

FONT_SERIF = r"C:\Windows\Fonts\simsun.ttc"


def make_cover(name: str, glyph: str, subtitle: str, accent: tuple, seed: int, sub_size: int = 28):
    rng = random.Random(seed)
    nrng = np.random.default_rng(seed)
    ar, ag, ab = accent

    # 背景：纯黑 + 极淡的中心辉光
    base = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    d2 = ((xx - SIZE * 0.5) ** 2 + (yy - SIZE * 0.46) ** 2) / (SIZE * SIZE)
    glow = np.exp(-d2 * 5.5) * 15.0
    base[..., 0] = 4.0 + glow * ar / 255.0
    base[..., 1] = 5.0 + glow * ag / 255.0
    base[..., 2] = 7.0 + glow * ab / 255.0
    # 细微颗粒
    grain = nrng.normal(0, 4.2, (SIZE, SIZE, 1))
    base = np.clip(base + grain, 0, 255).astype(np.uint8)
    img = Image.fromarray(base, "RGB").convert("RGBA")

    # 矩形场：细线 + 低透明度填充，越靠近边缘越密
    layer_fill = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    layer_line = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    fd = ImageDraw.Draw(layer_fill)
    ld = ImageDraw.Draw(layer_line)

    def place_rect(x, y, w, h, bright=1.0):
        fill_a = int(rng.uniform(5, 16) * bright)
        line_a = int(rng.uniform(70, 170) * bright)
        fd.rectangle([x, y, x + w, y + h], fill=(ar, ag, ab, fill_a))
        ld.rectangle([x, y, x + w, y + h], outline=(ar, ag, ab, line_a), width=1)
        # 部分矩形加一条偏移的细边，制造叠影
        if rng.random() < 0.32:
            ox, oy = rng.choice([-3, -2, 2, 3]), rng.choice([-3, -2, 2, 3])
            ld.rectangle([x + ox, y + oy, x + w + ox, y + h + oy],
                         outline=(ar, ag, ab, int(line_a * 0.55)), width=1)

    # 大框铺底
    for _ in range(18):
        w = rng.randint(130, 300)
        h = rng.randint(90, 280)
        x = rng.randint(-60, SIZE - 40)
        y = rng.randint(-60, SIZE - 40)
        place_rect(x, y, w, h, bright=rng.uniform(0.55, 0.9))
    # 中框
    for _ in range(42):
        w = rng.randint(45, 150)
        h = rng.randint(40, 150)
        x = rng.randint(-30, SIZE - 20)
        y = rng.randint(-30, SIZE - 20)
        place_rect(x, y, w, h, bright=rng.uniform(0.75, 1.1))
    # 窄条 / 小方块
    for _ in range(16):
        if rng.random() < 0.5:
            w, h = rng.randint(16, 44), rng.randint(50, 130)
        else:
            w, h = rng.randint(40, 110), rng.randint(14, 40)
        x = rng.randint(0, SIZE - w)
        y = rng.randint(0, SIZE - h)
        place_rect(x, y, w, h, bright=rng.uniform(0.9, 1.25))

    # 线层轻微发光
    glow_layer = layer_line.filter(ImageFilter.GaussianBlur(2.2))
    glow_layer.putalpha(glow_layer.getchannel("A").point(lambda a: int(a * 0.45)))
    img = Image.alpha_composite(img, glow_layer)
    img = Image.alpha_composite(img, layer_fill)
    img = Image.alpha_composite(img, layer_line)

    # 文字层（主体大字 + 小标题）
    txt = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    td = ImageDraw.Draw(txt)
    big_font = ImageFont.truetype(FONT_SERIF, 350)
    td.text((SIZE // 2, 420), glyph, font=big_font, anchor="mm",
            fill=(238, 242, 241, 255), stroke_width=5, stroke_fill=(238, 242, 241, 255))

    sub_color = (
        int(ar * 0.62 + 255 * 0.38),
        int(ag * 0.62 + 255 * 0.38),
        int(ab * 0.62 + 255 * 0.38),
        255,
    )
    sub_font = ImageFont.truetype(FONT_SERIF, sub_size)

    def draw_tracked(text, cy, spacing=2):
        widths = [td.textbbox((0, 0), ch, font=sub_font)[2] for ch in text]
        total = sum(widths) + spacing * (len(text) - 1)
        x = (SIZE - total) / 2
        for ch, w in zip(text, widths):
            td.text((x, cy), ch, font=sub_font, anchor="lm", fill=sub_color)
            x += w + spacing

    draw_tracked(subtitle, 612, spacing=3 if len(subtitle) <= 6 else 1.6)

    # 大字下方微光
    txt_glow = txt.filter(ImageFilter.GaussianBlur(14))
    txt_glow.putalpha(txt_glow.getchannel("A").point(lambda a: int(a * 0.28)))
    img = Image.alpha_composite(img, txt_glow)
    img = Image.alpha_composite(img, txt)

    out_path = OUT / f"{name}.png"
    img.convert("RGB").save(out_path, "PNG", optimize=True)
    print("saved", out_path)


def install_cover(pack_path: Path, cover_path: Path):
    """把 cover.png 写入 karazip 并补全 manifest 的 song.cover，原条目与顺序保持不变。"""
    import io, json, zipfile

    with zipfile.ZipFile(pack_path, "r") as zin:
        entries = [(i, zin.read(i.filename)) for i in zin.infolist()]
        manifest = json.loads(zin.read("manifest.json").decode("utf-8"))
    manifest["song"]["cover"] = "cover.png"
    manifest_bytes = json.dumps(manifest, ensure_ascii=False, indent=2).encode("utf-8")
    cover_bytes = cover_path.read_bytes()

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zout:
        has_manifest = False
        has_cover = False
        for info, data in entries:
            name = info.filename
            if name.endswith("/"):
                continue
            if name == "manifest.json":
                zout.writestr("manifest.json", manifest_bytes)
                has_manifest = True
            elif name == "cover.png":
                zout.writestr("cover.png", cover_bytes)
                has_cover = True
            else:
                zout.writestr(info, data)
        assert has_manifest
        if not has_cover:
            zout.writestr("cover.png", cover_bytes)
    pack_path.write_bytes(buf.getvalue())
    print("installed cover ->", pack_path)


def main():
    import sys

    make_cover("everything", "伪", "If Everything Is False", (86, 224, 198), seed=1240, sub_size=27)
    make_cover("foolish", "愚", "Foolish Alpaca", (255, 126, 92), seed=1207, sub_size=29)

    if "--install" in sys.argv:
        for song_id in ("everything", "foolish"):
            cover = OUT / f"{song_id}.png"
            for pack in (ROOT / "content" / "songs" / f"{song_id}.karazip",
                         ROOT / "songs" / f"{song_id}.karazip"):
                if pack.exists():
                    install_cover(pack, cover)


if __name__ == "__main__":
    main()