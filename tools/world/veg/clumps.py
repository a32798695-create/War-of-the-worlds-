"""Second half of the leaf atlas: for every spray a clump of many of them, seen from outside
the crown. Coarser trees use clumps, so their leaves keep about the right size. Those of the
trees are modelled leaf by leaf (masses.py), the others are heaps of two dozen sprays.

Reads the sprays from _cache/foliage_base.npz (leaves.py) and writes the final atlas:
2048 x 4096, cells 0-15 sprays, 16-31 clumps in the same order. Nobody needs a clump of fern or
of bare twigs: there stand the walls of leaves that hedges are made of (WALLS). They close up at
all four edges and have no holes.

  clumps.py [walls]     with "walls" everything else stays as it was painted last"""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import masses  # noqa: E402
from common import ROOT, cache_path, log  # noqa: E402

PX = 512
CELLS = ["oak", "beech", "maple", "birch", "ash", "lime", "willow", "pine", "spruce", "larch", "hawthorn", "box", "fern", "bramble", "bare", "gorse"]
# Sprays per clump, their length relative to the clump, how much they hang.
SHAPE = {"birch": (19, 0.40, 0.55), "willow": (22, 0.44, 0.9), "pine": (20, 0.38, -0.3), "spruce": (22, 0.42, 0.1), "larch": (24, 0.42, 0.1), "bare": (16, 0.50, 0.0), "ash": (34, 0.27, 0.1), "maple": (28, 0.29, 0.1), "hawthorn": (38, 0.25, 0.0), "box": (34, 0.28, 0.0),
         "oak": (18, 0.38, 0.1), "beech": (18, 0.38, 0.1), "lime": (28, 0.29, 0.1)}

# Cell of the wall -> the clumps it is heaped up of: (kind, how many, size relative to the cell).
WALLS = {28: [("box", 110, 0.66)], 30: [("hawthorn", 100, 0.70), ("bramble", 12, 0.60)]}

lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
srgb = lambda c: np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)


def clump(name, alb, nrm, seed):
    """One cell at twice the size. Returns colour (linear), normal xyz, cover, through, rough."""
    rng = np.random.default_rng(seed)
    n, length, hang = SHAPE.get(name, (21, 0.40, 0.1))
    S = PX * 2
    a = alb[..., 3]
    src = np.dstack([lin(alb[..., :3]) * a[..., None], (nrm[..., 0] * 2 - 1) * a, (nrm[..., 1] * 2 - 1) * a, nrm[..., 2] * a, nrm[..., 3] * a, a])
    col, nn = np.zeros((S, S, 3), np.float32), np.zeros((S, S, 2), np.float32)
    rest, cov = np.zeros((S, S, 2), np.float32), np.zeros((S, S), np.float32)
    k1, k2 = rng.uniform(0, 6.28, 2)
    # From the back (outer ring, shaded) to the front (middle, lit).
    for i in range(n):
        t = i / (n - 1)
        # Ragged arms of sprays that point outward, then a loose heap in the middle. Gaps
        # stay open: a crown is a heap of small bunches, not of plates.
        ring = i < n * 0.66
        th = 2 * np.pi * (i * 0.381966 + rng.uniform(-0.09, 0.09)) if ring else rng.uniform(0, 2 * np.pi)
        arm = 0.74 + 0.26 * np.sin(3 * th + k1) * np.sin(2 * th + k2)
        limit = 0.50 * arm * (rng.uniform(0.70, 1.0) if ring else rng.uniform(0.25, 0.60))
        l = length * rng.uniform(0.62, 1.05) * (0.95 if ring else 0.80)
        # Direction of the spray: outward, bent up or down; y points down in the image.
        d = np.array([np.cos(th), np.sin(th) + hang * 0.6]) + rng.normal(0, 0.22 if ring else 0.6, 2)
        d /= np.linalg.norm(d) + 1e-6
        tip = np.array([np.cos(th), np.sin(th)]) * limit
        c = np.array([0.5, 0.5]) + tip - d * l * 0.45
        side = np.array([-d[1], d[0]])
        if rng.random() < 0.5:
            side = -side
        r = l * 0.75 * S
        mid = (c + d * l * 0.0) * S
        lo = np.maximum(np.floor(mid - r).astype(int), 0)
        hi = np.minimum(np.ceil(mid + r).astype(int), S)
        if (hi <= lo).any():
            continue
        yy, xx = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
        px, py = (xx + 0.5) / S - c[0], (yy + 0.5) / S - c[1]
        along, across = (px * d[0] + py * d[1]) / l + 0.5, (px * side[0] + py * side[1]) / l
        u, v = (0.5 + across) * PX - 0.5, (1 - along) * PX - 0.5
        layer = np.stack([map_coordinates(src[..., q], [v, u], order=1, cval=0.0) for q in range(8)], -1)
        la = np.clip(layer[..., 7:8], 0, 1)
        w = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
        # The spray in front throws a soft shadow on those behind it.
        shadow = 1 - 0.80 * np.clip(gaussian_filter(np.roll(la[..., 0], (30, 9), (0, 1)), 17), 0, 1)[..., None]
        col[w] *= shadow
        # Light at the tips, dark toward the twig.
        tone = ((0.50 + 0.55 * t ** 0.8) * rng.uniform(0.70, 1.22) * np.clip(0.42 + 0.92 * along, 0.35, 1.3))[..., None]
        # Rotate the spray's normal with it; in the cell x is right and y is up (= along d).
        nx, ny = layer[..., 3], layer[..., 4]
        wx = nx * side[0] + ny * d[0]
        wy = nx * side[1] + ny * d[1]
        col[w] = col[w] * (1 - la) + layer[..., :3] * tone
        nn[w] = nn[w] * (1 - la) + np.stack([wx, -wy], -1)
        rest[w] = rest[w] * (1 - la) + layer[..., 5:7] * np.array([0.6 + 0.4 * t, 1.0])
        cov[w] = cov[w] * (1 - la[..., 0]) + la[..., 0]
    # The clump as a whole bulges toward the viewer.
    yy, xx = np.mgrid[0:S, 0:S]
    bulge = np.stack([(xx + 0.5) / S - 0.5, 0.5 - (yy + 0.5) / S], -1) * 1.1
    nn = nn * 0.75 + bulge * cov[..., None]
    half = lambda x: x.reshape(PX, 2, PX, 2, *x.shape[2:]).mean((1, 3))
    return half(col), half(nn), half(rest), half(cov)


