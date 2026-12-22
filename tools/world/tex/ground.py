"""Ground materials. Every layer is a wrapping tile of modelled geometry (blades,
leaves, needles, stones, clods, straw) rendered straight down.

  python tools/world/tex/ground.py [layer ...]   renders to _cache/ground/<layer>_{a,n}.png
  python tools/world/tex/ground.py --pack        writes the texture arrays

a: albedo rgb + height. n: roughness, normal y, occlusion, normal x (DXT5-friendly order)."""
import os
import sys
import time

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from raster import *

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "_cache", "ground")
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SS = 2048
PX = 1024
# Layer order is the terrain shader's layer index. Tile size in metres.
LAYERS = [("meadow", 2.6), ("dry_grass", 3.0), ("leaf_litter", 2.6), ("needles", 2.4), ("dirt", 2.8), ("mud", 3.0), ("gravel", 1.8), ("plough", 2.6),
          ("stubble", 2.6), ("rock_a", 5.0), ("rock_b", 5.0), ("sand", 2.6), ("moss", 2.0), ("scree", 3.6), ("wheat", 2.6), ("moor", 2.8)]
SIZE = dict(LAYERS)


def pal(rng, n, colors, weights=None, jitter=0.10):
    """n linear colours picked from a palette with brightness and hue jitter."""
    c = np.array([srgb(k) for k in colors])
    i = rng.choice(len(c), n, p=None if weights is None else np.asarray(weights) / np.sum(weights))
    out = c[i] * np.exp(rng.normal(0, jitter * 1.6, (n, 1))) * np.exp(rng.normal(0, jitter * 0.45, (n, 3)))
    return out.astype(np.float32)


def scatter(rng, n, s):
    return rng.random((n, 2)) * s


def clustered(rng, n, s, cells, power, seed):
    """Points whose density follows tileable noise."""
    k = (tile_noise(256, cells, 3, 0.5, seed) * 0.9 + 0.5).clip(0.02, 1) ** power
    p = rng.random((int(n * 4), 2))
    keep = k[(p[:, 1] * 256).astype(int) % 256, (p[:, 0] * 256).astype(int) % 256] > rng.random(len(p))
    return p[keep][:n] * s


