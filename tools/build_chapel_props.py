#!/usr/bin/env python3
"""Paint the things that stand in the chapel: candles, their flames, the glass.

Writes into assets/look/:

    candles.png   six clusters of candles, 40x32 each, in a row
    flame.png     one candle flame, 10 frames of 12x18, in a row
    windows.png   eight stained-glass lancets, 60x74 each, in a row

One pixel is one world unit throughout, the same as chapel.png.

    python3 tools/build_chapel_props.py
"""

import os

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "look")


def hexes(*names):
    return np.array([[int(n[i:i + 2], 16) for i in (0, 2, 4)] for n in names], np.float32)


# --- candles ----------------------------------------------------------------

WAX = hexes("2a2026", "4d3b3a", "7a604f", "a98a68", "d4b585", "f3dda8", "fff3cf")
CW, CH = 40, 32

# x, how tall, how thick. Drawn back to front; the flame positions these imply
# are repeated in dungeon.gd as CANDLE_TIPS, printed below so they can be copied.
CLUSTERS = [
    [(13, 12, 4), (26, 9, 5), (20, 16, 5), (30, 5, 4), (9, 6, 4)],
    [(18, 14, 5), (27, 11, 4), (12, 8, 5)],
    [(11, 7, 4), (16, 13, 4), (23, 18, 5), (29, 10, 4), (20, 7, 5), (33, 5, 3)],
    [(20, 11, 6), (28, 6, 4), (12, 5, 4)],
    [(14, 17, 4), (20, 12, 5), (27, 15, 4), (10, 9, 4), (31, 7, 4)],
    [(17, 9, 5), (24, 13, 5), (11, 5, 3), (30, 6, 4)],
]