def wall(plan, base, seed):
    """A hedge from the side, heaped up of the clumps that also stand out of it, the nearer the
    lighter."""
    rng = np.random.default_rng(seed)
    S = PX * 2
    col, nn, rough = np.zeros((S, S, 3), np.float32), np.zeros((S, S, 2), np.float32), np.full((S, S), 0.6, np.float32)
    order = [(name, length, deep) for name, count, length in plan for deep in (np.arange(count) + rng.random(count)) / count]
    order.sort(key=lambda q: q[2])
    src = {}
    for name, _, _ in plan:
        alb, nrm = base[name]
        a = alb[..., 3]
        src[name] = np.dstack([lin(alb[..., :3]) * a[..., None], (nrm[..., 0] * 2 - 1) * a, (nrm[..., 1] * 2 - 1) * a, nrm[..., 3] * a, a])
    # Evenly spread, so that no spot stays bare.
    spots = np.column_stack([(np.arange(len(order)) * 0.7548777 + 0.3) % 1, (np.arange(len(order)) * 0.5698403 + 0.6) % 1])
    for (name, length, deep), (x, y) in zip(order, spots):
        l = length * rng.uniform(0.8, 1.2)
        th = -np.pi / 2 + rng.normal(0, 0.8)
        d = np.array([np.cos(th), np.sin(th)])
        side = np.array([-d[1], d[0]]) * (1 if rng.random() < 0.5 else -1)
        r = int(l * 0.75 * S)
        cx, cy = int(x * S), int(y * S)
        yy, xx = np.mgrid[-r:r, -r:r]
        along, across = ((xx + 0.5) * d[0] + (yy + 0.5) * d[1]) / S / l + 0.5, ((xx + 0.5) * side[0] + (yy + 0.5) * side[1]) / S / l
        u, v = (0.5 + across) * PX - 0.5, (1 - along) * PX - 0.5
        layer = np.stack([map_coordinates(src[name][..., q], [v, u], order=1, cval=0.0) for q in range(7)], -1)
        la = np.clip(layer[..., 6:7], 0, 1)
        w = np.ix_((yy[:, 0] + cy) % S, (xx[0] + cx) % S)
        shadow = 1 - 0.55 * np.clip(gaussian_filter(np.roll(la[..., 0], (22, 7), (0, 1)), 12), 0, 1)[..., None]
        tone = (0.35 + 0.65 * deep) * rng.uniform(0.85, 1.12) * np.clip(0.60 + 0.55 * along, 0.6, 1.1)[..., None]
        nx, ny = layer[..., 3], layer[..., 4]
        col[w] = col[w] * shadow * (1 - la) + layer[..., :3] * tone
        nn[w] = nn[w] * (1 - la) + np.stack([nx * side[0] + ny * d[0], -(nx * side[1] + ny * d[1])], -1)
        rough[w] = rough[w] * (1 - la[..., 0]) + layer[..., 5]
    half = lambda x: x.reshape(PX, 2, PX, 2, *x.shape[2:]).mean((1, 3))
    log("wall", [q[0] for q in plan], "mean", np.round(col.mean((0, 1)), 3))
    # No light comes through: there is more hedge behind.
    return np.dstack([srgb(np.clip(half(col), 0, 1)), np.ones((PX, PX))]), np.dstack([np.clip(half(nn) * 0.85, -0.95, 0.95) * 0.5 + 0.5, np.zeros((PX, PX)), np.clip(half(rough), 0, 1)])