def finish(name, gb, albedo, rough, height_range, ao_radius=0.05, ao_mix=0.42, normal_gain=1.0, ao_gain=1.0):
    z = gb.z
    ao = height_ao(z, SS / gb.size, ao_radius, 10, 7) ** ao_gain
    albedo = albedo * (1 - ao_mix + ao_mix * ao[..., None])
    n = gb.n.copy()
    n[..., :2] *= normal_gain
    a, n, ao, rough = down(albedo), down(n), down(ao), down(np.broadcast_to(rough, z.shape))
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
    h = down(z)
    lo, hi = height_range
    h = np.clip((h - lo) / (hi - lo), 0, 1)
    os.makedirs(OUT, exist_ok=True)
    A = np.dstack([to_srgb(a), h])
    # Image rows run along +z of the world, so normal y is +z.
    B = np.dstack([rough, n[..., 1] * 0.5 + 0.5, ao, n[..., 0] * 0.5 + 0.5])
    Image.fromarray((np.clip(A, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_a.png"))
    Image.fromarray((np.clip(B, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_n.png"))
    print(f"{name}: mean sRGB {(to_srgb(a.mean((0, 1))) * 255).astype(int)}, height {down(z).min():.3f}..{down(z).max():.3f}, ao {ao.mean():.2f}")


def soil(s, seed, amp=0.012, cells=5, color=("5a4632", "3f3024", "6d5840"), fine=1.0):
    """Crumbly earth: height, linear colour."""
    big = tile_noise(SS, cells, 6, 0.55, seed)
    f1, f2, ids = tile_worley(SS, int(s * 46), seed + 3)
    g1, g2, _ = tile_worley(SS, int(s * 120), seed + 4)
    crumb = np.clip(1 - f1 * 1.5, 0, 1) ** 0.6 * 0.004 + np.clip(1 - g1 * 1.5, 0, 1) ** 0.6 * 0.0016
    h = big * amp + crumb * fine + tile_noise(SS, 160, 3, 0.6, seed + 5) * 0.0007
    c = [srgb(k) for k in color]
    m = np.clip(tile_noise(SS, cells + 2, 5, 0.6, seed + 9) * 0.8 + 0.5, 0, 1)[..., None]
    col = c[1] * (1 - m) + c[0] * m
    r = ((ids.astype(np.int64) * 2654435761) % 4294967296 / 4294967296.0)[..., None]
    col = col * (0.8 + 0.4 * r) + (c[2] - col) * np.clip(tile_noise(SS, 60, 3, 0.6, seed + 11)[..., None] * 0.7, 0, 0.5)
    return h.astype(np.float32), col.astype(np.float32)


class Scene:
    """Collects instances with a colour each and shades them."""
    def __init__(self, name, seed):
        self.name, self.s = name, SIZE[name]
        self.rng = np.random.default_rng(seed)
        self.gb = GBuffer(SS, self.s)
        self.colors, self.kinds, self.rough = [], [], []
        self.count = 0

    def ground(self, h, col, rough=0.95):
        self.gb.base(h)
        self.base_h, self.base_c, self.base_r = h, col, rough

    def at(self, p):
        k = SS / self.s
        return self.gb.z[(p[:, 1] * k).astype(int) % SS, (p[:, 0] * k).astype(int) % SS]

    def under(self, p):
        k = SS / self.s
        return self.base_h[(p[:, 1] * k).astype(int) % SS, (p[:, 0] * k).astype(int) % SS]

    def add(self, mesh, colors, kind, rough=0.8):
        self.gb.draw(mesh)
        self.colors.append(colors)
        self.kinds.append(np.full(len(colors), kind))
        self.rough.append(np.broadcast_to(np.asarray(rough, np.float32), (len(colors),)))
        self.count += len(colors)

    def shade(self):
        """Per-pixel colour, roughness and kind (0 is the ground)."""
        c = np.concatenate(self.colors)
        k = np.concatenate(self.kinds)
        r = np.concatenate(self.rough)
        i = self.gb.id
        m = i >= 0
        col = self.base_c.copy()
        col[m] = c[i[m]]
        kind = np.zeros(i.shape, np.int8)
        kind[m] = k[i[m]]
        rough = np.broadcast_to(np.float32(self.base_r), i.shape).copy()
        rough[m] = r[i[m]]
        return col, rough, kind


def grass_fill(sc, n, colors, weights, length, width, lift, first_ramp=0.45, cells=6, power=0.6, seed=1, droop=0.6, segs=4):
    rng = sc.rng
    p = clustered(rng, n, sc.s, cells, power, seed)
    n = len(p)
    L = rng.uniform(*length, n) * np.exp(rng.normal(0, 0.18, n))
    m = blades(p, sc.under(p), rng.uniform(0, 6.283, n), L, rng.uniform(*width, n), rng.uniform(*lift, n), segs, sc.count, droop, rng.normal(0, 0.7, n))
    sc.add(m, pal(rng, n, colors, weights), 1, 0.72)


def blade_tone(col, gb, kind, which=1, lo=0.62, hi=1.16):
    """Darker at the root, lighter to the tip, a pale midrib."""
    m = kind == which
    t = gb.u
    rib = np.exp(-((gb.v - 0.5) / 0.09) ** 2) * 0.16
    col[m] *= (lo + (hi - lo) * t + rib)[m][:, None]


def meadow():
    sc = Scene("meadow", 11)
    sc.ground(*soil(sc.s, 21, 0.010))
    greens = ["55662c", "647734", "4a5a28", "7b8743", "8f8f4c", "a99c63"]
    grass_fill(sc, 40000, greens, [3, 3, 2, 2, 1, 0.7], (0.05, 0.12), (0.0030, 0.0056), (0.08, 0.40), seed=31, power=0.2)
    rng = sc.rng
    # Clover patches: three leaflets per plant.
    p = clustered(rng, 900, sc.s, 4, 3.0, 32)
    a0 = rng.uniform(0, 6.28, len(p))
    z = rng.uniform(0.03, 0.05, len(p))
    for k in range(3):
        a = a0 + k * 2.094
        q = p + np.column_stack([np.cos(a), np.sin(a)]) * 0.0062
        sc.add(leaves("birch", q, sc.under(p) + z, a, rng.uniform(0.012, 0.017, len(p)), rng.normal(0, 0.1, len(p)), rng.normal(0, 0.1, len(p)),
                      np.full(len(p), 0.1), sc.count, 14), pal(rng, len(p), ["4d6b30", "587a38", "456028"]), 2, 0.7)
    grass_fill(sc, 17000, greens, [3, 3, 1, 3, 1.2, 0.8], (0.06, 0.15), (0.0028, 0.0052), (0.20, 0.58), seed=33, power=0.5)
    q = scatter(rng, 7, sc.s)
    sc.add(leaves("beech", q, sc.at(q) + 0.004, rng.uniform(0, 6.28, 7), rng.uniform(0.045, 0.07, 7), rng.normal(0, 0.12, 7), rng.normal(0, 0.12, 7), rng.uniform(0.1, 0.4, 7), sc.count),
           pal(rng, 7, ["a3762f", "8a5a2a", "b89040"]), 3, 0.75)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind)
    finish(sc.name, sc.gb, col, rough, (-0.01, 0.11), 0.06, 0.5, 0.8)


def dry_grass():
    sc = Scene("dry_grass", 12)
    sc.ground(*soil(sc.s, 22, 0.012, color=("6a5439", "4d3b29", "7c674b")))
    straw = ["b7a06a", "a08a55", "c8b582", "8d7a4a", "7f8148", "667038"]
    grass_fill(sc, 19000, straw, [3, 3, 2, 2, 1.3, 0.9], (0.08, 0.20), (0.0020, 0.0040), (0.05, 0.30), seed=41, power=0.5, segs=5)
    grass_fill(sc, 9000, straw, [3, 2, 3, 1, 1.4, 1.2], (0.10, 0.26), (0.0020, 0.0042), (0.2, 0.55), seed=42, power=1.1, segs=5)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind, lo=0.7, hi=1.12)
    finish(sc.name, sc.gb, col, rough, (-0.01, 0.13), 0.06, 0.5, 0.8)


def leaf_shade(sc, col, kind, which):
    """Veins, blotches and rims on fallen leaves."""
    gb = sc.gb
    m = kind == which
    u, v = gb.u, gb.v
    mid = np.exp(-(v / 0.018) ** 2)
    side = np.exp(-(((np.abs(v) * 1.0 - u * 1.0) * 9 % 1.0) - 0.5) ** 2 / 0.012) * 0.5
    r = np.sqrt(u * u + v * v) * 2
    blot = np.clip(tile_noise(SS, 90, 3, 0.6, 77) * 1.3, -0.6, 0.6)
    f = (1 + 0.30 * mid + 0.10 * side) * (1.06 - 0.26 * r ** 3) * (1 + 0.32 * blot)
    col[m] *= f[m][:, None]


def leaf_litter():
    sc = Scene("leaf_litter", 13)
    h, c = soil(sc.s, 23, 0.016, color=("4a3626", "33251a", "5c4632"))
    sc.ground(h, c)
    rng = sc.rng
    old = ["6b4a2a", "5a3d24", "7c5a34", "4d3521", "8a6a42"]
    new = ["9c6f35", "a98444", "87502a", "80592f", "b09456", "74422a", "6f5d36"]
    for n, cols, z0, z1, curl in ((2600, old, 0.0, 0.012, 0.30), (2000, old + new, 0.006, 0.022, 0.45), (900, new, 0.014, 0.034, 0.7)):
        for kind, share, s0, s1 in (("beech", 0.42, 0.045, 0.08), ("oak", 0.26, 0.055, 0.10), ("birch", 0.16, 0.032, 0.05), ("maple", 0.16, 0.07, 0.115)):
            k = int(n * share)
            p = scatter(rng, k, sc.s)
            sc.add(leaves(kind, p, sc.under(p) + rng.uniform(z0, z1, k), rng.uniform(0, 6.283, k), rng.uniform(s0, s1, k), rng.normal(0, 0.16, k), rng.normal(0, 0.16, k),
                          rng.uniform(-0.2, curl, k), sc.count), pal(rng, k, cols, jitter=0.13), 2, rng.uniform(0.55, 0.85, k))
        t = scatter(rng, 26, sc.s)
        sc.add(twigs(t, sc.at(t) * 0.6 + 0.004, rng.uniform(0, 6.28, 26), rng.uniform(0.06, 0.32, 26), rng.uniform(0.0014, 0.0048, 26), rng, sc.count), pal(rng, 26, ["5a4a3a", "493a2c", "6d6152"]), 3, 0.85)
    grass_fill(sc, 260, ["647734", "7b8743", "8f8f4c"], None, (0.07, 0.15), (0.0026, 0.004), (0.3, 0.6), seed=51, power=3)
    col, rough, kind = sc.shade()
    leaf_shade(sc, col, kind, 2)
    blade_tone(col, sc.gb, kind)
    finish(sc.name, sc.gb, col, rough, (-0.01, 0.06), 0.05, 0.5, 0.9)


def needles():
    sc = Scene("needles", 14)
    h, c = soil(sc.s, 24, 0.016, color=("4c3626", "35261b", "5d4531"))
    sc.ground(h, c)
    rng = sc.rng
    cols = ["8a5a32", "744826", "9c6c3e", "5f3f26", "a5804e", "6b5a34"]
    for n, z1 in ((17000, 0.006), (13000, 0.013)):
        p = clustered(rng, n, sc.s, 7, 0.3, 61 + n)
        k = len(p)
        sc.add(blades(p, sc.under(p) + rng.uniform(0, z1, k), rng.uniform(0, 6.283, k), rng.uniform(0.022, 0.055, k), rng.uniform(0.0013, 0.0021, k), rng.uniform(0, 0.12, k), 2, sc.count,
                      0.3, rng.normal(0, 0.25, k), 0.35), pal(rng, k, cols, jitter=0.14), 1, 0.8)
    t = scatter(rng, 90, sc.s)
    sc.add(twigs(t, sc.under(t) + 0.008, rng.uniform(0, 6.28, 90), rng.uniform(0.05, 0.30, 90), rng.uniform(0.0014, 0.0042, 90), rng, sc.count), pal(rng, 90, ["63513f", "4a3b2e", "7a6c5a"]), 3, 0.85)
    # Cones: overlapping scales on a flattened ovoid.
    for q in scatter(rng, 9, sc.s):
        a, L = rng.uniform(0, 6.28), rng.uniform(0.05, 0.075)
        t = np.linspace(-0.5, 0.5, 11)
        pts, ang, sz, z = [], [], [], []
        for i, tt in enumerate(t):
            w = np.sqrt(max(1 - (tt * 2) ** 2, 0.05)) * 0.23
            for k in np.linspace(-1, 1, 5) + (0.2 if i % 2 else 0):
                pts.append([tt, k * w]); ang.append(k * 0.7); sz.append(0.30); z.append(w * np.sqrt(max(1 - min(k * k, 1), 0)))
        pts, ang, sz, z = np.array(pts) * L, np.array(ang), np.array(sz) * L, np.array(z) * L
        ca, sa = np.cos(a), np.sin(a)
        pts = pts @ np.array([[ca, sa], [-sa, ca]]) + q
        sc.add(leaves("birch", pts, sc.under(q[None])[0] + 0.006 + z, ang + a + np.pi, sz, np.full(len(sz), -0.5), np.zeros(len(sz)), np.full(len(sz), 0.2), sc.count, 12),
               pal(rng, len(sz), ["7a5636", "8d6844"], jitter=0.06), 4, 0.8)
    # Moss cushions between the needles.
    grass_fill(sc, 2600, ["5a6a2c", "6d7c36", "4b5b26"], None, (0.012, 0.03), (0.0016, 0.0026), (0.3, 0.7), seed=62, power=5, cells=4)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind, lo=0.85, hi=1.1)
    finish(sc.name, sc.gb, col, rough, (-0.012, 0.035), 0.035, 0.5, 0.9)


def stones_fill(sc, n, radius, flat, colors, level=2, rough=0.35, angular=0.5, sink=0.35, stack=0.0, weights=None, jitter=0.1, cluster=None):
    rng = sc.rng
    p = scatter(rng, n, sc.s) if cluster is None else clustered(rng, n, sc.s, cluster[0], cluster[1], cluster[2])
    n = len(p)
    r = np.exp(rng.uniform(np.log(radius[0]), np.log(radius[1]), n))
    r = np.sort(r)[::-1]
    sc.add(stones(p, sc.under(p) + rng.uniform(0, 1, n) * stack, r, rng.uniform(*flat, n), rng, level, rough, sc.count, angular, sink), pal(rng, n, colors, weights, jitter), 4, 0.86)


def speckle(sc, col, kind, which=4, seed=5, amount=0.35):
    """Mineral grain on stone."""
    m = kind == which
    g = tile_noise(SS, 220, 3, 0.7, seed) * amount + tile_noise(SS, 40, 3, 0.6, seed + 1) * amount * 0.7
    col[m] *= np.clip(1 + g[m], 0.4, 1.7)[:, None]


def dirt():
    sc = Scene("dirt", 15)
    h, c = soil(sc.s, 25, 0.012, color=("77603f", "5a452d", "8b7350"))
    sc.ground(h, c)
    stones_fill(sc, 1500, (0.003, 0.010), (0.4, 0.75), ["8a7d6a", "6f6353", "9a8f7c", "5f564a"], 1)
    stones_fill(sc, 170, (0.010, 0.030), (0.35, 0.65), ["8a7d6a", "75695a", "9a8f7c"], 3)
    grass_fill(sc, 900, ["647734", "8f8f4c", "b7a06a"], None, (0.03, 0.09), (0.002, 0.0036), (0.05, 0.4), seed=71, power=4)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind)
    blade_tone(col, sc.gb, kind)
    finish(sc.name, sc.gb, col, rough, (-0.015, 0.03), 0.04, 0.45)


def mud():
    sc = Scene("mud", 16)
    big = tile_noise(SS, 4, 5, 0.5, 81)
    lump = tile_noise(SS, 14, 4, 0.5, 82)
    f1, f2, ids = tile_worley(SS, 22, 83)
    crack = np.clip((f2 - f1) * 6, 0, 1)
    h = big * 0.022 + np.abs(lump) * -0.018 + crack * 0.0035 + tile_noise(SS, 90, 4, 0.6, 84) * 0.0025
    m = np.clip(big * 0.8 + 0.5, 0, 1)[..., None]
    c = srgb("4b3b2b") * m + srgb("35291e") * (1 - m)
    c = c * (0.86 + 0.14 * crack[..., None]) * (1 + 0.25 * tile_noise(SS, 50, 4, 0.6, 85)[..., None])
    sc.ground(h.astype(np.float32), c.astype(np.float32), 0.62)
    stones_fill(sc, 260, (0.003, 0.012), (0.4, 0.7), ["6f6353", "5f564a"], 1, sink=0.6)
    grass_fill(sc, 700, ["8f8f4c", "8d7a4a", "5a6a2c"], None, (0.04, 0.12), (0.002, 0.004), (0.0, 0.12), seed=86, power=3)
    q = scatter(sc.rng, 26, sc.s)
    sc.add(leaves("beech", q, sc.under(q) + 0.002, sc.rng.uniform(0, 6.28, 26), sc.rng.uniform(0.04, 0.07, 26), np.zeros(26), np.zeros(26), np.full(26, 0.08), sc.count),
           pal(sc.rng, 26, ["6b4a2a", "5a3d24", "7c5a34"]), 2, 0.6)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind)
    leaf_shade(sc, col, kind, 2)
    finish(sc.name, sc.gb, col, rough, (-0.035, 0.035), 0.07, 0.4)


def gravel():
    sc = Scene("gravel", 17)
    h, c = soil(sc.s, 27, 0.006, color=("7d7160", "645a4c", "948873"))
    sc.ground(h, c)
    cols = ["8f8a80", "a39c8d", "77736c", "6a6358", "b0a690", "8a7a66"]
    stones_fill(sc, 15000, (0.004, 0.009), (0.5, 0.8), cols, 1, stack=0.005)
    stones_fill(sc, 6000, (0.008, 0.015), (0.45, 0.75), cols, 2, stack=0.010)
    stones_fill(sc, 190, (0.015, 0.024), (0.4, 0.65), cols, 3, stack=0.008)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind)
    finish(sc.name, sc.gb, col, rough, (-0.006, 0.034), 0.025, 0.55)


