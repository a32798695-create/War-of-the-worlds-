"""The ground of an emergence: everything the earth does, as one mesh and one map.

  tools/common/heavy.sh /opt/art/bin/python tools/tripod/make_emergence.py

models/tripod/emergence_ground.glb   meshes Near and Far (slabs, shaft, furrows,
                                     turf plates, debris) and Marks (flat grid)
textures/tripod/emergence_marks.png  120 x 120 m around the site, turned with it
    R  nearness to a fissure, 1 in its middle .. 0 at MARK_WIDTH
    G  when that fissure opens, 0 centre .. 1 far end
    B  nearness to a fused streak left by lightning
    A  which strike left it, 0..1

All motion happens in shaders/tripod/emergence_ground.gdshader. A vertex carries
the centre of its piece and what will happen to it:
    CUSTOM0  pivot x, pivot z, time or strike, random 0..1
    CUSTOM1  kind and three values, see the KIND table there
    COLOR    r occlusion, g old surface 1 / broken earth 0, b nearness to the broken
             edge, a depth below the old surface / 8 m
Heights are relative to the ground of the site. x and z are metres from its
centre in the frame of the machine; the leg lines are those of the Harrow.
"""
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb import FLOAT, U8, U16, U32, Glb

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TAU = 2 * math.pi
RADIUS = 24.0  # the hole in the terrain, MachineGround.RADIUS
EDGE = 24.9
LEG_YAW = (math.pi / 2, -math.pi * 5 / 6, -math.pi / 6)
REACH = 46.0
BURST = (31.0, 39.5, 48.0)  # HarrowRise.BURST
MARK_SIZE, MARK_SPAN, MARK_WIDTH = 1024, 120.0, 1.4
FALL, RIM, SHAFT, FURROW, PLATE, DEBRIS, RUBBLE, FLAKE = range(8)


def leg_dir(i):
    return np.array([math.cos(LEG_YAW[i]), -math.sin(LEG_YAW[i])])


def turn(a, b):
    """Third component of the cross product of two flat vectors."""
    return a[0] * b[1] - a[1] * b[0]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- Slab outlines ----------------------------------------------------------------
def seeds(rng):
    p = [rng.uniform(-0.8, 0.8, 2)]
    for r, n in ((4.6, 5), (9.0, 10), (13.4, 14), (17.6, 17), (21.8, 20)):
        a0 = rng.random() * TAU
        for k in range(n):
            a = a0 + TAU * (k + rng.uniform(-0.28, 0.28)) / n
            q = r + rng.uniform(-1.1, 1.1)
            p.append((q * math.cos(a), q * math.sin(a)))
    return np.array(p)


def cells(p):
    """Voronoi cells inside the circle: per cell [(point a, point b, neighbour)]."""
    ring = [(EDGE * math.cos(TAU * k / 56), EDGE * math.sin(TAU * k / 56)) for k in range(56)]
    out = []
    for i, c in enumerate(p):
        poly = [(np.array(ring[k]), np.array(ring[(k + 1) % 56]), -1) for k in range(56)]
        order = np.argsort(((p - c) ** 2).sum(1))
        for j in order[1:26]:
            n = p[j] - c
            m = (p[j] + c) / 2
            new, cut = [], []
            for a, b, tag in poly:
                da, db = (a - m) @ n, (b - m) @ n
                if da <= 0 and db <= 0:
                    new.append((a, b, tag))
                elif da <= 0 < db:
                    q = a + (b - a) * da / (da - db)
                    new.append((a, q, tag))
                    cut.append(q)
                elif db <= 0 < da:
                    q = a + (b - a) * da / (da - db)
                    cut.append(q)
                    new.append((q, b, tag))
            if len(cut) == 2 and np.linalg.norm(cut[0] - cut[1]) > 1e-6:
                k = next((k for k, e in enumerate(new) if np.allclose(e[1], cut[0], atol=1e-7) or np.allclose(e[1], cut[1], atol=1e-7)) , None)
                if k is not None:
                    a = new[k][1]
                    b = cut[1] if np.allclose(a, cut[0], atol=1e-7) else cut[0]
                    if not np.allclose(new[(k + 1) % len(new)][0], a, atol=1e-7):
                        new.insert(k + 1, (a, b, j))
            poly = new
        out.append([e for e in poly if np.linalg.norm(e[0] - e[1]) > 1e-5])
    return out