def candles():
    sheet = np.zeros((CH, CW * len(CLUSTERS), 4), np.float32)
    tips = []
    for c, cluster in enumerate(CLUSTERS):
        rng = np.random.default_rng(70 + c)
        base = CH - 7
        cell = np.zeros((CH, CW, 4), np.float32)

        def put(x, y, tone):
            if 0 <= x < CW and 0 <= y < CH:
                cell[y, x, :3] = WAX[int(np.clip(round(tone), 0, len(WAX) - 1))]
                cell[y, x, 3] = 255

        # wax that has run together on the floor
        xs = [q[0] for q in cluster]
        mid, half = (min(xs) + max(xs)) / 2, (max(xs) - min(xs)) / 2 + 6
        for y in range(base - 2, CH - 1):
            for x in range(CW):
                r = ((x - mid) / half) ** 2 + ((y - base - 1) / 4.2) ** 2
                if r + rng.uniform(-0.10, 0.10) < 1.0:
                    put(x, y, 1.0 + (1 - r) * 1.5 + (0.6 if y < base else 0))
        spots = []
        for k, (x0, h, w) in enumerate(cluster):
            foot = base + (k % 3) - 1
            top = foot - h
            left = x0 - w // 2
            spots.append((left + w / 2.0, top))
            for y in range(top, foot + 2):
                for i in range(w):
                    round_ = [0.5, 1.0, 0.3, -0.6, -1.0, -1.4][i] if w > 3 else [0.4, 0.4, -0.8][i]
                    # wax glows from inside for the first few pixels under a flame
                    hot = 3.0 * np.exp(-(y - top) / 3.6)
                    fall = -1.3 * (y - top) / max(h, 1)
                    put(left + i, y, 2.7 + round_ + hot + fall)
            for i in range(w):                       # a rim, and runs down the side
                put(left + i, top, 5.2 if 0 < i < w - 1 else 4.0)
                if rng.random() < 0.5:
                    run = int(rng.integers(2, max(3, h // 2 + 2)))
                    for y in range(top, top + run):
                        put(left + i, y, 4.6 - 0.9 * (y - top) / run)
            side = left - 1 if rng.random() < 0.5 else left + w
            for y in range(top + 1, top + 1 + int(rng.integers(2, max(3, h // 2 + 1)))):
                put(side, y, 3.2)
            put(int(left + w / 2.0), top - 1, 0)      # the wick
        sheet[:, c * CW:(c + 1) * CW] = cell
        tips.append(spots)
    Image.fromarray(sheet.astype(np.uint8)).save(os.path.join(OUT, "candles.png"), optimize=True)
    print("const CANDLE_TIPS := [")
    for t in tips:
        print("\t[" + ", ".join("Vector2(%.1f, %.1f)" % (x - CW / 2, y - (CH - 7)) for x, y in t) + "],")
    print("]")


# --- a flame ----------------------------------------------------------------

FW, FH, FN = 12, 18, 10
FIRE = hexes("3a4fb8", "a8300f", "e8641a", "ffa52e", "ffd866", "fff6d2")


def flame():
    s = 6
    sheet = np.zeros((FH, FW * FN, 4), np.float32)
    for f in range(FN):
        t = f / FN * 2 * np.pi
        yy, xx = np.mgrid[0:FH * s, 0:FW * s].astype(np.float32) / s
        tall = 11.5 + 1.5 * np.sin(t) + 0.8 * np.sin(2 * t + 1.0)
        u = (FH - 2.0 - yy) / tall                     # 0 at the wick, 1 at the tip
        c = np.clip(u, 0, 1)
        sway = (np.sin(t + u * 2.4) * 1.5 + np.sin(2 * t - u * 3.5) * 0.5) * c ** 1.6
        x = (xx + 0.0) - FW / 2 - sway
        # pinched at the wick, fullest a third of the way up, drawn out to a point
        wide = 5.1 * (c + 0.05) ** 0.55 * (1 - c) ** 1.15 + 0.25
        body = np.where((u > -0.03) & (u < 1), 1 - np.abs(x) / wide, -1.0)
        heat = np.clip(body, 0, 1) ** 0.8 * 0.95 + 0.20 - 0.62 * np.abs(c - 0.22) ** 1.1
        cover = (body > 0).reshape(FH, s, FW, s)
        a = cover.mean((1, 3))
        h = np.where(body > 0, heat, 0).reshape(FH, s, FW, s).sum((1, 3)) / np.maximum(cover.sum((1, 3)), 1)
        idx = np.clip(np.round(1 + h * 4.6), 1, 5).astype(int)
        idx[FH - 3] = np.where(idx[FH - 3] < 4, 0, idx[FH - 3])      # the blue at the wick
        px = np.zeros((FH, FW, 4), np.float32)
        px[..., :3] = FIRE[idx]
        px[..., 3] = np.where(a > 0.38, 255, 0)
        sheet[:, f * FW:(f + 1) * FW] = px
    Image.fromarray(sheet.astype(np.uint8)).save(os.path.join(OUT, "flame.png"), optimize=True)


# --- the glass --------------------------------------------------------------

GW, GH = 60, 74
S = 6
LEAD = (14, 13, 22)
BLUES = ["1d3a8f", "264fae", "2c63c4", "1a2f74", "3a7bd0"]
DEEPS = ["4a2a8c", "3a2478", "5b36a4", "2d2a80", "6a3fae"]
HOT = {"gold": "ffc24a", "amber": "f08a24", "ruby": "c81e3c", "rose": "ff5a5a",
       "white": "fff0cc", "green": "2f9a5c", "sky": "7ec8f0", "violet": "9a5cf0"}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lancet_points(cx, base, w, h, inset=0.0):
    w, h = w - inset * 2, h - inset * 2
    base -= inset
    spring = base - h + w * 0.86
    pts = [(cx - w / 2, base)]
    for i in range(33):
        a = i / 32 * np.pi / 3
        pts.append((cx + w / 2 - w * np.cos(a), spring - w * np.sin(a)))
    return pts + [(2 * cx - x, y) for x, y in reversed(pts)]


def windows():
    sheet = Image.new("RGBA", (GW * 8, GH), (0, 0, 0, 0))
    for k in range(8):
        rng = np.random.default_rng(500 + k)
        im = Image.new("RGB", (GW * S, GH * S), LEAD)
        d = ImageDraw.Draw(im)

        def poly(pts, col, w=1.5):
            q = [(x * S, y * S) for x, y in pts]
            d.polygon(q, fill=rgb(col))
            d.line(q + [q[0]], fill=LEAD, width=int(w * S), joint="curve")

        def disc(x, y, r, col, w=1.5):
            d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S],
                      fill=rgb(col), outline=LEAD, width=int(w * S))

        # diamond quarries behind everything, no two panes the same blue
        for j in range(-2, 12):
            for i in range(-2, 9):
                x, y = i * 9.0 + (4.5 if j % 2 else 0), j * 7.5
                pool = BLUES if rng.random() < 0.72 else DEEPS
                poly([(x, y - 7.5), (x + 4.5, y), (x, y + 7.5), (x - 4.5, y)],
                     pool[int(rng.integers(len(pool)))], 1.0)
        cx, cy = GW / 2, 43.0
        # a halo for the figure to stand in
        for i in range(12):
            a0, a1 = i / 12 * 2 * np.pi, (i + 1) / 12 * 2 * np.pi
            poly([(cx + np.cos(a0) * 10, cy + np.sin(a0) * 10), (cx + np.cos(a0) * 19, cy + np.sin(a0) * 19),
                  (cx + np.cos((a0 + a1) / 2) * 20, cy + np.sin((a0 + a1) / 2) * 20),
                  (cx + np.cos(a1) * 19, cy + np.sin(a1) * 19), (cx + np.cos(a1) * 10, cy + np.sin(a1) * 10)],
                 HOT["ruby"] if i % 2 else HOT["violet"], 1.4)
        disc(cx, cy, 11.5, ["14245c", "2a1650"][k % 2], 1.6)
        # The night, told left to right along the wall: a light, a death, the
        # sand, the thing that watches, a blade, a wood, a crown, the morning.
        if k == 0:
            poly([(cx - 3, cy + 9), (cx - 3, cy - 1), (cx + 3, cy - 1), (cx + 3, cy + 9)], HOT["white"])
            poly([(cx, cy - 11), (cx + 3.6, cy - 4), (cx, cy - 1), (cx - 3.6, cy - 4)], HOT["gold"])
        elif k == 1:
            disc(cx, cy - 2, 7, HOT["white"])
            poly([(cx - 4, cy + 3), (cx + 4, cy + 3), (cx + 3, cy + 9), (cx - 3, cy + 9)], HOT["white"])
            disc(cx - 2.8, cy - 1, 2.0, "120c1c", 0.2)
            disc(cx + 2.8, cy - 1, 2.0, "120c1c", 0.2)
        elif k == 2:
            poly([(cx - 7, cy - 9), (cx + 7, cy - 9), (cx, cy)], HOT["sky"])
            poly([(cx - 7, cy + 9), (cx + 7, cy + 9), (cx, cy)], HOT["gold"])
        elif k == 3:
            poly([(cx - 11, cy), (cx - 5, cy - 5.5), (cx, cy - 7), (cx + 5, cy - 5.5), (cx + 11, cy),
                  (cx + 5, cy + 5.5), (cx, cy + 7), (cx - 5, cy + 5.5)], HOT["white"])
            disc(cx, cy, 5, HOT["ruby"])
            disc(cx, cy, 2, "120c1c", 0.2)
        elif k == 4:
            poly([(cx, cy - 12), (cx + 2.6, cy - 8), (cx + 2.6, cy + 3), (cx - 2.6, cy + 3), (cx - 2.6, cy - 8)], HOT["sky"])
            poly([(cx - 7, cy + 3), (cx + 7, cy + 3), (cx + 7, cy + 6), (cx - 7, cy + 6)], HOT["gold"])
            poly([(cx - 1.8, cy + 6), (cx + 1.8, cy + 6), (cx + 1.8, cy + 11), (cx - 1.8, cy + 11)], HOT["amber"])
        elif k == 5:
            poly([(cx - 2, cy + 10), (cx - 2, cy), (cx + 2, cy), (cx + 2, cy + 10)], HOT["amber"])
            for x, y, r in ((-5, -1, 5), (5, -1, 5), (0, -6, 5.5)):
                disc(cx + x, cy + y, r, HOT["green"])
        elif k == 6:
            poly([(cx - 9, cy + 6), (cx - 9, cy - 5), (cx - 4.5, cy), (cx, cy - 8), (cx + 4.5, cy),
                  (cx + 9, cy - 5), (cx + 9, cy + 6)], HOT["gold"])
            for x in (-5, 0, 5):
                disc(cx + x, cy + 3, 1.8, HOT["ruby"], 0.8)
        else:
            for i in range(12):
                a = i / 12 * 2 * np.pi
                poly([(cx + np.cos(a - 0.2) * 5, cy + np.sin(a - 0.2) * 5),
                      (cx + np.cos(a) * 11, cy + np.sin(a) * 11),
                      (cx + np.cos(a + 0.2) * 5, cy + np.sin(a + 0.2) * 5)], HOT["amber"], 0.8)
            disc(cx, cy, 6, HOT["gold"])
        # a small light in the head of the arch, and the frame
        disc(cx, 14.0, 6.0, HOT["amber"] if k % 2 else HOT["rose"], 1.6)
        disc(cx, 14.0, 2.4, HOT["white"], 0.8)
        for y in (25.0, 63.0):
            d.line([(0, y * S), (GW * S, y * S)], fill=LEAD, width=int(1.8 * S))
        m = Image.new("L", im.size, 0)
        ImageDraw.Draw(m).polygon([(x * S, y * S) for x, y in lancet_points(GW / 2, GH, GW, GH)], fill=255)
        q = [(x * S, y * S) for x, y in lancet_points(GW / 2, GH, GW, GH, 1.2)]
        d.line(q + [q[0]], fill=LEAD, width=int(2.6 * S))
        im = np.asarray(im.resize((GW, GH), Image.BOX), np.float32)
        # hand-blown: streaks, bubbles, thicker at the bottom of every pane
        streak = np.random.default_rng(k).normal(1.0, 0.09, (GH, 1)) * np.random.default_rng(k + 9).normal(1.0, 0.07, (1, GW))
        im = np.clip(im * streak[..., None], 0, 255)
        im = np.round(im / 12) * 12
        a = np.asarray(m.resize((GW, GH), Image.BOX))
        out = np.dstack([im, np.where(a > 128, 255, 0)]).clip(0, 255).astype(np.uint8)
        sheet.paste(Image.fromarray(out), (GW * k, 0))
    sheet.save(os.path.join(OUT, "windows.png"), optimize=True)


os.makedirs(OUT, exist_ok=True)
candles()
flame()
windows()
