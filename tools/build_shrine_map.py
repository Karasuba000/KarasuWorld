#!/usr/bin/env python3
"""Build the Inari shrine map ground and a full-map preview.

Input : content/shrine_map/layout.json  (+ assets/east_shrine_free large sprites)
Output: assets/shrine_map/ground.png
        assets/shrine_map/glow.png
        assets/shrine_map/vignette.png
        assets/shrine_map/player_shadow.png
        shrine_real_preview.png  (full 1600x900 composite, for review)
        build/preview/shrine_preview_*.png  (camera crops, gitignored)

The ground is deliberately *not* a tiled texture: the stone approach, raked
gravel forecourt, pond and forest floor are painted once at 1600x900 so the
map has no visible 32px repetition.  Everything is seeded, so rebuilding is
deterministic.

Run from the project root:
    python tools/build_shrine_map.py
    python tools/build_shrine_map.py --skip-ground      # only re-composite preview
"""
from __future__ import annotations

import argparse
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
LAYOUT_PATH = ROOT / "content" / "shrine_map" / "layout.json"
OUT_DIR = ROOT / "assets" / "shrine_map"

LAYOUT = json.loads(LAYOUT_PATH.read_text(encoding="utf-8"))
W, H = LAYOUT["world"]


# --------------------------------------------------------------------------- utils

def smoothstep(a: float, b: float, x):
    t = np.clip((x - a) / float(b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise_field(scale: float, seed: int, w: int = W, h: int = H) -> np.ndarray:
    """Smooth value noise in [0,1] from a low-res random grid upsampled bicubically."""
    rng = np.random.default_rng(seed)
    gw = max(2, int(math.ceil(w / scale)) + 3)
    gh = max(2, int(math.ceil(h / scale)) + 3)
    grid = (rng.random((gh, gw)) * 255).astype(np.uint8)
    img = Image.fromarray(grid, "L").resize((w, h), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


def fbm(seed: int, scales, weights) -> np.ndarray:
    out = np.zeros((H, W), dtype=np.float32)
    for i, (scale, weight) in enumerate(zip(scales, weights)):
        out += weight * noise_field(scale, seed + i * 101)
    return out / float(sum(weights))


def as_mask_image(mask: np.ndarray) -> Image.Image:
    return Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8), "L")


def rgba_layer_to_canvas(canvas: Image.Image, layer: Image.Image, mask: np.ndarray) -> None:
    arr = np.asarray(layer.convert("RGBA"), dtype=np.uint8).copy()
    arr[..., 3] = np.where(mask, arr[..., 3], 0)
    canvas.alpha_composite(Image.fromarray(arr, "RGBA"))


# --------------------------------------------------------------------------- masks

X, Y = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32))

# Stone approach: bottom centre up to the forecourt, bending to the hall.
_path_knots_y = [500, 520, 550, 590, 640, 690, 740, 790, 840, 900]
_path_knots_x = [915, 874, 843, 824, 813, 806, 799, 797, 800, 800]
_cx = np.interp(np.arange(H, dtype=np.float32), _path_knots_y, _path_knots_x)
_PATH_EDGE_N = fbm(71, [80, 34, 15], [0.55, 0.3, 0.15])
_path_half = 52.0 + 8.0 * smoothstep(520, 700, Y)  # slightly wider at the foot
PATH = (np.abs(X - _cx[:, None]) < (_path_half + (_PATH_EDGE_N - 0.5) * 9.0)) & (Y >= 508)


def rounded_rect(x0, y0, x1, y1, r, grow=0.0):
    dx = np.maximum(np.maximum(x0 + r - X, X - (x1 - r)), 0.0)
    dy = np.maximum(np.maximum(y0 + r - Y, Y - (y1 - r)), 0.0)
    return np.sqrt(dx * dx + dy * dy) - r - grow


_court_edge = fbm(83, [90, 36, 16], [0.55, 0.3, 0.15])
COURT = rounded_rect(688, 322, 1216, 548, 54) + (_court_edge - 0.5) * 14.0 < 0.0
_front_edge = fbm(97, [60, 26], [0.65, 0.35])
FRONT = rounded_rect(858, 432, 1062, 552, 22) + (_front_edge - 0.5) * 8.0 < 0.0

# Pond (left of the approach, under the big sakura).
_pond_n = fbm(131, [110, 48, 20], [0.5, 0.3, 0.2])
_pond_ang = np.arctan2(Y - 720.0, X - 390.0)
_pond_r = np.sqrt(((X - 390.0) / 150.0) ** 2 + ((Y - 720.0) / 70.0) ** 2)
_pond_wobble = 1.0 + 0.10 * np.sin(_pond_ang * 3.0 + 0.8) + 0.06 * np.sin(_pond_ang * 5.0 - 1.7)
POND = _pond_r < (_pond_wobble + (_pond_n - 0.5) * 0.10)

