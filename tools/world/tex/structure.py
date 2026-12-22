"""Building materials: brick, stone, tiles, timber, metal, paving. Each layer is built as
a height field with real joints, bevels and wear, then shaded into albedo + height and
roughness + normal + occlusion, laid out like the ground layers.

  python tools/world/tex/structure.py [layer ...]
  python tools/world/tex/structure.py --pack | --sheet"""
import os
import sys
import time

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from raster import *

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "_cache", "structure")
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SS, PX = 2048, 1024
# Order is the layer index in the game; metres covered by one tile.
LAYERS = [("brick_red", 1.8), ("brick_buff", 1.8), ("brick_dark", 1.8), ("rubble", 2.4), ("ashlar", 2.4), ("render", 2.4), ("clapboard", 1.8), ("planks", 2.0), ("tiles", 1.92), ("slate", 2.4), ("corrugated", 2.0),
          ("corrugated_rust", 2.0), ("concrete", 3.0), ("asphalt", 3.0), ("setts", 1.6), ("flags", 2.4), ("paint_wood", 1.0), ("paint_metal", 1.5), ("rust", 2.0), ("galvanised", 1.5), ("timber", 1.5),
          ("plaster", 2.4), ("floor", 2.0), ("ballast", 1.2), ("canvas", 1.0), ("ivy", 1.6), ("straw", 1.5), ("coal", 2.0), ("felt", 2.0), ("slabs", 3.0), ("leaf_mat", 1.5), ("gravel_grey", 1.5)]
SIZE = dict(LAYERS)
Y, XX = np.mgrid[0:SS, 0:SS].astype(np.float32)


def S(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t)
    if np.ndim(b) == 1 or np.ndim(a) == 1 or (np.ndim(a) == 3 and t.ndim == 2):
        t = t[..., None]
    return a * (1 - t) + b * t


def C(h):
    return srgb(h).astype(np.float32)


def noise(cells, octaves=4, gain=0.5, seed=1):
    return tile_noise(SS, cells, octaves, gain, seed)


def grain(cells, squeeze, seed, vertical=True, octaves=4):
    """Noise stretched `squeeze` times along the fibre, still tileable."""
    n = noise(cells, octaves, 0.55, seed)
    r, c = np.arange(SS), np.arange(SS)
    return n[r][:, (c * squeeze) % SS] if vertical else n[(r * squeeze) % SS][:, c]


