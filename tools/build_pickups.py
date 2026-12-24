#!/usr/bin/env python3
"""Paint the small things you walk over.

Writes into assets/look/:

    pickups.png   top row, the coin turning (8 frames of 12x12);
                  below it, soul motes in three sizes (4 frames of 12x16 each)
    alms.png      the common strongbox, 40x34: shut, giving way, open

The cursed chest a boss leaves already has art, a wooden trunk with a skull on
it. This one is the other half of that pair: an alms box with a scrap of the
chapel's own glass let into the front, and a candle's worth of light behind it.
Money is behind gold glass, a bargain is behind a skull.

    python3 tools/build_pickups.py
"""

import os

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "look")


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


INK = rgb("15121c")

# --- the coin -------------------------------------------------------------------
# A disc turning about its own upright axis. The edge has a thickness, so the
# narrow frames are a slab of dark gold rather than a line that flickers.
GOLD = [rgb(h) for h in ("5e330b", "9c5f12", "d8921f", "f7bf3e", "ffe48e", "fffbe0")]
coin = Image.new("RGBA", (96, 12))
for f in range(8):
    turn = np.pi * f / 8
    half, edge = 4.6 * abs(np.cos(turn)), 1.5 * abs(np.sin(turn))
    lit = np.cos(turn) >= 0
    for y in range(12):
        for x in range(12):
            u, v = x - 5.5, y - 5.5
            tall = np.sqrt(max(0.0, 1 - (v / 5.0) ** 2))
            if abs(v) > 5.0 or abs(u) > half * tall + edge + 0.45:
                continue
            on_face = half > 0.9 and ((u + edge * 0.5) / max(half, 0.1)) ** 2 + (v / 4.6) ** 2 < 0.80
            if on_face:
                k = 3 + (u - v * -1.0 < -2.2) - (u + v > 3.0)
                if half > 3.4 and abs(u + edge * 0.5) < 1.0 and abs(v) < 2.4:
                    k = 1 if lit else 2                      # the slot of an eye, on one side
            else:
                k = 4 if (u < 0 and v < 0) else (1 if u > 0 or v > 2 else 2)
            coin.putpixel((f * 12 + x, y), GOLD[k])

# --- soul motes -------------------------------------------------------------------
# Splinters of green glass, standing on their points, with a glint that climbs.
SOUL = [rgb(h) for h in ("0c3a1c", "1c7a34", "4fc83a", "a4ec3e", "e6f87c", "fdffdc")]
motes = Image.new("RGBA", (48, 48))
for size, (w, h) in enumerate(((2.2, 3.6), (3.1, 5.0), (4.2, 6.6))):
    for f in range(4):
        for y in range(16):
            for x in range(12):
                u, v = x - 5.5, y - 7.5
                reach = w * (1 - (v / h) if v > -h * 0.25 else (v + h) / (h * 0.75)) if abs(v) <= h else -1
                if v > -h * 0.25:
                    reach = w * (h - v) / (h * 1.25)
                if reach < 0 or abs(u) > reach + 0.35:
                    continue
                rim = abs(u) > reach - 0.65 or abs(v) > h - 0.8
                left, up = u < -0.2, v < -h * 0.25
                k = (4 if up else 3) if left else (3 if up else 1)
                if abs(u) < 0.9:
                    k = 4
                glint = h * (0.7 - 0.5 * f)
                if abs(v + u * 0.7 - glint) < 0.8:
                    k = 5
                if rim and k != 5:
                    k = max(k - 1, 1)
                motes.putpixel((f * 12 + x, size * 16 + y), SOUL[k])

sheet = Image.new("RGBA", (96, 60))
sheet.paste(coin, (0, 0))
sheet.paste(motes, (0, 12))
sheet.save(os.path.join(OUT, "pickups.png"))

# --- the alms box -----------------------------------------------------------------
IRON = [rgb(h) for h in ("20202c", "34354a", "4d5068", "6f738e", "9ba0b8")]
OAK = [rgb(h) for h in ("1c1418", "34222a", "4d333a", "6b4a4c", "8a6660")]
PANE = [rgb(h) for h in ("8a4a0c", "e08a1c", "ffbe48", "ffe9a0", "fffbe6")]


