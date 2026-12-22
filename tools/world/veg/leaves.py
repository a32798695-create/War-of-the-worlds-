"""Leaf atlas: 16 sprays of modelled leaves and needles on modelled twigs, seen from the
front. 2048 x 2048, 4 x 4 cells. The twig enters every cell at the middle of its lower edge.

  textures/world/foliage_albedo.webp   rgb colour, a coverage
  textures/world/foliage_normal.webp   r normal x, g normal y (up), b light let through, a roughness
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tex"))
from common import ROOT, cache_path, log  # noqa: E402
from raster import GBuffer, blades, height_ao, leaves, to_srgb  # noqa: E402
import raster  # noqa: E402

PX, SS = 512, 3
CELLS = ["oak", "beech", "maple", "birch", "ash", "lime", "willow", "pine", "spruce", "larch", "hawthorn", "box", "fern", "bramble", "bare", "gorse"]
SIZE = 1.0  # metres covered by a cell

_outline = raster.leaf_outline


def srgb(h):
    return raster.srgb(h.lstrip("#"))


def leaf_outline(kind, count=40):
    a = np.linspace(-np.pi, np.pi, count, endpoint=False)
    flat = {"narrow": 0.17, "leaflet": 0.40, "heart": 0.90, "haw": 0.85, "berry": 1.0}
    if kind not in flat:
        return _outline(kind, count)
    r = 0.5 / np.sqrt(np.cos(a) ** 2 + (np.sin(a) / flat[kind]) ** 2)
    if kind == "leaflet":
        r *= 1 + 0.04 * np.cos(14 * a)
    elif kind == "heart":
        r *= (1 - 0.18 * np.exp(-((np.abs(a) - np.pi) / 0.35) ** 2)) * (1 + 0.14 * np.exp(-(a / 0.25) ** 2)) * (1 + 0.03 * np.cos(20 * a))
    elif kind == "haw":
        r *= 1 + 0.20 * np.cos(7 * a) * (0.35 + 0.65 * np.abs(np.sin(a)))
    return a, r


raster.leaf_outline = leaf_outline


class Spray:
    """Collects stems and leaves of one cell. x right, y down in the image, z towards the viewer."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.gb = GBuffer(PX * SS, SIZE, wrap=False)
        self.colors, self.kinds, self.rough = [], [], []
        self.count = 0

    def add(self, mesh, colors, kind, rough):
        self.gb.draw(mesh)
        n = len(colors)
        self.colors.append(colors)
        self.kinds.append(np.full(n, kind, np.int8))
        self.rough.append(np.full(n, rough, np.float32))
        self.count += n

    def stem(self, points, r0, r1, color):
        """Tube along a polyline, drawn as six strips with round normals."""
        p = np.asarray(points, float)
        n = len(p)
        d = np.gradient(p[:, :2], axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        side = np.stack([-d[:, 1], d[:, 0]], 1)
        r = np.linspace(r0, r1, n)[:, None]
        q = np.sin(np.linspace(-1, 1, 7) * np.pi / 2)
        P = np.empty((n, 7, 3)); N = np.empty((n, 7, 3)); UV = np.empty((n, 7, 2))
        P[..., :2] = p[:, None, :2] + side[:, None] * (r * q[None])[..., None]
        P[..., 2] = p[:, 2:3] + r * np.sqrt(np.maximum(1 - q ** 2, 0))[None]
        N[..., :2] = side[:, None] * q[None, :, None]
        N[..., 2] = np.sqrt(np.maximum(1 - q ** 2, 0.02))[None]
        UV[..., 0] = np.linspace(0, 1, n)[:, None]
        UV[..., 1] = (q[None] + 1) / 2
        k = (np.arange(n - 1)[:, None] * 7 + np.arange(6)[None]).ravel()
        T = np.concatenate([np.stack([k, k + 1, k + 7], 1), np.stack([k + 1, k + 8, k + 7], 1)])
        self.add((P.reshape(-1, 3), N.reshape(-1, 3), UV.reshape(-1, 2), T, np.full(len(T), self.count)), np.array([color], np.float32), 1, 0.85)

    def leaf(self, kind, at, z, phi, size, colors, tilt=0.35, curl=0.25, rough=0.55, count=30, mark=0):
        n = len(at)
        r = self.rng
        m = leaves(kind, np.asarray(at, float), np.asarray(z, float), np.asarray(phi, float), np.asarray(size, float), r.normal(0, tilt, n), r.normal(0, tilt, n), r.normal(curl, 0.12, n), first_id=self.count, count=count)
        self.add(m, colors, mark, rough)

    def needles(self, at, z, phi, length, width, colors, lift=0.12, rough=0.5, droop=0.2):
        n = len(at)
        m = blades(np.asarray(at, float), np.asarray(z, float), np.asarray(phi, float), np.asarray(length, float), np.full(n, width), np.full(n, lift) * self.rng.uniform(0.2, 1.8, n), segs=2, first_id=self.count, droop=droop, curl=self.rng.normal(0, 0.12, n))
        self.add(m, colors, 2, rough)


def pal(rng, n, colors, weights=None, jitter=0.13):
    c = np.array([srgb(h) for h in colors], np.float32)
    w = None if weights is None else np.asarray(weights, float) / np.sum(weights)
    a, b = c[rng.choice(len(c), n, p=w)], c[rng.choice(len(c), n, p=w)]
    t = rng.uniform(0, 0.35, (n, 1))
    return (a * (1 - t) + b * t) * (1 + rng.normal(0, jitter, (n, 1)))


def path(start, angle, length, bend, rng, n=14, z0=0.0, wobble=0.05, sag=0.0):
    """Points of a shoot; angle 0 is up the image, positive turns right."""
    t = np.linspace(0, 1, n)
    a = angle + bend * t + np.cumsum(rng.normal(0, wobble, n)) * 0.6 + sag * t * t
    d = np.stack([np.sin(a), -np.cos(a)], 1) * length / (n - 1)
    p = np.array(start[:2]) + np.concatenate([np.zeros((1, 2)), np.cumsum(d[:-1], 0)])
    return np.column_stack([p, z0 + 0.03 * np.sin(t * 2.2 + rng.uniform(0, 6)) * length])


def at(p, t):
    k = np.clip(np.asarray(t) * (len(p) - 1), 0, len(p) - 1.001)
    i = k.astype(int)
    f = (k - i)[:, None]
    q = p[i] * (1 - f) + p[i + 1] * f
    d = p[i + 1] - p[i]
    return q, np.arctan2(d[:, 1], d[:, 0])


def branchlets(s, shoots, length, spread, bend, base=0.97, start_t=0.10, sag=0.0, main=0.74, radius=0.006, color="#4b3a2b", wobble=0.05):
    """A main twig with alternating side shoots; returns all shoots as polylines."""
    rng = s.rng
    c = srgb(color)
    m = path((0.5, base), rng.normal(0, 0.05), main, rng.normal(0, 0.12), rng, 22, wobble=wobble, sag=sag * 0.5)
    s.stem(m, radius, radius * 0.35, c)
    out = [m]
    for k in range(shoots):
        t = start_t + (0.95 - start_t) * (k + rng.uniform(0.1, 0.8)) / shoots
        q, d = at(m, [t])
        side = 1 if k % 2 else -1
        a = d[0] + np.pi / 2 + side * rng.normal(spread, 0.14)
        l = length * (1.05 - 0.55 * t) * rng.uniform(0.8, 1.15)
        b = path(q[0], a, l, -side * bend, rng, 12, z0=q[0, 2] + rng.normal(0, 0.01), wobble=wobble, sag=sag * side * 0)
        s.stem(b, radius * 0.6, radius * 0.25, c)
        out.append(b)
    return out


def dress(s, shoots, spacing, kind, size, colors, weights=None, angle=0.9, first=0.12, tilt=0.42, stalk=0.25, count=30, rough=0.55, whorl=1, skip=0.0, curl=0.25):
    """Leaves in two rows along every shoot plus one at its tip."""
    rng = s.rng
    pts, zs, phis = [], [], []
    for p in shoots:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        n = max(int(l / spacing), 2)
        t = np.linspace(first if p is not shoots[0] else 0.3, 1.0, n)
        q, d = at(p, t)
        for w in range(whorl):
            side = np.where((np.arange(n) + w) % 2 == 0, 1.0, -1.0)
            a = d + side * (angle + rng.normal(0, 0.28, n)) * np.where(t > 0.97, 0.1, 1.0)
            keep = rng.random(n) >= skip
            pts.append((q[:, :2])[keep]); zs.append((q[:, 2] + 0.004 + rng.uniform(0, 0.05, n))[keep]); phis.append(a[keep])
    pts, zs, phis = np.concatenate(pts), np.concatenate(zs), np.concatenate(phis)
    n = len(pts)
    sz = rng.uniform(size[0], size[1], n)
    c = pts + np.stack([np.cos(phis), np.sin(phis)], 1) * (sz * (0.5 + stalk))[:, None]
    order = rng.permutation(n)
    s.leaf(kind, c[order], zs[order], phis[order], sz[order], pal(rng, n, colors, weights), tilt=tilt, count=count, rough=rough, curl=curl)
    return n


def oak():
    s = Spray(1)
    b = branchlets(s, 9, 0.44, 0.85, 0.35)
    dress(s, b, 0.044, "oak", (0.085, 0.125), ["#8f5a26", "#a9702c", "#6f4a22", "#b98a3c", "#7a6a2c", "#5e6428"], [5, 5, 3, 3, 3, 2], count=44, whorl=2)
    return s


def beech():
    s = Spray(2)
    b = branchlets(s, 10, 0.46, 0.95, 0.25, radius=0.005)
    dress(s, b, 0.036, "beech", (0.065, 0.092), ["#b5652b", "#c98435", "#9a5023", "#d6a048", "#8c7a30"], [5, 5, 3, 3, 1.5], angle=0.8, whorl=2)
    return s


def maple():
    s = Spray(3)
    b = branchlets(s, 8, 0.44, 0.8, 0.2)
    dress(s, b, 0.056, "maple", (0.10, 0.145), ["#b23a1d", "#d0611f", "#dd902c", "#8d2a1a", "#e0b040"], [4, 5, 4, 2, 2], stalk=0.35, count=46, whorl=2)
    return s


def birch():
    s = Spray(4)
    b = branchlets(s, 13, 0.50, 0.65, -0.30, radius=0.0035, color="#3f2f2a")
    dress(s, b, 0.026, "birch", (0.040, 0.058), ["#d9b23c", "#c99c2e", "#b8a838", "#8f9234", "#e2c65a"], [5, 4, 3, 2, 2], stalk=0.35, count=24, whorl=2)
    return s


def ash():
    s = Spray(5)
    rng = s.rng
    m = path((0.5, 0.97), 0, 0.5, 0.1, rng, 16)
    s.stem(m, 0.007, 0.004, srgb("#55503f"))
    n = 9
    for k in range(n):
        q, d = at(m, [0.35 + 0.65 * k / (n - 1)])
        side = 1 if k % 2 else -1
        a = d[0] + np.pi / 2 + (side * rng.normal(1.0, 0.18) * (1.12 - 0.85 * k / (n - 1)))
        r = path(q[0], a, rng.uniform(0.27, 0.36), side * 0.25, rng, 10, z0=q[0, 2] + rng.uniform(0, 0.04))
        s.stem(r, 0.0022, 0.0012, srgb("#7d7a3c"))
        t = np.repeat(np.linspace(0.22, 0.92, 6), 2)
        p, dd = at(r, t)
        sd = np.tile([1.0, -1.0], 6)
        phi = np.concatenate([dd + sd * 1.05, [dd[-1]]])
        c = np.concatenate([p, r[-1:]])
        sz = np.concatenate([rng.uniform(0.066, 0.090, 12), [0.085]])
        pos = c[:, :2] + np.stack([np.cos(phi), np.sin(phi)], 1) * (sz * 0.54)[:, None]
        tone = pal(rng, 1, ["#a9a638", "#8c9634", "#c6b548", "#75862f"], [4, 4, 3, 2])
        s.leaf("leaflet", pos, c[:, 2] + 0.004 + rng.uniform(0, 0.008, 13), phi, sz, tone * (1 + rng.normal(0, 0.08, (13, 1))), tilt=0.3)
    return s


def lime():
    s = Spray(6)
    b = branchlets(s, 9, 0.44, 0.85, 0.3)
    dress(s, b, 0.048, "heart", (0.070, 0.105), ["#d2b23e", "#b9a33a", "#979638", "#74822f", "#c98f32"], [4, 4, 4, 3, 1.5], stalk=0.4, whorl=2, curl=0.08)
    return s


def willow():
    s = Spray(7)
    rng = s.rng
    for k in range(9):
        m = path((0.5 + rng.normal(0, 0.05), 0.97), (k - 4) * 0.10, rng.uniform(0.80, 0.93), -(k - 4) * 0.055, rng, 24, z0=rng.uniform(0, 0.05), wobble=0.03)
        s.stem(m, 0.0026, 0.0012, srgb("#7c7434"))
        dress(s, [m], 0.017, "narrow", (0.075, 0.115), ["#9fa055", "#b8ab50", "#808b4a", "#c9b85c", "#6f7d45"], [4, 4, 4, 2, 2], angle=0.42, tilt=0.35, stalk=0.0, count=16)
    return s


def pine():
    s = Spray(8)
    b = branchlets(s, 6, 0.40, 0.75, 0.55, radius=0.008, color="#6b5138", main=0.72)
    rng = s.rng
    for p in b:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        n = int(l * 1100)
        t = rng.uniform(0.30, 1.0, n) ** 0.8
        q, d = at(p, t)
        a = d + rng.choice([-1, 1], n) * rng.uniform(0.25, 1.15, n) * (1.15 - 0.65 * t)
        s.needles(q[:, :2], q[:, 2] + rng.uniform(-0.01, 0.05, n), a, rng.uniform(0.065, 0.105, n), 0.0034, pal(rng, n, ["#46603f", "#567049", "#35492f", "#6a7f4e"], [4, 4, 3, 2], 0.2))
    return s


def spruce():
    s = Spray(9)
    rng = s.rng
    b = branchlets(s, 17, 0.46, 0.95, 0.35, radius=0.007, color="#5a4530", start_t=0.05, main=0.80)
    more = []
    for p in b[1:]:
        for k in range(5):
            q, d = at(p, [0.25 + 0.15 * k])
            side = 1 if k % 2 else -1
            more.append(path(q[0], d[0] + np.pi / 2 + side * 0.75, 0.13 * (1.1 - 0.12 * k), -side * 0.3, rng, 6, z0=q[0, 2]))
            s.stem(more[-1], 0.0022, 0.0014, srgb("#5a4530"))
    for p in b + more:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        n = int(l * 1150)
        t = rng.uniform(0.03, 1.0, n)
        q, d = at(p, t)
        a = d + rng.choice([-1, 1], n) * rng.uniform(0.35, 1.05, n)
        s.needles(q[:, :2], q[:, 2] + rng.uniform(-0.004, 0.012, n), a, rng.uniform(0.018, 0.028, n), 0.0034, pal(rng, n, ["#2f4a2c", "#3c5a35", "#243a24", "#4d6a3e"], [4, 4, 3, 1.5], 0.2))
    return s


def larch():
    s = Spray(10)
    rng = s.rng
    b = branchlets(s, 10, 0.48, 0.95, 0.15, radius=0.005, color="#5f4a35", wobble=0.07)
    for p in b:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        k = int(l / 0.020)
        q, d = at(p, np.linspace(0.08, 1.0, k))
        m = 16
        base = np.repeat(q, m, 0)
        a = rng.uniform(0, 2 * np.pi, k * m)
        tone = np.repeat(pal(rng, k, ["#cfa038", "#dcb84e", "#b08a2e", "#a39a3a"], [4, 4, 3, 2]), m, 0) * (1 + rng.normal(0, 0.12, (k * m, 1)))
        s.needles(base[:, :2] + rng.normal(0, 0.002, (k * m, 2)), base[:, 2] + rng.uniform(0, 0.012, k * m), a, rng.uniform(0.020, 0.034, k * m), 0.0032, tone)
    return s


def hawthorn():
    s = Spray(11)
    rng = s.rng
    b = branchlets(s, 13, 0.46, 0.95, 0.25, radius=0.006, color="#4c4036", start_t=0.05, wobble=0.09)
    dress(s, b, 0.022, "haw", (0.036, 0.056), ["#4d5c28", "#5f6b2d", "#3d4a22", "#84702c", "#8d4a24"], [5, 5, 4, 2.5, 1.5], count=30, whorl=2, stalk=0.2)
    n = 34
    k = rng.integers(1, len(b), n)
    c = np.array([at(b[i], [rng.uniform(0.2, 1)])[0][0] for i in k]) + np.column_stack([rng.normal(0, 0.014, (n, 2)), np.full(n, 0.05)])
    s.leaf("berry", c[:, :2], c[:, 2], np.zeros(n), np.full(n, 0.013), pal(rng, n, ["#9c1f16", "#b52a1a", "#7a1712"]), tilt=0.1, curl=-1.2, rough=0.3, count=12, mark=3)
    return s


def box():
    s = Spray(12)
    b = branchlets(s, 17, 0.50, 0.95, 0.3, radius=0.005, color="#4d4a34", start_t=0.03)
    dress(s, b, 0.017, "beech", (0.034, 0.054), ["#33491f", "#425a28", "#28391b", "#557033", "#6a7a38"], [4, 5, 3, 3, 1.2], whorl=2, tilt=0.5, count=18, rough=0.42)
    return s


def fern():
    """One frond that fills the height of the cell."""
    s = Spray(13)
    rng = s.rng
    m = path((0.5, 0.985), 0, 0.95, 0.05, rng, 30, wobble=0.012)
    s.stem(m, 0.0055, 0.0015, srgb("#7a6330"))
    n = 23
    for k in range(n):
        t = 0.13 + 0.85 * k / (n - 1)
        reach = 0.36 * np.sin(np.pi * min((t + 0.03) ** 0.75, 1.0)) ** 0.8 * (1.12 - 0.35 * t) + 0.02
        for side in (-1, 1):
            q, d = at(m, [t])
            a = d[0] + np.pi / 2 + side * (1.22 - 0.35 * t)
            p = path(q[0], a, reach * rng.uniform(0.92, 1.05), -side * 0.25, rng, 12, z0=0.01 + rng.uniform(0, 0.02), wobble=0.02)
            s.stem(p, 0.0020, 0.0008, srgb("#8a7234"))
            j = max(int(reach / 0.0145), 3)
            tt = np.repeat(np.linspace(0.06, 0.98, j), 2)
            pp, dd = at(p, tt)
            sd = np.tile([1.0, -1.0], j)
            phi = dd + sd * 1.12
            sz = (0.040 * (1 - tt) ** 0.55 + 0.010) * (0.55 + 0.45 * reach / 0.36)
            tone = pal(rng, 1, ["#8d6a2c", "#a88238", "#6f6a2c", "#5f6a2c", "#b5742c"], [4, 4, 4, 3, 2]) * (1 + rng.normal(0, 0.10, (j * 2, 1)))
            s.leaf("narrow", pp[:, :2] + np.stack([np.cos(phi), np.sin(phi)], 1) * (sz * 0.5)[:, None], pp[:, 2] + 0.002, phi, sz * 1.15, tone, tilt=0.25, count=12)
    return s


def bramble():
    s = Spray(14)
    rng = s.rng
    b = branchlets(s, 8, 0.44, 0.9, 0.5, radius=0.0065, color="#6a3b32", start_t=0.05)
    for p in b:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        k = max(int(l / 0.055), 2)
        q, d = at(p, np.linspace(0.12, 1, k))
        a = d + np.where(np.arange(k) % 2, 1, -1) * rng.normal(0.85, 0.2, k)
        sz = rng.uniform(0.052, 0.082, k)
        tone = pal(rng, k, ["#3f5226", "#52622b", "#6b6a2e", "#8a3a24", "#2f3f1f"], [5, 5, 2.5, 2, 3])
        c = q[:, :2] + np.stack([np.cos(a), np.sin(a)], 1) * 0.03
        for turn, reach in ((0.0, 0.62), (1.15, 0.45), (-1.15, 0.45)):
            f = a + turn
            s.leaf("birch", c + np.stack([np.cos(f), np.sin(f)], 1) * (sz * reach)[:, None], q[:, 2] + 0.01 + rng.uniform(0, 0.03, k), f, sz, tone * (1 + rng.normal(0, 0.05, (k, 1))), tilt=0.35, count=24)
    return s


def bare():
    s = Spray(15)
    rng = s.rng
    c = "#5b4c3f"
    first = branchlets(s, 9, 0.50, 0.75, 0.25, radius=0.0085, color=c, start_t=0.12, wobble=0.09)
    for p in first:
        for k in range(7):
            q, d = at(p, [0.2 + 0.115 * k])
            side = 1 if (k + len(p)) % 2 else -1
            t = path(q[0], d[0] + np.pi / 2 + side * rng.normal(0.7, 0.15), 0.19 * rng.uniform(0.6, 1.2), -side * 0.25, rng, 8, z0=q[0, 2], wobble=0.1)
            s.stem(t, 0.0032, 0.0016, srgb(c))
            for j in range(3):
                q2, d2 = at(t, [0.35 + 0.25 * j])
                u = path(q2[0], d2[0] + np.pi / 2 + (1 if j % 2 else -1) * 0.7, 0.07, 0, rng, 4, z0=q2[0, 2], wobble=0.1)
                s.stem(u, 0.0020, 0.0012, srgb(c))
    return s


def gorse():
    s = Spray(16)
    rng = s.rng
    b = branchlets(s, 15, 0.46, 0.7, 0.2, radius=0.006, color="#5a5236", start_t=0.03)
    for p in b:
        l = np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1).sum()
        n = int(l * 900)
        q, d = at(p, rng.uniform(0.05, 1.0, n))
        a = d + rng.choice([-1, 1], n) * rng.uniform(0.3, 1.3, n)
        s.needles(q[:, :2], q[:, 2] + rng.uniform(0, 0.03, n), a, rng.uniform(0.018, 0.036, n), 0.0036, pal(rng, n, ["#45562a", "#586a33", "#364622", "#74783a"], [4, 4, 3, 2], 0.2))
        k = int(l / 0.030)
        q, d = at(p, rng.uniform(0.45, 1.0, k))
        s.leaf("heart", q[:, :2] + rng.normal(0, 0.012, (k, 2)), q[:, 2] + 0.05, rng.uniform(0, 6.3, k), rng.uniform(0.014, 0.022, k), pal(rng, k, ["#dcb42a", "#e8c945", "#c79a20"]), tilt=0.6, count=12, mark=3)
    return s


