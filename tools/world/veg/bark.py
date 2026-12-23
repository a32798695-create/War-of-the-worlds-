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
# Mean colour of each bark, linear. Pictures of far trees (bake.py) hold it too: bake again after a change.
TONE = {'furrowed': (0.095, 0.069, 0.043), 'smooth': (0.199, 0.191, 0.153), 'birch': (0.598, 0.569, 0.49), 'plated': (0.22, 0.127, 0.075)}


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


def upright(cells, k, octaves=3, gain=0.6, seed=1):
    """Fibres along the trunk: noise squashed k times across."""
    return stretch(n(cells, octaves, gain, seed), k)


def crack(a, width):
    """1 on the thin lines where a noise crosses zero."""
    return np.clip(1 - np.abs(a) / width, 0, 1)


def furrowed():
    x = np.arange(PX)[None, :] / PX
    bend = n(3, 3, 0.5, 11) * 0.10 + n(10, 3, 0.5, 12) * 0.035 + n(32, 3, 0.6, 18) * 0.010
    # Ridges that meet and part: two sets of upright waves.
    a = np.abs(np.sin((x + bend) * np.pi * 9))
    b = np.abs(np.sin((x + n(4, 3, 0.5, 13) * 0.13 + n(40, 3, 0.6, 19) * 0.008 + 0.3) * np.pi * 7))
    h = np.minimum(a, b * 1.1) ** 0.65
    cross = np.clip(1 - np.abs(n(14, 2, 0.5, 14)) * 7, 0, 1)
    h = h * (1 - 0.45 * cross) + n(40, 4, 0.55, 15) * 0.12
    # The ridges themselves are split lengthwise and break off in small steps.
    fibre = upright(24, 4, 4, 0.65, 101)
    split = crack(upright(12, 4, 3, 0.55, 102), 0.05) * np.clip(h * 1.6 - 0.3, 0, 1)
    chip = crack(n(34, 3, 0.55, 103), 0.05) * np.clip(h * 1.6 - 0.4, 0, 1)
    h = h + fibre * 0.13 - split * 0.22 - chip * 0.12
    col = ramp(h * 0.92 + n(6, 3, 0.5, 16) * 0.16 + fibre * 0.22 + n(90, 3, 0.7, 104) * 0.16, ["1f1812", "40342a", "6b5a47", "8d7d67", "a3957f"])
    moss = np.clip((n(3, 4, 0.55, 17) - 0.10) * 4, 0, 1) * np.clip((n(48, 4, 0.7, 105) + 0.12) * 5, 0, 1) * np.clip(h * 1.3, 0, 1)
    col = col * (1 - 0.6 * moss[..., None]) + np.array(srgb("566331"), np.float32) * ((0.6 + 0.5 * n(70, 2, 0.6, 106)) * moss)[..., None]
    return h * 0.022, col, 0.92


def smooth():
    rows = np.arange(PX)[:, None] / PX
    # Wrinkles run across the trunk, close together, each only a hand long.
    fold = np.sin((rows + n(5, 3, 0.5, 21) * 0.05) * np.pi * 14)
    lines = np.clip(1 - np.abs(fold) * 12, 0, 1) * np.clip(n(7, 2, 0.5, 22) * 3.0, 0, 1)
    fold = np.sin((rows + n(9, 3, 0.55, 121) * 0.035) * np.pi * 52)
    lines = np.maximum(lines, np.clip(1 - np.abs(fold) * 3.2, 0, 1) * np.clip((n(11, 3, 0.55, 122) - 0.05) * 2.4, 0, 0.6))
    grain = n(110, 3, 0.75, 123)
    pores = np.clip((n(70, 2, 0.5, 124) - 0.33) * 9, 0, 1)
    run = upright(7, 6, 4, 0.6, 125)
    h = 0.5 + n(9, 4, 0.5, 23) * 0.30 - lines * 0.45 + grain * 0.16 + pores * 0.30
    col = ramp(0.5 + n(4, 4, 0.55, 25) * 0.28 + run * 0.34 + grain * 0.30, ["45433b", "67645a", "858277", "9f9c90", "b4b1a6"])
    col *= (1 - 0.45 * lines - 0.30 * pores)[..., None]
    # Lichen grows in crusts with a sharp rim: pale ones, and green on the side the rain runs down.
    edge = n(30, 4, 0.7, 126) * 0.35
    for seed, shade, size, amount in ((26, "a9ad97", 0.20, 0.75), (127, "7f8a55", 0.26, 0.60)):
        crust = np.clip((n(7, 4, 0.6, seed) + edge - size) * 14, 0, 1) * (0.75 + 0.6 * n(100, 2, 0.6, seed + 1))
        col = col * (1 - amount * crust[..., None]) + np.array(srgb(shade), np.float32) * (amount * crust)[..., None]
        h = h + crust * 0.18
    return h * 0.0045, col, 0.87