def ragged(i, j, a, b, step):
    """The broken line between two slabs, the same seen from either side."""
    lo, hi = min(i, j), max(i, j)
    flip = i > j
    if flip:
        a, b = b, a
    length = np.linalg.norm(b - a)
    n = max(1, int(round(length / step)))
    rng = np.random.default_rng(1000 + lo * 131 + hi)
    s = np.linspace(0, 1, n + 1)
    side = np.array([-(b - a)[1], (b - a)[0]]) / max(length, 1e-6)
    d = rng.uniform(-1, 1, n + 1) * min(0.42, 0.12 * length) * np.sin(np.pi * s) ** 0.5
    d[0] = d[-1] = 0
    q = a + (b - a) * s[:, None] + side * d[:, None]
    return q[::-1] if flip else q


# --- Mesh collector -----------------------------------------------------------------
class Kit:
    def __init__(self):
        self.p, self.n, self.uv, self.c, self.c0, self.c1, self.i = [], [], [], [], [], [], []
        self.count = 0
        self.a = (0, 0, 0, 0)
        self.b = (0, 0, 0, 0)

    def piece(self, pivot, when, seed, kind, x=0.0, y=0.0, z=0.0):
        self.a = (pivot[0], pivot[1], when, seed)
        self.b = (kind, x, y, z)

    def add(self, pos, nrm, uv, col, idx):
        pos = np.asarray(pos, float)
        k = len(pos)
        self.p.append(pos)
        self.n.append(np.broadcast_to(np.asarray(nrm, float), (k, 3)))
        self.uv.append(np.asarray(uv, float))
        self.c.append(np.broadcast_to(np.asarray(col, float), (k, 4)))
        self.c0.append(np.tile(self.a, (k, 1)))
        self.c1.append(np.tile(self.b, (k, 1)))
        self.i.append(np.asarray(idx, int).reshape(-1, 3) + self.count)
        self.count += k

    def quads(self, grid, col, uv=None, close=False):
        """Flat-shaded strip of (rows, cols, 3) points; the outside is to the left
        when rows go up and columns to the right."""
        g = np.asarray(grid, float)
        rows, cols = g.shape[:2]
        col = np.broadcast_to(np.asarray(col, float), (rows, cols, 4))
        for r in range(rows - 1):
            for c in range(cols - (0 if close else 1)):
                d = (c + 1) % cols
                q = np.array([g[r, c], g[r, d], g[r + 1, d], g[r + 1, c]])
                n = np.cross(q[2] - q[0], q[3] - q[1])
                n /= max(np.linalg.norm(n), 1e-9)
                if uv is None:
                    t = np.linalg.norm(q[1] - q[0])
                    w = np.array([(0, q[0][1]), (t, q[1][1]), (t, q[2][1]), (0, q[3][1])]) + (c * 1.37, 0)
                else:
                    w = np.array([uv[r, c], uv[r, d], uv[r + 1, d], uv[r + 1, c]])
                self.add(q, n, w, np.array([col[r, c], col[r, d], col[r + 1, d], col[r + 1, c]]), [(0, 2, 1), (0, 3, 2)])

    def arrays(self):
        j = np.concatenate
        return dict(pos=j(self.p), nrm=j(self.n), uv=j(self.uv), color=j(self.c), c0=j(self.c0), c1=j(self.c1), idx=j(self.i))


