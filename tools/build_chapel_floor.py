#!/usr/bin/env python3
"""Paint the chapel the game is fought in.

Writes three files into assets/look/:

    chapel.png     what colour the stone is (one texel = one world unit)
    chapel_n.png   which way it faces: R,G = surface slope, B = how wet it is
    gobo.png       the shape moonlight takes after it has been through a window

The floor used to be 1,500 draw_rect calls a frame in one flat grey. It is a
painting now, because the thing that makes stone look like stone is that every
slab leans a slightly different way -- and the light in this game moves, so the
lean has to be real. The colour file is deliberately dull and mid-grey: all the
drama is in the light that falls on it (look/chapel.gdshader), and a floor that
already had its own drama would fight the things walking on it.

Everything comes from one seed, so running this twice gives the same chapel.

    python3 tools/build_chapel_floor.py
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "look")

ARENA = (1920, 1080)
# How much wall is painted past each edge of the arena. look/chapel.gd states
# the same three numbers; if you change one, change both.
WALL_TOP, WALL_SIDE, WALL_BOTTOM = 96, 40, 40
W = ARENA[0] + WALL_SIDE * 2
H = ARENA[1] + WALL_TOP + WALL_BOTTOM
CX, CY = ARENA[0] / 2, ARENA[1] / 2      # the rose sits here, in arena units
ROSE_R = 196.0                           # the glass; stone tracery outside it
SEED = 20260820                          # the seed dungeon.gd always used

rng = np.random.default_rng(SEED)


# --- small tools ------------------------------------------------------------

def blur(a, r):
    """Gaussian-ish blur of a float array, via three box passes."""
    a = a.astype(np.float32)
    r = max(1, int(round(r)))
    for _ in range(3):
        for ax in (0, 1):
            n = a.shape[ax]
            pad = [(0, 0), (0, 0)]
            pad[ax] = (r + 1, r)
            c = np.cumsum(np.pad(a, pad, mode="edge"), axis=ax, dtype=np.float64)
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=ax)
            lo = np.take(c, np.arange(0, n), axis=ax)
            a = ((hi - lo) / (2 * r + 1)).astype(np.float32)
    return a


def noise(cell, seed):
    """Smooth value noise in 0..1, one random value every `cell` units."""
    r = np.random.default_rng(seed)
    gw, gh = int(W / cell) + 3, int(H / cell) + 3
    small = Image.fromarray((r.random((gh, gw)) * 255).astype(np.uint8))
    big = small.resize((int(gw * cell), int(gh * cell)), Image.BICUBIC)
    return np.asarray(big, dtype=np.float32)[:H, :W] / 255.0


def fbm(cell, seed, octaves=4):
    out, amp, tot = np.zeros((H, W), np.float32), 1.0, 0.0
    for o in range(octaves):
        out += noise(max(cell / 2 ** o, 1.01), seed + o) * amp
        tot += amp
        amp *= 0.5
    return out / tot


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]],
                 np.float32) / 16.0 - 0.47


def posterise(rgb, steps):
    """Quantise value onto a few steps with an ordered dither.

    This is what makes a generated texture sit beside hand-placed pixels: a
    pixel artist has a dozen greys, not two hundred.
    """
    v = rgb.max(axis=2)
    t = np.tile(BAYER, (H // 4 + 1, W // 4 + 1))[:H, :W]
    q = np.clip(np.round(v * steps + t * 0.85), 1, steps) / steps
    return rgb * (q / np.maximum(v, 1e-3))[..., None]


# --- the paving -------------------------------------------------------------

label = np.full((H, W), -1, np.int32)       # which stone
edge = np.zeros((H, W), np.float32)         # how far in from its edge
stones = []                                 # (cx, cy, family)


def add_rect(x0, y0, x1, y1, fam, corner=3.0):
    """One slab, in ARENA units. Later slabs lie over earlier ones."""
    ix0, iy0 = int(round(x0)) + WALL_SIDE, int(round(y0)) + WALL_TOP
    ix1, iy1 = int(round(x1)) + WALL_SIDE, int(round(y1)) + WALL_TOP
    cx0, cy0, cx1, cy1 = max(ix0, 0), max(iy0, 0), min(ix1, W), min(iy1, H)
    if cx1 <= cx0 or cy1 <= cy0:
        return
    xs = np.arange(cx0, cx1, dtype=np.float32) + 0.5
    ys = np.arange(cy0, cy1, dtype=np.float32) + 0.5
    dx = np.minimum(xs - ix0, ix1 - xs)[None, :]
    dy = np.minimum(ys - iy0, iy1 - ys)[:, None]
    d = np.minimum(dx, dy)
    round_off = corner - np.hypot(np.maximum(corner - dx, 0), np.maximum(corner - dy, 0))
    d = np.where((dx < corner) & (dy < corner), round_off, d)
    label[cy0:cy1, cx0:cx1] = len(stones)
    edge[cy0:cy1, cx0:cx1] = d
    stones.append(((ix0 + ix1) / 2, (iy0 + iy1) / 2, fam))


NAVE = 74.0        # half-width of the cross that runs wall to wall through the rose


def lay_quarters():
    """Flagstones in courses, no two the same width, laid by somebody in a hurry."""
    y = 0.0
    while y < ARENA[1]:
        h = float(rng.choice([34, 40, 46]))
        if y + h > ARENA[1] - 14:
            h = ARENA[1] - y
        x = -float(rng.uniform(0, 40))
        while x < ARENA[0]:
            w = float(rng.uniform(38, 86))
            fam = rng.choice(["slate", "warm", "green", "dark"], p=[0.60, 0.13, 0.12, 0.15])
            add_rect(x, y, min(x + w, ARENA[0]), y + h, fam)
            x += w
        y += h


def lay_nave():
    """The cross: big worn slabs with a thin dark border, the way in and the way out."""
    b = 9.0
    for x0, x1 in ((0.0, CX - NAVE), (CX + NAVE, float(ARENA[0]))):
        n = max(1, int(round((x1 - x0) / 96.0)))
        for i in range(n):
            a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
            add_rect(a, CY - NAVE, c, CY - NAVE + b, "dark", 1.5)
            add_rect(a, CY + NAVE - b, c, CY + NAVE, "dark", 1.5)
            j = float(rng.uniform(-9, 9))
            add_rect(a, CY - NAVE + b, c, CY + j, "worn")
            add_rect(a, CY + j, c, CY + NAVE - b, "worn")
    for y0, y1 in ((0.0, CY - NAVE), (CY + NAVE, float(ARENA[1]))):
        n = max(1, int(round((y1 - y0) / 78.0)))
        for i in range(n):
            a, c = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
            add_rect(CX - NAVE, a, CX - NAVE + b, c, "dark", 1.5)
            add_rect(CX + NAVE - b, a, CX + NAVE, c, "dark", 1.5)
            j = float(rng.uniform(-10, 10))
            add_rect(CX - NAVE + b, a, CX + j, c, "worn")
            add_rect(CX + j, a, CX + NAVE - b, c, "worn")


yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
ax_, ay_ = xx - WALL_SIDE + 0.5, yy - WALL_TOP + 0.5          # arena units
rr = np.hypot(ax_ - CX, ay_ - CY)
th = np.arctan2(ay_ - CY, ax_ - CX)


def lay_ring(r0, r1, count, fam, turn=0.0):
    """A ring of wedge-cut stones round the rose."""
    global label, edge
    m = (rr >= r0) & (rr < r1)
    a = ((th - turn) / (2 * np.pi)) % 1.0 * count
    k = np.floor(a).astype(np.int32)
    side = np.minimum(a - k, 1 - (a - k)) / count * 2 * np.pi * rr
    d = np.minimum(np.minimum(rr - r0, r1 - rr), side)
    base = len(stones)
    label[m] = base + k[m]
    edge[m] = d[m]
    for i in range(count):
        t = (i + 0.5) / count * 2 * np.pi + turn
        rm = (r0 + r1) / 2
        stones.append((CX + np.cos(t) * rm + WALL_SIDE, CY + np.sin(t) * rm + WALL_TOP, fam))


# The dead are under the floor, as they are in any church old enough. Laid in
# the angles of the cross, out of the way of the rose.
LEDGERS = [
    (430, 372, 0), (668, 690, 1), (1254, 388, 2), (1496, 704, 3),
    (246, 760, 4), (1702, 330, 5), (820, 208, 6), (1106, 884, 7),
    (520, 930, 3), (1392, 168, 0),
]
LW, LH = 54, 104


def ledger_art(kind):
    """What is cut into a grave slab: a mask, 0..1, at 4x and brought down."""
    s = 4
    im = Image.new("L", (LW * s, LH * s), 0)
    d = ImageDraw.Draw(im)

    def ln(pts, w=2):
        d.line([(x * s, y * s) for x, y in pts], fill=255, width=int(w * s), joint="curve")

    def el(cx, cy, rx, ry, fill=None, w=1.6):
        d.ellipse([(cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s],
                  outline=255 if fill is None else None, fill=fill, width=int(w * s))

    d.rectangle([5 * s, 5 * s, (LW - 5) * s, (LH - 5) * s], outline=255, width=int(1.6 * s))
    m = LW / 2
    if kind in (0, 4):                         # a wheel cross on a stepped base
        el(m, 32, 13, 13)
        ln([(m, 14), (m, 78)], 3)
        ln([(m - 17, 32), (m + 17, 32)], 3)
        ln([(m - 10, 78), (m + 10, 78)], 2)
        ln([(m - 14, 84), (m + 14, 84)], 2)
    elif kind in (1, 5):                       # a skull over crossed bones
        el(m, 30, 11, 12, 255)
        d.rectangle([(m - 6) * s, 38 * s, (m + 6) * s, 46 * s], fill=255)
        el(m - 4.4, 31, 3, 3.6, 0)
        el(m + 4.4, 31, 3, 3.6, 0)
        for t in (-3, 0, 3):
            d.line([((m + t) * s, 41 * s), ((m + t) * s, 47 * s)], fill=0, width=s)
        ln([(m - 15, 54), (m + 15, 72)], 3)
        ln([(m + 15, 54), (m - 15, 72)], 3)
    elif kind in (2, 6):                       # an hourglass, nearly run out
        ln([(m - 12, 18), (m + 12, 18)], 3)
        ln([(m - 12, 62), (m + 12, 62)], 3)
        ln([(m - 10, 20), (m - 9, 28), (m - 1, 40), (m - 9, 52), (m - 10, 60)], 1.6)
        ln([(m + 10, 20), (m + 9, 28), (m + 1, 40), (m + 9, 52), (m + 10, 60)], 1.6)
        d.polygon([((m - 8) * s, 60 * s), ((m + 8) * s, 60 * s), (m * s, 50 * s)], fill=255)
        ln([(m, 40), (m, 50)], 1)
    else:                                      # an open eye, and rays
        el(m, 36, 16, 9)
        el(m, 36, 5, 5, 255)
        for i in range(9):
            t = np.pi * (1.08 + 0.105 * i)
            ln([(m + np.cos(t) * 20, 36 + np.sin(t) * 14),
                (m + np.cos(t) * 26, 36 + np.sin(t) * 22)], 1.4)
    r = np.random.default_rng(kind + 99)       # a name nobody can read any more
    for row in range(2 if kind in (0, 4) else 3):
        x = 11.0
        while x < LW - 13:
            w = float(r.uniform(2.5, 7))
            y = 86 - (2 - row) * 6 + (6 if kind in (0, 4) else 0)
            ln([(x, y), (min(x + w, LW - 11), y)], 1.6)
            x += w + 2.4
    return np.asarray(im.resize((LW, LH), Image.BOX), np.float32) / 255.0


print("laying stone")
lay_quarters()
lay_nave()
lay_ring(ROSE_R + 34, ROSE_R + 86, 30, "slate", 0.05)
lay_ring(ROSE_R + 25, ROSE_R + 34, 60, "dark")
lay_ring(ROSE_R, ROSE_R + 25, 45, "worn", 0.02)
lay_ring(0.0, ROSE_R, 1, "dark")

cut = np.zeros((H, W), np.float32)            # engraving
for lx, ly, kind in LEDGERS:
    x0, y0 = lx - LW // 2, ly - LH // 2
    add_rect(x0 - 3, y0 - 3, x0 + LW + 3, y0 + LH + 3, "dark", 2)
    add_rect(x0, y0, x0 + LW, y0 + LH, "ledger", 4)
    cut[y0 + WALL_TOP:y0 + WALL_TOP + LH, x0 + WALL_SIDE:x0 + WALL_SIDE + LW] = ledger_art(kind)

# Nothing here was cut with a machine, so nothing keeps a straight edge.
wx = ((noise(26, 11) - 0.5) * 5.0 + (noise(7, 12) - 0.5) * 2.6)
wy = ((noise(26, 13) - 0.5) * 5.0 + (noise(7, 14) - 0.5) * 2.6)
sx = np.clip(np.round(xx + wx), 0, W - 1).astype(np.int32)
sy = np.clip(np.round(yy + wy), 0, H - 1).astype(np.int32)
label, edge, cut = label[sy, sx], edge[sy, sx], cut[sy, sx]

N = len(stones)
sc = np.array([(s[0], s[1]) for s in stones], np.float32)
fam = np.array([s[2] for s in stones])
lab = np.clip(label, 0, N - 1)
FAMILY = {
    "slate": (0.415, 0.428, 0.465), "warm": (0.448, 0.432, 0.432),
    "green": (0.398, 0.428, 0.435), "dark": (0.318, 0.328, 0.370),
    "worn": (0.490, 0.488, 0.500), "ledger": (0.520, 0.512, 0.518),
}
stone_rgb = np.array([FAMILY[f] for f in fam], np.float32)
stone_rgb *= (1.0 + rng.normal(0, 0.075, N))[:, None].clip(0.82, 1.18)
tilt = rng.normal(0, 0.020, (N, 2)).astype(np.float32)      # every slab leans
tilt[fam == "ledger"] *= 0.4
sunk = (rng.random(N) < 0.045) & np.isin(fam, ["slate", "warm", "green", "dark"])
lift = rng.normal(0, 0.55, N).astype(np.float32) - sunk * 3.0

print("weathering it")
hgt = lift[lab] + tilt[lab, 0] * (xx - sc[lab, 0]) + tilt[lab, 1] * (yy - sc[lab, 1])
hgt += 2.2 * (1.0 - np.exp(-np.maximum(edge, 0) / 2.0))       # worn round at the lip
grain, lumps = fbm(5, 21, 3), fbm(17, 31, 3)
hgt += (lumps - 0.5) * 2.4 + (grain - 0.5) * 1.1
mortar = np.clip((1.9 - edge) / 1.2, 0, 1)
hgt -= mortar * 1.8
hgt -= cut * 1.5


# Cracks wander from a slab's edge and fork once.
def cracks(n):
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(SEED + 5)
    for _ in range(n):
        p = np.array([r.uniform(0, W), r.uniform(WALL_TOP, H - WALL_BOTTOM)])
        if np.hypot(p[0] - WALL_SIDE - CX, p[1] - WALL_TOP - CY) < ROSE_R + 60:
            continue
        a = r.uniform(0, 2 * np.pi)
        todo = [(p, a, int(r.integers(5, 13)), 2)]
        while todo:
            p, a, k, w = todo.pop()
            for i in range(k):
                a += r.normal(0, 0.55)
                q = p + np.array([np.cos(a), np.sin(a)]) * r.uniform(5, 13)
                d.line([tuple(p), tuple(q)], fill=255, width=w if i < k * 0.5 else 1)
                p = q
                if w == 2 and r.random() < 0.13:
                    todo.append((p.copy(), a + r.choice([-0.9, 0.9]), int(r.integers(2, 6)), 1))
    return np.asarray(im, np.float32) / 255.0


crack = cracks(120)
hgt -= crack * 2.0

# Grit in the joints and on the sunken stones.
gm = Image.new("L", (W, H), 0)
gd = ImageDraw.Draw(gm)
for _ in range(1500):
    x, y = rng.uniform(0, W), rng.uniform(WALL_TOP, H - WALL_BOTTOM)
    s = rng.choice([1, 1, 1, 2, 2, 3])
    gd.ellipse([x, y, x + s, y + s], fill=int(rng.integers(120, 255)))
grit = np.asarray(gm, np.float32) / 255.0
grit[rr < ROSE_R + 4] = 0
hgt += grit * 1.6

# --- colour ----------------------------------------------------------------

rgb = stone_rgb[lab]
rgb *= (0.90 + 0.20 * lumps + 0.10 * (grain - 0.5))[..., None]

# Six hundred years of feet have polished the way from the doors to the rose.
walk = np.maximum(np.exp(-((ay_ - CY) / 46.0) ** 2), np.exp(-((ax_ - CX) / 46.0) ** 2))
walk = np.maximum(walk, np.exp(-((rr - ROSE_R - 30) / 60.0) ** 2) * 0.8)
walk *= 0.55 + 0.45 * noise(60, 41)
rgb *= (1.0 + 0.13 * walk)[..., None]

# Damp, in big slow patches. It is darker and it shines.
damp = np.clip((fbm(210, 51, 3) - 0.52) * 5.0, 0, 1) * (1 - 0.7 * walk)
rgb *= (1.0 - 0.20 * damp)[..., None]

moss = np.clip((fbm(120, 61, 4) - 0.54) * 6.0, 0, 1)
moss = moss * np.clip(1.25 - np.maximum(edge, 0) / 5.0, 0, 1) * np.clip(grain * 2.2 - 0.6, 0, 1)
moss *= np.clip((rr - ROSE_R - 60) / 60.0, 0, 1)
rgb = rgb * (1 - 0.62 * moss[..., None]) + np.array([0.215, 0.315, 0.255]) * 0.62 * moss[..., None]

rgb *= (1.0 - 0.34 * np.exp(-np.maximum(edge, 0) / 2.6))[..., None]      # soot in the joints
rgb = rgb * (1 - mortar[..., None]) + np.array([0.165, 0.170, 0.205]) * mortar[..., None]
rgb *= (1.0 - 0.60 * crack)[..., None]
rgb *= (1.0 - 0.38 * cut)[..., None]
rgb *= (1.0 - 0.30 * sunk[lab])[..., None]
rgb = rgb * (1 - 0.5 * grit[..., None]) + np.array([0.50, 0.49, 0.50]) * 0.5 * grit[..., None]

# --- the walls --------------------------------------------------------------

inside = (ax_ >= 0) & (ax_ < ARENA[0]) & (ay_ >= 0) & (ay_ < ARENA[1])
top = ay_ < 0
WINDOW_X = [120 + 240 * i for i in range(8)]       # look/chapel.gd hangs glass here

wall_h = np.zeros((H, W), np.float32)
wall_c = np.zeros((H, W, 3), np.float32)
course = 16.0
row = np.floor((ay_ + WALL_TOP) / course)
off = (row % 2) * 17.0
col = np.floor((ax_ + off + 400) / 34.0)
fx, fy = (ax_ + off + 400) % 34.0, (ay_ + WALL_TOP) % course
bed = np.minimum(np.minimum(fx, 34 - fx), np.minimum(fy, course - fy))
tone = np.sin(row * 127.1 + col * 311.7) * 43758.5453
tone = tone - np.floor(tone)
wall_h = 1.8 * (1 - np.exp(-bed / 1.4)) + (lumps - 0.5) * 2.0 + (tone - 0.5) * 1.2
wall_c[:] = np.array([0.335, 0.345, 0.400])
wall_c *= (0.82 + 0.30 * tone + 0.16 * (lumps - 0.5))[..., None]
wall_c *= (1.0 - 0.45 * np.exp(-bed / 1.3))[..., None]
# It goes up into the dark a good way before it stops.
wall_c *= np.clip(0.34 + 0.66 * (ay_ + WALL_TOP) / 62.0, 0, 1)[..., None]

# buttresses between the windows, a plinth along the foot
for i in range(9):
    bx = 240.0 * i
    d = np.abs(ax_ - bx)
    m = d < 17
    wall_h = np.where(m, wall_h + 3.0 * np.clip((17 - d) / 3.0, 0, 1), wall_h)
    wall_c = np.where(m[..., None], wall_c * 1.18, wall_c)
    e = np.exp(-np.maximum(d - 17, 0) / 5.0) * (d >= 17)
    wall_c *= (1 - 0.45 * e)[..., None]
plinth = (ay_ > -13) & top
wall_h = np.where(plinth, 4.0 + 2.2 * (1 - np.exp(-np.maximum(np.minimum(ay_ + 13, -ay_ + 1), 0) / 1.5)), wall_h)
wall_c = np.where(plinth[..., None], np.array([0.41, 0.41, 0.455]) * (0.88 + 0.24 * lumps[..., None]), wall_c)
wall_c *= (1 - 0.4 * np.exp(-np.abs(ay_ + 13.5) / 1.2) * top)[..., None]

# window openings: a deep reveal the glass hangs in
def lancet(px, py, cx, base, w, h):
    """Signed depth inside a pointed arch: >0 inside."""
    x = np.abs(px - cx)
    spring = base - h + w * 0.86
    side = w / 2 - x
    # the head is two arcs struck from the opposite springing points
    arc = w - np.hypot(x + w / 2, py - spring)
    return np.where(py > spring, np.minimum(side, base - py), np.minimum(side, arc))

for wx_ in WINDOW_X:
    d = lancet(ax_, ay_, wx_, -20.0, 60.0, 74.0)
    hood = (d > -5) & (d <= 0) & top
    wall_h = np.where(hood, wall_h + 3.2, wall_h)
    wall_c = np.where(hood[..., None], np.array([0.46, 0.455, 0.49]) * (0.85 + 0.3 * lumps[..., None]), wall_c)
    hole = (d > 0) & top
    wall_h = np.where(hole, -6.0 + 4.0 * np.exp(-np.maximum(d, 0) / 2.0), wall_h)
    wall_c = np.where(hole[..., None], np.array([0.09, 0.095, 0.13])[None, None] + 0.16 * np.exp(-np.maximum(d, 0) / 2.4)[..., None], wall_c)

side = ~inside & ~top
cap = np.where((ax_ < 0) | (ax_ >= ARENA[0]), np.maximum(-ax_, ax_ - ARENA[0] + 1), ay_ - ARENA[1] + 1)
lip = np.clip(1 - np.abs(cap - 4) / 4.0, 0, 1)
side_c = np.array([0.150, 0.155, 0.195]) * (0.8 + 0.4 * lumps)[..., None] \
    * np.clip(1.15 - cap / 34.0, 0.25, 1)[..., None]
side_c = side_c * (1 - lip[..., None]) + np.array([0.40, 0.40, 0.445]) * (0.85 + 0.3 * lumps)[..., None] * lip[..., None]
side_h = lip * 4.0 + (lumps - 0.5) * 2.0

rgb = np.where(top[..., None], wall_c, np.where(side[..., None], side_c, rgb))
hgt = np.where(top, wall_h, np.where(side, side_h, hgt))

# The floor is darkest where it meets the wall. That one gradient is what
# stands the wall up.
foot = np.exp(-np.maximum(ay_, 0) / 15.0) * inside
for d in (ax_, ARENA[0] - ax_, ARENA[1] - ay_):
    foot = np.maximum(foot, 0.75 * np.exp(-np.maximum(d, 0) / 10.0) * inside)
rgb *= (1 - 0.55 * foot)[..., None]

# --- which way it faces -----------------------------------------------------

gx = np.zeros_like(hgt)
gy = np.zeros_like(hgt)
gx[:, 1:-1] = (hgt[:, 2:] - hgt[:, :-2]) * 0.5
gy[1:-1, :] = (hgt[2:, :] - hgt[:-2, :]) * 0.5
nx, ny = np.clip(-gx * 0.55, -1, 1), np.clip(-gy * 0.55, -1, 1)
wet = np.clip(damp * 0.75 + 0.35 * walk + 0.15, 0, 1) * (1 - mortar) * (1 - 0.8 * moss)
wet = np.where(top | side, 0.10, wet)

# A little relief is baked in from above, so the stone still reads as stone in
# the parts of the room no candle reaches.
rgb *= np.clip(1.0 + 0.30 * (-0.35 * nx - 0.80 * ny), 0.62, 1.38)[..., None]

# The rose is drawn by look/rose.gdshader; leave a dark bed for it.
bed = np.clip((ROSE_R + 1.0 - rr) / 2.0, 0, 1)
rgb = rgb * (1 - bed[..., None]) + np.array([0.09, 0.09, 0.12]) * bed[..., None]
nx, ny = nx * (1 - bed), ny * (1 - bed)

rgb = posterise(np.clip(rgb, 0.02, 0.98), 26)

os.makedirs(OUT, exist_ok=True)
albedo = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8))
albedo = albedo.quantize(160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
albedo.save(os.path.join(OUT, "chapel.png"), optimize=True)
normal = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, wet], axis=2)
normal = np.round(np.clip(normal, 0, 1) * 24) / 24
Image.fromarray((normal * 255 + 0.5).astype(np.uint8)).save(
    os.path.join(OUT, "chapel_n.png"), optimize=True)


# --- moonlight through a window --------------------------------------------

def gobo():
    """The patch a lancet window throws on the floor. Greyscale: the leads are
    the dark lines, and the chapel shader puts the colour in."""
    s, w, h = 4, 96, 224
    im = Image.new("L", (w * s, h * s), 0)
    d = ImageDraw.Draw(im)
    cx, base, ww, hh = w / 2, h - 10, 72.0, h - 22.0
    pts = []
    spring = base - hh + ww * 0.86
    for i in range(41):
        t = i / 40
        y = spring - np.sin(np.arccos(max(-1, min(1, 1 - t * 0.5)))) * ww
        x = cx - ww / 2 + (1 - np.cos(np.arcsin(min(1, (spring - y) / ww)))) * ww
        pts.append((min(x, cx), y))
    left = [(cx - ww / 2, base)] + pts
    right = [(2 * cx - x, y) for x, y in reversed(left)]
    d.polygon([(x * s, y * s) for x, y in left + right], fill=255)
    lead = int(3.0 * s)
    d.line([(cx * s, base * s), (cx * s, (spring - 4) * s)], fill=26, width=lead)
    for k in range(1, 5):
        y = base - (base - spring) * k / 4.4
        d.line([((cx - ww / 2) * s, y * s), ((cx + ww / 2) * s, y * s)], fill=30, width=lead)
    for k in range(-1, 9):                    # diamond quarries inside each light
        y0 = base - k * 24
        for a, b in ((-1, 1), (1, -1)):
            d.line([((cx + a * ww / 2) * s, y0 * s), ((cx + b * ww / 2) * s, (y0 - 48) * s)],
                   fill=120, width=int(1.3 * s))
    oc = spring - 24                          # a little rose in the head of it
    d.ellipse([(cx - 13) * s, (oc - 13) * s, (cx + 13) * s, (oc + 13) * s],
              fill=235, outline=26, width=lead)
    for i in range(6):
        t = i / 6 * 2 * np.pi
        d.line([(cx * s, oc * s), ((cx + np.cos(t) * 13) * s, (oc + np.sin(t) * 13) * s)],
               fill=60, width=int(1.6 * s))
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).polygon([(x * s, y * s) for x, y in left + right], fill=255)
    im = Image.fromarray(np.minimum(np.asarray(im), np.asarray(mask)))
    im = im.resize((w, h), Image.BOX).filter(ImageFilter.GaussianBlur(1.3))
    a = np.asarray(im, np.float32) / 255.0
    # Light falling a long way goes soft at the far end.
    soft = np.asarray(im.filter(ImageFilter.GaussianBlur(4)), np.float32) / 255.0
    t = np.linspace(1.0, 0.0, h)[:, None] ** 1.2
    a = a * (1 - t * 0.7) + soft * t * 0.7
    a *= 0.62 + 0.38 * np.linspace(0, 1, h)[:, None]
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "gobo.png"))


gobo()
for f in ("chapel.png", "chapel_n.png", "gobo.png"):
    print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")
sys.exit(0)
