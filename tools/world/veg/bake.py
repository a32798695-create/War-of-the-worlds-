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
CELL, VIEWS = 128, 4
# The atlas: 8 x 16 cells. Rows 0-10 hold the trees (two kinds a row, four sides each), rows
# 11 and 12 eight stretches of wood, row 13 hedges from the side, row 14 a row of maize.
ROWS, COLS = 16, 8
WOOD_SIZE = (48.0, 24.0)
WOODS = [["oak_wood", "beech_wood", "oak", "birch"], ["beech_wood", "maple", "oak_wood", "ash"], ["birch", "birch", "oak_wood", "sapling"],
         ["spruce_wood", "spruce_wood", "spruce", "spruce_wood"], ["spruce", "pine", "spruce_wood", "larch"], ["pine", "pine", "spruce_wood", "birch"],
         ["oak_wood", "spruce_wood", "beech_wood", "birch"], ["maple", "spruce", "oak_wood", "larch"]]
# Name -> length, half width and height of the simple shape that stands for a piece far away.
HEDGES = {"hedge_field": (3.0, 0.62, 2.12), "hedge": (3.0, 0.44, 1.86), "hedge_low": (2.0, 0.30, 1.02)}


def bake_trees():
    """Levels 1 and 2. The first one also serves for the pictures of the far trees."""
    out, sizes = {}, {}
    for name, make in trees.TREES.items():
        for v, p in enumerate(make()):
            for lod in (1, 2):
                out["%s_%d:%d" % (name, v, lod)] = [p.single(lod)]
            sizes["%s_%d" % (name, v)] = [round(float(p.height()), 2), round(float(p.spread()), 2)]
            log(name, v, "%.1f m" % p.height(), p.triangles())
    write("trees", out, "res://models/world/veg/trees.res")
    return sizes


def far_hedge(name, slot):
    """Two leaning sides, a top and a cross piece that show the hedge's own picture."""
    length, half, high = HEDGES[name]
    u0, v0 = slot
    u1, v1 = u0 + 2 / COLS, v0 + 1 / ROWS
    m = 0.5 / (CELL * ROWS)
    P, N, UV, T = [], [], [], []

    def quad(a, b, c, d, n, ua, ub, va, vb):
        k = len(P)
        P.extend([a, b, c, d]); N.extend([n] * 4)
        UV.extend([(ua, vb), (ub, vb), (ub, va), (ua, va)])
        T.extend([(k, k + 2, k + 1), (k, k + 3, k + 2)])
    e = 1e-3
    for s in (-1.0, 1.0):
        z, zt = s * half * 0.80, s * half * 0.45
        a, b, c, d = (0, 0, z), (length, 0, z), (length, high, zt), (0, high, zt)
        n = (0, 0.35, 0.94 * s)
        if s > 0:
            quad(a, b, c, d, n, u0 + e, u1 - e, v0 + m, v1 - m)
        else:
            quad(b, a, d, c, n, u1 - e, u0 + e, v0 + m, v1 - m)
    y = high * 0.84
    quad((0, y, half * 0.75), (length, y, half * 0.75), (length, y, -half * 0.75), (0, y, -half * 0.75), (0, 1, 0), u0 + e, u1 - e, v0 + 0.36 / ROWS, v0 + 0.72 / ROWS)
    quad((length * 0.5, 0, half), (length * 0.5, 0, -half), (length * 0.5, high * 0.92, -half * 0.7), (length * 0.5, high * 0.92, half * 0.7), (0.4, 0.5, 0), u0 + e, u0 + (u1 - u0) * 0.45, v0 + m, v1 - m)
    n = len(P)
    # The same colours as the leafy levels: light, random number, sway, leaf.
    return surface(P, T, N, UV, np.tile([100.0, 0.3], (n, 1)), np.tile([235, 128, 60, 255], (n, 1)).astype(np.uint8))