def finish(name, albedo, height, rough, ao_radius=0.05, ao_mix=0.55, gain=1.0):
    m = SIZE[name]
    px = SS / m
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * px / 2
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * px / 2
    n = np.dstack([-gx * gain, -gy * gain, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    ao = height_ao(height.astype(np.float32), px, ao_radius, 8, 6)
    a = albedo * (1 - ao_mix + ao_mix * ao[..., None])
    a, n, ao, rough, h = down(a.astype(np.float32)), down(n.astype(np.float32)), down(ao), down(np.broadcast_to(rough, height.shape).astype(np.float32)), down(height.astype(np.float32))
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    lo, hi = np.percentile(h, 0.5), np.percentile(h, 99.5)
    h = np.clip((h - lo) / max(hi - lo, 1e-6), 0, 1)
    os.makedirs(OUT, exist_ok=True)
    A = np.dstack([to_srgb(np.clip(a, 0, 1)), h])
    B = np.dstack([rough, n[..., 1] * 0.5 + 0.5, ao, n[..., 0] * 0.5 + 0.5])
    for q, s in ((A, "a"), (B, "n")):
        Image.fromarray((np.clip(q, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, f"{name}_{s}.png"))
    print(f"{name}: mean {(to_srgb(a.mean((0, 1))) * 255).astype(int)} height {hi - lo:.4f}")


def courses(m, rows, cuts, warp=0.0, seed=1, row_h=None):
    """Blocks in rows. cuts[i]: joint positions (0..1) of row i. Returns block id, distance
    to the nearest joint in metres, and the position inside the block (0..1, 0..1)."""
    x, y = XX / SS, Y / SS
    if warp:
        x = (x + warp / m * noise(9, 3, 0.5, seed)) % 1.0
        y = (y + warp / m * noise(9, 3, 0.5, seed + 1)) % 1.0
    edges = np.concatenate([[0], np.cumsum(row_h)]) if row_h is not None else np.linspace(0, 1, rows + 1)
    edges = edges / edges[-1]
    r = np.clip(np.searchsorted(edges, y.ravel(), "right") - 1, 0, rows - 1).reshape(y.shape)
    v = (y - edges[r]) / (edges[r + 1] - edges[r])
    dy = np.minimum(y - edges[r], edges[r + 1] - y) * m
    ident, dx, u = np.zeros((SS, SS), np.int32), np.zeros((SS, SS), np.float32), np.zeros((SS, SS), np.float32)
    base = 0
    for i in range(rows):
        k = r == i
        q = np.sort(np.asarray(cuts[i]) % 1.0)
        xs = x[k]
        j = np.searchsorted(q, xs, "right") - 1
        lo = np.where(j < 0, q[-1] - 1, q[np.maximum(j, 0)])
        hi = np.where(j + 1 >= len(q), q[0] + 1, q[np.minimum(j + 1, len(q) - 1)])
        dx[k] = np.minimum(xs - lo, hi - xs) * m
        u[k] = (xs - lo) / (hi - lo)
        ident[k] = base + np.where(j < 0, len(q) - 1, j)
        base += len(q)
    return ident, np.minimum(dx, dy), u, v, dx, dy, base


def brick(name, tones, weights, mortar, dirt, seed):
    m = SIZE[name]
    rng = np.random.default_rng(seed)
    cuts = []
    for i in range(24):
        n = 16 if i % 6 == 5 else 8
        cuts.append(np.arange(n) / n + (0.5 / n if i % 2 else 0) + rng.normal(0, 0.0012, n))
    ident, d, u, v, dx, dy, count = courses(m, 24, cuts, 0.0022, seed)
    n1, n2, n3 = noise(40, 5, 0.6, seed + 3), noise(7, 4, 0.5, seed + 4), noise(180, 3, 0.6, seed + 5)
    edge = d - 0.0048 - 0.0016 * n1
    face = S(0.0, 0.0045, edge)
    tilt = rng.normal(0, 0.0011, count)[ident]
    height = face * (0.0085 + tilt + 0.0006 * n3) + (1 - face) * 0.0010 * n3
    height -= S(0.55, 0.9, n1) * face * 0.003
    pal = np.array([C(t) for t in tones])
    pick = rng.choice(len(pal), count, p=weights)
    col = pal[pick] * rng.normal(1, 0.10, (count, 1)).clip(0.7, 1.3)
    a = col[ident] * (1 + 0.16 * n1 + 0.10 * n3)[..., None]
    burnt = rng.random(count) < 0.05
    a *= np.where(burnt[ident], 0.62, 1.0)[..., None]
    a = mix(C(mortar) * (1 + 0.18 * n3 + 0.15 * n2)[..., None], a, face)
    a *= (1 - dirt * S(-0.1, 0.9, n2))[..., None]
    bloom = S(0.35, 0.8, noise(5, 4, 0.5, seed + 9)) * 0.22
    a = mix(a, C("b8aea2"), bloom * face)
    finish(name, a, height, 0.90 - 0.06 * face + 0.05 * n3, 0.02, 0.5)


def brick_red():
    brick("brick_red", ["8e4a35", "9b553c", "7d3d2c", "a3614a", "6d3528"], [0.32, 0.26, 0.2, 0.12, 0.1], "a59a89", 0.22, 11)


def brick_buff():
    brick("brick_buff", ["b59a6e", "a98b5e", "c2a87e", "96794f", "b08a62"], [0.3, 0.25, 0.2, 0.15, 0.1], "a39a88", 0.25, 12)


def brick_dark():
    brick("brick_dark", ["5a3a30", "4b3029", "6a4538", "3b2a26", "5d4439"], [0.3, 0.25, 0.2, 0.15, 0.1], "6f675d", 0.42, 13)


def rubble():
    m, rng = SIZE["rubble"], np.random.default_rng(21)
    rows = rng.uniform(0.7, 1.35, 13)
    cuts = []
    for i in range(13):
        w = rng.uniform(0.6, 1.9, int(rng.integers(7, 11)))
        cuts.append(np.cumsum(w) / w.sum() + rng.random())
    ident, d, u, v, dx, dy, count = courses(m, 13, cuts, 0.030, 21, rows)
    n1, n2, n3 = noise(24, 5, 0.6, 23), noise(6, 4, 0.5, 24), noise(120, 4, 0.6, 25)
    edge = d - 0.007 - 0.007 * n1
    dome = S(0.0, 0.028, edge)
    out = rng.uniform(0.0, 0.020, count)[ident]
    height = dome * (0.022 + out) + 0.006 * n1 * dome + 0.0012 * n3
    pal = np.array([C(t) for t in ("8f8674", "a0967f", "7c7566", "b0a489", "6e6a60", "94806a")])
    a = pal[rng.choice(6, count, p=[0.24, 0.22, 0.18, 0.12, 0.12, 0.12])] * rng.normal(1, 0.10, (count, 1)).clip(0.75, 1.25)
    a = a[ident] * (1 + 0.28 * n1 + 0.16 * n3)[..., None]
    a = mix(C("958b7a") * (1 + 0.2 * n3)[..., None], a, S(0.0, 0.006, edge))
    lichen = S(0.42, 0.62, noise(17, 4, 0.6, 26)) * dome
    a = mix(a, C("a9a57c"), lichen * 0.45)
    a *= (1 - 0.25 * S(0.0, 0.8, n2))[..., None]
    finish("rubble", a, height, 0.90, 0.05, 0.6)


def ashlar():
    m, rng = SIZE["ashlar"], np.random.default_rng(31)
    cuts = [np.arange(4) / 4 + (0.125 if i % 2 else 0) + rng.uniform(-0.03, 0.03, 4) for i in range(8)]
    ident, d, u, v, dx, dy, count = courses(m, 8, cuts, 0.002, 31)
    n1, n2, n3 = noise(20, 5, 0.6, 33), noise(5, 4, 0.5, 34), noise(130, 4, 0.6, 35)
    face = S(0.003, 0.009, d + 0.002 * n1)
    height = face * (0.008 + rng.normal(0, 0.0012, count)[ident]) + 0.0009 * n1 + 0.0006 * n3
    pal = np.array([C(t) for t in ("b3a88f", "a89c82", "bfb59d", "9d9380")])
    a = pal[rng.integers(0, 4, count)] * rng.normal(1, 0.05, (count, 1))
    a = a[ident] * (1 + 0.16 * n1 + 0.10 * n3)[..., None]
    a = mix(C("8d8474"), a, face)
    a *= (1 - 0.30 * S(-0.1, 0.8, n2))[..., None]
    finish("ashlar", a, height, 0.86, 0.02, 0.5)


def render():
    n1, n2, n3 = noise(60, 5, 0.65, 41), noise(4, 5, 0.55, 42), noise(220, 3, 0.6, 43)
    height = 0.0016 * n1 + 0.0010 * n3
    crack = S(0.012, 0.0, np.abs(noise(3, 5, 0.55, 44))) * S(0.1, 0.5, noise(4, 3, 0.5, 45))
    height -= crack * 0.002
    a = np.ones((SS, SS, 3), np.float32) * C("d9d5cb") * (1 + 0.05 * n1 + 0.05 * n3)[..., None]
    a = mix(a, a * C("cfc6b0") * 1.35, S(0.0, 0.7, n2) * 0.6)
    a *= (1 - 0.35 * crack)[..., None]
    finish("render", a, height, 0.92, 0.008, 0.35)


def board_layer(name, count, vertical, gap, bevel, lap, tones, seed, wear=0.0, paint=None, joints=2, knots=True):
    """Timber boards: vertical planking or overlapping horizontal boards."""
    m, rng = SIZE[name], np.random.default_rng(seed)
    along, across = (Y, XX) if vertical else (XX, Y)
    q = across / SS * count
    i = np.floor(q).astype(int) % count
    f = q - np.floor(q)
    shift = rng.random(count)
    pos = (along / SS + shift[i]) % 1.0
    j = np.floor(pos * joints).astype(int)
    ident = i * joints + j
    end = np.minimum(pos * joints - j, 1 - (pos * joints - j)) * m / joints
    w = m / count
    side = np.minimum(f, 1 - f) * w
    g1 = grain(6, 1, seed + 1, vertical)
    fibre = grain(5, 16, seed + 2, vertical, 5)
    fine = grain(12, 24, seed + 3, vertical, 3)
    n2 = noise(6, 4, 0.5, seed + 4)
    face = S(gap, gap + bevel, side) * S(0.0008, 0.003, end)
    height = face * 0.010 + (f * lap if lap else 0) + 0.0011 * fibre * (1 + wear) + rng.normal(0, 0.0012, count * joints)[ident]
    split = S(0.62, 0.75, fibre) * S(0.0, 0.6, noise(8, 3, 0.5, seed + 6)) * wear
    height -= split * 0.004
    pal = np.array([C(t) for t in tones])
    a = pal[rng.integers(0, len(pal), count * joints)] * rng.normal(1, 0.10, (count * joints, 1)).clip(0.7, 1.3)
    a = a[ident] * (1 + 0.26 * fibre + 0.20 * fine + 0.12 * n2)[..., None]
    if knots:
        k = tile_worley(SS, 9, seed + 7)
        k = k[0]
        a *= (1 - 0.45 * S(0.10, 0.03, k))[..., None]
    if paint is not None:
        coat = 1 - S(0.42 - wear * 0.25, 0.60 - wear * 0.25, noise(11, 5, 0.6, seed + 8) * 0.6 + fibre * 0.35) * wear
        a = mix(a, C(paint) * (1 + 0.05 * fibre + 0.05 * n2)[..., None], coat)
        height += coat * 0.0005
    a *= (0.35 + 0.65 * face)[..., None]
    a *= (1 - split * 0.5)[..., None]
    return a, height, face, fibre


def clapboard():
    a, h, face, fibre = board_layer("clapboard", 12, False, 0.0004, 0.0016, 0.014, ("8a7a64", "7a6b58"), 51, 0.35, "dcd9d0", 2, False)
    f = Y / SS * 12 % 1.0
    a *= (0.78 + 0.22 * S(0.0, 0.10, f))[..., None]
    a *= (1 - 0.12 * S(0.86, 1.0, f))[..., None]
    finish("clapboard", a, h, 0.62 + 0.1 * fibre, 0.02, 0.5)


def planks():
    a, h, face, fibre = board_layer("planks", 12, True, 0.0022, 0.0025, 0.0, ("5b4a38", "4d4134", "67553f", "443b32", "6a5d4e"), 61, 0.9)
    finish("planks", a, h, 0.86 + 0.06 * fibre, 0.012, 0.6)


def timber():
    a, h, face, fibre = board_layer("timber", 6, True, 0.0008, 0.0014, 0.0, ("8c7a62", "7d6b55", "9a8a72", "6f614f"), 62, 0.8)
    finish("timber", a, h, 0.84 + 0.06 * fibre, 0.010, 0.5)


def floor():
    a, h, face, fibre = board_layer("floor", 14, False, 0.0012, 0.0014, 0.0, ("7d5d3f", "8b6a49", "6e5138", "94744f"), 63, 0.3)
    finish("floor", a, h, 0.60 + 0.1 * fibre, 0.008, 0.5)


def shingles(name, rows, per_row, thick, tones, weights, seed, chipped, moss, rough, round_=0.0):
    m, rng = SIZE[name], np.random.default_rng(seed)
    y, x = Y / SS * rows, XX / SS * per_row
    # Lower edges are a touch uneven.
    r = np.floor(y).astype(int)
    row_shift = np.where(r % 2, 0.5, 0.0)
    c = np.floor(x + row_shift).astype(int) % per_row
    ident = (r % rows) * per_row + c
    fx = (x + row_shift) % 1.0
    drop = rng.normal(0, 0.035, rows * per_row)[ident]
    fy = y - r + drop
    over = fy >= 1.0
    under = fy < 0.0
    w, hh = m / per_row, m / rows
    side = np.minimum(fx, 1 - fx) * w
    n1, n2, n3 = noise(40, 5, 0.6, seed + 1), noise(6, 4, 0.5, seed + 2), noise(160, 3, 0.6, seed + 3)
    # Each piece rises toward its lower edge and lies over the one below.
    t = np.clip(fy, 0, 1)
    height = t * thick + rng.normal(0, thick * 0.12, rows * per_row)[ident] * t
    height += round_ * np.sin(fx * np.pi) ** 0.6
    edge = S(0.0006, 0.0026, side + 0.0010 * n1)
    low = S(0.0, 0.004, (1 - fy) * hh + 0.0015 * n1)
    height = height * (0.55 + 0.45 * edge) * np.where(over, 0.1, 1.0) + 0.0008 * n1 * chipped
    pal = np.array([C(q) for q in tones])
    col = pal[rng.choice(len(pal), rows * per_row, p=weights)] * rng.normal(1, 0.09, (rows * per_row, 1)).clip(0.7, 1.3)
    a = col[ident] * (1 + 0.15 * n1 + 0.10 * n3)[..., None]
    shade = (0.45 + 0.55 * S(0.0, 0.10, t)) * (0.55 + 0.45 * edge) * (0.72 + 0.28 * low)
    a *= shade[..., None]
    a *= (1 - 0.22 * S(0, 0.8, n2))[..., None]
    g = S(0.36, 0.60, noise(13, 5, 0.6, seed + 5)) * moss
    a = mix(a, C("6c7048") * (1 + 0.3 * n3)[..., None], g)
    finish(name, a, height, rough + 0.12 * g, 0.03, 0.55)


def slate():
    shingles("slate", 12, 8, 0.0085, ("4c5058", "565a61", "43464e", "5f6066", "50505a", "62676a"), [0.25, 0.22, 0.18, 0.13, 0.12, 0.10], 71, 1.0, 0.35, 0.62)


def tiles():
    shingles("tiles", 16, 12, 0.013, ("a55f42", "99543a", "b06b4b", "8b4b35", "a8694e", "7b4534"), [0.24, 0.22, 0.18, 0.16, 0.12, 0.08], 72, 1.0, 0.45, 0.86, 0.0012)


def sheet_metal(name, rusty, seed):
    m = SIZE[name]
    n1, n2, n3 = noise(26, 5, 0.6, seed), noise(5, 4, 0.55, seed + 1), noise(190, 3, 0.6, seed + 2)
    wave = np.cos(XX / SS * 2 * np.pi * 26)
    height = 0.0075 * wave
    lap = (XX / SS * 3) % 1.0
    height += S(0.055, 0.045, lap) * 0.0022
    row = (Y / SS * 1) % 1.0
    height += S(0.965, 0.970, row) * 0.0016
    a = np.ones((SS, SS, 3), np.float32) * C("8f9496") * (1 + 0.06 * n1 + 0.05 * n3 + 0.06 * wave)[..., None]
    stain = grain(7, 1, seed + 3) * 0.5 + 0.5 * noise(9, 4, 0.6, seed + 4)
    streak = np.maximum(S(0.955, 0.985, row), S(0.0, 0.5, noise(8, 4, 0.55, seed + 5)) * 0.55)
    level = {False: 0.52, True: -0.08}[rusty]
    rust = S(level, level + 0.34, n2 * 0.5 + stain * 0.45 + (streak - 0.3) * 0.25 + 0.12 * n1)
    rc = mix(C("7a4526"), C("4e2c1c"), S(-0.4, 0.5, n1))
    rc = mix(rc, C("9b6034"), S(0.2, 0.7, noise(50, 4, 0.6, seed + 6)))
    a = mix(a, rc * (1 + 0.2 * n3)[..., None], rust)
    # Bolts with a small stain below each.
    bx, by = (XX / SS * 13) % 1.0 - 0.5, (Y / SS * 2 + 0.3) % 1.0 - 0.5
    d = np.hypot(bx * m / 13, by * m / 2)
    bolt = S(0.0075, 0.0060, d)
    height += bolt * 0.0045
    a = mix(a, C("6b6e6e"), bolt * 0.6)
    below = S(0.006, 0.0, np.abs(bx * m / 13)) * S(0.0, 0.01, by) * S(0.22, 0.0, by)
    a = mix(a, C("6b4028"), below * 0.45)
    a *= (0.80 + 0.20 * S(-1.0, 0.2, wave))[..., None]
    finish(name, a, height, 0.46 + 0.42 * rust + 0.06 * n1, 0.03, 0.45)


def corrugated():
    sheet_metal("corrugated", False, 81)


def corrugated_rust():
    sheet_metal("corrugated_rust", True, 85)


def concrete():
    n1, n2, n3 = noise(18, 6, 0.6, 91), noise(3, 5, 0.55, 92), noise(260, 3, 0.6, 93)
    w = tile_worley(SS, 110, 94)
    w = w[0]
    pores = S(0.10, 0.02, w) * (noise(9, 3, 0.5, 95) > 0.05)
    lift = (Y / SS * 3) % 1.0
    seam = S(0.0050, 0.0, np.minimum(lift, 1 - lift) * 1.0)
    height = 0.0012 * n1 + 0.0005 * n3 - pores * 0.003 - seam * 0.003
    a = np.ones((SS, SS, 3), np.float32) * C("9a968d") * (1 + 0.11 * n1 + 0.06 * n3)[..., None]
    drip = S(0.0, 0.55, grain(9, 1, 96) * 0.4 + noise(4, 4, 0.55, 97) * 0.8)
    a = mix(a, C("6f6b63"), drip * 0.55)
    a = mix(a, C("b2aea4"), S(0.1, 0.6, n2) * 0.35)
    a *= (1 - 0.45 * pores - 0.35 * seam)[..., None]
    finish("concrete", a, height, 0.88, 0.01, 0.4)


def asphalt():
    w = tile_worley(SS, 250, 101)
    w = w[0]
    n1, n2, n3 = noise(30, 5, 0.6, 102), noise(4, 5, 0.55, 103), noise(400, 2, 0.6, 104)
    stone = S(0.62, 0.22, w)
    rng = np.random.default_rng(105)
    height = stone * 0.0035 + 0.0010 * n1 + 0.0004 * n3
    tone = noise(200, 2, 0.5, 106)
    a = mix(C("2c2c2e") * np.ones((SS, SS, 1)), mix(C("5b5a59"), C("7c7770"), S(0.0, 0.6, tone)), stone * 0.72)
    a *= (1 + 0.14 * n1 + 0.10 * n2)[..., None]
    crack = S(0.010, 0.0, np.abs(noise(3, 6, 0.55, 107))) * S(0.12, 0.42, noise(3, 3, 0.5, 108))
    height -= crack * 0.004
    a *= (1 - 0.6 * crack)[..., None]
    finish("asphalt", a, height, 0.88 - 0.08 * stone, 0.008, 0.45)


def paving_blocks(name, rows, cuts, joint, dome, tones, seed, warp, rough, joint_col, tilt=0.002, rh=None, dirt=0.25):
    m, rng = SIZE[name], np.random.default_rng(seed)
    ident, d, u, v, dx, dy, count = courses(m, rows, cuts(rng), warp, seed, rh)
    n1, n2, n3 = noise(26, 5, 0.6, seed + 1), noise(5, 4, 0.5, seed + 2), noise(200, 3, 0.6, seed + 3)
    e = d - joint - 0.0012 * n1
    top = S(0.0, dome, e)
    a1, a2 = rng.normal(0, tilt, count)[ident], rng.normal(0, tilt, count)[ident]
    height = top * (dome * 0.55 + rng.normal(0, tilt, count)[ident] + a1 * (u - 0.5) + a2 * (v - 0.5)) + 0.0008 * n1 + 0.0005 * n3
    pal = np.array([C(t) for t in tones])
    a = pal[rng.integers(0, len(pal), count)] * rng.normal(1, 0.07, (count, 1)).clip(0.8, 1.2)
    a = a[ident] * (1 + 0.14 * n1 + 0.09 * n3)[..., None]
    a = mix(C(joint_col) * (1 + 0.25 * n3)[..., None], a, S(0.0, 0.003, e))
    a *= (1 - dirt * S(-0.1, 0.8, n2))[..., None]
    finish(name, a, height, rough, 0.02, 0.6)


def setts():
    paving_blocks("setts", 16, lambda r: [np.arange(9) / 9 + (0.055 if i % 2 else 0) + r.uniform(-0.011, 0.011, 9) for i in range(16)], 0.0045, 0.020, ("6c6864", "7a746d", "5c5a59", "857b70", "686a6e"), 111, 0.006, 0.72, "4a4438", 0.004)


def flags():
    paving_blocks("flags", 4, lambda r: [np.cumsum(r.permutation([0.25, 0.375, 0.375])) + 0.21 * i for i in range(4)], 0.005, 0.006, ("a39c8e", "978f81", "aea797", "8d877c"), 112, 0.003, 0.84, "5b5448", 0.0022)


def slabs():
    paving_blocks("slabs", 5, lambda r: [np.arange(5) / 5 for i in range(5)], 0.004, 0.004, ("a5a197", "9c988f", "b0aca2", "949088"), 113, 0.0012, 0.86, "5f594e", 0.0016)


def paint_wood():
    a, h, face, fibre = board_layer("paint_wood", 1, True, -1, 0.0001, 0.0, ("8a7a64",), 121, 0.30, "e2dfd7", 1, False)
    finish("paint_wood", a, h * 0.6, 0.50 + 0.10 * fibre, 0.006, 0.3)


def paint_metal():
    n1, n2, n3 = noise(20, 5, 0.6, 131), noise(5, 5, 0.6, 132), noise(300, 2, 0.6, 133)
    chip = S(0.50, 0.56, n1 * 0.55 + n2 * 0.6)
    a = np.ones((SS, SS, 3), np.float32) * C("dcdad4") * (1 + 0.03 * n3)[..., None]
    a = mix(a, a * C("cbbfa8") * 1.3, S(0.0, 0.6, noise(4, 4, 0.55, 134)) * 0.4)
    halo = S(0.40, 0.55, n1 * 0.55 + n2 * 0.6)
    a = mix(a, C("8a5a3a"), halo * 0.45)
    a = mix(a, mix(C("5c3421"), C("7d4b2b"), S(-0.3, 0.4, noise(60, 4, 0.6, 135))), chip)
    height = 0.0003 * n3 - chip * 0.0009 + 0.0004 * n1
    finish("paint_metal", a, height, 0.38 + 0.45 * chip + 0.10 * halo, 0.004, 0.3)


def rust():
    n1, n2, n3 = noise(16, 6, 0.62, 141), noise(4, 5, 0.55, 142), noise(180, 4, 0.6, 143)
    a = mix(C("5a3222"), C("8a5130"), S(-0.45, 0.45, n1))
    a = mix(a, C("a8693a"), S(0.15, 0.6, noise(34, 5, 0.6, 144)) * 0.8)
    a = mix(a, C("3a2620"), S(0.1, 0.6, n2) * 0.6) * (1 + 0.18 * n3)[..., None]
    height = 0.0016 * n1 + 0.0010 * n3
    finish("rust", a, height, 0.90 - 0.08 * S(0, 0.5, n2), 0.01, 0.4)


def galvanised():
    w = tile_worley(SS, 46, 151)
    k = ((w[2].astype(np.float64) * 0.6180339) % 1.0).astype(np.float32)
    n1, n2 = noise(14, 5, 0.6, 153), noise(4, 4, 0.5, 154)
    a = np.ones((SS, SS, 3), np.float32) * C("8d9294") * (0.90 + 0.16 * k + 0.08 * n1)[..., None]
    a = mix(a, C("6f706c"), S(0.0, 0.7, n2) * 0.5)
    finish("galvanised", a, 0.0004 * n1, 0.42 + 0.16 * k + 0.12 * S(0, 0.7, n2), 0.004, 0.2)


def plaster():
    n1, n2, n3 = noise(9, 6, 0.6, 161), noise(3, 5, 0.55, 162), noise(200, 3, 0.6, 163)
    lost = S(0.33, 0.37, n2 * 0.75 + n1 * 0.3)
    a = np.ones((SS, SS, 3), np.float32) * C("b9b09c") * (1 + 0.10 * n1 + 0.05 * n3)[..., None]
    a = mix(a, C("8c8470"), S(0.0, 0.5, noise(4, 5, 0.6, 164)) * 0.5)
    lath = 0.5 + 0.5 * np.sign(np.sin(Y / SS * 2 * np.pi * 48))
    a = mix(a, mix(C("4a3c2c"), C("7a6448"), lath), lost)
    height = 0.0010 * n1 - lost * (0.010 - 0.004 * lath)
    finish("plaster", a, height, 0.93, 0.02, 0.5)


def pebbles(name, cells, tones, amp, seed, rough):
    m, rng = SIZE[name], np.random.default_rng(seed)
    w = tile_worley(SS, cells, seed)
    d, ident = w[0], w[2]
    k = np.abs((ident.astype(np.float64) * 0.6180339) % 1.0).astype(np.float32)
    n1, n3 = noise(cells // 2, 4, 0.6, seed + 2), noise(200, 3, 0.6, seed + 3)
    top = np.sqrt(np.clip(1 - (d * 1.35) ** 2, 0, 1))
    height = top * amp * (0.5 + 0.7 * k) + n1 * amp * 0.12
    pal = np.array([C(t) for t in tones])
    a = pal[(k * len(pal)).astype(int) % len(pal)] * (0.82 + 0.36 * ((k * 17.3) % 1.0))[..., None]
    a = a * (1 + 0.16 * n1 + 0.12 * n3)[..., None] * (0.35 + 0.65 * S(0.0, 0.6, top))[..., None]
    finish(name, a, height, rough, 0.04, 0.7)


def ballast():
    pebbles("ballast", 24, ("7d766c", "6b655e", "8d857a", "5f5a55", "77695a"), 0.030, 171, 0.90)


def gravel_grey():
    pebbles("gravel_grey", 46, ("8f8a80", "7b766d", "a09a8d", "6c6862", "877a68"), 0.016, 172, 0.90)


def coal():
    pebbles("coal", 22, ("25262a", "1c1d20", "2f3034", "222227"), 0.055, 173, 0.45)


def canvas():
    n1, n2 = noise(6, 5, 0.55, 181), noise(3, 4, 0.5, 182)
    weave = np.sin(XX / SS * 2 * np.pi * 180) * np.sin(Y / SS * 2 * np.pi * 180)
    fold = grain(5, 1, 183)
    a = np.ones((SS, SS, 3), np.float32) * C("cfcabb") * (1 + 0.05 * weave + 0.10 * n1)[..., None]
    a = mix(a, C("8f8a78"), S(0.1, 0.7, n2) * 0.45)
    finish("canvas", a, 0.0003 * weave + 0.006 * fold, 0.90, 0.01, 0.3)


def leaf_layer(name, kind, tones, count, size, seed, lift):
    m, rng = SIZE[name], np.random.default_rng(seed)
    gb = GBuffer(SS, m)
    gb.base(0.004 * tile_noise(SS, 8, 4, 0.5, seed))
    base = rng.random((count, 2)) * m
    z = np.sort(rng.uniform(0.0, lift, count))
    mesh = leaves(kind, base, z, rng.uniform(0, 6.283, count) if name != "ivy" else rng.normal(1.57, 0.5, count), rng.uniform(size * 0.7, size * 1.25, count), rng.normal(0, 0.35, count), rng.normal(0.1, 0.35, count), rng.normal(0.1, 0.25, count), first_id=1)
    gb.draw(mesh)
    pal = np.array([C(t) for t in tones])
    col = pal[rng.integers(0, len(pal), count + 1)] * rng.normal(1, 0.14, (count + 1, 1)).clip(0.6, 1.5)
    ident = np.clip(gb.id, 0, count)
    a = np.where((gb.id > 0)[..., None], col[ident], C("2c2418"))
    vein = np.abs(gb.v if hasattr(gb, "v") else 0.0)
    a = a * (0.55 + 0.45 * S(0.0, lift * 0.8, gb.z))[..., None]
    finish(name, a, gb.z, 0.62 if name == "ivy" else 0.85, 0.05, 0.75)


def ivy():
    leaf_layer("ivy", "ivy", ("34451f", "3e5226", "2b3a1a", "4c5a2a", "5a4a24"), 5200, 0.062, 191, 0.05)


def leaf_mat():
    leaf_layer("leaf_mat", "beech", ("8a5a2a", "a06c30", "6d4522", "b1853f", "7d6a34", "5a3c22"), 4200, 0.052, 192, 0.03)


def straw():
    m, rng = SIZE["straw"], np.random.default_rng(201)
    gb = GBuffer(SS, m)
    gb.base(0.006 * tile_noise(SS, 6, 4, 0.5, 201))
    n = 15000
    base = rng.random((n, 2)) * m
    z = np.sort(rng.uniform(0.0, 0.035, n))
    gb.draw(blades(base, z, rng.normal(0, 0.8, n) + np.pi * (rng.random(n) < 0.5), rng.uniform(0.10, 0.28, n), rng.uniform(0.0022, 0.0042, n), rng.uniform(-0.02, 0.10, n), segs=3, first_id=1))
    pal = np.array([C(t) for t in ("c2a563", "b3934f", "d0b678", "9c7f43", "a88a50")])
    col = pal[rng.integers(0, 5, n + 1)] * rng.normal(1, 0.12, (n + 1, 1)).clip(0.6, 1.4)
    a = np.where((gb.id > 0)[..., None], col[np.clip(gb.id, 0, n)], C("4d3c20")) * (0.40 + 0.60 * S(0.0, 0.035, gb.z))[..., None]
    finish("straw", a, gb.z, 0.88, 0.03, 0.7)


def felt():
    n1, n2, n3 = noise(20, 5, 0.6, 211), noise(4, 4, 0.5, 212), noise(420, 2, 0.6, 213)
    seam = (Y / SS * 2) % 1.0
    height = 0.0006 * n3 + 0.001 * n1 + S(0.93, 0.94, seam) * 0.004
    a = np.ones((SS, SS, 3), np.float32) * C("4a4a4c") * (1 + 0.18 * n3 + 0.14 * n1)[..., None]
    a = mix(a, C("66675a"), S(0.1, 0.7, n2) * 0.4)
    finish("felt", a, height, 0.93, 0.01, 0.4)


def pack():
    for suffix in "an":
        atlas = Image.new("RGBA", (PX * 4, PX * 8))
        for i, (name, _) in enumerate(LAYERS):
            atlas.paste(Image.open(os.path.join(OUT, f"{name}_{suffix}.png")), (i % 4 * PX, i // 4 * PX))
        p = os.path.join(ROOT, "textures/world", {"a": "structure_albedo.webp", "n": "structure_normal.webp"}[suffix])
        atlas.save(p, quality=84 if suffix == "a" else 82, alpha_quality=70 if suffix == "a" else 55, method=4, exact=True)
        print(os.path.basename(p), round(os.path.getsize(p) / 1e6, 1), "MB")


def sheet(path):
    w = Image.new("RGB", (8 * 250, 4 * 250))
    for i, (name, _) in enumerate(LAYERS):
        f = os.path.join(OUT, name + "_a.png")
        if os.path.exists(f):
            w.paste(Image.open(f).convert("RGB").resize((246, 246), Image.LANCZOS), (i % 8 * 250, i // 8 * 250))
    w.save(path, quality=90)


if __name__ == "__main__":
    if "--pack" in sys.argv:
        pack()
    elif "--sheet" in sys.argv:
        sheet(sys.argv[-1])
    else:
        for name in sys.argv[1:] or [n for n, _ in LAYERS]:
            t0 = time.time()
            globals()[name]()
            print("   ", round(time.time() - t0, 1), "s", flush=True)
