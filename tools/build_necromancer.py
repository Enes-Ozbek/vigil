#!/usr/bin/env python3
"""Relight the Necromancer's flame, from blood red to ember.

Reads assets/necromancer.png (which is left exactly as it was) and writes
assets/look/necromancer_ember.png. To go back, point NECRO in characters.gd at
the original again; nothing else refers to either file.

Why: in this game red is what hurts you. The staff he carries is the light that
keeps you alive, and it was the same colour as a Hollow Mage's bolt.

    python3 tools/build_necromancer.py
"""

import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "assets", "necromancer.png")
OUT = os.path.join(HERE, "..", "assets", "look", "necromancer_ember.png")

# The same ramp Cinder burns in: ember, in tools/build_vfx_atlas.py.
EMBER = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in
    "2a0a08 7a1c0a cf4a10 f58a1e ffc850 fff2c4".split()], np.float32)

px = np.asarray(Image.open(SRC).convert("RGBA")).copy()
r, g, b = (px[..., i].astype(np.float32) for i in range(3))
hi, lo = np.maximum(np.maximum(r, g), b), np.minimum(np.minimum(r, g), b)
# Red paint and nothing else: his bones, cloth and the skull's face are not it.
red = (px[..., 3] > 0) & (r == hi) & ((hi - lo) / np.maximum(hi, 1) > 0.55) & (hi > 40)
# What was bright red is the flame and climbs well up the ramp; what was dark
# red is stitching and stays a coal.
heat = np.clip((hi / 255.0) ** 0.9 * 3.15 + (lo / 255.0) * 5.0, 0, 4.999)
i = np.floor(heat).astype(int)
t = (heat - i)[..., None]
burn = EMBER[i] * (1 - t) + EMBER[np.minimum(i + 1, 5)] * t
px[..., :3] = np.where(red[..., None], burn.round(), px[..., :3]).astype(np.uint8)
Image.fromarray(px).save(OUT, optimize=True)
print("%d red pixels relit" % int(red.sum()))
