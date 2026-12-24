#!/usr/bin/env python3
"""Paint the brushes every effect in the game is made with.

Writes into assets/look/:

    fx.png     an 8x8 sheet of 64px brushes
    ramps.png  one row of colour per material (look/ramps are named in vfx.gd)

No brush has a colour. Each channel says something about the SHAPE instead:

    R  heat   0 at the rim of the thing .. 1 at its heart
    G  keep   what lasts: as an effect dies, low numbers go first
    A  cover  where there is any paint at all

look/paint.gdshader looks heat up in a row of ramps.png. That split is the whole
art style in one trick. The same flame brush is a candle in one row and a curse
in another, because the rows differ in one way that matters: everything that is
yours has a LIGHT heart, and everything that is theirs has a DARK one. You can
tell whose it is with the colour turned off.

    python3 tools/build_vfx_atlas.py
"""

import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "look")
CELL, S = 64, 4
N = CELL * S

# The order here is the order in the sheet, and vfx.gd's Brush enum.
BRUSHES = [
    "glow", "puff_a", "puff_b", "wisp", "flame_a", "flame_b", "flame_c", "ember",
    "needle", "star", "burst", "shard_a", "shard_b", "shard_c", "pane", "chip",
    "crescent", "crescent_thin", "curl", "comet_a", "comet_b", "comet_c", "claw", "fang",
    "scorch", "splat_a", "splat_b", "crack", "rays", "pillar", "tendril", "skull",
    "leaf", "thorn", "bone", "drop", "mote", "dash", "moon", "feather",
]

yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
U = (xx + 0.5) / N * 2 - 1           # -1..1, right
V = (yy + 0.5) / N * 2 - 1           # -1..1, DOWN
R = np.hypot(U, V)
A = np.arctan2(V, U)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0 + 1e-9), 0, 1)
    return t * t * (3 - 2 * t)


def noise(cells, seed, octaves=3):
    out, amp, tot = np.zeros((N, N), np.float32), 1.0, 0.0
    for o in range(octaves):
        r = np.random.default_rng(seed + o * 17)
        n = int(cells * 2 ** o) + 1
        im = Image.fromarray((r.random((n, n)) * 255).astype(np.uint8))
        out += np.asarray(im.resize((N, N), Image.BICUBIC), np.float32) / 255 * amp
        tot += amp
        amp *= 0.55
    out /= tot
    return np.clip((out - out.min()) / (out.max() - out.min()), 0, 1)


def poly(points):
    im = Image.new("L", (N, N), 0)
    ImageDraw.Draw(im).polygon([((x + 1) / 2 * N, (y + 1) / 2 * N) for x, y in points], fill=255)
    return np.asarray(im, np.float32) / 255


