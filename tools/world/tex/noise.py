"""The two small pictures that tile over everything: `macro_noise.png` (four fields of noise that
break up repetition in the shaders) and `ripples.png` (the small waves of still water)."""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from common import ROOT, log
from raster import tile_noise

PX = 512


def save(name, a):
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "textures/world")
    Image.fromarray(a).save(os.path.join(folder, name))
    log(name)


def macro():
    out = []
    for cells, octaves, seed in ((5, 6, 11), (9, 5, 12), (4, 7, 13), (14, 4, 14)):
        n = tile_noise(PX, cells, octaves, 0.55, seed)
        # Flatten the histogram so thresholds in shaders behave.
        rank = np.argsort(np.argsort(n.ravel())).reshape(n.shape) / n.size
        out.append(0.35 * np.clip(n * 0.9 + 0.5, 0, 1) + 0.65 * rank)
    save("macro_noise.png", (np.dstack(out) * 255).astype(np.uint8))


def ripples():
    h = np.zeros((PX, PX), np.float32)
    rng = np.random.default_rng(4)
    y, x = np.mgrid[0:PX, 0:PX] / PX * 2 * np.pi
    # Many short waves with whole wave numbers, bent by noise, sharpened at the crests.
    b1, b2 = tile_noise(PX, 3, 3, 0.5, 5), tile_noise(PX, 3, 3, 0.5, 6)
    for i in range(64):
        k = rng.uniform(4, 26)
        a = rng.uniform(0, 6.283)
        kx, ky = int(round(k * np.cos(a))), int(round(k * np.sin(a)))
        if kx == 0 and ky == 0:
            continue
        m = np.hypot(kx, ky)
        w = np.sin(kx * x + ky * y + rng.uniform(0, 6.283) + m * 0.22 * (b1 * np.cos(a) + b2 * np.sin(a)))
        h += (1 - np.abs(w)) ** 1.2 * m ** -1.25
    h = (h - h.mean()) / h.std()
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    g = np.sqrt((gx ** 2 + gy ** 2).mean())
    n = np.dstack([-gx / g * 0.32, -gy / g * 0.32, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    save("ripples.png", (np.clip(n * 0.5 + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8))


if __name__ == "__main__":
    macro()
    ripples()