def shade(s):
    g = s.gb
    hit = g.id >= 0
    i = np.maximum(g.id, 0)
    col = np.concatenate(s.colors).astype(np.float32)[i]
    kind = np.concatenate(s.kinds)[i]
    rough = np.concatenate(s.rough)[i]
    leaf = kind == 0
    # Midrib and side veins, darker towards the stalk, dry edges.
    u, v = g.u, g.v
    rib = np.exp(-((v - 0.5) / 0.035) ** 2)
    vein = np.clip(np.cos((u * 7.0 - np.abs(v - 0.5) * 5.0) * 2 * np.pi), 0, 1) ** 8
    tone = 1 + 0.30 * rib + 0.12 * vein - 0.16 * (np.abs(v - 0.5) * 2) ** 3 + 0.10 * (u - 0.5)
    col = np.where(leaf[..., None], col * tone[..., None], col)
    grain = gaussian_filter(np.random.default_rng(5).normal(0, 1, u.shape).astype(np.float32), 2.2) * 2.5
    col = col * (1 + 0.09 * grain[..., None])
    stem = kind == 1
    col = np.where(stem[..., None], col * (0.8 + 0.5 * np.abs(np.sin(u * 90 + grain * 3)))[..., None], col)
    H = np.where(hit, g.z, g.z[hit].min() - 0.02)
    ao = height_ao(H.astype(np.float32), PX * SS / SIZE, 0.05, 8, 5)
    col = col * (0.42 + 0.58 * ao)[..., None]
    n = g.n.copy()
    flip = n[..., 2] < 0
    n[flip] *= -1
    through = np.where(leaf, 0.95, np.where(kind == 2, 0.45, 0.05)) * (0.45 + 0.55 * ao)
    return hit.astype(np.float32), col, n, through, rough