def dilate(col, alpha, rounds=9):
    acc = col.copy()
    out, ow = acc.copy(), alpha.copy()
    for k in range(rounds):
        s = 1.2 * 1.6 ** k
        bw = gaussian_filter(alpha, s)
        bc = np.stack([gaussian_filter(acc[..., c], s) for c in range(acc.shape[-1])], -1)
        f = np.where((ow < 0.02) & (bw > 1e-5), 1.0, 0.0)
        out += bc / np.maximum(bw, 1e-6)[..., None] * f[..., None] * 0.02
        ow += f * 0.02
    return out / np.maximum(ow, 1e-6)[..., None]


def cell(job):
    """Colour and cover, normal and the rest of one clump."""
    k, name, alb, nrm = job
    col, nn, rest, a = masses.paint(name, 70 + k) if name in masses.KINDS else clump(name, alb, nrm, 40 + k)
    m = dilate(np.dstack([col, nn, rest]), a)
    edge = np.ones((PX, PX), np.float32)
    edge[:3] = edge[-3:] = edge[:, :3] = edge[:, -3:] = 0
    log("clump", name, "cover %.2f" % a.mean())
    return np.dstack([srgb(np.clip(m[..., :3], 0, 1)), a * edge]), np.dstack([np.clip(m[..., 3:5], -0.95, 0.95) * 0.5 + 0.5, np.clip(m[..., 5:7], 0, 1)])


def main():
    f = np.load(cache_path("foliage_base.npz"))
    base_a, base_n = f["albedo"].astype(np.float32) / 255, f["normal"].astype(np.float32) / 255
    at = [(slice(k // 4 * PX, k // 4 * PX + PX), slice(k % 4 * PX, k % 4 * PX + PX)) for k in range(32)]
    if "walls" in sys.argv[1:]:
        f = np.load(cache_path("foliage.npz"))
        albedo, normal = f["albedo"].astype(np.float32) / 255, f["normal"].astype(np.float32) / 255
    else:
        albedo, normal = np.zeros((PX * 8, PX * 4, 4), np.float32), np.zeros((PX * 8, PX * 4, 4), np.float32)
        albedo[: PX * 4], normal[: PX * 4] = base_a, base_n
        with ProcessPoolExecutor(3) as pool:
            for k, (a, n) in enumerate(pool.map(cell, [(k, name, base_a[at[k]], base_n[at[k]]) for k, name in enumerate(CELLS)])):
                albedo[at[k + 16]], normal[at[k + 16]] = a, n
    base = {name: (albedo[at[k + 16]].copy(), normal[at[k + 16]].copy()) for k, name in enumerate(CELLS)}
    for k, plan in WALLS.items():
        albedo[at[k]], normal[at[k]] = wall(plan, base, 90 + k)
    for name, a in (("foliage_albedo", albedo), ("foliage_normal", normal)):
        img = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        img.save(os.path.join(ROOT, "textures/world", name + ".webp"), quality=86, method=5, exact=True, alpha_quality=88)
    np.savez_compressed(cache_path("foliage.npz"), albedo=(np.clip(albedo, 0, 1) * 255).astype(np.uint8), normal=(np.clip(normal, 0, 1) * 255).astype(np.uint8))
    back = np.full((PX * 4, PX * 4, 3), 0.42, np.float32)
    v = albedo[PX * 4:]
    Image.fromarray(((v[..., :3] * v[..., 3:] + back * (1 - v[..., 3:])) * 255).astype(np.uint8)).resize((1200, 1200), Image.LANCZOS).save(cache_path("clumps_view.png"))


if __name__ == "__main__":
    main()