def plough():
    sc = Scene("plough", 18)
    s = sc.s
    y = (np.arange(SS) + 0.5) / SS
    wob = tile_noise(SS, 5, 3, 0.5, 91) * 0.05
    w = (y[:, None] * 8 + wob) % 1.0
    ridge = np.where(w < 0.62, np.sin(np.clip(w / 0.62, 0, 1) * np.pi / 2) ** 1.2, np.cos(np.clip((w - 0.62) / 0.38, 0, 1) * np.pi / 2) ** 0.8)
    h, c = soil(s, 28, 0.012, 7, color=("5b4431", "423021", "71563d"), fine=1.4)
    h = h + ridge.astype(np.float32) * 0.075 - 0.035
    c = c * (0.78 + 0.36 * ridge[..., None])
    sc.ground(h.astype(np.float32), c.astype(np.float32))
    browns = ["5b4431", "4b3626", "6d523a", "7b6147"]
    stones_fill(sc, 3400, (0.006, 0.018), (0.55, 0.9), browns, 2, 0.8, 0.35, 0.25)
    stones_fill(sc, 420, (0.018, 0.045), (0.5, 0.8), browns, 3, 1.0, 0.4, 0.3)
    p = scatter(sc.rng, 420, s)
    k = len(p)
    sc.add(blades(p, sc.at(p) + 0.001, sc.rng.uniform(0, 6.28, k), sc.rng.uniform(0.04, 0.14, k), sc.rng.uniform(0.002, 0.004, k), sc.rng.uniform(0, 0.1, k), 3, sc.count), pal(sc.rng, k, ["b7a06a", "a08a55"]), 1)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind, amount=0.25)
    finish(sc.name, sc.gb, col, rough, (-0.045, 0.075), 0.09, 0.5)