def bake_plants():
    out = {}
    for name, make in plants.PLANTS.items():
        if name == "maize":
            continue
        for v, p in enumerate(make()):
            last = len([q for q in p.parts if q]) - 1
            # Shrubs go without their finest level, herbs have only two to begin with.
            out["%s_%d:0" % (name, v)] = [p.single(1 if last > 1 else 0)]
            out["%s_%d:1" % (name, v)] = [p.single(last)]
    for k, name in enumerate(HEDGES):
        out[name + "_0:2"] = [far_hedge(name, ((k * 2) / COLS, 13 / ROWS))]
    write("plants", out, "res://models/world/veg/plants.res")
    rocks = {}
    for name, make in plants.ROCKS.items():
        p = make()[0]
        for lod in (1, 2):
            rocks["%s:%d" % (name, lod - 1)] = [p.single(lod)]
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
    # In order of rank: GrassField cuts the mesh short to thin the grass out.
    order = np.argsort(rank)
    P, UV2, rnd = P[order], UV2[order], rnd[order]
    T = (np.array(tri)[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 3)
    N = np.broadcast_to(np.array([0, 1.0, 0]), (n * m, 3))
    return surface(P.reshape(-1, 3), T, N, UV.reshape(-1, 2), UV2.reshape(-1, 2), np.repeat((rnd * 255).astype(np.uint8), m, 0))


MAIZE_ROW, MAIZE_HIGH = 0.8, 2.45


def maize_patch(lod, share, fat, size=4.0, step=0.22):
    """4 x 4 m of maize in rows along x. COLOR.a holds 0 for stalks (no atlas); UV2.x the colour."""
    src = plants.maize()
    rng = np.random.default_rng(5)
    rows = np.arange(int(size / MAIZE_ROW)) * MAIZE_ROW + MAIZE_ROW / 2 - size / 2
    cols = np.arange(int(size / step)) * step + step / 2 - size / 2
    spots = np.array([(x + rng.normal(0, 0.03), z + rng.normal(0, 0.03)) for z in rows for x in cols])
    use = rng.permutation(len(spots))[: int(len(spots) * share)]
    m = len(use)
    P, N, UV, code, phase, ao, rnd, sway, leaf, T = src.level(lod)
    turn, g = rng.uniform(0, 6.283, m), rng.uniform(0.82, 1.12, m)[:, None]
    c, s = np.cos(turn)[:, None], np.sin(turn)[:, None]
    x, y, z = P[None, :, 0] * fat, P[None, :, 1], P[None, :, 2] * fat
    # Root position in UV, height over ground in y: the shader sets the plant on the ground.
    q = np.stack([(x * c + z * s) * g + spots[use, 0:1], np.broadcast_to(y * g, (m, len(P))), (-x * s + z * c) * g + spots[use, 1:2]], -1)
    nn = np.stack([N[None, :, 0] * c + N[None, :, 2] * s, np.broadcast_to(N[None, :, 1], (m, len(P))), -N[None, :, 0] * s + N[None, :, 2] * c], -1)
    k = len(P)
    q8 = lambda v: np.clip(np.round(v * 255), 0, 255).astype(np.uint8)
    col = np.stack([q8(np.tile(ao, m)), q8(np.repeat(rng.random(m), k)), q8(np.tile(sway, m)), q8(np.tile(leaf, m))], 1)
    tri = (T[None] + (np.arange(m) * k)[:, None, None]).reshape(-1, 3)
    return surface(q.reshape(-1, 3), tri[:, [0, 2, 1]], nn.reshape(-1, 3), np.repeat(spots[use], k, 0) / 16.0 + 0.5, np.stack([np.tile(code, m), np.repeat(rng.random(m), k)], 1), col)


def maize_far(size=16.0, step=4.0):
    """The outline of standing maize in the distance: rows and cross rows of pictures."""
    P, N, UV, T = [], [], [], []
    u0, u1, v0, v1 = 0.002, 2 / COLS - 0.002, 14 / ROWS + 0.0005, 15 / ROWS - 0.0005
    h = size / 2
    lines = [((a, z), (a + step, z)) for z in (-h + 1.0, -1.0, h - 3.0) for a in np.arange(-h, h - 0.1, step)]
    lines += [((x, a), (x, a + step)) for x in (-h + 2.0, h - 2.0) for a in np.arange(-h, h - 0.1, step)]
    for (x0, z0), (x1, z1) in lines:
        k = len(P)
        P += [(x0, 0, z0), (x1, 0, z1), (x1, MAIZE_HIGH, z1), (x0, MAIZE_HIGH, z0)]
        N += [(0, 1, 0)] * 4
        UV += [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]
        T += [(k, k + 2, k + 1), (k, k + 3, k + 2)]
    n = len(P)
    return surface(P, T, N, UV, np.tile([100.0, 0.3], (n, 1)), np.tile([235, 128, 60, 255], (n, 1)).astype(np.uint8))


def maize_rows(size=4.0):
    """The same patch from afar: every second row is a picture, two cross rows close the view
    along the rows, a lid of leaves at half their height hides the ground from above."""
    P, N, UV, T = [], [], [], []
    u0, u1, v0, v1 = 0.002, 2 / COLS - 0.002, 14 / ROWS + 0.0005, 15 / ROWS - 0.0005
    h = size / 2

    def quad(points, normal, top, bottom):
        k = len(P)
        P.extend(points)
        N.extend([normal] * 4)
        UV.extend([(u0, bottom), (u1, bottom), (u1, top), (u0, top)])
        T.extend([(k, k + 2, k + 1), (k, k + 3, k + 2)])

    for z in (-1.2, 0.4, 1.99):
        quad([(-h, 0, z), (h, 0, z), (h, MAIZE_HIGH, z), (-h, MAIZE_HIGH, z)], (0, 0.8, 0.6), v0, v1)
    for x in (-1.0, 1.0):
        quad([(x, 0, h), (x, 0, -h), (x, MAIZE_HIGH, -h), (x, MAIZE_HIGH, h)], (0.6, 0.8, 0), v0, v1)
    y = MAIZE_HIGH * 0.45
    quad([(-h, y, h), (h, y, h), (h, y, -h), (-h, y, -h)], (0, 1, 0), v0 + 0.2 / ROWS, v0 + 0.62 / ROWS)
    n = len(P)
    return surface(P, T, N, UV, np.tile([100.0, 0.3], (n, 1)), np.tile([235, 128, 60, 255], (n, 1)).astype(np.uint8))


def bake_grass():
    """Densities for the richest setting; GrassField leaves out the last ranks on others."""
    out = {
        "near": [grass_patch(2.0, 190, 2, 0.0080, 1, 9)],
        "middle": [grass_patch(4.0, 56, 1, 0.0150, 2, 7)],
        "far": [grass_patch(8.0, 17.0, 1, 0.040, 3, 4)],
        "maize:0": [maize_patch(1, 1.0, 1.35)],
        "maize:1": [maize_patch(2, 0.62, 2.0)],
        "maize:2": [maize_rows()],
        "maize:3": [maize_far()],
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


def stretch_of_wood(alb, nrm, kinds, sizes, seed):
    """A 48 m wide edge of a wood, three trees deep, put together from the single pictures."""
    rng = np.random.default_rng(seed)
    w, h = 2 * CELL, CELL
    px = w / WOOD_SIZE[0]
    col, nor, cover = np.zeros((h, w, 3), np.float32), np.zeros((h, w, 4), np.float32), np.zeros((h, w), np.float32)
    # Undergrowth and shade that close the lower part.
    y = np.arange(h)[:, None] / px
    low = np.clip((np.arange(h)[:, None] - (h - 6.5 * px)) / (1.5 * px), 0, 1) * np.ones((1, w))
    fade = np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / (2.0 * px), 0, 1)[None]
    cover[:] = low * fade
    col[:] = (0.016, 0.018, 0.008)
    nor[:] = (0.5, 0.75, 0.75, 0.0)
    from PIL import Image as I
    # As many trees in a row as it takes to close it.
    full = 44.0 / np.mean([sizes[FAR_KINDS.index(k)][0] for k in kinds])
    for row, (light, share) in enumerate(((0.42, 1.35), (0.66, 1.30), (1.0, 1.10))):
        count = int(np.clip(full * share, 5, 11))
        for x in np.sort(rng.uniform(4.0, 44.0, count)) if row else np.linspace(4.5, 43.5, count) + rng.normal(0, 0.8, count):
            k = FAR_KINDS.index(kinds[rng.integers(0, len(kinds))])
            grow = rng.uniform(0.78, 1.08)
            tw, th = sizes[k][0] * grow * px, sizes[k][1] * grow * px
            r, q = k // 2, (k % 2) * VIEWS + rng.integers(0, VIEWS)
            at = (slice(r * CELL, r * CELL + CELL), slice(q * CELL, q * CELL + CELL))
            size = (max(int(tw), 4), max(int(th), 4))
            get = lambda a: np.asarray(I.fromarray(a.astype(np.float32)).resize(size, I.BOX if size[0] < CELL else I.BILINEAR))
            a = get(alb[at][..., 3])
            left, top = int(x * px - size[0] / 2), h - size[1] + int(rng.uniform(0, 0.4) * px)
            x0, x1, y0 = max(left, 0), min(left + size[0], w), max(top, 0)
            y1 = min(top + size[1], h)
            cut = (slice(y0 - top, y1 - top), slice(x0 - left, x1 - left))
            put = (slice(y0, y1), slice(x0, x1))
            m = a[cut][..., None]
            tone = light * rng.uniform(0.85, 1.12)
            src = np.dstack([get(alb[at][..., c]) for c in range(3)])[cut]
            linear = np.where(src <= 0.04045, src / 12.92, ((src + 0.055) / 1.055) ** 2.4) * tone
            col[put] = col[put] * (1 - m) + linear * m
            nor[put] = nor[put] * (1 - m) + np.dstack([get(nrm[at][..., c]) for c in range(4)])[cut] * m
            cover[put] = np.maximum(cover[put], a[cut])
    return col, nor, cover


def repeated(level, length, lift=1):
    """Three pieces in a line, so that the middle one tiles."""
    out = []
    for k in range(9):
        a = level[k]
        parts = []
        for s in (-1, 0, 1):
            b = a.copy()
            if k == 0:
                b[:, 0] += s * length - length / 2
            parts.append(b)
        out.append(np.concatenate(parts))
    n = len(level[0])
    return out + [np.concatenate([level[9] + n * i for i in range(3)])]


def bake_impostors():
    alb = np.zeros((ROWS * CELL, COLS * CELL, 4), np.float32)
    nrm = np.zeros((ROWS * CELL, COLS * CELL, 4), np.float32)
    nrm[:] = (0.5, 0.5, 1.0, 0.0)
    sizes = []
    lin = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)

    def store(at, c, n, a, th, border=True):
        a = a.copy()
        if border:
            a[:1] = a[:, :1] = a[:, -1:] = 0
        col = dilate(np.dstack([c, n, th]), a)
        nn = col[..., 3:6]
        nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-6
        alb[at] = np.dstack([lin(np.clip(col[..., :3], 0, 1)), a])
        nrm[at] = np.dstack([nn * 0.5 + 0.5, np.clip(col[..., 6], 0, 1)])
    for k, name in enumerate(FAR_KINDS):
        p = trees.TREES[name]()[0]
        # The same model that stands there up close, so that nothing changes on the way.
        level = p.level(1)
        w, h = p.spread() * 2.0 * 1.04, p.height() * 1.02
        sizes.append([float(w), float(h)])
        for v in range(VIEWS):
            c, n, a, th = draw(level, v * np.pi / 2, w, h, CELL, CELL, 5)
            r, q = k // 2, (k % 2) * VIEWS + v
            store((slice(r * CELL, r * CELL + CELL), slice(q * CELL, q * CELL + CELL)), c, n, a, th)
        log("impostor", name, "%.1f x %.1f" % (w, h), "cover %.2f" % a.mean())
    for g, kinds in enumerate(WOODS):
        c, n, a = stretch_of_wood(alb, nrm, kinds, sizes, 40 + g)
        r, q = 11 + g // 4, g % 4 * 2
        at = (slice(r * CELL, r * CELL + CELL), slice(q * CELL, q * CELL + 2 * CELL))
        a[:1] = a[:, :1] = a[:, -1:] = 0
        alb[at] = np.dstack([lin(np.clip(dilate(c, a), 0, 1)), a])
        nrm[at] = n
    for g, name in enumerate(HEDGES):
        p = plants.PLANTS[name]()[0]
        length, half, high = HEDGES[name]
        c, n, a, th = draw(repeated(p.level(0), length), 0.0, length, high * 1.06, 2 * CELL, CELL, 4)
        at = (slice(13 * CELL, 14 * CELL), slice(g * 2 * CELL, (g * 2 + 2) * CELL))
        store(at, c, n, a, th, False)
        log("hedge", name, "cover %.2f" % a.mean())
    level = plants.maize().level(0)
    rng = np.random.default_rng(9)
    rows = []
    for k in range(40):
        turn, grow = rng.uniform(0, 6.283), rng.uniform(0.84, 1.1)
        q = [v.copy() for v in level]
        cs, sn = np.cos(turn), np.sin(turn)
        for v in (0, 1):
            x, z = q[v][:, 0].copy(), q[v][:, 2].copy()
            q[v][:, 0], q[v][:, 2] = x * cs + z * sn, -x * sn + z * cs
        q[0] = q[0] * grow
        q[0][:, 0] += (k + 0.5) * 4.0 / 20 if k < 20 else (k - 19.75) * 4.0 / 20
        if k >= 20:  # The next row, in the shade of the first.
            q[0][:, 2] -= 0.8
            q[5] = q[5] * 0.6
        rows.append(q)
    n = len(level[0])
    row = [np.concatenate([q[k] for q in rows]) for k in range(9)] + [np.concatenate([level[9] + n * i for i in range(40)])]
    c, n_, a, th = draw(repeated(row, 4.0), 0.0, 4.0, MAIZE_HIGH, 2 * CELL, CELL, 4)
    store((slice(14 * CELL, 15 * CELL), slice(0, 2 * CELL)), c, n_, a, th, False)
    log("maize cover %.2f" % a.mean())
    for name, a in (("tree_far_albedo", alb), ("tree_far_normal", nrm)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(ROOT, "textures/world", name + ".webp"), quality=90, method=5, exact=True, alpha_quality=92)
    back = np.array([0.42, 0.47, 0.52], np.float32)
    Image.fromarray(((alb[..., :3] * alb[..., 3:] + back * (1 - alb[..., 3:])) * 255).astype(np.uint8)).save(cache_path("impostors_view.png"))
    json.dump(dict(kinds=FAR_KINDS, sizes=sizes, cell=CELL), open(cache_path("impostors.json"), "w"))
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