def slab(k, outline, thick, rng, fine, scale=(0.86, 0.6)):
    """A plate of ground: old surface on top, soil layers down its broken sides."""
    o = np.asarray(outline)
    c = o.mean(0)
    n = len(o)
    top = np.column_stack([o[:, 0], np.zeros(n), o[:, 1]])
    mid = np.column_stack([o[:, 0], np.zeros(n), o[:, 1]])
    low = mid.copy()
    q1 = scale[0] + rng.uniform(-0.07, 0.07, n)
    q2 = scale[1] + rng.uniform(-0.16, 0.16, n)
    mid[:, [0, 2]] = c + (o - c) * q1[:, None]
    mid[:, 1] = -thick * rng.uniform(0.35, 0.6, n)
    low[:, [0, 2]] = c + (o - c) * q2[:, None]
    low[:, 1] = -thick * rng.uniform(0.8, 1.15, n)
    # Old surface: a ring keeps the crumbling edge apart from the turf.
    inner = np.column_stack([c[0] + (o[:, 0] - c[0]) * 0.72, np.zeros(n), c[1] + (o[:, 1] - c[1]) * 0.72])
    if fine:
        pts = np.concatenate([top, inner, [[c[0], 0, c[1]]]])
        col = np.array([(1, 1, 1, 0)] * n + [(1, 1, 0, 0)] * (n + 1))
        idx = []
        for i in range(n):
            j = (i + 1) % n
            idx += [(i, n + i, j), (j, n + i, n + j), (n + i, 2 * n, n + j)]
    else:
        pts = np.concatenate([top, [[c[0], 0, c[1]]]])
        col = np.array([(1, 1, 0.6, 0)] * n + [(1, 1, 0, 0)])
        idx = [(i, n, (i + 1) % n) for i in range(n)]
    pts2, idx = np.asarray(pts), np.asarray(idx)
    up = np.cross(pts2[idx[:, 1]] - pts2[idx[:, 0]], pts2[idx[:, 2]] - pts2[idx[:, 0]])[:, 1]
    idx[up > 0] = idx[up > 0][:, ::-1]  # clockwise seen from above is Godot's front
    k.add(pts, (0, 1, 0), pts2[:, [0, 2]], col, idx)
    rows = np.stack([low, mid, top] if fine else [low, top])
    depth = -rows[:, :, 1] / 8.0
    ao = np.stack([np.full(n, 0.25), np.full(n, 0.6), np.full(n, 0.95)] if fine else [np.full(n, 0.3), np.full(n, 0.95)])
    colr = np.stack([ao, np.zeros_like(ao), np.ones_like(ao), depth], -1)
    k.quads(np.flip(rows, 1), np.flip(colr, 1), close=True)
    if fine:
        d = np.concatenate([low, [[c[0], low[:, 1].mean() * 1.08, c[1]]]])
        idx = [(i, (i + 1) % n, n) for i in range(n)]
        t = np.cross(d[1] - d[0], d[n] - d[0])[1]
        idx = np.array(idx)
        k.add(d, (0, -1, 0), d[:, [0, 2]], (0.22, 0, 1, thick / 8.0), idx if t > 0 else idx[:, ::-1])


def lump(k, size, rng, flat=True):
    """A clod or stone around its own centre."""
    t = (1 + 5 ** 0.5) / 2
    p = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)], float) / math.hypot(1, t)
    f = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    for _ in range(4):
        m = rng.normal(size=3)
        m /= np.linalg.norm(m)
        p -= np.maximum(p @ m - 0.6, 0)[:, None] * m
    p *= rng.uniform(0.85, 1.15, (12, 1)) * np.array([1.0, rng.uniform(0.55, 0.85), rng.uniform(0.7, 1.0)]) * size * 0.55
    shade = rng.uniform(0.6, 1.0)
    depth = rng.uniform(0.05, 0.4)
    if flat:
        for a in f:
            q = p[a]
            n = np.cross(q[1] - q[0], q[2] - q[0])
            n /= max(np.linalg.norm(n), 1e-9)
            k.add(q, n, q[:, [0, 2]] + q[:, [1, 1]], (shade, 0, 0.5, depth), [(0, 2, 1)])
    else:
        k.add(p, p / np.linalg.norm(p, axis=1, keepdims=True), p[:, [0, 2]], (shade, 0, 0.5, depth), f[:, ::-1])


# --- The whole ground ---------------------------------------------------------------------
def angle_to_leg(q):
    """Leg whose line a point is nearest to, distance along it and beside it."""
    best = None
    for i in range(3):
        d = leg_dir(i)
        along, beside = q @ d, abs(q[0] * d[1] - q[1] * d[0])
        if along > 0 and (best is None or beside < best[2]):
            best = (i, along, beside)
    return best