def rows_points(rng, s, rows, per_row, spread):
    y = (np.repeat(np.arange(rows), per_row) + 0.5) / rows * s + rng.normal(0, spread, rows * per_row)
    return np.column_stack([rng.random(rows * per_row) * s, y])


def stubble():
    sc = Scene("stubble", 19)
    s = sc.s
    h, c = soil(s, 29, 0.010, 6, color=("6b543a", "4d3a28", "80674a"), fine=1.2)
    sc.ground(h, c)
    rng = sc.rng
    straw = ["c9b57c", "b59c62", "d8c795", "a08750", "8f7a4c"]
    # Loose chopped straw.
    p = clustered(rng, 7000, s, 5, 0.8, 101)
    k = len(p)
    sc.add(blades(p, sc.under(p) + rng.uniform(0, 0.012, k), rng.uniform(0, 6.283, k), rng.uniform(0.03, 0.17, k), rng.uniform(0.0022, 0.0042, k), rng.uniform(0, 0.10, k), 2, sc.count, 0.2, None, 0.12),
           pal(rng, k, straw, jitter=0.12), 1, 0.6)
    # Standing stubs in drilled rows, leaning at random.
    p = rows_points(rng, s, 16, 330, 0.012)
    k = len(p)
    sc.add(blades(p, sc.under(p), rng.uniform(0, 6.283, k), rng.uniform(0.07, 0.13, k), rng.uniform(0.0030, 0.0046, k), rng.uniform(0.72, 0.92, k), 3, sc.count, 0.05, None, 0.1), pal(rng, k, straw, jitter=0.1), 1, 0.55)
    grass_fill(sc, 1500, ["5f7030", "728340"], None, (0.03, 0.08), (0.0024, 0.004), (0.1, 0.5), seed=102, power=3)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind, lo=0.72, hi=1.12)
    finish(sc.name, sc.gb, col, rough, (-0.012, 0.10), 0.06, 0.55, 0.75)