def box_down(a, k):
    h, w = a.shape[0] // k, a.shape[1] // k
    return a.reshape(h, k, w, k, *a.shape[2:]).mean((1, 3))


def dilate(col, alpha, rounds=9):
    """Colours spread into the transparent area so that mip levels do not darken."""
    acc = col * alpha[..., None]
    w = alpha.copy()
    out, ow = acc.copy(), w.copy()
    for k in range(rounds):
        s = 1.2 * 1.6 ** k
        bw = gaussian_filter(w, s)
        bc = np.stack([gaussian_filter(acc[..., c], s) for c in range(acc.shape[-1])], -1)
        need = ow < 0.02
        f = np.where(need & (bw > 1e-5), 1.0, 0.0)
        out += bc / np.maximum(bw, 1e-6)[..., None] * f[..., None] * 0.02
        ow += f * 0.02
    return out / np.maximum(ow, 1e-6)[..., None]


def main():
    albedo = np.zeros((PX * 4, PX * 4, 4), np.float32)
    normal = np.zeros((PX * 4, PX * 4, 4), np.float32)
    for k, name in enumerate(CELLS):
        s = globals()[name]()
        hit, col, n, through, rough = shade(s)
        a = box_down(hit, SS)

        def pre(x):
            wide = x.ndim == 3
            return box_down(x * (hit[..., None] if wide else hit), SS) / (np.maximum(a, 1e-4)[..., None] if wide else np.maximum(a, 1e-4))
        c = dilate(pre(col), a)
        nn = dilate(pre(n), a)
        rest = dilate(np.stack([pre(through), pre(rough)], -1), a)
        nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-6
        r, q = divmod(k, 4)
        w = (slice(r * PX, r * PX + PX), slice(q * PX, q * PX + PX))
        edge = np.ones((PX, PX), np.float32)
        edge[:3] = edge[:, :3] = edge[:, -3:] = 0
        albedo[w] = np.dstack([to_srgb(np.clip(c, 0, 1)), a * edge])
        normal[w] = np.dstack([nn[..., 0] * 0.5 + 0.5, -nn[..., 1] * 0.5 + 0.5, rest[..., 0], rest[..., 1]])
        log(name, "leaves", s.count, "cover %.2f" % a.mean())
    os.makedirs(os.path.join(ROOT, "textures/world"), exist_ok=True)
    for name, a, quality in (("foliage_albedo", albedo, 88), ("foliage_normal", normal, 88)):
        img = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        img.save(os.path.join(ROOT, "textures/world", name + ".webp"), quality=quality, method=5, exact=True, alpha_quality=90)
    np.savez_compressed(cache_path("foliage.npz"), albedo=(np.clip(albedo, 0, 1) * 255).astype(np.uint8), normal=(np.clip(normal, 0, 1) * 255).astype(np.uint8))
    back = np.full((PX * 4, PX * 4, 3), 0.42, np.float32)
    a = albedo[..., 3:]
    Image.fromarray(((albedo[..., :3] * a + back * (1 - a)) * 255).astype(np.uint8)).save(cache_path("foliage_view.png"))


if __name__ == "__main__":
    main()
