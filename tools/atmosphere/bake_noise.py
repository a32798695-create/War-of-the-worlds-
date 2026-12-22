"""Bake the tileable noise used by the clouds, the sky and the drifting fog.

Writes
  textures/sky/cloud_shape.png    128^3 RGBA, slices 16 x 8
      R cumulus body (Perlin-Worley)   G smooth stratiform body
      B billow detail                  A torn, ridged detail
  textures/sky/cloud_detail.png   48^3 RGBA, slices 8 x 6: fine billow, fine ridge,
      soft noise, and a second billow used for the storm
  textures/sky/cloud_map.png      512^2 RGBA: coverage at two scales, height, breaks
  textures/sky/cirrus.png         1024^2 RGBA: streaks, ripples, veil, patches

R and G of the volume and every map channel are histogram-equalised, so a
coverage of 0.4 in the shader really means 40 percent.
"""
import os

import numpy as np
from numba import njit, prange
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
OUT = os.path.join(ROOT, "textures/sky")


@njit(cache=True)
def hash3(x, y, z, seed):
    h = np.uint32((x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (seed * 2654435761))
    h = np.uint32((h ^ (h >> np.uint32(16))) * np.uint32(0x45D9F3B))
    h = np.uint32((h ^ (h >> np.uint32(16))) * np.uint32(0x45D9F3B))
    return np.uint32(h ^ (h >> np.uint32(16)))


@njit(cache=True)
def gradient(h, x, y, z):
    h &= 15
    u = x if h < 8 else y
    v = y if h < 4 else (x if h == 12 or h == 14 else z)
    return (u if (h & 1) == 0 else -u) + (v if (h & 2) == 0 else -v)


@njit(cache=True)
def fade(t):
    return t * t * t * (t * (t * 6 - 15) + 10)


@njit(cache=True)
def perlin(px, py, pz, period, seed):
    ix, iy, iz = int(np.floor(px)), int(np.floor(py)), int(np.floor(pz))
    fx, fy, fz = px - ix, py - iy, pz - iz
    u, v, w = fade(fx), fade(fy), fade(fz)
    total = 0.0
    for dz in range(2):
        for dy in range(2):
            for dx in range(2):
                g = gradient(hash3((ix + dx) % period, (iy + dy) % period, (iz + dz) % period, seed), fx - dx, fy - dy, fz - dz)
                total += g * (u if dx else 1 - u) * (v if dy else 1 - v) * (w if dz else 1 - w)
    return total


@njit(cache=True)
def worley(px, py, pz, period, seed):
    """Inverted cell distance: 1 at a cell centre, 0 far away."""
    ix, iy, iz = int(np.floor(px)), int(np.floor(py)), int(np.floor(pz))
    best = 9.0
    for dz in range(-1, 2):
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                cx, cy, cz = ix + dx, iy + dy, iz + dz
                h = hash3(cx % period, cy % period, cz % period, seed)
                ox = cx + (h & 1023) / 1023.0 - px
                oy = cy + ((h >> 10) & 1023) / 1023.0 - py
                oz = cz + ((h >> 20) & 1023) / 1023.0 - pz
                best = min(best, ox * ox + oy * oy + oz * oz)
    return max(0.0, 1.0 - np.sqrt(best))


@njit(cache=True)
def perlin_fbm(x, y, z, period, octaves, seed, ridged):
    total = 0.0
    amplitude = 0.5
    norm = 0.0
    p = period
    for o in range(octaves):
        n = perlin(x * p, y * p, z * p, p, seed + o)
        total += amplitude * ((1.0 - abs(n) * 2.0) if ridged else n)
        norm += amplitude
        amplitude *= 0.5
        p *= 2
    return total / norm


@njit(cache=True)
def worley_fbm(x, y, z, period, seed):
    return (worley(x * period, y * period, z * period, period, seed) * 0.625
            + worley(x * period * 2, y * period * 2, z * period * 2, period * 2, seed + 1) * 0.25
            + worley(x * period * 4, y * period * 4, z * period * 4, period * 4, seed + 2) * 0.125)


@njit(parallel=True, cache=True)
def shape_volume(n):
    out = np.zeros((n, n, n, 4), dtype=np.float32)
    for k in prange(n):
        z = (k + 0.5) / n
        for j in range(n):
            y = (j + 0.5) / n
            for i in range(n):
                x = (i + 0.5) / n
                soft = perlin_fbm(x, y, z, 4, 6, 11, False) * 0.5 + 0.5
                w = worley_fbm(x, y, z, 4, 31)
                # Dilate Perlin with Worley: billows that still connect.
                body = w + soft * (1.0 - w * 0.62)
                erode = worley_fbm(x, y, z, 9, 47)
                body -= (1.0 - erode) * 0.32
                out[k, j, i, 0] = body
                warp = perlin_fbm(x, y, z, 3, 3, 91, False) * 0.16
                out[k, j, i, 1] = perlin_fbm(x + warp, y - warp * 0.4, z + warp * 0.7, 3, 6, 131, False)
                out[k, j, i, 2] = worley_fbm(x, y, z, 14, 61)
                out[k, j, i, 3] = perlin_fbm(x + warp * 0.3, y, z - warp * 0.3, 10, 4, 71, True)
    return out


@njit(parallel=True, cache=True)
def detail_volume(n):
    out = np.zeros((n, n, n, 4), dtype=np.float32)
    for k in prange(n):
        z = (k + 0.5) / n
        for j in range(n):
            y = (j + 0.5) / n
            for i in range(n):
                x = (i + 0.5) / n
                out[k, j, i, 0] = worley_fbm(x, y, z, 5, 7)
                out[k, j, i, 1] = perlin_fbm(x, y, z, 6, 3, 19, True)
                out[k, j, i, 2] = perlin_fbm(x, y, z, 4, 4, 23, False)
                out[k, j, i, 3] = worley_fbm(x, y, z, 3, 87)
    return out


@njit(parallel=True, cache=True)
def weather_map(n):
    out = np.zeros((n, n, 4), dtype=np.float32)
    for j in prange(n):
        y = (j + 0.5) / n
        for i in range(n):
            x = (i + 0.5) / n
            wx = perlin_fbm(x, y, 0.13, 3, 3, 201, False) * 0.12
            wy = perlin_fbm(x, y, 0.57, 3, 3, 211, False) * 0.12
            big = perlin_fbm(x + wx, y + wy, 0.21, 4, 5, 221, False) * 0.5 + 0.5
            cells = worley_fbm(x + wx, y + wy, 0.37, 9, 231)
            out[j, i, 0] = big * 0.75 + cells * 0.42
            fine = perlin_fbm(x - wy, y + wx, 0.71, 11, 4, 241, False) * 0.5 + 0.5
            out[j, i, 1] = fine * 0.55 + worley_fbm(x, y, 0.83, 21, 251) * 0.5
            out[j, i, 2] = perlin_fbm(x + wy, y - wx, 0.41, 5, 4, 261, False)
            out[j, i, 3] = perlin_fbm(x + wx * 2, y + wy * 2, 0.91, 4, 5, 271, True)
    return out


@njit(parallel=True, cache=True)
def cirrus_map(n):
    out = np.zeros((n, n, 4), dtype=np.float32)
    for j in prange(n):
        y = (j + 0.5) / n
        for i in range(n):
            x = (i + 0.5) / n
            wx = perlin_fbm(x, y, 0.3, 2, 4, 301, False) * 0.22
            wy = perlin_fbm(x, y, 0.6, 2, 4, 311, False) * 0.16
            # Long fall streaks: noise compressed across the wind, tileable.
            streak = 0.0
            amplitude = 0.5
            for o in range(5):
                fx = 3 * 2 ** o
                fy = 16 * 2 ** o
                px, py = (x + wx) * fx, (y + wy) * fy
                ix, iy = int(np.floor(px)), int(np.floor(py))
                tx, ty = fade(px - ix), fade(py - iy)
                v = 0.0
                for dy in range(2):
                    for dx in range(2):
                        h = (hash3((ix + dx) % fx, (iy + dy) % fy, o, 321) & 65535) / 65535.0
                        v += h * (tx if dx else 1 - tx) * (ty if dy else 1 - ty)
                streak += amplitude * v
                amplitude *= 0.56
            patches = perlin_fbm(x + wx, y + wy, 0.2, 3, 5, 331, False) * 0.5 + 0.5
            out[j, i, 0] = streak * 0.7 + patches * 0.55
            cells = worley_fbm(x + wx * 0.35, y + wy * 0.35, 0.5, 34, 341)
            out[j, i, 1] = cells * 0.7 + patches * 0.45
            out[j, i, 2] = perlin_fbm(x + wx, y + wy, 0.77, 3, 7, 351, False)
            out[j, i, 3] = patches
    return out


def equalise(channel, power=1.0):
    flat = channel.reshape(-1)
    order = np.sort(flat[:: max(1, flat.size // 200000)])
    rank = np.searchsorted(order, flat) / order.size
    return (rank ** power).reshape(channel.shape).astype(np.float32)


def stretch(channel, low=0.4, high=99.6):
    a, b = np.percentile(channel[..., ::3], [low, high])
    return np.clip((channel - a) / (b - a), 0.0, 1.0)


def save_volume(name, volume, across, down):
    n = volume.shape[0]
    sheet = np.zeros((down * n, across * n, volume.shape[3]), dtype=np.uint8)
    data = (np.clip(volume, 0, 1) * 255.0 + 0.5).astype(np.uint8)
    for k in range(n):
        row, col = divmod(k, across)
        sheet[row * n:(row + 1) * n, col * n:(col + 1) * n] = data[k]
    Image.fromarray(sheet, "RGBA").save(os.path.join(OUT, name), optimize=True)


def save_map(name, image):
    Image.fromarray((np.clip(image, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name), optimize=True)


def main():
    shape = shape_volume(128)
    for c in (0, 1):
        shape[..., c] = equalise(shape[..., c])
    for c in (2, 3):
        shape[..., c] = stretch(shape[..., c])
    save_volume("cloud_shape.png", shape, 16, 8)
    detail = detail_volume(48)
    for c in range(4):
        detail[..., c] = stretch(detail[..., c])
    save_volume("cloud_detail.png", detail, 8, 6)
    clouds = weather_map(512)
    for c in range(4):
        clouds[..., c] = equalise(clouds[..., c])
    save_map("cloud_map.png", clouds)
    cirrus = cirrus_map(1024)
    for c in range(4):
        cirrus[..., c] = equalise(cirrus[..., c])
    save_map("cirrus.png", cirrus)


main()
