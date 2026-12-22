"""Stage 7b: water sheets. Cells of the water raster become quads (large ones on open
lakes). Every vertex knows the current, the depth, and how high the banks and trees stand
in the four directions, which is what the surface mirrors on phones. Output: s7_water.pkl,
one mesh per 256 m tile."""
import json
import os
import pickle

import numpy as np
from scipy.ndimage import maximum_filter

from common import *

TILE = 256.0
TN = 32
CELLS = 128


def currents(level):
    """Flow direction and speed on the 2 m grid from the river courses."""
    z = np.load(cache_path("s2_courses.npz"))
    vx, vz, foam = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    best = np.full((N, N), 1e9, np.float32)
    for k in z.files:
        p = z[k]
        s = arclength(p[:, :2])
        t = np.gradient(p[:, :2], axis=0)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        fall = np.maximum(-np.gradient(p[:, 2], s), 0)
        fall = np.convolve(np.pad(fall, 8, mode="edge"), np.ones(17) / 17, "valid")
        lake = fall < 1e-5
        speed = np.where(lake, 0.04, 0.35 + 9.0 * np.sqrt(fall))
        f = PolylineField(70.0)
        f.add(p[:, :2])
        near = (f.dist < 69) & (f.dist < best)
        i = np.clip(np.round(f.idx).astype(int), 0, len(p) - 1)
        side = np.clip(f.dist / np.maximum(p[i, 3], 1.0), 0, 1.6)
        v = speed[i] * np.clip(1.15 - 0.55 * side * side, 0.15, 1.2)
        vx[near] = (t[i, 0] * v)[near]
        vz[near] = (t[i, 1] * v)[near]
        foam[near] = np.clip((fall[i] - 0.006) * 26, 0, 1)[near]
        best[near] = f.dist[near]
    return vx, vz, foam


def skyline(h, x, z, level):
    """Sine of the angle up to the highest thing toward north, east, south and west."""
    top = h.copy()
    path = cache_path("s10_trees.npy")
    if os.path.exists(path):
        t = np.load(path)
        crowns = np.zeros_like(h)
        r, c = np.round((t[:, 1] + HALF) / CELL).astype(int), np.round((t[:, 0] + HALF) / CELL).astype(int)
        np.maximum.at(crowns, (np.clip(r, 0, N - 1), np.clip(c, 0, N - 1)), t[:, 3] * 12.5 + 1.0)
        top += maximum_filter(crowns, 4)
    out = []
    for dx, dz in ((0, -1), (1, 0), (0, 1), (-1, 0)):
        best = np.zeros(len(x))
        for d in (3, 6, 9, 13, 18, 25, 34, 46, 62, 84, 114, 155, 210):
            y = np.zeros(len(x))
            for side in (-0.22, 0.0, 0.22):
                px, pz = x + d * (dx - dz * side), z + d * (dz + dx * side)
                i, j = np.clip(np.round((pz + HALF) / CELL).astype(int), 0, N - 1), np.clip(np.round((px + HALF) / CELL).astype(int), 0, N - 1)
                y += top[i, j] / 3
            up = y - level
            best = np.maximum(best, up / np.sqrt(up * up + d * d))
        out.append(np.clip(best, 0, 1))
    return np.stack(out, 1)


def main():
    water, h = load("s6_water"), load("s6_height")
    wet = water > -1000
    vx, vz, foam = currents(water)
    out = {}
    count = 0
    lvl = np.where(wet, water, np.nan)
    for tz in range(TN):
        for tx in range(TN):
            r0, c0 = tz * CELLS, tx * CELLS
            r1, c1 = min(r0 + CELLS + 1, N), min(c0 + CELLS + 1, N)
            w = wet[r0:r1, c0:c1]
            if not w.any():
                continue
            L = lvl[r0:r1, c0:c1]
            full = w[:-1, :-1] & w[1:, :-1] & w[:-1, 1:] & w[1:, 1:]
            quads = []

            def split(r, c, n):
                a = full[r:r + n, c:c + n]
                if a.shape != (n, n) or not a.any():
                    if n > 1 and a.any():
                        for i in range(4):
                            split(r + (i >> 1) * n // 2, c + (i & 1) * n // 2, n // 2)
                    return
                q = L[r:r + n + 1, c:c + n + 1]
                if a.all() and (n == 1 or np.nanmax(q) - np.nanmin(q) < (0.002 if n > 2 else 0.05)):
                    quads.append((r, c, n))
                elif n > 1:
                    for i in range(4):
                        split(r + (i >> 1) * n // 2, c + (i & 1) * n // 2, n // 2)
            for r in range(0, CELLS, 16):
                for c in range(0, CELLS, 16):
                    split(r, c, 16)
            if not quads:
                continue
            ids, verts, tri = {}, [], []

            def vert(r, c):
                k = (r, c)
                if k not in ids:
                    ids[k] = len(verts)
                    R, C = min(r0 + r, N - 1), min(c0 + c, N - 1)
                    verts.append((c * CELL, water[R, C], r * CELL, vx[R, C], vz[R, C], foam[R, C], max(water[R, C] - h[R, C], 0)))
                return ids[k]
            for r, c, n in quads:
                a, b, d, e = vert(r, c), vert(r, c + n), vert(r + n, c + n), vert(r + n, c)
                tri += [a, b, d, a, d, e]
            out[tz * TN + tx] = (np.array(verts, np.float32), np.array(tri, np.int32))
            count += len(quads)
    log("water tiles", len(out), "quads", count)
    keys = list(out)
    P = np.vstack([out[k][0][:, :3] + (k % TN * TILE - HALF, 0, k // TN * TILE - HALF) for k in keys])
    sky = skyline(h, P[:, 0], P[:, 2], P[:, 1]).astype(np.float32)
    log("skyline mean", sky.mean(0).round(3), "highest", sky.max().round(2))
    cut = np.cumsum([len(out[k][0]) for k in keys])[:-1]
    for k, part in zip(keys, np.split(sky, cut)):
        out[k] = (np.hstack([out[k][0], part]), out[k][1])
    # The rim of the sheet should be buried in the bank.
    rim = wet & ~(np.roll(wet, 1, 0) & np.roll(wet, -1, 0) & np.roll(wet, 1, 1) & np.roll(wet, -1, 1))
    rim[[0, -1]] = False
    rim[:, [0, -1]] = False
    gap = (water - h)[rim]
    log("rim nodes", rim.sum(), "exposed", round(float((gap > 0.02).mean()), 4), "worst", round(float(gap.max()), 2))
    rr, cc = np.nonzero(rim & (water - h > 0.3))
    log("exposed at", [(int(-HALF + c * 2), int(-HALF + r * 2), round(float(water[r, c] - h[r, c]), 2)) for r, c in list(zip(rr, cc))[:: max(len(rr) // 14, 1)]])
    pickle.dump(out, open(cache_path("s7_water.pkl"), "wb"))


if __name__ == "__main__":
    main()
