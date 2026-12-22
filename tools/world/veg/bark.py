"""Bark: four 1024 px layers stacked in one image (a texture array in the engine).
0 furrowed (oak, ash, willow), 1 smooth grey (beech, maple), 2 birch, 3 plated (pine).
One tile covers 1 m around the trunk and 1 m along it.

  bark_albedo.webp  rgb colour, a height     bark_normal.webp  r x, g up, b occlusion, a roughness
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tex"))
from common import ROOT, cache_path, log  # noqa: E402
from raster import height_ao, srgb, tile_noise, tile_worley, to_srgb  # noqa: E402

PX = 1024


def n(cells, octaves=4, gain=0.5, seed=1):
    return tile_noise(PX, cells, octaves, gain, seed)


def warp(a, dx, dy):
    """Samples a wrapping image at shifted places (shifts in pixels)."""
    y, x = np.mgrid[0:PX, 0:PX]
    fx, fy = x + dx, y + dy
    x0, y0 = np.floor(fx).astype(int), np.floor(fy).astype(int)
    tx, ty = fx - x0, fy - y0
    g = lambda i, j: a[i % PX, j % PX]
    return (g(y0, x0) * (1 - tx) + g(y0, x0 + 1) * tx) * (1 - ty) + (g(y0 + 1, x0) * (1 - tx) + g(y0 + 1, x0 + 1) * tx) * ty


def ramp(t, colors):
    c = np.array([srgb(h) for h in colors], np.float32)
    k = np.clip(t, 0, 1) * (len(c) - 1.001)
    i = k.astype(int)
    f = (k - i)[..., None]
    return c[i] * (1 - f) + c[i + 1] * f


def stretch(a, k):
    """Squash an image k times across, so that its features stand upright."""
    y, x = np.mgrid[0:PX, 0:PX]
    return a[y, (x * k) % PX]


def furrowed():
    x = np.arange(PX)[None, :] / PX
    bend = n(3, 3, 0.5, 11) * 0.10 + n(10, 3, 0.5, 12) * 0.035
    # Ridges that meet and part: two sets of upright waves.
    a = np.abs(np.sin((x + bend) * np.pi * 9))
    b = np.abs(np.sin((x + n(4, 3, 0.5, 13) * 0.13 + 0.3) * np.pi * 7))
    h = np.minimum(a, b * 1.1) ** 0.65
    cross = np.clip(1 - np.abs(n(14, 2, 0.5, 14)) * 7, 0, 1)
    h = h * (1 - 0.45 * cross) + n(40, 4, 0.55, 15) * 0.12
    col = ramp(h * 0.95 + n(6, 3, 0.5, 16) * 0.18, ["241c16", "44372b", "6b5a47", "857560"])
    moss = np.clip((n(3, 4, 0.55, 17) - 0.12) * 3, 0, 1) * np.clip(h * 1.3, 0, 1)
    col = col * (1 - 0.55 * moss[..., None]) + np.array(srgb("4f5a2c"), np.float32) * (0.55 * moss[..., None])
    return h * 0.022, col, 0.92


def smooth():
    lines = np.clip(1 - np.abs(np.sin((np.arange(PX)[:, None] / PX + n(5, 3, 0.5, 21) * 0.05) * np.pi * 14)) * 9, 0, 1) * np.clip(n(7, 2, 0.5, 22) * 2.4, 0, 1)
    h = 0.5 + n(9, 4, 0.5, 23) * 0.35 + lines * 0.35 + n(60, 2, 0.5, 24) * 0.10
    col = ramp(0.5 + n(4, 4, 0.55, 25) * 0.75, ["4c4a42", "6d6a5e", "88857a", "a09d90"])
    col *= (1 - 0.30 * lines)[..., None]
    lichen = np.clip((n(9, 5, 0.6, 26) - 0.22) * 5, 0, 1)[..., None]
    col = col * (1 - 0.6 * lichen) + np.array(srgb("8d9470"), np.float32) * 0.6 * lichen
    return h * 0.004, col, 0.85


def birch():
    y = np.arange(PX)[:, None] / PX
    peel = n(5, 4, 0.5, 31)
    band = tile_noise(PX, 8, 3, 0.5, 32)
    fine = band[(np.arange(PX) * 5) % PX][:, np.arange(PX)]
    # Short dark lines across the trunk.
    rows = tile_noise(PX, 16, 2, 0.5, 33)[(np.arange(PX) * 4) % PX]
    lent = np.clip((rows - 0.36) * 9, 0, 1)
    scar = tile_worley(PX, 3, 34)
    scar = scar[0] if isinstance(scar, tuple) else scar
    black = np.clip((0.20 - scar + n(20, 4, 0.6, 35) * 0.16) * 9, 0, 1)
    col = ramp(0.62 + peel * 0.5 + fine * 0.15, ["8f8878", "c2bcab", "d9d5c8", "e6e2d6"])
    dark = np.maximum(lent * 0.8, black)[..., None]
    col = col * (1 - dark) + np.array(srgb("2a2320"), np.float32) * dark
    h = 0.6 + fine * 0.18 - lent * 0.25 + black * (0.25 + n(50, 3, 0.6, 36) * 0.6)
    return h * 0.006, col, 0.72 + 0.15 * dark[..., 0] + 0 * y


def plated():
    def cells(count, seed):
        w = tile_worley(PX, count, seed, 0.9)
        f1, f2 = (w[0], w[1]) if isinstance(w, tuple) else (w, None)
        x, y = n(7, 4, 0.55, seed + 1) * 60, n(6, 3, 0.5, seed + 2) * 60
        f1 = warp(stretch(f1, 2), x, y)
        if f2 is None:
            return np.clip(1 - f1 / max(np.percentile(f1, 95), 1e-6), 0, 1)
        return np.clip((warp(stretch(f2, 2), x, y) - f1) * count * 0.8, 0, 1)
    big, small = cells(4, 41), cells(9, 47)
    flakes = n(26, 4, 0.6, 44)
    h = big ** 0.45 * 0.75 + small ** 0.6 * 0.25 * big + flakes * 0.20
    col = ramp(big * 0.45 + small * 0.25 + flakes * 0.55 + n(4, 3, 0.5, 45) * 0.35 + 0.1, ["2a1f19", "553b2c", "7d5a43", "93745c", "a88a6e"])
    return h * 0.022, col, 0.88


def main():
    alb, nrm = [], []
    for name, make in (("furrowed", furrowed), ("smooth", smooth), ("birch", birch), ("plated", plated)):
        h, col, rough = make()
        h = h.astype(np.float32)
        ao = height_ao(h, PX / 1.0, 0.04, 8, 6)
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * PX / 2
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * PX / 2
        l = np.sqrt(gx * gx + gy * gy + 1)
        col = np.clip(col, 0, 1) * (0.55 + 0.45 * ao)[..., None]
        hh = (h - h.min()) / max(np.ptp(h), 1e-6)
        alb.append(np.dstack([to_srgb(np.clip(col, 0, 1)), hh]))
        nrm.append(np.dstack([-gx / l * 0.5 + 0.5, gy / l * 0.5 + 0.5, ao, np.broadcast_to(rough, h.shape)]))
        log(name, "mean", np.round(col.mean((0, 1)), 3))
    for name, a in (("bark_albedo", alb), ("bark_normal", nrm)):
        img = Image.fromarray((np.clip(np.concatenate(a), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        img.save(os.path.join(ROOT, "textures/world", name + ".webp"), quality=84, method=5, exact=True, alpha_quality=80)
    Image.fromarray((np.clip(np.concatenate([a[..., :3] for a in alb], 1), 0, 1) * 255).astype(np.uint8)).resize((2048, 512)).save(cache_path("bark_view.png"))


if __name__ == "__main__":
    main()