def birch():
    y = np.arange(PX)[:, None] / PX
    peel = n(5, 4, 0.5, 31)
    band = tile_noise(PX, 8, 3, 0.5, 32)
    fine = band[(np.arange(PX) * 5) % PX][:, np.arange(PX)]
    paper = tile_noise(PX, 14, 4, 0.7, 131)[(np.arange(PX) * 9) % PX]
    # Short dark lines across the trunk.
    rows = tile_noise(PX, 16, 2, 0.5, 33)[(np.arange(PX) * 4) % PX]
    lent = np.clip((rows - 0.36) * 14, 0, 1)
    scar = tile_worley(PX, 3, 34)
    scar = scar[0] if isinstance(scar, tuple) else scar
    black = np.clip((0.20 - scar + n(20, 5, 0.7, 35) * 0.18) * 14, 0, 1)
    # Where a strip of the paper has come off, its edge curls and the bark below is pink.
    torn = n(6, 5, 0.6, 132) + tile_noise(PX, 5, 2, 0.5, 133)[(np.arange(PX) * 3) % PX] * 0.5
    under = np.clip((torn - 0.34) * 16, 0, 1)
    rim = crack(torn - 0.34, 0.035)
    col = ramp(0.60 + peel * 0.42 + fine * 0.15 + paper * 0.34, ["857d6c", "b9b2a0", "d6d1c3", "eae6da"])
    col = col * (1 - 0.40 * under[..., None]) + np.array(srgb("b39a80"), np.float32) * 0.40 * under[..., None]
    col *= (1 - 0.35 * rim)[..., None]
    dark = np.maximum(lent * 0.8, black * (0.94 + 0.16 * n(60, 3, 0.7, 134)))[..., None].clip(0, 1)
    col = col * (1 - dark) + np.array(srgb("2a2320"), np.float32) * dark
    h = 0.6 + fine * 0.18 + paper * 0.14 - lent * 0.25 - under * 0.18 + rim * 0.16 + black * (0.25 + n(50, 4, 0.65, 36) * 0.9)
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
    # A plate is a stack of thin scales; each ends in a step with a shadow under it.
    stack = (n(9, 5, 0.6, 141) + big * 0.35) * 5.0
    step = stack - np.floor(stack)
    lip = np.clip(1 - step * 9, 0, 1) * big
    grain = upright(30, 3, 4, 0.7, 142)
    h = big ** 0.45 * 0.75 + small ** 0.6 * 0.25 * big + flakes * 0.16 + step * 0.20 * big + grain * 0.10
    tone = np.floor(stack) * 0.37
    tone = (tone - np.floor(tone) - 0.5) * 0.30 * big
    col = ramp(big * 0.45 + small * 0.25 + flakes * 0.42 + n(4, 3, 0.5, 45) * 0.30 + tone + grain * 0.30 + 0.1, ["261c17", "513629", "7d5a43", "9a7a60", "b3967a"])
    col *= (1 - 0.45 * lip)[..., None]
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
        # The same tone as the pictures of far trees, which were taken with it.
        col = np.clip(col * (np.array(TONE[name], np.float32) / col.mean((0, 1))), 0, 1)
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
