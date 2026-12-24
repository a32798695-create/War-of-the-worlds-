"""Step 10: where every tree stands, and the map colours seen from far away.

Woods get stands of different species by soil, height and slow noise; river banks get
willows; rough ground a few hawthorns. Everything ends up in one table together with the
trees of gardens, streets and hedgerows. Crowns and hedges are then painted into the far map."""
import os
import pickle

import numpy as np
from PIL import Image
from numba import njit
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

from common import *
from s4_land import *
from s5_places import BUILT
from s8_tables import RUN_NAMES, TREES
import design_places as dp

STEP = 5.7
CELL_M = 64.0


def noise_at(x, z, freq, seed, octaves=2):
    return fbm_points(x * freq, z * freq, octaves, seed)


def fbm_points(x, z, octaves, seed):
    """Value noise at scattered points, about -1..1."""
    out, amp, total = np.zeros(len(x)), 1.0, 0.0
    for o in range(octaves):
        f = 2.0 ** o
        a, b = x * f + 17.3 * (seed + o), z * f - 9.1 * (seed + 2 * o)
        i, j = np.floor(a), np.floor(b)
        u, v = a - i, b - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        h = lambda p, q: np.modf(np.abs(np.sin(p * 127.1 + q * 311.7 + seed * 74.7)) * 43758.5453)[0]
        out += amp * ((h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v)
        total += amp
        amp *= 0.5
    return (out / total - 0.5) * 2.4


def at(a, x, z):
    r = np.clip(((z + HALF) / CELL + 0.5).astype(int), 0, a.shape[0] - 1)
    c = np.clip(((x + HALF) / CELL + 0.5).astype(int), 0, a.shape[1] - 1)
    return a[r, c]


def woods(h, water, land, forest, paved, soft, slope, built_d, town, rng):
    n = int(2 * HALF / STEP)
    c, r = np.meshgrid(np.arange(n), np.arange(n))
    x = (c.ravel() + 0.5 + rng.uniform(-0.38, 0.38, n * n)) * STEP - HALF
    z = (r.ravel() + 0.5 + rng.uniform(-0.38, 0.38, n * n)) * STEP - HALF
    f = at(forest, x, z)
    wet = water > h - 0.05
    dw = distance_transform_edt(~wet) * CELL
    y, L, d = at(h, x, z), at(land, x, z), at(dw, x, z)
    ok = (d > 1.6) & (at(slope, x, z) < 0.95) & (at(paved, x, z) > 3.2) & (at(soft, x, z) > 2.0) & (at(built_d, x, z) > 5.0) & (np.maximum(np.abs(x), np.abs(z)) < HALF - 6)
    n1, n2, n3 = noise_at(x, z, 1 / 150, 3), noise_at(x, z, 1 / 95, 5), noise_at(x, z, 1 / 38, 7)
    u = rng.random(len(x))
    kinds = np.full(len(x), -1)
    size = np.ones(len(x))

    def choose(mask, weights):
        """weights: {kind: array or number}."""
        i = np.nonzero(mask)[0]
        w = np.stack([np.broadcast_to(np.asarray(v, float), (len(x),))[i] for v in weights.values()], 1)
        cum = np.cumsum(w, 1)
        pick = (rng.random(len(i))[:, None] * cum[:, -1:] > cum).sum(1)
        kinds[i] = np.array([TREES.index(k) for k in weights])[np.minimum(pick, len(weights) - 1)]
    edge = 1 - smoothstep(0.25, 0.75, f)
    high = smoothstep(170, 280, y)
    inside = ok & (u < smoothstep(0.03, 0.40, f) * (0.93 - 0.35 * smoothstep(260, 340, y)))
    up = lambda a: np.clip(a, 0, None)
    broad = inside & (L == BROADLEAF)
    choose(broad, {"oak": 0.34 * (1 + 2.5 * up(-n1)) * (1 - 0.7 * high), "beech": 0.30 * (1 + 3.0 * up(n1)), "birch": 0.09 + 0.25 * up(n2) + 0.20 * edge + 0.30 * high, "ash": 0.09 + 0.22 * up(-n2), "maple": 0.07 + 0.16 * up(n3),
                   "hawthorn": 0.02 + 0.16 * edge, "sapling": 0.04 + 0.14 * edge, "dead": 0.008})
    fir = inside & (L == CONIFER)
    choose(fir, {"spruce": 0.68 + 0 * n1, "pine": 0.07 + 1.3 * up(n1 - 0.25), "larch": 0.02 + 1.6 * up(n2 - 0.40), "birch": 0.015 + 0.12 * edge, "conifer_small": 0.02 + 0.10 * edge, "dead": 0.012})
    mixed = inside & (L == MIXED)
    choose(mixed, {"oak": 0.13 + 0.4 * up(-n1), "beech": 0.14 + 0.4 * up(n1), "birch": 0.16 + 0.3 * up(n2), "spruce": 0.17 + 0.7 * up(n3), "pine": 0.12 + 0.6 * up(-n3) * up(n2 + 0.3), "larch": 0.05 + 0.6 * up(-n2 - 0.3), "ash": 0.05, "maple": 0.05,
                   "hawthorn": 0.12 * edge, "sapling": 0.02 + 0.10 * edge, "dead": 0.01})
    rest = inside & (kinds < 0)
    choose(rest, {"birch": 0.30 + 0 * n1, "oak": 0.20, "hawthorn": 0.22, "ash": 0.12, "pine": 0.08 + 0.5 * high, "sapling": 0.14})
    # Banks: alder-like ash, willow, birch in broken rows.
    empty = ok & (kinds < 0) & (at(town, x, z) < 0.12)
    bank = empty & (d < 9.5) & (u < 0.42 * smoothstep(-0.25, 0.65, n3)) & ~np.isin(L, (GREEN, YARD, GARDEN))
    choose(bank, {"willow": 0.26 + 0.5 * up(n1), "ash": 0.26, "birch": 0.12 + 0.3 * high, "hawthorn": 0.16, "sapling": 0.12, "poplar": 0.02})
    # Lone trees and thorn scrub on rough ground.
    clump = smoothstep(0.15, 0.75, n3) * smoothstep(-0.3, 0.3, n2)
    rough = empty & (kinds < 0) & (L == ROUGH) & (u < 0.012 + 0.34 * clump)
    choose(rough, {"hawthorn": 0.42 + 0 * n1, "birch": 0.16, "oak": 0.14, "sapling": 0.18, "ash": 0.06, "dead": 0.015})
    moor = empty & (kinds < 0) & (L == MOOR) & (y < 345) & (u < 0.005 + 0.13 * clump)
    choose(moor, {"pine": 0.45 + 0 * n1, "birch": 0.30, "hawthorn": 0.16, "dead": 0.05, "conifer_small": 0.10})
    marsh = empty & (kinds < 0) & (L == MARSH) & (u < 0.012 + 0.10 * clump)
    choose(marsh, {"willow": 0.45 + 0 * n1, "birch": 0.25, "sapling": 0.20, "dead": 0.10})
    mead = empty & (kinds < 0) & np.isin(L, (MEADOW, HAY)) & (u < 0.0010 + 0.006 * clump)
    choose(mead, {"oak": 0.5 + 0 * n1, "ash": 0.2, "hawthorn": 0.3})
    plain = empty & (kinds < 0) & (L == PLAIN) & (u < 0.00035)
    choose(plain, {"hawthorn": 0.6 + 0 * n1, "dead": 0.4})
    crag = empty & (kinds < 0) & np.isin(L, (ROCK, SCREE)) & (y < 340) & (u < 0.010 + 0.05 * clump)
    choose(crag, {"pine": 0.6 + 0 * n1, "birch": 0.4})
    # Inside a wood trees grow tall and narrow; the open-grown shapes stand along the edge.
    deep = inside & (rng.random(len(x)) < 1.15 - 1.3 * edge)
    for a, b in (("oak", "oak_wood"), ("beech", "beech_wood"), ("spruce", "spruce_wood")):
        kinds[deep & (kinds == TREES.index(a))] = TREES.index(b)
    k = kinds >= 0
    size = rng.uniform(0.74, 1.12, len(x)) * (1 - 0.22 * edge * inside) * (1 - 0.30 * high) * (1 + 0.10 * np.clip(n1, -1, 1))
    log("woods", int(inside.sum()), "banks", int(bank.sum()), "rough", int(rough.sum()), "moor", int(moor.sum()), "other", int((marsh | mead | plain | crag).sum()))
    return np.column_stack([x, z, kinds, size])[k]


@njit(cache=True)
def _crowns(img, xs, zs, rad, col, order, half, cell, seed):
    np.random.seed(seed)
    n = img.shape[0]
    for q in range(order.shape[0]):
        t = order[q]
        cx, cz, r = (xs[t] + half) / cell, (zs[t] + half) / cell, rad[t] / cell
        # The sun stands in the south-west: a lit side, and a shadow to the north-east.
        for zz in range(int(np.floor(cz - r - 2)), int(np.ceil(cz + r + 2)) + 1):
            for xx in range(int(np.floor(cx - r - 2)), int(np.ceil(cx + r + 2)) + 1):
                if zz < 0 or xx < 0 or zz >= n or xx >= n:
                    continue
                dx, dz = (xx - cx) / r, (zz - cz) / r
                d = np.sqrt(dx * dx + dz * dz)
                sx, sz = dx - 0.45, dz + 0.45
                s = np.sqrt(sx * sx + sz * sz)
                if d > 1.0 and s < 1.0:
                    for c in range(3):
                        img[zz, xx, c] *= 0.74
                cover = min(max((1.12 - d) * r * 0.9, 0.0), 1.0)
                if cover > 0:
                    light = 0.92 + 0.26 * (-dx + dz) * min(d, 1.0) - 0.12 * d * d
                    for c in range(3):
                        img[zz, xx, c] = img[zz, xx, c] * (1 - cover) + col[t, c] * light * cover


@njit(cache=True)
def _lines(img, x0, z0, x1, z1, width, col, half, cell):
    n = img.shape[0]
    for t in range(x0.shape[0]):
        l = max(np.hypot(x1[t] - x0[t], z1[t] - z0[t]), 0.1)
        for zz in range(int((min(z0[t], z1[t]) + half) / cell - 2), int((max(z0[t], z1[t]) + half) / cell + 3)):
            for xx in range(int((min(x0[t], x1[t]) + half) / cell - 2), int((max(x0[t], x1[t]) + half) / cell + 3)):
                if zz < 0 or xx < 0 or zz >= n or xx >= n:
                    continue
                px, pz = xx * cell - half - x0[t], zz * cell - half - z0[t]
                u = min(max((px * (x1[t] - x0[t]) + pz * (z1[t] - z0[t])) / (l * l), 0.0), 1.0)
                d = np.hypot(px - u * (x1[t] - x0[t]), pz - u * (z1[t] - z0[t]))
                a = min(max((width[t] * 0.5 + 0.7 - d) / 1.4, 0.0), 1.0) * min(width[t] / 1.2, 1.0)
                for c in range(3):
                    img[zz, xx, c] = img[zz, xx, c] * (1 - a) + col[t, c] * a


def crown_colours():
    """Mean colour of each kind, taken from the pictures of the trees."""
    import json
    import sys
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "veg"))
    info = json.load(open(cache_path("impostors.json")))
    a = np.array(Image.open(os.path.join(ROOT, "textures/world/tree_far_albedo.webp")), np.float32) / 255
    lin = np.where(a[..., :3] <= 0.04045, a[..., :3] / 12.92, ((a[..., :3] + 0.055) / 1.055) ** 2.4)
    out, wide = np.zeros((len(TREES), 3), np.float32) + (0.05, 0.06, 0.02), np.full(len(TREES), 1.2, np.float32)
    for k, name in enumerate(info["kinds"]):
        size = info["cell"]
        r, q = k // 2 * size, (k % 2) * size * 4
        c, w = lin[r:r + size * 3 // 4, q:q + size * 4], a[r:r + size * 3 // 4, q:q + size * 4, 3]
        i = TREES.index(name)
        out[i] = (c * w[..., None]).sum((0, 1)) / w.sum()
        wide[i] = info["sizes"][k][0] * 0.42
    return out, wide


# Which picture of a stretch of wood (bake.py, WOODS) suits which trees.
WOODS = [["oak_wood", "beech_wood", "oak", "birch"], ["beech_wood", "maple", "oak_wood", "ash"], ["birch", "birch", "oak_wood", "sapling"],
         ["spruce_wood", "spruce_wood", "spruce", "spruce_wood"], ["spruce", "pine", "spruce_wood", "larch"], ["pine", "pine", "spruce_wood", "birch"],
         ["oak_wood", "spruce_wood", "beech_wood", "birch"], ["maple", "spruce", "oak_wood", "larch"]]
ALIKE = {"beech": "beech_wood", "oak": "oak_wood", "conifer_small": "spruce", "hawthorn": "birch", "dead": "oak_wood", "willow": "ash", "lime": "ash"}


def wood_cards(A, rng, tile=32.0, least=6):
    """Beyond a few hundred metres a wood is drawn as one picture per 32 m square. Returns
    which trees belong to such a square, and the squares themselves in order of 256 m tiles."""
    kind, size = A[:, 2].astype(int), A[:, 3]
    tall = np.array([INFO_TALL.get(TREES[k], 0.0) for k in range(len(TREES))], np.float32)[kind] * size
    n = int(2 * HALF / tile)
    cell = ((A[:, 1] + HALF) // tile).astype(int) * n + ((A[:, 0] + HALF) // tile).astype(int)
    big = tall > 5.0
    count = np.bincount(cell[big], minlength=n * n)
    member = big & (count[cell] >= least)
    at_ = np.flatnonzero(count >= least)
    m = len(at_)
    index = np.full(n * n, -1)
    index[at_] = np.arange(m)
    i = index[cell[member]]
    P, h = A[member, :2], tall[member]
    c = count[at_]
    mean = np.stack([np.bincount(i, P[:, k], m) for k in (0, 1)], 1) / c[:, None]
    low, high_ = np.full((m, 2), 1e9), np.full((m, 2), -1e9)
    for k in (0, 1):
        np.minimum.at(low[:, k], i, P[:, k])
        np.maximum.at(high_[:, k], i, P[:, k])
    wide = np.clip((high_ - low).max(1) + 9.0, 14.0, 46.0)
    height = np.bincount(i, h, m) / c
    score = np.zeros((m, len(WOODS)))
    names = [ALIKE.get(TREES[k], TREES[k]) for k in range(len(TREES))]
    for g, members in enumerate(WOODS):
        worth = np.array([members.count(names[k]) / 4.0 if names[k] in members else 0.0 for k in range(len(TREES))])
        score[:, g] = np.bincount(i, worth[kind[member]], m) / c
    picture = np.argmax(score + rng.uniform(0, 0.12, score.shape), 1)
    tile_of = ((mean[:, 1] + HALF) // 256).astype(int) * 32 + ((mean[:, 0] + HALF) // 256).astype(int)
    order = np.argsort(tile_of, kind="stable")
    q = np.round((mean[order] + HALF) * 8).astype(np.uint32)
    log("wood squares", m, "trees in them", int(member.sum()), "single", int((~member).sum()), "pictures", np.bincount(picture, minlength=8).tolist())
    look = np.stack([picture[order], np.round(wide[order] * 4), np.round(np.clip(height[order], 5, 25) * 10)], 1)
    return member, dict(wood_place=(q[:, 0] | (q[:, 1] << 16)).astype(np.uint32).view(np.int32), wood_look=np.clip(look, 0, 255).astype(np.uint8),
                        wood_start=np.searchsorted(tile_of[order], np.arange(1025)).astype(np.int32))


def on_road(A):
    """Trees of hedges and gardens that would stand on a carriageway or a track."""
    ways = [r for r in pickle.load(open(cache_path("s3_network.pkl"), "rb"))["roads"] if r["kind"] not in ("rail", "siding", "highway")]
    half = np.concatenate([np.full(len(r["p"]), r["half"]) for r in ways])
    d, i = cKDTree(np.vstack([r["p"][:, :2] for r in ways])).query(A[:, :2], distance_upper_bound=9.0)
    return d < np.append(half, 0.0)[i] + 0.3


def main():
    rng = np.random.default_rng(1010)
    h, water, land, forest = load("s6_height"), load("s6_water"), load("s6_land"), load("s6_forest")
    paved, soft, town = load("s4_paved"), load("s5_soft"), load("s4_town")
    gz, gx = np.gradient(h, CELL)
    slope = np.hypot(gx, gz).astype(np.float32)
    built_d = (distance_transform_edt(load("s5_occ") != BUILT).astype(np.float32))
    built_d = built_d[::2, ::2]
    W = woods(h, water, land, forest, paved, soft, slope, built_d, town, rng)
    T = np.load(cache_path("s8_trees.npy")).astype(float)
    clear = [(e[1], e[2], e[3] if len(e) > 3 else 45.0) for e in dp.EMERGENCE] if isinstance(dp.EMERGENCE[0], (tuple, list)) else []
    for x, z, r in clear:
        W = W[np.hypot(W[:, 0] - x, W[:, 1] - z) > r + 6]
    for x, z, yaw, hw, hd in pickle.load(open(cache_path("s5_places.pkl"), "rb"))["clear"]:
        u, v = (W[:, 0] - x) * np.cos(yaw) - (W[:, 1] - z) * np.sin(yaw), (W[:, 0] - x) * np.sin(yaw) + (W[:, 1] - z) * np.cos(yaw)
        W = W[(np.abs(u) > hw) | (np.abs(v) > hd)]
    near = cKDTree(T[:, :2]).query(W[:, :2], distance_upper_bound=3.6)[0]
    W = W[~np.isfinite(near)]
    A = np.vstack([W, T])
    A = A[(np.abs(A[:, :2]) < HALF - 0.5).all(1) & ~on_road(A)]
    side = int(2 * HALF / CELL_M)
    cell = ((A[:, 1] + HALF) // CELL_M).astype(int) * side + ((A[:, 0] + HALF) // CELL_M).astype(int)
    A, cell = A[np.argsort(cell, kind="stable")], np.sort(cell, kind="stable")
    start = np.searchsorted(cell, np.arange(side * side + 1)).astype(np.int32)
    member, woods_ = wood_cards(A, rng)
    # Single trees first in every cell; the rest are also part of a wood seen from afar.
    order = np.lexsort((member, cell))
    A, member = A[order], member[order]
    split = np.array([start[c] + np.searchsorted(member[start[c]:start[c + 1]], True) for c in range(side * side)], np.int32)
    q = np.round((A[:, :2] + HALF) * 8).astype(np.uint32)
    place = (q[:, 0] | (q[:, 1] << 16)).astype(np.uint32).view(np.int32)
    look = np.stack([A[:, 2], np.clip(np.round(A[:, 3] * 160), 20, 255)], 1).astype(np.uint8)
    write_pack(cache_path("trees_table.pack"), dict(place=place, look=look, start=start, split=split, **woods_), dict(kinds=TREES, cell=CELL_M, target="res://resources/world/valley_trees.res"), level=12)
    count = np.bincount(A[:, 2].astype(int), minlength=len(TREES))
    log("trees", len(A), {TREES[i]: int(c) for i, c in enumerate(count) if c})
    log("fullest cell", int(np.diff(start).max()))
    np.save(cache_path("s10_trees.npy"), A.astype(np.float32))

    far = np.load(cache_path("s6_far.npy")).astype(np.float32)
    lin = np.where(far <= 0.04045, far / 12.92, ((far + 0.055) / 1.055) ** 2.4)
    R = np.load(cache_path("s8_runs.npy"))
    style = {"hedge_field": (2.0, (0.040, 0.045, 0.016)), "hedge": (1.3, (0.038, 0.050, 0.018)), "hedge_low": (0.8, (0.038, 0.050, 0.018)), "wall_field": (0.9, (0.17, 0.16, 0.14)), "wall_stone": (0.8, (0.18, 0.17, 0.15)), "wall_brick": (0.6, (0.12, 0.05, 0.035)),
             "panel": (0.4, (0.10, 0.07, 0.04))}
    for name, (w, c) in style.items():
        k = R[R[:, 0] == RUN_NAMES.index(name)]
        l = {"panel": 1.83, "hedge_low": 2.0}.get(name, 3.0) * k[:, 4]
        col = np.array(c, np.float32)[None] * rng.uniform(0.8, 1.25, (len(k), 1))
        _lines(lin, k[:, 1].astype(float), k[:, 2].astype(float), k[:, 1] + np.cos(k[:, 3]) * l, k[:, 2] - np.sin(k[:, 3]) * l, np.full(len(k), w), col.astype(np.float32), HALF, CELL)
    colour, wide = crown_colours()
    kind = A[:, 2].astype(int)
    tint = 1 + rng.normal(0, 0.12, (len(A), 1))
    warm = rng.normal(0, 0.07, len(A))
    col = colour[kind] * 1.18 * tint * np.stack([1 + warm, np.ones(len(A)), 1 - warm], 1)
    order = np.argsort(at(h, A[:, 0], A[:, 1]) + A[:, 3] * 10)
    _crowns(lin, A[:, 0], A[:, 1], wide[kind] * A[:, 3], col.astype(np.float32), order, HALF, CELL, 5)
    out = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 1e-9) ** (1 / 2.4) - 0.055)
    q = os.path.join(ROOT, "textures/world/valley_far.webp")
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(q, quality=84, method=5)
    log("valley_far.webp", round(os.path.getsize(q) / 1e6, 2), "MB")
    relief(h, water, A, wide[kind] * A[:, 3], np.array([INFO_TALL.get(TREES[k], 9.0) for k in range(len(TREES))], np.float32)[kind] * A[:, 3])


# Rough heights for the relief of woods seen from afar.
INFO_TALL = {"oak": 14, "beech": 17, "maple": 12, "birch": 14, "ash": 17, "lime": 16, "poplar": 21, "willow": 10, "pine": 19, "spruce": 20, "larch": 18, "oak_wood": 17, "beech_wood": 20, "spruce_wood": 21,
             "hawthorn": 5, "apple": 4, "yew": 8, "conifer_small": 5, "ornamental": 6}


@njit(cache=True)
def _domes(field, x, z, r, tall, half, cell):
    n = field.shape[0]
    for t in range(len(x)):
        cx, cz = (x[t] + half) / cell, (z[t] + half) / cell
        k = r[t] / cell
        for zz in range(max(int(cz - k), 0), min(int(cz + k) + 2, n)):
            for xx in range(max(int(cx - k), 0), min(int(cx + k) + 2, n)):
                d = ((xx - cx) ** 2 + (zz - cz) ** 2) / (k * k + 0.3)
                if d < 1.0:
                    field[zz, xx] = max(field[zz, xx], tall[t] * (0.62 + 0.38 * np.sqrt(1.0 - d)))


def relief(h, water, A, wide, tall):
    """2048 px, 4 m: r open water, g normal toward +z, b light in hollows and between crowns,
    a normal toward +x. Woods count with their crowns."""
    crowns = np.zeros(h.shape, np.float32)
    _domes(crowns, A[:, 0], A[:, 1], wide.astype(np.float32), tall.astype(np.float32), HALF, CELL)
    wet = np.where(water > -1000, water - h, -1) > 0.02
    top = np.where(wet, water, h) + crowns * 0.55
    half = lambda v: v.reshape(2048, 2, 2048, 2).mean((1, 3))
    # Sample points of the map lie on even cells; average around them.
    even = lambda v: gaussian_filter(v, 0.9)[::2, ::2]
    t = even(top)
    gz, gx = np.gradient(t, 4.0)
    l = 1 / np.sqrt(1 + gx * gx + gz * gz)
    c = even(crowns)
    hollow = np.clip(1.0 - 0.055 * np.maximum(gaussian_filter(t, 3.0) - t, 0), 0.35, 1.0)
    land = even(h)
    valley = np.clip(1.0 - 0.012 * np.maximum(gaussian_filter(land, 14.0) - land, 0), 0.6, 1.0)
    out = np.dstack([even(wet.astype(np.float32)), -gz * l * 0.5 + 0.5, hollow * valley, -gx * l * 0.5 + 0.5])
    q = os.path.join(ROOT, "textures/world/valley_relief.webp")
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(q, quality=88, method=4, exact=True)
    log("valley_relief.webp", round(os.path.getsize(q) / 1e6, 2), "MB, crowned", round(float((c > 1).mean()), 3))


if __name__ == "__main__":
    main()