def ground(fine):
    k = Kit()
    rng = np.random.default_rng(26)
    p = seeds(rng)
    shapes = cells(p)
    step = 1.5 if fine else 9.0
    edges = {}
    for i, poly in enumerate(shapes):
        outline = []
        for a, b, j in poly:
            line = ragged(i, j, a, b, step) if j >= 0 else np.array([a, b])
            if j >= 0:
                edges[(min(i, j), max(i, j))] = ragged(min(i, j), max(i, j), *((a, b) if i < j else (b, a)), 1.5)
            outline += list(line[:-1])
        outline = np.array(outline)
        c = outline.mean(0)
        r = np.linalg.norm(c)
        seed = rng.random()
        thick = rng.uniform(1.5, 2.3) + 0.9 * smooth(16, 4, r)
        leg = angle_to_leg(c)
        by_leg = leg is not None and leg[2] < 3.2 and leg[1] > 11
        if r < 17.0 or by_leg:
            if by_leg:
                when = BURST[leg[0]] + 0.9 + rng.uniform(0, 0.8)
            elif r < 7:
                when = 15.0 + rng.uniform(0, 3.5)
            elif r < 11.5:
                when = 18.5 + rng.uniform(0, 7.0)
            else:
                when = 24.0 + rng.uniform(0, 11.0)
            # The burst in the middle throws slabs up before they fall in.
            launch = rng.uniform(8.5, 13.0) if r < 12.5 and not by_leg and rng.random() < 0.62 else 0.0
            k.piece(c, when, seed, FALL, rng.uniform(0.14, 0.34), launch, thick)
        else:
            up = rng.random() < 0.62
            k.piece(c, 17.0 + rng.uniform(0, 22), seed, RIM, rng.uniform(0.26, 0.85) if up else -rng.uniform(0.15, 0.5), rng.uniform(0.3, 1.5) if up else -rng.uniform(0.1, 0.9), thick)
        slab(k, outline, thick, rng, fine)
    slabs = k.count

    # Shaft: walls that end in the dark, and the bowl they collapse to.
    prof = [(25.4, -0.10, 25.4), (23.7, -0.9, 23.9), (22.0, -2.7, 22.0), (19.8, -3.4, 20.0), (17.6, -5.2, 17.4), (16.3, -9.0, 14.6), (15.6, -15.0, 11.8), (15.2, -24.0, 9.0), (14.4, -34.0, 6.2), (8.0, -38.0, 3.0), (0.02, -39.0, 0.02)]
    if not fine:
        prof = [prof[i] for i in (0, 1, 3, 4, 6, 8, 10)]
    seg = 40 if fine else 18
    a = np.arange(seg) * TAU / seg
    bump = np.sin(a * 3 + 1.0) * 0.4 + np.sin(a * 7 + 2.2) * 0.35 + np.sin(a * 11) * 0.25
    pos, nrm, uv, col, c0, c1, idx = [], [], [], [], [], [], []
    for q, (r, y, rf) in enumerate(prof):
        t = q / (len(prof) - 1)
        wob = bump * (1.0 if 0 < q < len(prof) - 1 else 0.0) * (1.0 if r > 9 else 0.4)
        wob = wob + rng.uniform(-0.35, 0.35, seg) * (1.0 if 0 < q < len(prof) - 1 else 0)
        rr = r + wob
        yy = y + (rng.uniform(-0.5, 0.5, seg) if 0 < q < len(prof) - 1 else np.zeros(seg))
        for s in range(seg + 1):
            m = s % seg
            pos.append((rr[m] * math.cos(a[m]), yy[m], rr[m] * math.sin(a[m])))
            wall = smooth(20.5, 16.5, r) * smooth(5.0, 13.0, r)
            v = np.array([-math.cos(a[m]) * wall, 1.02 - wall, -math.sin(a[m]) * wall])
            nrm.append(v / np.linalg.norm(v))
            uv.append((s / seg * TAU * 16.0, y if wall > 0.5 else r))
            col.append((max(0.08, math.exp(y / 9.0)), 0, 1, min(1, -y / 8.0)))
            c0.append((math.cos(a[m]), math.sin(a[m]), 0, m / seg))
            c1.append((SHAFT, rf, rng.uniform(-0.45, 0.45) if s < seg else 0, t))
    n = seg + 1
    for q in range(len(prof) - 1):
        for s in range(seg):
            i = q * n + s
            idx += [(i, i + 1, i + n), (i + 1, i + n + 1, i + n)]
    c1 = np.array(c1)
    c1[seg::n, 2] = c1[0::n, 2]
    k.a, k.b = (0, 0, 0, 0), (0, 0, 0, 0)
    pos, idx = np.array(pos), np.array(idx)
    up = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])
    if up[:seg, 1].mean() > 0:
        idx = idx[:, ::-1]
    k.add(pos, np.array(nrm), uv, np.array(col), idx)
    k.c0[-1], k.c1[-1] = np.array(c0), c1

    # Furrows: where the shins tear out of the ground between the shaft and the foot.
    for i in range(3):
        d = leg_dir(i)
        side = np.array([-d[1], d[0]])
        n = 14 if fine else 5
        s = np.linspace(23.0, REACH - 1.0, n)
        when = lambda r, i=i: BURST[i] + 0.5 + 1.2 * (REACH - r) / 23.0
        across = np.array([-3.4, -2.2, -1.3, -0.5, 0.5, 1.3, 2.2, 3.4])
        height = np.array([-0.35, 0.55, 0.95, 0.12, 0.12, 0.95, 0.55, -0.35])
        rows = []
        for q in s:
            w = across * (1 + rng.uniform(-0.16, 0.16, 8)) * (0.75 + 0.35 * smooth(REACH, 30, q)) + rng.uniform(-0.2, 0.2)
            h = height * rng.uniform(0.55, 1.25, 8)
            rows.append([(d[0] * q + side[0] * x, y, d[1] * q + side[1] * x) for x, y in zip(w, h)])
        g = np.array(rows)
        for r in range(n - 1):
            m = (s[r] + s[r + 1]) / 2
            for c in range(7):
                q = np.array([g[r, c], g[r, c + 1], g[r + 1, c + 1], g[r + 1, c]])
                v = np.cross(q[2] - q[0], q[3] - q[1])
                v *= np.sign(v[1]) / max(np.linalg.norm(v), 1e-9)
                k.piece(d * m, when(m), rng.random(), FURROW, 0, 0, 0)
                low = np.where(q[:, 1] < 0.3, 0.5, 0.95)
                f = np.array([(0, 1, 2), (0, 2, 3)])
                if np.cross(q[1] - q[0], q[2] - q[0])[1] > 0:
                    f = f[:, ::-1]
                k.add(q, v, q[:, [0, 2]], np.column_stack([low, np.zeros(4), np.ones(4), np.full(4, 0.09)]), f)
        if not fine:
            continue
        # Sod torn open along both sides, hinged on its outer edge.
        for sgn in (-1, 1):
            q = 24.6
            while q < REACH - 3.0:
                w = rng.uniform(1.6, 3.0)
                if rng.random() < 0.86:
                    wide = rng.uniform(1.0, 1.7)
                    o = d * (q + w / 2) + side * sgn * (1.55 + wide)
                    u = d * w / 2
                    v = -side * sgn * wide
                    shape = np.array([o - u, o - u + v * rng.uniform(0.7, 1.1), o + v * rng.uniform(0.85, 1.25), o + u + v * rng.uniform(0.6, 1.1), o + u])
                    k.piece(o, when(q + w / 2) + rng.uniform(-0.1, 0.35), rng.random(), PLATE, math.atan2(d[1] * sgn, d[0] * sgn), rng.uniform(0.7, 1.5), 0)
                    slab(k, shape if sgn < 0 else shape[::-1], rng.uniform(0.25, 0.5), rng, False, (0.9, 0.82))
                q += w * 0.96
        # Petals around the hole the foot comes through.
        o0 = d * (REACH + 0.6)
        n = 9
        for j in range(n):
            b = TAU * (j + rng.uniform(-0.2, 0.2)) / n
            e = np.array([math.cos(b), math.sin(b)])
            t = np.array([-e[1], e[0]])
            far, half = rng.uniform(3.4, 4.6), rng.uniform(1.0, 1.35)
            o = o0 + e * far
            shape = np.array([o - t * half, o - t * half * 0.9 - e * far * 0.5, o0 + e * rng.uniform(0.2, 0.7), o + t * half * 0.9 - e * far * 0.5, o + t * half])
            k.piece(o, BURST[i] - 0.25 + rng.uniform(0, 0.4), rng.random(), PLATE, math.atan2(t[1], t[0]) + math.pi, rng.uniform(0.75, 1.45), 0)
            slab(k, shape, rng.uniform(0.4, 0.7), rng, False, (0.9, 0.8))

    # Whole plates of ground thrown clear of the hole: the silhouettes one sees from
    # the street. They come to rest around the crater.
    for j in range(20 if fine else 12):
        b = TAU * (j + rng.uniform(-0.4, 0.4)) / (20 if fine else 12)
        q = np.array([math.cos(b), math.sin(b)]) * rng.uniform(23.0, 41.0)
        size = rng.uniform(1.9, 4.2)
        flight = rng.uniform(2.2, 3.2)
        leg = angle_to_leg(q)
        burst = [15.4, 17.0, 19.2, 22.6, 26.0][j % 5] + rng.uniform(-0.3, 0.9)
        if leg is not None and leg[2] < 6 and leg[1] > 30:
            burst = BURST[leg[0]] + rng.uniform(0.0, 0.5)
        k.piece(q, burst, rng.random(), DEBRIS, rng.uniform(3.0, 13.0), flight, size * 0.5)
        n = rng.integers(5, 8)
        a0 = rng.random() * TAU
        w = size * 0.5 * rng.uniform(0.7, 1.15, n)
        o = np.column_stack([np.cos(a0 - TAU * np.arange(n) / n) * w, np.sin(a0 - TAU * np.arange(n) / n) * w])
        if turn(o[1] - o[0], o[2] - o[0]) < 0:
            o = o[::-1]
        slab(k, o, size * rng.uniform(0.22, 0.38), rng, False, (0.9, 0.72))
    # Loose clods and stones that fly and stay around the rim.
    for j in range(76 if fine else 16):
        size = 0.32 + 1.5 * rng.random() ** 3 if fine else rng.uniform(1.0, 1.8)
        b = rng.random() * TAU
        r = rng.uniform(20.5, 27) if rng.random() < 0.55 else rng.uniform(25, 42)
        q = np.array([math.cos(b), math.sin(b)]) * r
        leg = angle_to_leg(q)
        if leg is not None and leg[2] < 5 and leg[1] > 22:
            when = BURST[leg[0]] + rng.uniform(0.3, 1.4)
        else:
            when = rng.choice([rng.uniform(15, 34), rng.uniform(56, 88)])
        k.piece(q, when, rng.random(), DEBRIS, min(r * 0.55, 17.0), rng.uniform(1.4, 2.9), size)
        lump(k, size, rng, flat=size > 0.75)
    # What the shaft has swallowed comes to rest in the crater.
    for j in range(26 if fine else 6):
        size = rng.uniform(0.9, 2.8)
        b, r = rng.random() * TAU, 17.5 * math.sqrt(rng.random())
        k.piece((r * math.cos(b), r * math.sin(b)), 0, rng.random(), RUBBLE, size, rng.uniform(-0.6, 0.6), 0)
        lump(k, size, rng)
    # Flakes of turf that the strikes pry loose along the fissures.
    if fine:
        lines = [e for e in edges.values() if np.linalg.norm(e.mean(0)) < 21]
        for j in range(30):
            e = lines[rng.integers(len(lines))]
            m = rng.integers(len(e) - 1)
            a_, b_ = e[m], e[m + 1]
            t = (b_ - a_) / max(np.linalg.norm(b_ - a_), 1e-6)
            nrm2 = np.array([-t[1], t[0]]) * rng.choice([-1, 1])
            wide, half = rng.uniform(0.7, 1.6), rng.uniform(0.6, 1.3)
            o = (a_ + b_) / 2 + nrm2 * wide
            shape = np.array([o - t * half, o - t * half * 0.8 - nrm2 * wide * 0.9, o + t * half * 0.9 - nrm2 * wide, o + t * half])
            k.piece(o, 3 + 22 * smooth(0, 21, np.linalg.norm(o)) + rng.uniform(-2, 1), rng.random(), FLAKE, math.atan2(t[1], t[0]) + (0 if turn(t, nrm2) > 0 else math.pi), rng.uniform(0.15, 0.5), 0)
            area = turn(shape[1] - shape[0], shape[2] - shape[0])
            slab(k, shape if area > 0 else shape[::-1], rng.uniform(0.22, 0.4), rng, False, (0.92, 0.85))
    m = k.arrays()
    print("%s: %d slabs, %d vertices, %d triangles" % ("near" if fine else "far", len(shapes), len(m["pos"]), len(m["idx"])))
    return m, edges