def wheat():
    sc = Scene("wheat", 20)
    s = sc.s
    h, c = soil(s, 30, 0.012, 6, color=("5f4932", "453424", "755c40"), fine=1.4)
    sc.ground(h, c)
    rng = sc.rng
    stones_fill(sc, 700, (0.004, 0.014), (0.5, 0.85), ["5b4431", "6d523a", "7b6147"], 2, 0.8, 0.35)
    p = rows_points(rng, s, 20, 430, 0.011)
    k = len(p)
    sc.add(blades(p, sc.under(p), rng.uniform(0, 6.283, k), rng.uniform(0.07, 0.15, k), rng.uniform(0.0030, 0.0052, k), rng.uniform(0.22, 0.7, k), 4, sc.count, 0.7, rng.normal(0, 0.5, k)),
           pal(rng, k, ["5c8034", "6a8f3e", "4d6f2c", "7f9c4c"], jitter=0.09), 1, 0.6)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind, amount=0.25)
    blade_tone(col, sc.gb, kind, lo=0.7, hi=1.2)
    finish(sc.name, sc.gb, col, rough, (-0.012, 0.11), 0.06, 0.5, 0.8)


def rock(name, seed, tones, blocks, lichen, moss):
    """Broken bedrock face: thousands of wedged angular blocks lying in rough beds.
    `blocks` lists (count, smallest, largest radius, stretch along the bed)."""
    s = SIZE[name]
    rng = np.random.default_rng(seed)
    h = tile_noise(SS, 3, 5, 0.5, seed) * 0.16 + tile_noise(SS, 12, 4, 0.55, seed + 1) * 0.04
    gb = GBuffer(SS, s)
    gb.base(h.astype(np.float32))
    count = 0
    for n, r0, r1, stretch in blocks:
        p = scatter(rng, n, s)
        r = np.sort(np.exp(rng.uniform(np.log(r0), np.log(r1), n)))[::-1]
        z = h[(p[:, 1] / s * SS).astype(int) % SS, (p[:, 0] / s * SS).astype(int) % SS]
        gb.draw(stones(p, z - r * 0.35 + rng.uniform(-0.04, 0.05, n), r, rng.uniform(0.35, 0.6, n), rng, 3, 0.12, count, 1.0, 0.35, (stretch, 1.0 / stretch), 0.22, 13))
        count += n
    ids = gb.id.astype(np.int64) + 1
    z = gb.z + tile_noise(SS, 40, 6, 0.62, seed + 7) * 0.012
    # Micro relief on the block faces goes into the normal.
    k = s / SS
    m = tile_noise(SS, 40, 6, 0.66, seed + 7) * 0.010
    gx = (np.roll(m, -1, 1) - np.roll(m, 1, 1)) / (2 * k)
    gy = (np.roll(m, -1, 0) - np.roll(m, 1, 0)) / (2 * k)
    gb.n[..., 0] -= gx * 0.8
    gb.n[..., 1] -= gy * 0.8
    gb.z = z.astype(np.float32)
    c = [srgb(t) for t in tones]
    w = rng.random(count + 2)
    v = rng.random(count + 2)
    m = np.clip(w[ids] * 0.7 + tile_noise(SS, 5, 5, 0.6, seed + 8) * 0.6 + 0.15, 0, 1)[..., None]
    col = (c[0] * m + c[1] * (1 - m)) * (0.80 + 0.40 * v[ids])[..., None]
    t = np.clip(tile_noise(SS, 9, 6, 0.65, seed + 9) * 2.2 - 0.25, 0, 1)[..., None]
    col = col * (1 - 0.5 * t) + c[2] * 0.5 * t
    streak = gaussian_filter(tile_noise(SS, 19, 5, 0.75, seed + 10), (70, 1.0), mode="wrap") * 2.0
    streak *= np.clip(tile_noise(SS, 4, 3, 0.5, seed + 20) * 1.6 + 0.4, 0, 1)
    col *= (1 + np.clip(streak, -0.25, 0.10))[..., None]
    if lichen:
        l = np.clip(tile_noise(SS, 26, 5, 0.7, seed + 11) * 3.4 - 0.9, 0, 1)[..., None] * lichen
        col = col * (1 - l) + srgb("a3a288") * l
    if moss:
        ao = height_ao(gb.z, SS / s, 0.12, 8, 6)
        l = np.clip(tile_noise(SS, 7, 6, 0.6, seed + 12) * 2.4 + 1.1 - 1.9 * ao, 0, 1)[..., None] * moss
        col = col * (1 - l) + srgb("515a2e") * l
    col = col * (1 + 0.34 * tile_noise(SS, 210, 3, 0.7, seed + 13)[..., None])
    lo, hi = np.percentile(gb.z, (0.5, 99.5))
    finish(name, gb, np.clip(col, 0, 1).astype(np.float32), np.float32(0.88), (float(lo), float(hi)), 0.16, 0.6)