def inset(mask, px):
    """How deep inside the mask, 0 at its edge .. 1 at `px` (in cell pixels) in."""
    im = Image.fromarray((mask * 255).astype(np.uint8))
    acc = np.zeros((N, N), np.float32)
    steps = 6
    for i in range(steps):
        r = max(1, int(px * S * (i + 1) / steps))
        acc += np.asarray(im.filter(ImageFilter.MinFilter(3 if r < 2 else r // 2 * 2 + 1)), np.float32) / 255
    return acc / steps


def steps(h, n):
    return np.round(h * n) / n


out = {}


def brush(name, heat, keep, cover):
    out[name] = (np.clip(heat, 0, 1), np.clip(keep, 0, 1), np.clip(cover, 0, 1))


# --- soft things: smoke, light, fire ----------------------------------------

f = np.clip(1 - R, 0, 1)
brush("glow", f ** 0.9, f, f ** 1.7)


def puff(seed, lobes):
    r = np.random.default_rng(seed)
    height = np.full((N, N), -1.0, np.float32)
    for i in range(lobes):
        a = i / lobes * 2 * np.pi + r.uniform(-0.3, 0.3)
        d = 0.0 if i == 0 else r.uniform(0.26, 0.44)
        rad = 0.52 if i == 0 else r.uniform(0.26, 0.42)
        x, y = np.cos(a) * d, np.sin(a) * d * 0.9
        q = 1 - ((U - x) ** 2 + (V - y) ** 2) / rad ** 2
        height = np.maximum(height, np.sqrt(np.clip(q, 0, 1)) * rad * 1.6 + np.where(q > 0, 0, -1))
    cover = (height > 0).astype(np.float32)
    h = np.clip(height, 0, 1)
    gx, gy = np.gradient(h, axis=1) * N / 2, np.gradient(h, axis=0) * N / 2
    lit = np.clip(0.42 + 0.34 * (gx * 0.5 + gy * 0.85) + 0.30 * (h - 0.4), 0, 1)
    keep = 0.45 * noise(5, seed + 3) + 0.55 * np.clip(h * 1.25, 0, 1)
    brush_ = (steps(lit, 5), keep, cover)
    return brush_


out["puff_a"] = puff(4, 7)
out["puff_b"] = puff(11, 6)

# a thread of smoke, thinning as it climbs
path = 0.30 * np.sin(V * 4.2 + 0.6) * (1 - (V + 1) / 2 * 0.5)
wide = 0.15 * np.sqrt(np.clip(1 - V ** 2, 0, 1)) + 0.02
d = np.abs(U - path) / wide
brush("wisp", 0.35 + 0.5 * (1 - d), 0.4 * noise(6, 40) + 0.6 * (V + 1) / 2, smooth(1.0, 0.55, d) * (np.abs(V) < 0.97))


def flame(seed, lean, split):
    """A tongue of fire standing on the bottom of the cell."""
    n = noise(4, seed)
    up = np.clip((0.92 - V) / 1.80, 0, 1)                    # 0 at the root
    sway = lean * up ** 1.6 + 0.20 * np.sin(up * 5.0 + seed) * up
    w = 1.15 * (up + 0.03) ** 0.42 * (1 - up) ** 0.95 + 0.0
    w = w * (0.86 + 0.34 * n)
    x = np.abs(U - sway)
    body = 1 - x / np.maximum(w, 1e-3)
    if split:
        notch = np.clip(up - 0.48, 0, 1) * 1.5
        body = np.minimum(body, (np.abs(U - sway - 0.03) - notch * 0.20) / 0.05 + 1.0)
    body = np.where((V < 0.92) & (up < 1), body, -1)
    cover = smooth(-0.02, 0.10, body)
    heat = np.clip(body, 0, 1) ** 0.75 * (1.12 - 0.85 * up) + 0.10
    keep = 0.62 * (1 - up) + 0.38 * n
    return steps(heat, 7), keep, cover


out["flame_a"] = flame(2, 0.16, False)
out["flame_b"] = flame(5, -0.22, False)
out["flame_c"] = flame(9, 0.06, True)

d = (np.abs(U) + np.abs(V)) / 0.62
brush("ember", 1.15 - d * 0.7, 1 - d, d < 1)

# --- sharp things: glints, impacts, glass ------------------------------------

d = np.abs(V) / (0.115 * np.clip(1 - U ** 2, 1e-4, 1) ** 1.3)
brush("needle", 1.05 - 0.55 * np.clip(d, 0, 1), 1 - np.abs(U), smooth(1.05, 0.85, d))

d = (np.abs(U) ** 0.52 + np.abs(V) ** 0.52)
brush("star", 1.15 - 0.75 * d, 1 - R, smooth(1.0, 0.94, d))


def burst(seed, spikes):
    r = np.random.default_rng(seed)
    pts = []
    for i in range(spikes):
        a = (i + r.uniform(-0.22, 0.22)) / spikes * 2 * np.pi
        b = (i + 0.5 + r.uniform(-0.12, 0.12)) / spikes * 2 * np.pi
        l = r.uniform(0.60, 0.97)
        pts += [(np.cos(a) * l, np.sin(a) * l), (np.cos(b) * 0.30, np.sin(b) * 0.30)]
    m = poly(pts)
    heat = 1.12 - 0.82 * R
    keep = 0.72 * np.clip(R * 1.15, 0, 1) + 0.28 * noise(7, seed)
    return steps(heat, 6), keep, m


out["burst"] = burst(3, 11)


def shard(pts, ridge, tones, seed):
    """A splinter of glass: three flat facets meeting at a ridge, and a lead edge."""
    whole = poly(pts)
    heat = np.zeros((N, N), np.float32)
    n = len(pts)
    for i in range(n):
        tri = poly([pts[i], pts[(i + 1) % n], ridge])
        heat = np.where(tri > 0.5, tones[i % len(tones)], heat)
    rim = inset(whole, 3.0)
    heat = np.where(rim < 0.34, 0.06, heat)
    keep = 0.6 * noise(5, seed) + 0.4 * rim
    return heat, keep, whole


out["shard_a"] = shard([(-0.62, 0.42), (0.02, -0.82), (0.58, 0.55)], (0.06, 0.05), [0.92, 0.42, 0.66], 1)
out["shard_b"] = shard([(-0.55, -0.30), (0.22, -0.72), (0.66, 0.16), (-0.12, 0.74)], (0.02, -0.10), [0.70, 0.95, 0.38, 0.55], 2)
out["shard_c"] = shard([(-0.88, 0.12), (0.10, -0.24), (0.90, 0.02), (0.05, 0.24)], (0.12, -0.04), [0.95, 0.72, 0.40, 0.52], 3)

petal = np.minimum(np.hypot(U, V + 0.34) - 0.52, np.maximum(np.abs(U) - 0.06 - 0.46 * np.clip((0.86 - V) / 1.2, 0, 1), np.maximum(V - 0.86, -0.34 - V)))
m = smooth(0.01, -0.01, petal)
rim = np.clip(-petal / 0.09, 0, 1)
brush("pane", np.where(rim < 0.55, 0.06, 0.55 + 0.45 * np.clip(-petal / 0.4, 0, 1)), 0.6 * noise(5, 8) + 0.4 * rim, m)

m = poly([(-0.52, -0.30), (0.40, -0.42), (0.56, 0.24), (-0.36, 0.42)])
brush("chip", np.where(V < -0.02 - U * 0.1, 0.72, 0.40), noise(4, 9), m)

# --- arcs: a blade going past -------------------------------------------------


def crescent(thick, sharp, seed):
    """Convex side to the right. `keep` runs down the arc, so eating it away with
    erosion looks like the stroke being finished rather than fading out."""
    span = np.radians(112)
    t = A / span                                       # -1 at the top .. 1 at the bottom
    inside = np.abs(t) < 1
    th = thick * np.clip(np.cos(t * np.pi / 2), 0, 1) ** sharp + 0.004
    depth = (0.96 - R) / th                            # 0 at the leading edge .. 1 at the back
    streak = noise(3, seed, 1)
    lanes = np.interp(((0.96 - R) * 26 + streak * 2.0) % 1.0, [0, 0.5, 1], [0, 1, 0])
    body = inside & (depth > 0) & (depth < 1 - 0.30 * lanes * (0.3 + 0.7 * np.abs(t)))
    heat = 1.0 - 0.80 * np.clip(depth, 0, 1) ** 0.8 - 0.14 * lanes
    keep = 0.86 * (t + 1) / 2 + 0.14 * noise(9, seed + 1)
    return steps(heat, 7), keep, body.astype(np.float32)


out["crescent"] = crescent(0.52, 0.9, 31)
out["crescent_thin"] = crescent(0.24, 1.0, 37)

# a curl of wind: a spiral that unwinds from the middle
ang = (A - 0.4) % (2 * np.pi)
best = np.full((N, N), 9.0, np.float32)
along = np.zeros((N, N), np.float32)
for k in range(2):
    phi = ang + 2 * np.pi * k
    rs = 0.10 + 0.068 * phi
    th = 0.018 + 0.055 * np.clip(np.sin(np.clip(phi / 10.0, 0, 1) * np.pi), 0, 1)
    dd = np.abs(R - rs) / th
    dd = np.where(phi < 10.0, dd, 9.0)
    along = np.where(dd < best, phi / 10.0, along)
    best = np.minimum(best, dd)
brush("curl", 1.0 - 0.6 * np.clip(best, 0, 1), along, smooth(1.0, 0.7, best))


def comet(seed):
    """Travelling right: a round head, and fire that has not caught up with it yet."""
    n = noise(5, seed)
    hx = 0.52
    head = np.hypot(U - hx, V) / 0.36
    back = np.clip((U + 1.0) / (hx + 1.0), 0, 1)
    w = 0.36 * back ** 0.72 * (0.62 + 0.62 * n) + 0.10 * np.sin(U * 9 + seed) * (1 - back) * back
    tail = np.where(U < hx, np.abs(V) / np.maximum(w, 1e-3), 9.0)
    d = np.minimum(head, tail)
    heat = np.maximum(1.10 - head * 0.75, (1 - tail) * (0.18 + 0.75 * back ** 1.5))
    heat = np.where(d < 1, np.maximum(heat, 0.10), 0)
    keep = 0.70 * back + 0.30 * n
    return steps(heat, 7), keep, smooth(1.0, 0.90, d)


out["comet_a"], out["comet_b"], out["comet_c"] = comet(61), comet(67), comet(73)

d = np.full((N, N), 9.0, np.float32)
for i, o in enumerate((-0.42, 0.0, 0.42)):
    bow = o + 0.26 * (1 - U ** 2) - 0.13
    th = 0.105 * np.clip(1 - (U + 0.10 * (i - 1)) ** 2 / 0.86, 0, 1) ** 1.2 + 1e-3
    d = np.minimum(d, np.abs(V - bow) / th)
brush("claw", 1 - 0.7 * np.clip(d, 0, 1), 0.85 * (U + 1) / 2 + 0.15 * noise(8, 3), smooth(1.0, 0.8, d))

m = np.zeros((N, N), np.float32)                          # two rows of teeth closing
for i in range(5):
    x = -0.72 + 0.36 * i
    l = 0.52 - 0.10 * abs(i - 2)
    m = np.maximum(m, poly([(x - 0.17, -0.80 + 0.08 * abs(i - 2)), (x + 0.17, -0.80 + 0.08 * abs(i - 2)), (x, -0.80 + l + 0.24)]))
    m = np.maximum(m, poly([(x - 0.17, 0.80 - 0.08 * abs(i - 2)), (x + 0.17, 0.80 - 0.08 * abs(i - 2)), (x, 0.80 - l - 0.24)]))
brush("fang", 0.35 + 0.65 * np.clip(1.1 - np.abs(V) * 1.1, 0, 1), 0.3 + 0.7 * noise(6, 5), m)

# --- marks on the floor -------------------------------------------------------

n = noise(4, 91)
ragged = 0.62 + 0.30 * noise(9, 92) + 0.10 * np.sin(A * 7)
d = R / ragged
brush("scorch", np.clip(0.85 - d * 0.8, 0, 1) * (0.5 + 0.5 * n), 0.5 * n + 0.5 * (1 - d), smooth(1.0, 0.35, d) * (0.45 + 0.55 * n))


def splat(seed):
    r = np.random.default_rng(seed)
    im = Image.new("L", (N, N), 0)
    dr = ImageDraw.Draw(im)

    def dot(x, y, a):
        dr.ellipse([(x - a + 1) / 2 * N, (y - a + 1) / 2 * N, (x + a + 1) / 2 * N, (y + a + 1) / 2 * N], fill=255)

    dot(0, 0, 0.30)
    for _ in range(11):
        a, l = r.uniform(0, 2 * np.pi), r.uniform(0.28, 0.80)
        for k in range(9):
            t = k / 8
            dot(np.cos(a) * l * t, np.sin(a) * l * t, 0.115 * (1 - t) + 0.020)
        dot(np.cos(a) * l, np.sin(a) * l, r.uniform(0.03, 0.085))
    m = np.asarray(im, np.float32) / 255
    d = inset(m, 5.0)
    return np.where(d < 0.3, 0.10, 0.30 + 0.35 * (V < -R * 0.2)), 0.5 * noise(6, seed) + 0.5 * d, m


out["splat_a"], out["splat_b"] = splat(21), splat(28)

# Stone gives way in straight runs that kink and fork, and each fork is thinner.
im = Image.new("L", (N, N), 0)
dr = ImageDraw.Draw(im)
r = np.random.default_rng(77)


def split(p, a, wide, left):
    while left > 0 and wide > 0.7:
        l = r.uniform(0.10, 0.24)
        q = p + np.array([np.cos(a), np.sin(a)]) * l
        dr.line([tuple((p + 1) / 2 * N), tuple((q + 1) / 2 * N)], fill=255, width=max(2, int(wide * S * 0.62)))
        if r.random() < 0.42:
            split(q, a + r.choice([-1, 1]) * r.uniform(0.5, 1.0), wide * 0.55, left * 0.45)
        p, a, wide, left = q, a + r.choice([-1, 1]) * r.uniform(0.12, 0.55), wide * 0.80, left - l


for i in range(7):
    split(np.zeros(2), i / 7 * 2 * np.pi + r.uniform(-0.25, 0.25), 3.4, r.uniform(0.62, 0.95))
m = np.asarray(im, np.float32) / 255
brush("crack", 0.42 - 0.34 * R, np.clip(1.05 - R, 0, 1), m)

# The same thing for a boss, who breaks a piece of floor as wide as a room. It
# has a 2x2 block of cells to itself so that it stays a drawing of cracks and
# does not turn into a blurred picture of one.
im = Image.new("L", (N, N), 0)
dr = ImageDraw.Draw(im)
r = np.random.default_rng(31)
for i in range(9):
    split(np.zeros(2), i / 9 * 2 * np.pi + r.uniform(-0.2, 0.2), 2.3, r.uniform(0.70, 0.99))
rubble = np.asarray(im, np.float32) / 255

# --- light with a shape ---------------------------------------------------------

fan = np.clip(np.sin(A * 9 + 1.5 * np.sin(A * 4)) * 0.5 + 0.5, 0, 1) ** 1.6
brush("rays", np.clip(1.05 - R, 0, 1), np.clip(1 - R, 0, 1) * 0.7 + fan * 0.3, fan * smooth(1.0, 0.12, R) * smooth(0.02, 0.10, R))
col = np.clip(1 - np.abs(U) / (0.50 + 0.16 * V), 0, 1)
brush("pillar", col ** 0.8, (V + 1) / 2 * 0.6 + 0.4 * noise(6, 12), col ** 1.2 * smooth(-1.0, 0.10, V) * smooth(1.0, 0.86, V))

d = np.full((N, N), 9.0, np.float32)                      # fingers of the dark coming up
for i, (x, l, s) in enumerate(((-0.52, 0.9, 1.0), (-0.16, 1.55, -0.8), (0.20, 1.2, 0.9), (0.56, 0.75, -1.0))):
    up = np.clip((0.95 - V) / l, 0, 1.0001)
    bend = x + 0.20 * s * np.sin(up * 4.0) * up
    th = 0.15 * np.clip(1 - up, 0, 1) ** 0.7 + 0.004
    d = np.minimum(d, np.where((up < 1) & (V < 0.95), np.abs(U - bend) / th, 9.0))
brush("tendril", 1 - 0.75 * np.clip(d, 0, 1), np.clip((V + 1) / 2, 0, 1) * 0.8 + 0.2 * noise(6, 4), smooth(1.0, 0.8, d))

# --- the small odd things -------------------------------------------------------

m = np.maximum((np.hypot(U / 0.66, (V + 0.16) / 0.62) < 1), (np.abs(U) < 0.36) & (V > 0.2) & (V < 0.72)).astype(np.float32)
eyes = (np.hypot((np.abs(U) - 0.27) / 0.19, (V + 0.06) / 0.22) < 1) | (np.hypot(U / 0.09, (V - 0.28) / 0.13) < 1)
teeth = (V > 0.48) & (np.abs(((U + 0.36) / 0.18) % 1 - 0.5) > 0.40)
heat = np.where(eyes | teeth, 0.03, 0.62 + 0.40 * np.clip(-V, -0.4, 1))
brush("skull", heat, 0.55 * noise(5, 14) + 0.45 * np.clip(1 - R, 0, 1), m)

x, y = U * 0.80 + V * 0.60, -U * 0.60 + V * 0.80
d = np.abs(y) / (0.34 * np.clip(1 - (x / 0.88) ** 2, 1e-4, 1) ** 0.8 * (1 - 0.25 * x))
brush("leaf", np.where(np.abs(y) < 0.035, 0.95, np.where(y < 0, 0.74, 0.44)), 0.4 + 0.6 * noise(5, 15), smooth(1.0, 0.9, d))
brush("thorn", *(lambda m: (np.where(V < 0, 0.8, 0.4), 0.4 + 0.6 * noise(4, 3), m))(poly([(-0.8, -0.16), (0.9, 0.02), (-0.8, 0.20), (-0.55, 0.0)])))
d = np.minimum(np.where(np.abs(U) < 0.56, np.abs(V) / 0.15, 9), np.minimum.reduce([np.hypot(U - sx * 0.62, V - sy * 0.15) / 0.20 for sx in (-1, 1) for sy in (-1, 1)]))
brush("bone", np.where(V < 0.0, 0.92, 0.55), 0.4 + 0.6 * noise(4, 6), d < 1)
w = np.where(V < 0.15, 0.50 * np.clip((V + 0.90) / 1.05, 0, 1) ** 1.5, np.sqrt(np.clip(0.50 ** 2 - (V - 0.15) ** 2, 0, 1)))
brush("drop", 0.35 + 0.55 * (np.hypot(U + 0.14, V - 0.05) < 0.2), 1 - R, np.abs(U) < w)
d = (np.abs(U) ** 0.60 + np.abs(V) ** 0.60)
brush("mote", np.maximum(1.2 - R * 2.1, 0.80 - 0.5 * d), 1 - R, np.maximum(smooth(0.46, 0.38, R), smooth(1.0, 0.94, d)))
d = np.abs(V) / (0.16 * np.clip((U + 1) / 2, 0, 1) ** 0.6 * (U < 0.92) + 1e-3)
brush("dash", 0.25 + 0.80 * np.clip((U + 1) / 2, 0, 1) - 0.3 * np.clip(d, 0, 1), np.clip((U + 1) / 2, 0, 1), smooth(1.05, 0.85, d))
m = (np.hypot(U + 0.05, V) < 0.86) & (np.hypot(U + 0.42, V) > 0.74)
brush("moon", np.clip(1.15 - (0.80 - np.hypot(U + 0.05, V)) * 1.6, 0.2, 1), 0.5 + 0.5 * noise(5, 22), m)
x, y = U * 0.92 + V * 0.38, -U * 0.38 + V * 0.92
d = np.abs(y) / (0.24 * np.clip(1 - x ** 2, 1e-4, 1) ** 0.6 * (0.8 + 0.2 * np.sin(x * 26)))
brush("feather", np.where(np.abs(y) < 0.03, 0.2, 0.80 - 0.3 * (y > 0)), 0.4 + 0.6 * noise(5, 25), smooth(1.0, 0.9, d))

sheet = np.zeros((CELL * 8, CELL * 8, 4), np.uint8)
for i, name in enumerate(BRUSHES):
    heat, keep, cover = (np.asarray(c, np.float32) for c in out[name])
    # Average colour weighted by cover, so nothing outside the shape bleeds in.
    small_a = cover.reshape(CELL, S, CELL, S).mean((1, 3))
    w = np.maximum(small_a, 1e-4)
    h = (heat * cover).reshape(CELL, S, CELL, S).mean((1, 3)) / w
    k = (keep * cover).reshape(CELL, S, CELL, S).mean((1, 3)) / w
    small_a[0, :] = small_a[-1, :] = small_a[:, 0] = small_a[:, -1] = 0
    y, x = i // 8 * CELL, i % 8 * CELL
    px = np.dstack([h, k, np.zeros_like(h), small_a])
    sheet[y:y + CELL, x:x + CELL] = (np.clip(px, 0, 1) * 255 + 0.5).astype(np.uint8)
half = rubble.reshape(CELL * 2, S // 2, CELL * 2, S // 2).mean((1, 3))
fade = R.reshape(CELL * 2, S // 2, CELL * 2, S // 2).mean((1, 3))
block = np.dstack([0.42 - 0.34 * fade, np.clip(1.05 - fade, 0, 1), np.zeros_like(fade), np.clip(half * 1.5, 0, 1)])
sheet[CELL * 6:, :CELL * 2] = (np.clip(block, 0, 1) * 255 + 0.5).astype(np.uint8)
Image.fromarray(sheet).save(os.path.join(OUT, "fx.png"), optimize=True)

# --- the materials ----------------------------------------------------------------
# rim -> heart. The order is the order of vfx.gd's Ramp enum.
RAMPS = [
    # yours: they get LIGHTER toward the heart
    ("ember", "2a0a08 7a1c0a cf4a10 f58a1e ffc850 fff2c4"),
    ("moonstone", "0a1236 1f3c86 3a7fd2 72c8ee c4f0fa fbffff"),
    ("wail", "06201e 0e5650 1f9a86 54dab2 b8f6d6 f8fff2"),
    ("bone", "1c1622 4a3c48 8a7672 c4b29a ebdfc2 fffbee"),
    ("soul", "08200c 12602a 34ab32 8ee036 e2f676 fdffdc"),
    ("gold", "2e1606 7a430c c8811a f5b936 ffe48e fffbe8"),
    # theirs: they get DARKER toward the heart
    ("ruby", "ff8a68 ff3a50 cc1634 6a0c22 220612 0a0208"),
    ("amethyst", "e8a0ff b04cf4 7a24cc 40107c 180630 08020e"),
    # nobody's: dust, smoke, stone, the dark itself
    ("smoke", "14121c 24212f 3a3648 565068 7a7488 a8a2b2"),
    ("lead", "050409 0d0a16 181325 2a2140 463a66 74689a"),
    ("stone", "17171f 2c2d38 484a58 6c6e7e 9698a4 c6c8d0"),
    ("grave", "120a1e 2c1c4a 4e3a78 7e68a8 b4a4d0 ece2f6"),       # the bound skull's smoke
    ("blood", "1a0308 4a0812 86101e bc2430 e85a50 ffb09a"),
    ("moss", "0c140a 1f3216 3c5a22 64863a 9cb45c dce4a4"),
    ("dawn", "4a1430 a8324a ee7048 ffb85a ffe6a0 ffffff"),
    ("plain", "000000 333333 666666 999999 cccccc ffffff"),
]
# The alpha channel says which of these ARE light. Smoke and lead are not: they
# are things in the room, and the room has to light them.
MATTER = {"smoke", "lead", "stone", "grave", "bone", "blood", "moss"}
ramp = np.zeros((len(RAMPS), 64, 4), np.float32)
for i, (material, cols) in enumerate(RAMPS):
    c = np.array([[int(h[j:j + 2], 16) for j in (0, 2, 4)] for h in cols.split()], np.float32)
    t = np.linspace(0, len(c) - 1, 64)
    lo = np.floor(t).astype(int).clip(0, len(c) - 2)
    ramp[i, :, :3] = c[lo] + (c[lo + 1] - c[lo]) * (t - lo)[:, None]
    ramp[i, :, 3] = 128 if material in MATTER else 255
Image.fromarray(ramp.round().astype(np.uint8)).save(os.path.join(OUT, "ramps.png"), optimize=True)

print("enum Brush {%s}" % ", ".join(b.upper() for b in BRUSHES))
print("enum Ramp {%s}" % ", ".join(r[0].upper() for r in RAMPS))
