"""Bakes every plant: mesh libraries for Godot and the pictures of trees for the distance.

  bake.py trees | plants | grass | impostors     (or several; no argument bakes all)
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

import mesh  # noqa: F401  (sets up the import path)
import plants
import trees
from common import ROOT, cache_path, log
from mesh import PLAIN, draw
from meshpack import surface, write

# Order of the pictures; the row of a kind is its place in this list.
FAR_KINDS = ["oak", "beech", "maple", "birch", "ash", "lime", "poplar", "willow", "pine", "spruce", "larch", "hawthorn", "apple", "ornamental", "sapling", "conifer_small", "yew", "dead", "oak_wood", "beech_wood", "spruce_wood"]
CELL, VIEWS = 256, 4


def bake_trees():
    out, sizes = {}, {}
    for name, make in trees.TREES.items():
        for v, p in enumerate(make()):
            e = p.height() / 16.0
            scale = float(np.clip(e, 0.5, 1.15))
            out["%s_%d" % (name, v)] = [p.surface([k * scale for k in trees.EDGES])]
            sizes["%s_%d" % (name, v)] = [round(float(p.height()), 2), round(float(p.spread()), 2)]
            log(name, v, "%.1f m" % p.height(), p.triangles())
    write("trees", out, "res://models/world/veg/trees.res")
    return sizes


def bake_plants():
    out = {}
    for name, make in plants.PLANTS.items():
        if name == "maize":
            continue
        for v, p in enumerate(make()):
            k = np.clip(p.height() / 2.2, 0.35, 1.2)
            out["%s_%d" % (name, v)] = [p.surface([0.018 * k, 0.050 * k][: len(p.parts) - 1])]
    write("plants", out, "res://models/world/veg/plants.res")
    rocks = {}
    for name, make in plants.ROCKS.items():
        rocks[name] = [make()[0].surface([0.022, 0.070])]
    write("rocks", rocks, "res://models/world/veg/rocks.res")


def grass_patch(size, per_m2, segs, width, seed, clump):
    """Blade roots with random numbers; grass.gdshader does the rest.
    VERTEX root x, share of the length, root z. UV side -1..1, length share.
    UV2 rank (0 stays longest when the grass thins out), width. COLOR four random numbers."""
    rng = np.random.default_rng(seed)
    n = int(size * size * per_m2)
    tufts = rng.random((n // clump + 1, 2)) * size
    k = rng.integers(0, len(tufts), n)
    at = (tufts[k] + rng.normal(0, 0.055 * (clump / 8) ** 0.5, (n, 2))) % size
    lone = rng.random(n) < 0.35
    at[lone] = rng.random((lone.sum(), 2)) * size
    t = np.linspace(0, 1, segs + 1)
    rnd = rng.random((n, 4))
    # Blades of a tuft share part of their looks.
    shared = np.random.default_rng(seed + 1).random((len(tufts), 4))
    rnd[~lone, 1] = rnd[~lone, 1] * 0.5 + shared[k[~lone], 1] * 0.5
    rnd[~lone, 3] = rnd[~lone, 3] * 0.45 + shared[k[~lone], 3] * 0.55
    rank = rng.permutation(n) / n
    rows, uv = [], []
    for i in range(segs):
        for s in (0.0, 1.0):
            rows.append(t[i]); uv.append((s, t[i]))
    rows.append(1.0); uv.append((0.5, 1.0))
    m = len(rows)
    P = np.empty((n, m, 3))
    P[:, :, 0], P[:, :, 2] = at[:, 0:1], at[:, 1:2]
    P[:, :, 1] = np.array(rows)[None]
    UV = np.broadcast_to(np.array(uv)[None], (n, m, 2))
    UV2 = np.broadcast_to(np.stack([rank, rng.uniform(0.75, 1.25, n) * width * 100], 1)[:, None], (n, m, 2))
    tri = []
    for i in range(segs - 1):
        a = i * 2
        tri += [(a, a + 1, a + 2), (a + 1, a + 3, a + 2)]
    a = (segs - 1) * 2
    tri.append((a, a + 1, a + 2))
    # In order of rank, so that thinning also keeps memory access local.
    order = np.argsort(rank)
    T = (np.array(tri)[None] + (order * m)[:, None, None]).reshape(-1, 3)
    N = np.broadcast_to(np.array([0, 1.0, 0]), (n * m, 3))
    return surface(P.reshape(-1, 3), T, N, UV.reshape(-1, 2), UV2.reshape(-1, 2), np.repeat((rnd * 255).astype(np.uint8), m, 0))


def maize_patch(size=8.0, row=0.8, step=0.22):
    """8 x 8 m of maize in rows along x. COLOR.a holds 0 for stalks (no atlas); UV2.x the colour."""
    src = plants.maize()
    rng = np.random.default_rng(5)
    rows = np.arange(int(size / row)) * row + row / 2 - size / 2
    cols = np.arange(int(size / step)) * step + step / 2 - size / 2
    spots = np.array([(x + rng.normal(0, 0.03), z + rng.normal(0, 0.03)) for z in rows for x in cols])
    n = len(spots)
    turn, grow = rng.uniform(0, 6.283, n), rng.uniform(0.82, 1.12, n)
    order = rng.permutation(n)
    parts, idx, o = [[] for _ in range(6)], [], 0
    for lod, share in enumerate((1.0, 0.55, 0.22)):
        P, N, UV, code, phase, ao, rnd, sway, leaf, T = src.level(lod)
        use = order[: int(n * share)]
        c, s = np.cos(turn[use])[:, None], np.sin(turn[use])[:, None]
        g = grow[use][:, None]
        fat = (1.0, 1.35, 2.3)[lod]
        x, y, z = P[None, :, 0] * fat, P[None, :, 1], P[None, :, 2] * fat
        # Root position in UV, height over ground in y: the shader sets the plant on the ground.
        q = np.stack([(x * c + z * s) * g + spots[use, 0:1], np.broadcast_to(y * g, (len(use), len(P))), (-x * s + z * c) * g + spots[use, 1:2]], -1)
        nn = np.stack([N[None, :, 0] * c + N[None, :, 2] * s, np.broadcast_to(N[None, :, 1], (len(use), len(P))), -N[None, :, 0] * s + N[None, :, 2] * c], -1)
        k = len(P)
        parts[0].append(q.reshape(-1, 3)); parts[1].append(nn.reshape(-1, 3))
        parts[2].append(np.repeat(spots[use], k, 0) / 16.0 + 0.5)
        parts[3].append(np.stack([np.tile(code, len(use)), np.repeat(rng.random(len(use)), k)], 1))
        q8 = lambda v: np.clip(np.round(v * 255), 0, 255).astype(np.uint8)
        parts[4].append(np.stack([q8(np.tile(ao, len(use))), q8(np.repeat(rng.random(len(use)), k)), q8(np.tile(sway, len(use))), q8(np.tile(leaf, len(use)))], 1))
        tri = (T[None] + (np.arange(len(use)) * k)[:, None, None]).reshape(-1, 3) + o
        idx.append(tri[:, [0, 2, 1]])
        o += len(use) * k
    P, N, UV, UV2, C = [np.concatenate(p) for p in parts[:5]]
    return surface(P, idx[0], N, UV, UV2, C, [(0.020, idx[1]), (0.060, idx[2])])


def bake_grass():
    out = {
        "near": [grass_patch(4.0, 180, 3, 0.0072, 1, 9)],
        "middle": [grass_patch(8.0, 50, 2, 0.0130, 2, 7)],
        "far": [grass_patch(16.0, 8.0, 1, 0.038, 3, 4)],
        "maize": [maize_patch()],
    }
    write("grass", out, "res://models/world/veg/grass.res")


def dilate(a, cover):
    out, w = a * cover[..., None], cover.copy()
    base, bw = out.copy(), w.copy()
    for k in range(6):
        s = 1.0 * 1.8 ** k
        g = gaussian_filter(bw, s)
        need = (w < 0.02) & (g > 1e-5)
        for c in range(a.shape[-1]):
            out[..., c] += np.where(need, gaussian_filter(base[..., c], s) / np.maximum(g, 1e-6) * 0.02, 0)
        w += need * 0.02
    return out / np.maximum(w, 1e-6)[..., None]


def bake_impostors():
    cols = 2 * VIEWS
    rows = (len(FAR_KINDS) + 1) // 2
    alb = np.zeros((rows * CELL, cols * CELL, 4), np.float32)
    nrm = np.zeros((rows * CELL, cols * CELL, 4), np.float32)
    sizes = []
    lin = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)
    for k, name in enumerate(FAR_KINDS):
        p = trees.TREES[name]()[0]
        level = p.level(0)
        w, h = p.spread() * 2.0 * 1.04, p.height() * 1.02
        sizes.append([float(w), float(h)])
        for v in range(VIEWS):
            c, n, a, th = draw(level, v * np.pi / 2, w, h, CELL, CELL, 3)
            r, q = k // 2, (k % 2) * VIEWS + v
            at = (slice(r * CELL, r * CELL + CELL), slice(q * CELL, q * CELL + CELL))
            a = a.copy()
            a[:2] = a[:, :2] = a[:, -2:] = 0
            col = dilate(np.dstack([c, n, th]), a)
            nn = col[..., 3:6]
            nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-6
            alb[at] = np.dstack([lin(np.clip(col[..., :3], 0, 1)), a])
            nrm[at] = np.dstack([nn * 0.5 + 0.5, np.clip(col[..., 6], 0, 1)])
        log("impostor", name, "%.1f x %.1f" % (w, h), "cover %.2f" % a.mean())
    for name, a in (("tree_far_albedo", alb), ("tree_far_normal", nrm)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(ROOT, "textures/world", name + ".webp"), quality=86, method=5, exact=True, alpha_quality=88)
    back = np.array([0.42, 0.47, 0.52], np.float32)
    Image.fromarray(((alb[..., :3] * alb[..., 3:] + back * (1 - alb[..., 3:])) * 255).astype(np.uint8)).save(cache_path("impostors_view.png"))
    json.dump(dict(kinds=FAR_KINDS, sizes=sizes), open(cache_path("impostors.json"), "w"))
    print("const vec2 FAR_SIZE[%d] = { %s };" % (len(sizes), ", ".join("vec2(%.2f, %.2f)" % tuple(s) for s in sizes)))


def main():
    what = sys.argv[1:] or ["trees", "plants", "grass", "impostors"]
    if "trees" in what:
        bake_trees()
    if "plants" in what:
        bake_plants()
    if "grass" in what:
        bake_grass()
    if "impostors" in what:
        bake_impostors()


if __name__ == "__main__":
    main()
