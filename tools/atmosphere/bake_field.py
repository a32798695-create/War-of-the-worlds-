"""Textures for the piece of valley behind the main menu.

  textures/ui/field_relief.png   rg turf normal, ba soil normal, 3 m tile
  textures/ui/field_tone.png     r turf height, g soil height, b slow mottling
  textures/ui/field_map.png      rg ground height (16 bit), b where grass grows;
                                 128 x 128 m in front of the camera, read by the CPU
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
OUT = os.path.join(ROOT, "textures/ui")
N = 1024


def spectral(n, slope, seed, low=1.0, high=1e9):
    """Tileable noise with a power spectrum f^-slope between two frequencies."""
    rng = np.random.default_rng(seed)
    f = np.hypot(np.fft.fftfreq(n)[:, None] * n, np.fft.fftfreq(n)[None] * n)
    gain = np.where((f >= low) & (f <= high), np.maximum(f, 1.0) ** -slope, 0)
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * gain).real
    a -= a.mean()
    return a / a.std()


def unit(a, low=1, high=99):
    lo, hi = np.percentile(a, [low, high])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def turf():
    """Short grass seen from above: thousands of blades, the upper hiding the lower."""
    rng = np.random.default_rng(3)
    top = np.zeros((N, N))
    for layer in range(14):
        spots = np.zeros((N, N))
        count = 900
        spots[rng.integers(0, N, count), rng.integers(0, N, count)] = rng.uniform(0.4, 1.0, count)
        angle = rng.uniform(0, np.pi)
        reach = np.arange(-17, 18)
        blade = np.zeros((41, 41))
        for r in reach:
            y, x = 20 + r * np.sin(angle) + 0.02 * r * r * np.cos(angle), 20 + r * np.cos(angle)
            w = 1.0 - (abs(r) / 18) ** 2
            yy, xx = np.mgrid[0:41, 0:41]
            blade = np.maximum(blade, w * np.exp(-((yy - y) ** 2 + (xx - x) ** 2) / 1.9) * (0.55 + 0.45 * (r + 17) / 34))
        f = np.fft.fft2(np.roll(np.pad(blade, ((0, N - 41), (0, N - 41))), (-20, -20), (0, 1)))
        drawn = np.fft.ifft2(np.fft.fft2(spots) * f).real
        top = np.maximum(top * 0.94, drawn)
    return unit(top + 0.10 * spectral(N, 1.4, 4, 2, 60), 0.5, 99.5)


def soil():
    """Trodden earth with small stones pressed into it."""
    rng = np.random.default_rng(9)
    ground = spectral(N, 1.5, 10, 2) * 0.10 + spectral(N, 0.6, 11, 60, 260) * 0.05
    height = ground.copy()
    yy, xx = np.mgrid[0:N, 0:N]
    for _ in range(1500):
        cy, cx = rng.uniform(0, N, 2)
        r = 2.2 + rng.pareto(2.6) * 3.2
        r = min(r, 24)
        k = int(r * 1.8) + 2
        ys, xs = (np.arange(int(cy) - k, int(cy) + k + 1)), (np.arange(int(cx) - k, int(cx) + k + 1))
        dy, dx = np.meshgrid(ys - cy, xs - cx, indexing="ij")
        a = rng.uniform(0, np.pi)
        u, v = dx * np.cos(a) + dy * np.sin(a), (-dx * np.sin(a) + dy * np.cos(a)) * rng.uniform(1.1, 1.7)
        d = (np.abs(u) ** 2.4 + np.abs(v) ** 2.4) ** (1 / 2.4) / r
        dome = np.sqrt(np.clip(1 - d ** 2, 0, 1)) * r * 0.020
        at = np.ix_(ys % N, xs % N)
        height[at] = np.maximum(height[at], np.where(d < 1, ground[at] * 0.5 + dome, -9))
    return unit(height, 0.2, 99.8)


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    k = 1 / np.sqrt(dx * dx + dy * dy + 1)
    return -dx * k * 0.5 + 0.5, dy * k * 0.5 + 0.5


def field_map():
    import build_backdrop as field
    x = (np.arange(N) + 0.5) / N * 128 - 64
    y = (np.arange(N) + 0.5) / N * 128
    xx, yy = np.meshgrid(x, y)
    h = np.clip((field.height(xx, yy) + 8.0) / 16.0, 0, 1) * 65535
    away = np.abs(xx - field.track_x(yy))
    grows = np.clip((away - 1.15) / 1.0, 0, 1) + 0.35 * np.exp(-(away / 0.34) ** 2)
    grows *= 0.45 + 0.55 * unit(field.noise(xx, yy, 7.0, 21) + 0.7 * field.noise(xx, yy, 2.1, 22), 3, 90)
    h = h.astype(np.uint16)
    return np.dstack([h >> 8, h & 255, np.clip(grows, 0, 1) * 255]).astype(np.uint8)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    t, s = turf(), soil()
    tn, sn = normal(t, 2.6), normal(ndimage.gaussian_filter(s, 0.6, mode="wrap"), 5.5)
    Image.fromarray((np.dstack([tn[0], tn[1], sn[0], sn[1]]) * 255).round().astype(np.uint8)).save(os.path.join(OUT, "field_relief.png"), optimize=True)
    Image.fromarray((np.dstack([t, s, unit(spectral(N, 1.7, 30, 1, 40))]) * 255).round().astype(np.uint8)).save(os.path.join(OUT, "field_tone.png"), optimize=True)
    Image.fromarray(field_map()).save(os.path.join(OUT, "field_map.png"), optimize=True)
    for f in sorted(os.listdir(OUT)):
        if f.startswith("field") and f.endswith(".png"):
            print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")