def rock_a():
    rock("rock_a", 201, ("99938a", "7c766d", "ab9f88"), [(120, 0.45, 0.85, 1.9), (420, 0.18, 0.45, 1.7), (900, 0.07, 0.18, 1.5)], 0.45, 0.3)


def rock_b():
    rock("rock_b", 231, ("716f6c", "5a5958", "85807a"), [(90, 0.4, 0.8, 1.2), (700, 0.16, 0.4, 1.35), (2200, 0.05, 0.16, 1.3)], 0.3, 0.45)


def sand():
    sc = Scene("sand", 24)
    big = tile_noise(SS, 3, 4, 0.5, 121)
    y = (np.arange(SS) + 0.5)[:, None] / SS
    rip = np.sin((y * 34 + tile_noise(SS, 4, 3, 0.5, 122) * 2.6) * 6.2832) * np.clip(0.6 + tile_noise(SS, 3, 2, 0.5, 123), 0, 1)
    h = big * 0.018 + rip * 0.0035 + tile_noise(SS, 240, 2, 0.7, 124) * 0.0008
    m = np.clip(big + 0.5, 0, 1)[..., None]
    c = srgb("9c8a6a") * m + srgb("7d6c50") * (1 - m)
    c = c * (1 + 0.10 * rip[..., None]) * (1 + 0.35 * tile_noise(SS, 300, 2, 0.8, 125)[..., None])
    sc.ground(h.astype(np.float32), c.astype(np.float32), 0.9)
    stones_fill(sc, 900, (0.003, 0.011), (0.4, 0.8), ["8f8a80", "a39c8d", "77736c", "8a7a66"], 2, angular=0.1, cluster=(4, 3.0, 126))
    stones_fill(sc, 46, (0.012, 0.03), (0.35, 0.6), ["8f8a80", "77736c", "8a7a66"], 3, angular=0.1, cluster=(4, 3.0, 126))
    col, rough, kind = sc.shade()
    speckle(sc, col, kind)
    finish(sc.name, sc.gb, col, rough, (-0.02, 0.03), 0.05, 0.4)