def grid(near=48.0, far=60.0):
    """Flat grid on the lattice of the terrain, split along the same diagonal. Beyond
    `near` only burnt grass is drawn, there cells of 4 m are enough."""
    k = Kit()
    ids, pos, idx = {}, [], []

    def at(x, z):
        if (x, z) not in ids:
            ids[(x, z)] = len(pos)
            pos.append((x, 0.0, z))
        return ids[(x, z)]

    def cell(x, z, w):
        a, b, c, d = at(x, z), at(x + w, z), at(x, z + w), at(x + w, z + w)
        idx.extend([(a, b, d), (a, d, c)])
    n = int(far / 4)
    for z in range(-n, n):
        for x in range(-n, n):
            r = math.hypot(x + 0.5, z + 0.5) * 4
            if r < near:
                for i in range(4):
                    cell(x * 4 + 2 * (i % 2), z * 4 + 2 * (i // 2), 2)
            elif r < far:
                cell(x * 4, z * 4, 4)
    pos = np.array(pos)
    k.add(pos, (0, 1, 0), pos[:, [0, 2]], (1, 1, 0, 0), idx)
    m = k.arrays()
    print("marks: %d vertices, %d triangles" % (len(m["pos"]), len(m["idx"])))
    return m


# --- The map of cracks and streaks -----------------------------------------------------------
class Lines:
    """Nearest-line map: keeps the value of the closest segment."""

    def __init__(self, width):
        self.near = np.zeros((MARK_SIZE, MARK_SIZE), np.float32)
        self.value = np.zeros((MARK_SIZE, MARK_SIZE), np.float32)
        self.width = width

    def segment(self, a, b, va, vb, strength=1.0):
        s = MARK_SIZE / MARK_SPAN
        w = self.width * strength
        lo = np.floor((np.minimum(a, b) - w + MARK_SPAN / 2) * s).astype(int)
        hi = np.ceil((np.maximum(a, b) + w + MARK_SPAN / 2) * s).astype(int) + 1
        lo, hi = np.clip(lo, 0, MARK_SIZE), np.clip(hi, 0, MARK_SIZE)
        if (hi <= lo).any():
            return
        y, x = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
        q = np.stack([(x + 0.5) / s - MARK_SPAN / 2, (y + 0.5) / s - MARK_SPAN / 2], -1)
        d = b - a
        t = np.clip(((q - a) @ d) / max(d @ d, 1e-9), 0, 1)
        f = strength - np.linalg.norm(q - a - t[..., None] * d, axis=-1) / self.width
        win = self.near[lo[1]:hi[1], lo[0]:hi[0]]
        val = self.value[lo[1]:hi[1], lo[0]:hi[0]]
        up = f > win
        win[up] = f[up]
        val[up] = (va + (vb - va) * t)[up]


def marks(edges):
    rng = np.random.default_rng(4)
    crack, streak = Lines(MARK_WIDTH), Lines(0.62)
    order = lambda q: min(np.linalg.norm(q) / 48.0, 1.0)

    def path(points, strength, taper=1.0):
        n = len(points) - 1
        for i in range(n):
            crack.segment(points[i], points[i + 1], order(points[i]), order(points[i + 1]), strength * (1 - (1 - taper) * i / n))

    def wander(a, heading, length, strength, turn, branch):
        """A fissure that feels its way outwards and splits."""
        points = [a]
        done = 0.0
        while done < length:
            heading += rng.normal(0, turn)
            step = rng.uniform(0.7, 1.7)
            points.append(points[-1] + np.array([math.cos(heading), math.sin(heading)]) * step)
            done += step
            if branch > 0 and rng.random() < 0.16:
                wander(points[-1], heading + rng.choice([-1, 1]) * rng.uniform(0.45, 1.0), (length - done) * rng.uniform(0.35, 0.7), strength * 0.7, turn, branch - 1)
        path(points, strength, 0.25)
    for e in edges.values():
        # What pushes from below tears the ground from the centre outwards; the cracks
        # across that direction are finer and open later.
        mid, way = e.mean(0), e[-1] - e[0]
        radial = abs(mid @ way) / max(np.linalg.norm(mid) * np.linalg.norm(way), 1e-6)
        path(e, (0.36 + 0.64 * radial ** 1.6) * rng.uniform(0.78, 1.04))
    for i in range(3):  # the three legs lie under these
        d = leg_dir(i)
        side = np.array([-d[1], d[0]])
        s = np.arange(20.0, REACH + 1.0, 1.1)
        p = [d * q + side * rng.normal(0, 0.32) for q in s]
        path(p, 1.0, 0.8)
        for q in s[2::3]:
            wander(d * q, math.atan2(d[1], d[0]) + rng.choice([-1, 1]) * rng.uniform(0.6, 1.3), rng.uniform(2, 7), 0.6, 0.3, 1)
    for j in range(17):
        a = TAU * (j + rng.uniform(-0.35, 0.35)) / 17
        wander(np.array([math.cos(a), math.sin(a)]) * 22.5, a + rng.normal(0, 0.2), rng.uniform(5, 28), rng.uniform(0.55, 0.9), 0.32, 2)

    def bolt(a, heading, length, value, width):
        """Fused glass: the branching mark a strike burns into the ground."""
        q = a
        done = 0.0
        while done < length and np.abs(q).max() < 48:
            heading += rng.normal(0, 0.42)
            step = rng.uniform(0.35, 1.0)
            nxt = q + np.array([math.cos(heading), math.sin(heading)]) * step
            streak.segment(q, nxt, value, value, width * (1 - 0.65 * done / length))
            if rng.random() < 0.2:
                bolt(nxt, heading + rng.choice([-1, 1]) * rng.uniform(0.4, 1.1), (length - done) * rng.uniform(0.25, 0.6), value, width * 0.7)
            q = nxt
            done += step
    for j in range(26):
        value = (j + 0.5) / 26
        for _ in range(2):
            bolt(rng.normal(0, 1.2, 2), rng.random() * TAU, rng.uniform(7, 14) + 20 * value * rng.random(), value, rng.uniform(0.75, 1.0))
    # The order spreads a little past each line, so filtering finds no border.
    out = np.stack([crack.near, np.where(crack.near > 0, crack.value, 0.5), streak.near, np.where(streak.near > 0, streak.value, 0.5)], -1)
    im = np.round(np.clip(out, 0, 1) * 255).astype(np.uint8)
    path_ = os.path.join(ROOT, "textures", "tripod", "emergence_marks.png")
    Image.fromarray(im, "RGBA").save(path_, optimize=True)
    print("marks %.2f MB, cracks on %.0f %%, streaks on %.0f %%" % (os.path.getsize(path_) / 1e6, 100 * (crack.near > 0.5).mean(), 100 * (streak.near > 0.3).mean()))


def write(path, meshes):
    g = Glb()
    out, nodes = [], []
    for name, m in meshes.items():
        f = lambda a, kind: g.add(np.asarray(a, np.float32), kind, FLOAT, 34962, kind == "VEC3")
        attr = {
            "POSITION": f(m["pos"], "VEC3"), "NORMAL": f(m["nrm"], "VEC3"), "TEXCOORD_0": f(m["uv"], "VEC2"), "TEXCOORD_1": f(m["uv"] * 0, "VEC2"),
            "COLOR_0": g.add(np.round(np.clip(m["color"], 0, 1) * 255).astype(np.uint8), "VEC4", U8, 34962, normalized=True),
            "TEXCOORD_2": f(m["c0"][:, :2], "VEC2"), "TEXCOORD_3": f(m["c0"][:, 2:], "VEC2"),
            "TEXCOORD_4": f(m["c1"][:, :2], "VEC2"), "TEXCOORD_5": f(m["c1"][:, 2:], "VEC2"),
        }
        idx = m["idx"][:, ::-1].ravel()  # glTF fronts turn the other way
        idx = g.add(idx.astype(np.uint32), "SCALAR", U32, 34963) if len(m["pos"]) > 65535 else g.add(idx.astype(np.uint16), "SCALAR", U16, 34963)
        out.append({"name": name, "primitives": [{"attributes": attr, "indices": idx, "material": 0}]})
        nodes.append({"name": name, "mesh": len(out) - 1})
    doc = {"asset": {"version": "2.0", "generator": "Hollow Ground tools/tripod"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
           "nodes": nodes, "meshes": out, "materials": [{"name": "Ground"}], "accessors": g.accessors, "bufferViews": g.views, "buffers": [{"byteLength": len(g.bin)}]}
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(g.bin) % 4:
        g.bin.append(0)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(g.bin)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(g.bin), 0x004E4942) + bytes(g.bin))
    print("%s  %.2f MB" % (path, os.path.getsize(path) / 1e6))


def beats(m):
    """When and where slabs fall, for the dust, the sounds and the shaking."""
    fall = m["c1"][:, 0] == FALL
    rows = np.unique(np.round(np.column_stack([m["c0"][fall, 2], m["c0"][fall, 0], m["c0"][fall, 1], m["c1"][fall, 3]]), 3), axis=0)
    path = os.path.join(ROOT, "resources", "tripod", "emergence_beats.tres")
    with open(path, "w") as f:
        f.write('[gd_resource type="Resource" script_class="MachineBeats" load_steps=2 format=3]\n\n')
        f.write('[ext_resource type="Script" path="res://scripts/tripod/machine_beats.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\n')
        f.write("falls = PackedFloat32Array(%s)\n" % ", ".join("%g" % v for v in rows.ravel()))
    print("%d slabs fall between %.1f and %.1f s" % (len(rows), rows[0, 0], rows[-1, 0]))


if __name__ == "__main__":
    near, lines = ground(True)
    far, _ = ground(False)
    write(os.path.join(ROOT, "models", "tripod", "emergence_ground.glb"), {"Near": near, "Far": far, "Marks": grid()})
    marks(lines)
    beats(near)