# Forest edge darkness.
_edge_dist = np.minimum.reduce([X, W - 1 - X, Y, H - 1 - Y])
_edge_f = smoothstep(0.0, 140.0, _edge_dist)


# --------------------------------------------------------------------------- ground

def build_ground() -> Image.Image:
    rng = random.Random(20261224)

    # --- base moss / forest floor ------------------------------------------------
    big = fbm(11, [260, 120, 55, 24], [0.46, 0.28, 0.17, 0.09])
    fine = fbm(29, [55, 26, 12, 6], [0.45, 0.28, 0.18, 0.09])
    t = np.clip(0.18 + 0.66 * big + 0.28 * (fine - 0.5), 0.0, 0.999)
    palette = np.array(
        [(5, 13, 11), (8, 21, 16), (12, 30, 22), (17, 40, 28), (23, 50, 34), (31, 62, 42)],
        dtype=np.float32,
    )
    pos = t * (len(palette) - 1)
    lo = np.floor(pos).astype(np.int32)
    fr = (pos - lo)[..., None]
    col = palette[lo] * (1.0 - fr) + palette[np.minimum(lo + 1, len(palette) - 1)] * fr

    # warm bare-earth patches under the trees at the edges
    dirt_n = fbm(57, [180, 70, 30], [0.5, 0.3, 0.2])
    dirt_mask = smoothstep(0.58, 0.78, dirt_n) * (1.0 - smoothstep(70, 190, _edge_dist) * 0.35)
    dirt_mask = dirt_mask * 0.38
    col = col * (1.0 - dirt_mask[..., None]) + np.array([33, 28, 21], dtype=np.float32) * dirt_mask[..., None]

    # cool moon tint in the open, deep shadow at the forest border
    col *= (0.42 + 0.58 * _edge_f)[..., None]
    col += np.array([4, 7, 10], dtype=np.float32) * (0.25 + 0.75 * _edge_f)[..., None]

    canvas = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    draw = ImageDraw.Draw(canvas, "RGBA")

    # --- dark bush / fern silhouettes at the border -------------------------------
    border_pts = []
    for _ in range(90):
        side = rng.randrange(4)
        if side == 0:
            border_pts.append((rng.uniform(0, W), rng.uniform(0, 80)))
        elif side == 1:
            border_pts.append((rng.uniform(0, W), rng.uniform(H - 60, H)))
        elif side == 2:
            border_pts.append((rng.uniform(0, 75), rng.uniform(0, H)))
        else:
            border_pts.append((rng.uniform(W - 75, W), rng.uniform(0, H)))
    for bx, by in border_pts:
        for _ in range(rng.randrange(2, 5)):
            rw = rng.uniform(16, 36)
            rh = rng.uniform(10, 22)
            c = rng.choice([(9, 25, 18, 210), (11, 30, 20, 210), (7, 19, 16, 220)])
            ox = rng.uniform(-20, 20)
            oy = rng.uniform(-10, 10)
            draw.ellipse((bx + ox - rw, by + oy - rh, bx + ox + rw, by + oy + rh), fill=c)
            for _ in range(5):
                fx = bx + ox + rng.uniform(-rw, rw)
                fy = by + oy + rng.uniform(-rh, rh)
                draw.line((fx, fy, fx + rng.uniform(-8, 8), fy - rng.uniform(6, 15)),
                          fill=(18, 42, 28, 200), width=1)

    # --- raked gravel forecourt ---------------------------------------------------
    gb = fbm(41, [40, 18, 8], [0.5, 0.3, 0.2])
    gravel = np.empty((H, W, 3), dtype=np.float32)
    base_g = np.array([102, 105, 96], dtype=np.float32)
    gravel[:] = base_g
    gravel *= (0.86 + 0.28 * gb)[..., None]
    # wavy rake lines, 9px pitch, kept low-contrast so it reads as raked gravel, not wood
    rake = (Y + 3.0 * np.sin(X / 46.0 + Y / 150.0) + 1.2 * np.sin(X / 17.0)) % 9.0
    gravel[rake < 1.1] *= 0.84
    gravel[(rake >= 3.8) & (rake < 4.7)] *= 1.07
    # scattered pebble speckle
    speck = noise_field(3.2, 173)
    gravel[speck > 0.86] *= 0.74
    gravel[speck < 0.12] *= 0.84
    # keep the very edge of the gravel darker (borders / shadow)
    court_inner = rounded_rect(688, 322, 1216, 548, 54, grow=-7.0) + (_court_edge - 0.5) * 14.0 < 0.0
    gravel[COURT & ~court_inner] *= 0.72
    gravel_img = Image.fromarray(np.clip(gravel, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    rgba_layer_to_canvas(canvas, gravel_img, COURT)
    draw = ImageDraw.Draw(canvas, "RGBA")

    # a low ring of mossy cobbles frames the gravel; the approach path will cut through it
    court_inner2 = rounded_rect(688, 322, 1216, 548, 54, grow=-11.0) + (_court_edge - 0.5) * 14.0 < 0.0
    border_band = COURT & ~court_inner2
    bys, bxs = np.where(border_band)
    if len(bxs):
        for _ in range(380):
            k = rng.randrange(len(bxs))
            px, py = float(bxs[k]), float(bys[k])
            rw = rng.uniform(8, 15)
            rh = rng.uniform(5, 9)
            c = rng.choice([(89, 94, 86), (73, 80, 75), (102, 104, 94), (64, 72, 68)])
            draw.ellipse((px - rw, py - rh + 2, px + rw, py + rh + 2), fill=(8, 14, 12, 140))
            draw.ellipse((px - rw, py - rh, px + rw, py + rh), fill=(c[0], c[1], c[2], 255))
            draw.arc((px - rw, py - rh, px + rw, py + rh), 188, 325, fill=(c[0] + 26, c[1] + 28, c[2] + 22, 190), width=1)
            draw.arc((px - rw, py - rh, px + rw, py + rh), 20, 150, fill=(c[0] - 30, c[1] - 30, c[2] - 28, 220), width=1)
            if rng.random() < 0.30:
                draw.ellipse((px - rw * 0.45, py - rh * 0.9, px + rw * 0.4, py - rh * 0.1),
                             fill=(rng.choice([(42, 74, 44), (52, 84, 46), (35, 64, 41)]) + (220,)))

    # --- stone approach + hall landing -------------------------------------------
    def draw_paving(mask, region, rows, stone_w, palette, seed, joint=(38, 43, 40), start_y=470):
        """Rows of irregular flagstones, clipped to a mask."""
        lrng = random.Random(seed)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer, "RGBA")
        x0, x1 = region
        y = start_y
        while y < H + 60:
            h = lrng.randrange(rows[0], rows[1] + 1)
            sx = x0 - lrng.randrange(0, stone_w[1])
            while sx < x1:
                w = lrng.randrange(stone_w[0], stone_w[1] + 1)
                j = lrng.randrange(2, 5)
                pts = [
                    (sx + lrng.uniform(0, 4), y + lrng.uniform(0, 3)),
                    (sx + w - lrng.uniform(0, 4), y + lrng.uniform(0, 3)),
                    (sx + w - lrng.uniform(0, 4), y + h - lrng.uniform(0, 3)),
                    (sx + lrng.uniform(0, 4), y + h - lrng.uniform(0, 3)),
                ]
                c = lrng.choice(palette)
                ld.polygon([(pts[0][0] - j, pts[0][1] - j), (pts[1][0] + j, pts[1][1] - j),
                            (pts[2][0] + j, pts[2][1] + j), (pts[3][0] - j, pts[3][1] + j)],
                           fill=(joint[0], joint[1], joint[2], 235))
                ld.polygon(pts, fill=(c[0], c[1], c[2], 255))
                # bevel: light top-left, dark bottom-right
                ld.line([pts[0], pts[1]], fill=(c[0] + 26, c[1] + 25, c[2] + 20, 210), width=2)
                ld.line([pts[0], pts[3]], fill=(c[0] + 18, c[1] + 18, c[2] + 14, 180), width=2)
                ld.line([pts[2], pts[3]], fill=(c[0] - 28, c[1] - 28, c[2] - 26, 220), width=2)
                ld.line([pts[1], pts[2]], fill=(c[0] - 30, c[1] - 30, c[2] - 28, 220), width=2)
                # a couple of hairline cracks / spots
                for _ in range(lrng.randrange(0, 3)):
                    px = sx + lrng.uniform(10, max(11, w - 10))
                    py = y + lrng.uniform(8, max(9, h - 8))
                    ld.line((px, py, px + lrng.uniform(-9, 9), py + lrng.uniform(-5, 5)),
                            fill=(c[0] - 34, c[1] - 34, c[2] - 30, 150), width=1)
                sx += w + lrng.randrange(2, 6)
            y += h + lrng.randrange(2, 5)
        # crisp black-ish joints from the base show through if we knock out 2px gaps;
        # instead just darken the whole layer edge by clipping with the mask.
        rgba_layer_to_canvas(canvas, layer, mask)

    # base under the path so joints read as dark moss/stone rather than grass
    base_dark = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    bd = ImageDraw.Draw(base_dark, "RGBA")
    bd.rectangle((0, 0, W, H), fill=(31, 36, 34, 255))
    rgba_layer_to_canvas(canvas, base_dark, PATH | FRONT)
    draw_paving(
        PATH, (690, 930), (29, 40), (38, 60),
        [(98, 100, 90), (108, 108, 97), (88, 92, 85), (94, 96, 89), (103, 101, 91), (78, 84, 80)],
        311,
    )
    draw_paving(
        FRONT | (COURT & (Y > 500) & (X > 858) & (X < 1062)), (840, 1085), (38, 52), (64, 92),
        [(116, 112, 99), (124, 118, 103), (105, 104, 94), (111, 108, 97), (99, 100, 92)],
        547,
        start_y=400,
    )
    draw = ImageDraw.Draw(canvas, "RGBA")

    # --- pond ---------------------------------------------------------------------
    angs = np.linspace(0.0, 2.0 * math.pi, 160, endpoint=False)
    def pond_poly(rx_scale=1.0, ry_scale=1.0, wobble=True):
        pts = []
        for a in angs:
            w = 1.0 + (0.10 * math.sin(a * 3 + 0.8) + 0.06 * math.sin(a * 5 - 1.7) if wobble else 0.0)
            pts.append((390.0 + math.cos(a) * 150.0 * w * rx_scale, 720.0 + math.sin(a) * 70.0 * w * ry_scale))
        return pts

    # wet earth / shadow ring, then stone bank
    draw.polygon(pond_poly(1.16, 1.28), fill=(12, 20, 18, 235))
    outer = pond_poly(1.10, 1.18)
    draw.polygon(outer, fill=(48, 54, 51, 255))
    for a in np.linspace(0, 2 * math.pi, 92, endpoint=False):
        w = 1.0 + 0.10 * math.sin(a * 3 + 0.8) + 0.06 * math.sin(a * 5 - 1.7)
        rxp = 150.0 * w * 1.07
        ryp = 70.0 * w * 1.15
        px = 390.0 + math.cos(a) * rxp + rng.uniform(-5, 5)
        py = 720.0 + math.sin(a) * ryp + rng.uniform(-4, 4)
        rw = rng.uniform(9, 17)
        rh = rng.uniform(6, 11)
        c = rng.choice([(86, 91, 86), (70, 78, 75), (99, 102, 94), (61, 70, 67), (108, 108, 96)])
        draw.ellipse((px - rw, py - rh, px + rw, py + rh), fill=(c[0], c[1], c[2], 255))
        draw.arc((px - rw, py - rh, px + rw, py + rh), 185, 320, fill=(c[0] + 28, c[1] + 28, c[2] + 24, 200), width=2)
        draw.arc((px - rw, py - rh, px + rw, py + rh), 20, 150, fill=(c[0] - 34, c[1] - 34, c[2] - 32, 230), width=2)

    # water body
    water = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    wd = ImageDraw.Draw(water, "RGBA")
    rr = np.sqrt(((X - 390.0) / 146.0) ** 2 + ((Y - 720.0) / 64.0) ** 2)
    wn = fbm(191, [60, 26, 12], [0.5, 0.3, 0.2])
    wcol = np.empty((H, W, 3), dtype=np.float32)
    depth = np.clip(1.0 - rr, 0.0, 1.0)
    wcol[:] = np.array([11, 35, 40], dtype=np.float32)
    wcol += np.array([10, 34, 31], dtype=np.float32) * depth[..., None]
    wcol *= (0.84 + 0.34 * wn)[..., None]
    wimg = Image.fromarray(np.clip(wcol, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    # clip soft ellipse to the wobbled pond polygon
    pond_mask_img = Image.new("L", (W, H), 0)
    ImageDraw.Draw(pond_mask_img).polygon(pond_poly(0.985, 0.94), fill=255)
    water.paste(wimg, (0, 0), pond_mask_img)
    canvas.alpha_composite(water)
    draw = ImageDraw.Draw(canvas, "RGBA")
    # outline
    draw.line(pond_poly(0.985, 0.94) + [pond_poly(0.985, 0.94)[0]], fill=(8, 20, 22, 255), width=3)

    # ripples & reflections
    for _ in range(14):
        a = rng.uniform(0, 2 * math.pi)
        rad = rng.uniform(0.15, 0.9)
        px = 390 + math.cos(a) * 135 * rad
        py = 720 + math.sin(a) * 56 * rad
        rw = rng.uniform(10, 30)
        draw.arc((px - rw, py - rw * 0.32, px + rw, py + rw * 0.32), 190, 350,
                 fill=(108, 166, 164, rng.randrange(28, 70)), width=1)
    # moon glare streaks
    for i in range(7):
        yy = 692 + i * 7 + rng.uniform(-2, 2)
        ww = rng.uniform(8, 24)
        draw.line((372 - ww + rng.uniform(-8, 8), yy, 372 + ww, yy),
                  fill=(150, 194, 190, rng.randrange(24, 58)), width=1)
    # lily pads
    for _ in range(11):
        a = rng.uniform(0, 2 * math.pi)
        rad = rng.uniform(0.25, 0.86)
        px = 390 + math.cos(a) * 135 * rad
        py = 720 + math.sin(a) * 54 * rad
        rw = rng.uniform(6, 12)
        rh = rng.uniform(3, 6)
        c = rng.choice([(34, 76, 46), (42, 88, 50), (28, 66, 42)])
        draw.ellipse((px - rw, py - rh, px + rw, py + rh), fill=(c[0], c[1], c[2], 255))
        draw.pieslice((px - rw, py - rh, px + rw, py + rh), 20, 80, fill=(11, 42, 42, 255))
        draw.arc((px - rw, py - rh, px + rw, py + rh), 190, 330, fill=(c[0] + 28, c[1] + 34, c[2] + 20, 220), width=1)
    # koi
    for kx, ky, kc, flip in [(332, 734, (226, 130, 62), False), (438, 708, (232, 226, 208), True), (410, 742, (214, 110, 48), False)]:
        pts = [(kx, ky), (kx - 9, ky - 4), (kx - 16, ky - 7), (kx - 16, ky + 5), (kx - 9, ky + 4)]
        if flip:
            pts = [(2 * kx - px, py) for px, py in pts]
        draw.polygon(pts, fill=(kc[0], kc[1], kc[2], 235))
        draw.ellipse((kx - 3, ky - 3, kx + 3, ky + 3), fill=(kc[0] + 20, kc[1] + 18, kc[2] + 14, 235))
        draw.line((kx + (5 if flip else -5), ky - 2, kx + (10 if flip else -10), ky + 3), fill=(245, 245, 238, 170), width=1)

    # --- stepping stones: approach -> pond, forecourt -> shrine office -----------
    for sx, sy, sw, sh, tilt in [
        (726, 704, 24, 14, -6), (688, 700, 21, 13, 5), (650, 705, 23, 13, -4),
        (612, 700, 20, 12, 7), (574, 706, 22, 13, -3), (538, 711, 18, 11, 4),
        (1088, 562, 23, 14, 12), (1114, 590, 21, 13, -8), (1142, 618, 23, 14, 9),
        (1170, 644, 21, 13, -6),
    ]:
        if POND[int(sy), int(sx)]:
            continue
        pts = []
        for a in np.linspace(0, 2 * math.pi, 14, endpoint=False):
            rw = sw * (1.0 + 0.10 * math.sin(a * 3 + tilt))
            rh = sh * (1.0 + 0.08 * math.cos(a * 2 + tilt))
            pts.append((sx + math.cos(a) * rw, sy + math.sin(a) * rh))
        draw.polygon([(px + 3, py + 3) for px, py in pts], fill=(5, 11, 10, 150))
        draw.polygon([(px - 1, py - 1) for px, py in pts], fill=(45, 52, 48, 255))
        draw.polygon(pts, fill=(86, 91, 83, 255))
        draw.arc((sx - sw, sy - sh, sx + sw, sy + sh), 188, 325, fill=(124, 125, 112, 200), width=2)
        draw.arc((sx - sw, sy - sh, sx + sw, sy + sh), 25, 150, fill=(40, 48, 44, 220), width=1)
        if rng.random() < 0.45:
            draw.ellipse((sx - sw * 0.4, sy - sh * 0.75, sx + sw * 0.3, sy - sh * 0.15),
                         fill=(rng.choice([(44, 74, 45), (55, 85, 48)]) + (215,)))

    # --- mossy boulders scattered off the path ------------------------------------
    def draw_boulder(px: float, py: float, rw: float, rh: float) -> None:
        draw.ellipse((px - rw * 1.05 + 5, py - rh * 0.6 + rh * 0.65, px + rw * 1.05 + 5, py + rh * 0.95),
                     fill=(4, 11, 10, 150))
        body = [(px - rw, py + rh * 0.2), (px - rw * 0.72, py - rh * 0.72), (px - rw * 0.1, py - rh),
                (px + rw * 0.62, py - rh * 0.78), (px + rw, py - rh * 0.08), (px + rw * 0.82, py + rh * 0.68),
                (px + rw * 0.14, py + rh), (px - rw * 0.58, py + rh * 0.72)]
        draw.polygon([(x + 3, y + 4) for x, y in body], fill=(17, 27, 25, 245))
        draw.polygon(body, fill=(55, 64, 58, 255))
        draw.polygon([(px - rw * 0.76, py - rh * 0.34), (px - rw * 0.15, py - rh * 0.84),
                      (px + rw * 0.58, py - rh * 0.64), (px + rw * 0.42, py - rh * 0.18),
                      (px - rw * 0.3, py - rh * 0.08)], fill=(83, 91, 79, 255))
        draw.polygon([(px - rw * 0.55, py - rh * 0.6), (px - rw * 0.1, py - rh * 0.9),
                      (px + rw * 0.32, py - rh * 0.72), (px - rw * 0.08, py - rh * 0.48)],
                     fill=(108, 111, 94, 190))
        draw.line([(px - rw * 0.38, py - rh * 0.18), (px - rw * 0.04, py + rh * 0.08),
                   (px + rw * 0.22, py + rh * 0.02)], fill=(30, 40, 36, 220), width=1)
        # moss cap and a few blades
        for _ in range(rng.randrange(3, 7)):
            mx = px + rng.uniform(-0.7, 0.6) * rw
            my = py - rng.uniform(0.55, 0.95) * rh
            mr = rng.uniform(3, 7)
            draw.ellipse((mx - mr, my - mr * 0.5, mx + mr, my + mr * 0.5),
                         fill=(rng.choice([(40, 72, 43), (52, 86, 46), (33, 62, 40)]) + (230,)))
        for _ in range(2):
            bx = px + rng.uniform(-0.8, 0.8) * rw
            draw.line((bx, py + rh * 0.2, bx + rng.uniform(-3, 3), py - rng.uniform(6, 12)),
                      fill=(42, 78, 47, 220), width=1)

    for bx, by, brw, brh in [
        (612, 764, 26, 15), (1080, 772, 30, 17), (1436, 792, 24, 14), (604, 466, 22, 12),
        (134, 604, 32, 17), (1128, 602, 28, 15), (486, 468, 20, 11), (1220, 808, 22, 12),
        (700, 828, 18, 10), (1120, 470, 17, 9), (586, 620, 18, 10), (1470, 640, 22, 12),
    ]:
        if not (PATH[int(by), int(bx)] or COURT[int(by), int(bx)] or POND[int(by), int(bx)] or FRONT[int(by), int(bx)]):
            draw_boulder(bx, by, brw, brh)

    # --- grass tufts, moss, flowers, pebbles -------------------------------------
    not_ground = PATH | COURT | POND | FRONT
    tuft_mask = fbm(67, [50, 22, 10], [0.45, 0.35, 0.2])
    greens = [(36, 74, 48), (44, 86, 54), (28, 64, 42), (52, 96, 58), (24, 55, 38), (60, 104, 62)]
    for _ in range(13500):
        px = rng.uniform(0, W - 1)
        py = rng.uniform(0, H - 1)
        if not_ground[int(py), int(px)]:
            continue
        edge = _edge_f[int(py), int(px)]
        strength = 0.35 + 0.65 * edge
        if tuft_mask[int(py), int(px)] < 0.32 and rng.random() > 0.35 * strength:
            continue
        if rng.random() > 0.30 + 0.70 * strength:
            continue
        g = rng.choice(greens)
        g = tuple(int(v * (0.55 + 0.45 * strength)) for v in g)
        for _ in range(rng.randrange(2, 5)):
            hgt = rng.uniform(3, 9)
            lean = rng.uniform(-4, 4)
            draw.line((px, py, px + lean, py - hgt), fill=(g[0], g[1], g[2], rng.randrange(130, 225)), width=1)
        if rng.random() < 0.035:
            c = rng.choice([(210, 208, 178), (168, 180, 196), (230, 190, 190)])
            draw.point((px + rng.uniform(-2, 2), py - rng.uniform(5, 10)), fill=(c[0], c[1], c[2], 235))
            draw.point((px + rng.uniform(-2, 2), py - rng.uniform(5, 10)), fill=(c[0], c[1], c[2], 200))

    # moss clumps in the paving joints and along the sides
    for _ in range(140):
        py = rng.uniform(520, 895)
        px = float(_cx[int(py)]) + rng.choice([-1, 1]) * rng.uniform(40, 64)
        for _ in range(rng.randrange(4, 12)):
            ox = px + rng.uniform(-9, 9)
            oy = py + rng.uniform(-6, 6)
            g = rng.choice([(44, 78, 45), (58, 92, 50), (36, 65, 40)])
            draw.rectangle((ox, oy, ox + rng.uniform(1, 3), oy + rng.uniform(1, 3)), fill=(g[0], g[1], g[2], 190))

    # pebbles near the pond bank and path
    for _ in range(95):
        if rng.random() < 0.55:
            a = rng.uniform(0, 2 * math.pi)
            px = 390 + math.cos(a) * rng.uniform(150, 205)
            py = 720 + math.sin(a) * rng.uniform(70, 110)
        else:
            py = rng.uniform(535, 880)
            px = float(_cx[int(py)]) + rng.choice([-1, 1]) * rng.uniform(58, 95)
        if px < 10 or px > W - 10 or py < 10 or py > H - 10:
            continue
        rw = rng.uniform(3, 8)
        rh = rw * rng.uniform(0.5, 0.8)
        c = rng.choice([(95, 98, 89), (77, 83, 78), (110, 108, 96), (63, 72, 68)])
        draw.ellipse((px - rw, py - rh, px + rw, py + rh), fill=(c[0], c[1], c[2], 245))
        draw.arc((px - rw, py - rh, px + rw, py + rh), 185, 320, fill=(c[0] + 30, c[1] + 32, c[2] + 26, 190), width=1)

    # --- seasonal petals / fallen leaves under the trees --------------------------
    for p in LAYOUT.get("props", []):
        tex = p.get("tex", "")
        if not any(k in tex for k in ("sakura", "maple", "bamboo")):
            continue
        sc = float(p.get("scale", 1.0))
        base_x, base_y = float(p["x"]), float(p["y"])
        if "sakura" in tex:
            cols = [(246, 196, 210), (232, 162, 186), (214, 130, 158), (252, 220, 228)]
            n = 150
        elif "maple" in tex:
            cols = [(204, 102, 48), (170, 74, 34), (226, 142, 62), (150, 62, 30)]
            n = 90
        else:
            cols = [(96, 130, 62), (74, 108, 50), (128, 150, 72)]
            n = 55
        for _ in range(int(n * sc)):
            a = rng.uniform(0, 2 * math.pi)
            rad = math.sqrt(rng.random())
            px = base_x + math.cos(a) * 105 * sc * rad
            py = base_y + 6 + math.sin(a) * 58 * sc * rad + rng.uniform(-30, 30) * sc
            if px < 4 or px > W - 4 or py < 4 or py > H - 4:
                continue
            c = rng.choice(cols)
            if rng.random() < 0.55:
                size = rng.uniform(1.2, 2.6)
                draw.polygon([(px, py - size), (px + size, py), (px, py + size), (px - size, py)],
                             fill=(c[0], c[1], c[2], rng.randrange(150, 225)))
            else:
                draw.rectangle((px, py, px + rng.uniform(1, 3), py + rng.uniform(1, 2)),
                               fill=(c[0], c[1], c[2], rng.randrange(120, 200)))

    return canvas


# --------------------------------------------------------------------------- textures

def make_glow() -> None:
    size = 256
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    r = np.sqrt((xx - (size - 1) / 2) ** 2 + (yy - (size - 1) / 2) ** 2) / (size / 2)
    fall = np.clip(1.0 - r, 0.0, 1.0) ** 2.2
    img = np.zeros((size, size, 4), dtype=np.uint8)
    img[..., 0] = 255
    img[..., 1] = 178
    img[..., 2] = 104
    img[..., 3] = np.clip(fall * 255, 0, 255).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT_DIR / "glow.png")


def make_vignette() -> None:
    w, h = 1280, 720
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - (w - 1) / 2) / (w / 2)
    ny = (yy - (h - 1) / 2) / (h / 2)
    r = np.sqrt(nx * nx * 0.82 + ny * ny * 1.0)
    a = smoothstep(0.48, 1.22, r) * 0.72
    img = np.zeros((h, w, 4), dtype=np.uint8)
    img[..., 0] = 2
    img[..., 1] = 7
    img[..., 2] = 10
    img[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(OUT_DIR / "vignette.png")


def make_player_shadow() -> None:
    size = 64
    img = Image.new("RGBA", (size, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((6, 5, 58, 27), fill=(0, 0, 0, 150))
    img = img.filter(ImageFilter.GaussianBlur(3.0))
    img.save(OUT_DIR / "player_shadow.png")


# --------------------------------------------------------------------------- preview

def resolve_tex(p: str) -> Path:
    return ROOT / p.replace("res://", "")


def find_shadow(tex_path: Path) -> Path | None:
    cand = tex_path.with_name(tex_path.stem + "_shadow" + tex_path.suffix)
    return cand if cand.exists() else None


def tint_image(img: Image.Image, tint) -> Image.Image:
    arr = np.asarray(img.convert("RGBA"), dtype=np.float32).copy()
    arr[..., 0] *= tint[0]
    arr[..., 1] *= tint[1]
    arr[..., 2] *= tint[2]
    if len(tint) > 3:
        arr[..., 3] *= tint[3]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def flipped(img: Image.Image) -> Image.Image:
    arr = np.asarray(img)
    return Image.fromarray(arr[:, ::-1].copy(), "RGBA")


def place_piece(base: Image.Image, tex_path: Path, x: float, y: float, scale: float,
                tint, flip: bool, layer: Image.Image | None = None) -> tuple[int, int, int, int]:
    """Place a sprite so that the bottom-centre of its alpha bbox sits on (x,y).

    Returns the full-image top-left and scaled size.  If *layer* is given, the
    sprite is composited onto that RGBA layer instead of *base*.
    """
    src = Image.open(tex_path).convert("RGBA")
    src = tint_image(src, tint)
    if flip:
        src = flipped(src)
    target = base if layer is None else layer
    bbox = src.getbbox()
    if bbox is None:
        return (0, 0, 0, 0)
    sw, sh = max(1, round(src.width * scale)), max(1, round(src.height * scale))
    scaled = src.resize((sw, sh), Image.NEAREST)
    bx = (bbox[0] + bbox[2]) * 0.5 * scale
    by = bbox[3] * scale
    ox = int(round(x - bx))
    oy = int(round(y - by))
    target.alpha_composite(scaled, (ox, oy))
    return (ox, oy, sw, sh)


def add_glows(img: Image.Image, alpha_scale: float = 1.0, only_props: bool = False) -> Image.Image:
    base = np.asarray(img.convert("RGB"), dtype=np.float32).copy()
    glow_tex = Image.open(OUT_DIR / "glow.png").convert("RGBA")
    items = []
    for p in LAYOUT.get("props", []):
        for g in p.get("glow", []):
            items.append((float(p["x"]) + g[0], float(p["y"]) + g[1], g[2], g[3], g[4]))
    for gx, gy, radius, color, alpha in items:
        size = max(8, int(round(radius * 2)))
        tex = glow_tex.resize((size, size), Image.BICUBIC)
        arr = np.asarray(tex, dtype=np.float32) / 255.0
        a = arr[..., 3] * alpha * alpha_scale
        rgb = np.array(color, dtype=np.float32) * 255.0
        x0 = int(round(gx - size / 2))
        y0 = int(round(gy - size / 2))
        xs0, ys0 = max(0, x0), max(0, y0)
        xs1, ys1 = min(W, x0 + size), min(H, y0 + size)
        if xs1 <= xs0 or ys1 <= ys0:
            continue
        sub = a[ys0 - y0:ys1 - y0, xs0 - x0:xs1 - x0]
        base[ys0:ys1, xs0:xs1] += sub[..., None] * rgb[None, None, :] * 0.62
    return Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def build_preview(ground: Image.Image) -> Image.Image:
    canvas = ground.copy().convert("RGBA")
    props = list(LAYOUT.get("props", []))
    props.sort(key=lambda p: float(p["y"]))

    # shadows first (light stays top-left, so shadows are never flipped)
    shadow_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    placements = {}
    for p in props:
        tex = resolve_tex(p["tex"])
        sh = find_shadow(tex)
        if sh is None:
            continue
        src = Image.open(tex).convert("RGBA")
        if p.get("flip"):
            src = flipped(src)
        bbox = src.getbbox()
        if bbox is None:
            continue
        sc = float(p.get("scale", 1.0))
        bx = (bbox[0] + bbox[2]) * 0.5 * sc
        by = bbox[3] * sc
        ox = int(round(float(p["x"]) - bx))
        oy = int(round(float(p["y"]) - by))
        sw, shh = max(1, round(src.width * sc)), max(1, round(src.height * sc))
        simg = Image.open(sh).convert("RGBA").resize((sw, shh), Image.NEAREST)
        shadow_layer.alpha_composite(simg, (ox, oy))
    # slightly soften the combined shadow layer, and let the ground breathe through
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(0.6))
    sarr = np.asarray(shadow_layer, dtype=np.float32).copy()
    sarr[..., 3] *= 0.56
    canvas.alpha_composite(Image.fromarray(np.clip(sarr, 0, 255).astype(np.uint8), "RGBA"))

    for p in props:
        tex = resolve_tex(p["tex"])
        place_piece(canvas, tex, float(p["x"]), float(p["y"]),
                    float(p.get("scale", 1.0)), p.get("tint", [1, 1, 1]), bool(p.get("flip", False)))

    return add_glows(canvas, 1.0)


def save_camera_crop(preview: Image.Image, cx: float, cy: float, out_name: str) -> None:
    """1280x720 screenshot-equivalent crop for a 1280x720 window with zoom=2."""
    out_dir = ROOT / "build" / "preview"
    out_dir.mkdir(parents=True, exist_ok=True)
    vw, vh = 640.0, 360.0
    cx = max(vw / 2, min(W - vw / 2, cx))
    cy = max(vh / 2, min(H - vh / 2, cy))
    x0 = int(round(cx - vw / 2))
    y0 = int(round(cy - vh / 2))
    crop = preview.crop((x0, y0, x0 + int(vw), y0 + int(vh)))
    crop = crop.resize((1280, 720), Image.NEAREST)
    crop.convert("RGB").save(out_dir / out_name)


# --------------------------------------------------------------------------- main

def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--skip-ground", action="store_true", help="reuse the existing ground.png")
    ap.add_argument("--skip-preview", action="store_true")
    args = ap.parse_args()

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_glow()
    make_vignette()
    make_player_shadow()

    ground_path = OUT_DIR / "ground.png"
    if args.skip_ground and ground_path.exists():
        ground = Image.open(ground_path).convert("RGBA")
        print("reusing", ground_path)
    else:
        print("painting ground ...")
        ground = build_ground()
        ground.convert("RGB").save(ground_path)
        print("saved", ground_path, ground.size)

    if args.skip_preview:
        return
    preview = build_preview(ground)
    preview.convert("RGB").save(ROOT / "shrine_real_preview.png")
    save_camera_crop(preview, 800, 720, "shrine_preview_start.png")
    save_camera_crop(preview, 800, 560, "shrine_preview_path.png")
    save_camera_crop(preview, 950, 430, "shrine_preview_hall.png")
    print("saved preview", preview.size)


if __name__ == "__main__":
    main()