def moss():
    sc = Scene("moss", 25)
    f1, f2, ids = tile_worley(SS, 11, 131, 1.0)
    dome = np.sqrt(np.clip(1 - (f1 / 0.85) ** 2, 0, 1))
    g1, _, _ = tile_worley(SS, 27, 132, 1.0)
    h = dome * 0.035 + np.sqrt(np.clip(1 - (g1 / 0.85) ** 2, 0, 1)) * 0.010 + tile_noise(SS, 5, 4, 0.5, 133) * 0.012
    c = np.broadcast_to(srgb("475526"), (SS, SS, 3)) * (0.6 + 0.5 * dome[..., None])
    sc.ground(h.astype(np.float32), c.astype(np.float32))
    grass_fill(sc, 42000, ["66752f", "7c8a3c", "939c4a", "566428"], [3, 3, 1.8, 2], (0.010, 0.022), (0.0016, 0.0028), (0.25, 0.8), seed=134, power=0.15, cells=5, segs=2)
    q = scatter(sc.rng, 22, sc.s)
    sc.add(leaves("birch", q, sc.at(q) + 0.002, sc.rng.uniform(0, 6.28, 22), sc.rng.uniform(0.03, 0.05, 22), sc.rng.normal(0, 0.1, 22), sc.rng.normal(0, 0.1, 22), np.full(22, 0.2), sc.count),
           pal(sc.rng, 22, ["b98a38", "8a5c2c", "c4a04c"]), 2, 0.7)
    t = scatter(sc.rng, 14, sc.s)
    sc.add(twigs(t, sc.at(t), sc.rng.uniform(0, 6.28, 14), sc.rng.uniform(0.06, 0.2, 14), sc.rng.uniform(0.0014, 0.003, 14), sc.rng, sc.count), pal(sc.rng, 14, ["5a4a3a", "493a2c"]), 3, 0.85)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind, lo=0.75, hi=1.15)
    leaf_shade(sc, col, kind, 2)
    finish(sc.name, sc.gb, col, rough, (-0.01, 0.065), 0.05, 0.5, 0.8)