def box(d, x0, y0, x1, y1, tones, grain):
    d.rectangle([x0, y0, x1, y1], fill=tones[2])
    d.line([x0, y0, x1, y0], fill=tones[4])
    d.line([x0, y1, x1, y1], fill=tones[0])
    for y in range(y0 + grain, y1, grain):                   # planks
        d.line([x0, y, x1, y], fill=tones[1])
        d.line([x0 + (y * 7) % 9, y + 1, x0 + (y * 7) % 9 + 6, y + 1], fill=tones[3])


def strap(d, x, y0, y1):
    d.rectangle([x, y0, x + 3, y1], fill=IRON[2])
    d.line([x, y0, x, y1], fill=IRON[4])
    d.line([x + 3, y0, x + 3, y1], fill=IRON[0])
    for y in range(y0 + 2, y1, 5):
        d.point((x + 1, y), fill=IRON[4])
        d.point((x + 2, y + 1), fill=IRON[0])


def lancet(d, cx, top, bottom, w):
    for y in range(top, bottom + 1):
        k = min(1.0, (y - top + 0.6) / (w * 1.5))
        half = int(round(w * np.sqrt(max(0.0, 1 - (1 - k) ** 2))))
        d.line([cx - half - 1, y, cx + half + 1, y], fill=INK)
        if half <= 0:
            continue
        for x in range(cx - half, cx + half + 1):
            hot = 1 - np.hypot((x - cx) / (w + 1.0), (y - (top + bottom) * 0.52) / ((bottom - top) * 0.62))
            d.point((x, y), fill=PANE[int(np.clip(hot * 5.4, 0, 4))])
    d.line([cx, top + 1, cx, bottom], fill=INK)
    d.line([cx - w, (top + bottom) // 2 + 1, cx + w, (top + bottom) // 2 + 1], fill=INK)


alms = Image.new("RGBA", (120, 34))
for f in range(3):
    im = Image.new("RGBA", (40, 34))
    d = ImageDraw.Draw(im)
    lift = (0, 2, 0)[f]
    if f < 2:
        d.rectangle([5, 14, 34, 31], fill=INK)
        box(d, 6, 15, 33, 30, OAK, 5)
        if lift:                                              # the seam, and what is behind it
            d.rectangle([6, 14 - lift, 33, 14], fill=PANE[3])
            d.line([6, 15, 33, 15], fill=PANE[1])
        d.rectangle([4, 4 - lift, 35, 14 - lift], fill=INK)
        box(d, 5, 5 - lift, 34, 13 - lift, [OAK[1], OAK[2], OAK[3], OAK[4], rgb("b08a78")], 4)
        for x in (8, 28):
            strap(d, x, 5 - lift, 13 - lift)
            strap(d, x, 15, 30)
        lancet(d, 20, 9 - lift, 27, 4)
    else:
        d.rectangle([4, 0, 35, 12], fill=INK)                 # the lid, thrown back
        box(d, 5, 1, 34, 11, OAK[:4] + [OAK[3]], 4)
        for x in (8, 28):
            strap(d, x, 1, 11)
        d.rectangle([5, 12, 34, 31], fill=INK)
        d.rectangle([6, 13, 33, 18], fill=PANE[1])            # full to the brim
        r = np.random.default_rng(4)
        for x in range(6, 34):
            top = 13 + int(1.5 + 1.5 * np.sin(x * 0.55 + 1.0))
            for y in range(13, 19):
                if y < top:
                    d.point((x, y), fill=OAK[0])
                else:
                    d.point((x, y), fill=GOLD[int(r.choice([2, 3, 3, 4, 5]))])
        box(d, 6, 19, 33, 30, OAK, 5)
        for x in (8, 28):
            strap(d, x, 19, 30)
        lancet(d, 20, 18, 28, 3)
    alms.paste(im, (f * 40, 0))
alms.save(os.path.join(OUT, "alms.png"))
