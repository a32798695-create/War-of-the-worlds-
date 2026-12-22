"""Bake the moon: 1024 x 512 equirectangular albedo (rgb) and height (alpha).

Craters follow a power-law size distribution; dark plains are flooded lowlands.
An invented moon, not a map of the real one.
"""
import os

import numpy as np
from numba import njit, prange
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
W, H = 1024, 512


@njit(cache=True)
def value3(ix, iy, iz, seed):
    h = np.uint32((ix * 374761393) ^ (iy * 668265263) ^ (iz * 2147483647) ^ (seed * 1274126177))
    h = np.uint32((h ^ (h >> np.uint32(13))) * np.uint32(1274126177))
    return np.uint32(h ^ (h >> np.uint32(16))) / 4294967295.0


@njit(cache=True)
def noise3(x, y, z, seed):
    ix, iy, iz = int(np.floor(x)), int(np.floor(y)), int(np.floor(z))
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    v = 0.0
    for k in range(2):
        for j in range(2):
            for i in range(2):
                v += value3(ix + i, iy + j, iz + k, seed) * (fx if i else 1 - fx) * (fy if j else 1 - fy) * (fz if k else 1 - fz)
    return v


@njit(cache=True)
def fbm3(x, y, z, seed, octaves):
    v = 0.0
    a = 0.5
    for o in range(octaves):
        v += a * noise3(x, y, z, seed + o)
        x, y, z = x * 2.03, y * 2.03, z * 2.03
        a *= 0.5
    return v / (1 - 0.5 ** octaves)


@njit(parallel=True, cache=True)
def build(craters):
    out = np.zeros((H, W, 2))
    for j in prange(H):
        lat = (0.5 - (j + 0.5) / H) * np.pi
        for i in range(W):
            lon = (i + 0.5) / W * 2 * np.pi
            x, y, z = np.cos(lat) * np.cos(lon), np.sin(lat), np.cos(lat) * np.sin(lon)
            low = fbm3(x * 1.7 + 5, y * 1.7, z * 1.7, 3, 5)
            height = fbm3(x * 6, y * 6, z * 6, 21, 6) * 0.25
            sea = 1.0 / (1.0 + np.exp((low - 0.47) * 42.0))
            albedo = 0.74 - 0.34 * sea + (fbm3(x * 14, y * 14, z * 14, 41, 5) - 0.5) * 0.24
            height *= 1.0 - 0.8 * sea
            for c in range(craters.shape[0]):
                d = craters[c, 0] * x + craters[c, 1] * y + craters[c, 2] * z
                radius = craters[c, 3]
                if d < 0.6:
                    continue
                r = np.sqrt(max(0.0, 2.0 - 2.0 * d)) / radius
                fresh = craters[c, 4]
                if r < 1.7:
                    keep = 1.0 - sea * 0.75 if radius > 0.03 else 1.0
                    if r < 1.0:
                        height += radius * 1.7 * (r * r - 1.0) * 0.55 * keep
                        albedo -= 0.05 * (1 - r) * keep
                    rim = np.exp(-((r - 1.0) / 0.16) ** 2)
                    height += radius * 0.8 * rim * keep
                    albedo += 0.07 * rim * keep
                if fresh > 0.93 and r < 9.0:  # bright ejecta rays
                    ax = np.arctan2(x - craters[c, 0], z - craters[c, 2])
                    streak = noise3(ax * 7.0, c * 3.1, 0.5, 77) ** 3
                    albedo += 0.5 * streak * np.exp(-r * 0.42) * (1.0 if r > 1 else 0.4)
            out[j, i, 0] = albedo
            out[j, i, 1] = height
    return out


def main():
    rng = np.random.default_rng(1977)
    n = 900
    v = rng.normal(size=(n, 3))
    v /= np.linalg.norm(v, axis=1, keepdims=True)
    radius = np.clip(0.010 * (1 - rng.random(n)) ** -0.62, 0.010, 0.13)
    craters = np.column_stack([v, radius, rng.random(n)])
    data = build(craters)
    albedo = np.clip(data[..., 0], 0.05, 1.0)
    height = data[..., 1]
    height = (height - height.min()) / (height.max() - height.min())
    tint = np.stack([albedo * 1.0, albedo * 0.965, albedo * 0.90, height], axis=-1)
    image = Image.fromarray((np.clip(tint, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    image.save(os.path.join(ROOT, "textures/sky/moon.png"), optimize=True)


main()