def scree():
    sc = Scene("scree", 26)
    h, c = soil(sc.s, 36, 0.02, color=("6f675c", "544d44", "857b6d"))
    sc.ground(h, c)
    cols = ["8b867e", "75716b", "9c968b", "64605b", "a69c88"]
    stones_fill(sc, 3000, (0.010, 0.028), (0.4, 0.75), cols, 2, angular=0.9, stack=0.010)
    stones_fill(sc, 760, (0.028, 0.075), (0.35, 0.65), cols, 3, angular=0.95, stack=0.018)
    stones_fill(sc, 70, (0.075, 0.15), (0.3, 0.55), cols, 4, angular=0.95, sink=0.45)
    grass_fill(sc, 700, ["8f8f4c", "8d7a4a", "647734"], None, (0.05, 0.12), (0.002, 0.004), (0.2, 0.6), seed=141, power=5)
    col, rough, kind = sc.shade()
    speckle(sc, col, kind)
    blade_tone(col, sc.gb, kind)
    finish(sc.name, sc.gb, col, rough, (-0.02, 0.13), 0.09, 0.55)


def moor():
    sc = Scene("moor", 27)
    f1, _, ids = tile_worley(SS, 9, 151, 1.0)
    h, c = soil(sc.s, 37, 0.010, color=("4a3a2c", "33281f", "5c4a38"))
    h = h + np.sqrt(np.clip(1 - (f1 / 0.8) ** 2, 0, 1)).astype(np.float32) * 0.05
    sc.ground(h, c)
    grass_fill(sc, 24000, ["8d7a4a", "a08a55", "7f8148", "667038"], [3, 3, 2, 1.5], (0.07, 0.18), (0.0022, 0.004), (0.05, 0.35), seed=152, power=0.3)
    # Heather: short woody sprigs with stubby side shoots.
    rng = sc.rng
    p = clustered(rng, 2600, sc.s, 5, 1.4, 153)
    a = rng.uniform(0, 6.283, len(p))
    for k in range(9):
        t = (k + 1) / 9
        L = rng.uniform(0.06, 0.11, len(p))
        q = p + np.column_stack([np.cos(a), np.sin(a)]) * (L * t)[:, None]
        for sgn in (-1, 1):
            n = len(p)
            sc.add(blades(q, sc.under(p) + 0.02 + 0.045 * t, a + sgn * rng.uniform(0.5, 1.1, n), rng.uniform(0.014, 0.028, n) * (1.2 - 0.6 * t), rng.uniform(0.0028, 0.0042, n), rng.uniform(0.1, 0.4, n), 2,
                          sc.count, 0.2, None, 0.3), pal(rng, n, ["7d6a44", "8d6a58", "6a6038", "9a7468", "5d5a32"], jitter=0.12), 1, 0.85)
    grass_fill(sc, 3500, ["566a26", "6b7f30"], None, (0.012, 0.03), (0.0016, 0.0026), (0.3, 0.7), seed=154, power=5, cells=4)
    col, rough, kind = sc.shade()
    blade_tone(col, sc.gb, kind, lo=0.8, hi=1.12)
    finish(sc.name, sc.gb, col, rough, (-0.01, 0.13), 0.06, 0.5, 0.8)


def pack():
    for suffix in "an":
        atlas = Image.new("RGBA", (PX * 4, PX * 4))
        for i, (name, _) in enumerate(LAYERS):
            atlas.paste(Image.open(os.path.join(OUT, f"{name}_{suffix}.png")), (i % 4 * PX, i // 4 * PX))
        p = os.path.join(ROOT, "textures/world", {"a": "ground_albedo.webp", "n": "ground_normal.webp"}[suffix])
        atlas.save(p, quality=86 if suffix == "a" else 84, alpha_quality=80 if suffix == "a" else 60, method=4, exact=True)
        print(p, round(os.path.getsize(p) / 1e6, 1), "MB")


if __name__ == "__main__":
    if "--pack" in sys.argv:
        pack()
    else:
        for name in sys.argv[1:] or [n for n, _ in LAYERS]:
            t0 = time.time()
            globals()[name]()
            print("   ", round(time.time() - t0, 1), "s")
