"""Bridges and the Isley dam, built to measure from the road network and the ground.
Local frame of every deck: x to the right of travel, y above the road, z = -distance along
it. Finished vertices are bent along the real centre line (see Deck.warp), then stored
relative to the middle of the deck with absolute heights."""
import os
import pickle
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import catalogue as cat
import design as d
from common import arclength, cache_path, load, sample
from industry import lattice, rails
from parts import *

FOOT = {"high_street": 3.0, "street": 2.1}
KIND = {"highway": 0, "slip": 1, "main": 1, "country": 2, "high_street": 3, "street": 4, "lane": 5}
NET = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
GROUND = load("s6_height")
HOUSES = pickle.load(open(cache_path("s5_places.pkl"), "rb"))["buildings"]
TOWN = {"High Street", "Crossing Street", "Beck Side"}
Y_ = np.array([0, 1.0, 0])


class Deck:
    """The whole deck, or only the opening it spans: arches, girders and piers belong to the
    opening, solid ends of `self.e` metres on both sides reach to the full height of the bank."""

    def __init__(self, road, b, opening=False):
        self.road, self.b, self.kind = road, b, road["kind"]
        reach = b["open"] if opening else b["half"]
        self.e = b["half"] - reach
        self.foot = FOOT.get(road["kind"], 0.0)
        self.half = road["half"]
        s = arclength(road["p"])
        self.lo, self.hi = b["at"] - reach, b["at"] + reach
        self.L = self.hi - self.lo
        self.q = np.arange(-14.0, self.L + 14.01, 1.0)
        at = np.clip(self.lo + self.q, 0, s[-1])
        # Straight on past the ends of the road.
        self.X, self.Z, self.H = (np.interp(at, s, v) for v in (road["p"][:, 0], road["p"][:, 1], road["h"]))
        t = np.column_stack([np.gradient(self.X), np.gradient(self.Z)])
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        over = self.lo + self.q - at
        self.X, self.Z = self.X + t[:, 0] * over, self.Z + t[:, 1] * over
        self.T = t
        self.origin = np.array([np.interp(self.L / 2, self.q, self.X), 0.0, np.interp(self.L / 2, self.q, self.Z)])
        self.level = b["level"]

    def height(self, q):
        return np.interp(q, self.q, self.H) - 0.02

    def place(self, q, x):
        c = [np.interp(q, self.q, v) for v in (self.X, self.Z, self.T[:, 0], self.T[:, 1])]
        return c[0] - c[3] * x, c[1] + c[2] * x

    def ground(self, q, x):
        """Ground relative to the road surface."""
        X, Z = self.place(q, x)
        return sample(GROUND, np.atleast_1d(X), np.atleast_1d(Z)).min() - self.height(q)

    def rel(self, y, q):
        return y - self.height(q)

    def warp(self, k):
        for i, (p, n) in enumerate(zip(k.P, k.N)):
            for arr in (k.P, k.Q):
                v = arr[i]
                q = -v[:, 2]
                x, z = self.place(q, v[:, 0])
                arr[i] = np.column_stack([x - self.origin[0], v[:, 1] + self.height(q), z - self.origin[2]])
            q = -p[:, 2]
            tx, tz = np.interp(q, self.q, self.T[:, 0]), np.interp(q, self.q, self.T[:, 1])
            m = np.column_stack([-tz * n[:, 0] - tx * n[:, 2], n[:, 1], tx * n[:, 0] - tz * n[:, 2]])
            k.N[i] = m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)

    def cuts(self, a, b, step):
        n = max(int(np.ceil((b - a) / step)), 1)
        return np.linspace(a, b, n + 1)


def long_box(k, D, x0, x1, y0, y1, a, b, code, step=4.0, skip="", **kw):
    """Box along the deck from distance a to b, cut into pieces that can follow bends."""
    q = D.cuts(a, b, step if k.lod < 2 else 12.0)
    for i in range(len(q) - 1):
        s = skip + ("" if i == 0 else "f") + ("" if i == len(q) - 2 else "k")
        k.box(x0, x1, y0, y1, -q[i + 1], -q[i], code, skip=s, **kw)


def upright(k, x, a, b, bottoms, tops, right, code):
    """Side wall at x between distances a and b with its own bottom and top at each end."""
    p = [(x, bottoms[0], -a), (x, bottoms[1], -b), (x, tops[1], -b), (x, tops[0], -a)]
    k.face(p if right else p[::-1], code)


def masonry(k, D, spans, code, coping="ashlar", parapet=0.95, ring="ashlar"):
    """Stone bridge with round arches; spans: list of (centre, half opening)."""
    lod = k.lod
    W = D.half + D.foot + 0.42
    T = 0.40
    a0, b0 = -D.e - 0.4, D.L + D.e + 0.4
    crown, arches = 0.72, []
    for c, a in spans:
        spring = max(D.rel(D.level + 0.15, c), D.ground(c, 0) + 0.2)
        rise = -crown - spring
        rise = max(rise, 0.5)
        if rise > a * 1.02:
            spring, rise = -crown - a * 1.02, a * 1.02
        arches.append((c, a, D.height(c) + spring, rise))

    def soffit(q):
        for c, a, spring, rise in arches:
            t = (q - c) / a
            if abs(t) <= 1.0001:
                return D.rel(spring + rise * np.sqrt(max(1 - t * t, 0)), q)
        return None
    n = {0: 15, 1: 9}.get(lod, 5)
    marks = {a0, b0, 0.0, D.L}
    for c, a, *_ in arches:
        marks |= {round(float(v), 4) for v in c - a * np.cos(np.linspace(0, np.pi, n))}
    marks |= {float(v) for v in D.cuts(a0, b0, 3.0 if lod < 2 else 9.0)}
    q = np.array(sorted(marks))
    q = q[np.concatenate([[True], np.diff(q) > 0.05])]
    for side in (-1, 1):
        base = [min(D.ground(v, side * W), D.ground(v, side * (W + 1.5))) - 1.3 for v in q]
        for i in range(len(q) - 1):
            m = (q[i] + q[i + 1]) / 2
            if soffit(m) is not None:
                lo = [soffit(np.clip(v, *next((c - a, c + a) for c, a, *_ in arches if abs(m - c) < a))) for v in (q[i], q[i + 1])]
            else:
                lo = [base[i], base[i + 1]]
            upright(k, side * W, q[i], q[i + 1], lo, [-0.12, -0.12], side > 0, code)
        # Ring of dressed stones.
        if lod < 2:
            for c, a, spring, rise in arches:
                t = np.linspace(0, np.pi, (n * 2 - 1) if lod == 0 else n)
                for u, v in zip(t[:-1], t[1:]):
                    p = []
                    for w, e in ((u, 0.0), (v, 0.0), (v, 0.42), (u, 0.42)):
                        qq = c - (a + e) * np.cos(w)
                        p.append((side * (W + 0.035), D.rel(spring + (rise + e) * np.sin(w), qq), -qq))
                    k.face(p if side > 0 else p[::-1], ring, uv=[(0, u * a), (0, v * a), (0.42, v * a), (0.42, u * a)], shift=(0, 0))
        # String course, parapet, coping.
        x0, x1 = sorted((side * (W - T), side * W))
        o0, o1 = sorted((side * (W - 0.05), side * (W + 0.07)))
        long_box(k, D, o0, o1, -0.16, 0.0, a0, b0, coping, skip="l" if side > 0 else "r")
        long_box(k, D, x0, x1, -0.12, parapet, a0, b0, code, skip="bt")
        long_box(k, D, x0 - 0.05, x1 + 0.05, parapet, parapet + 0.13, a0, b0, coping, step=3.0)
        for e in (a0, b0):
            k.box(x0 - 0.12, x1 + 0.12, -1.5, parapet + 0.30, -e - 0.32, -e + 0.32, code, skip="b")
            k.box(x0 - 0.17, x1 + 0.17, parapet + 0.30, parapet + 0.42, -e - 0.37, -e + 0.37, coping)
    # Barrels, and the inside of the piers below them.
    for c, a, spring, rise in arches:
        t = np.linspace(0, np.pi, n)
        pts = [(c - a * np.cos(u), spring + rise * np.sin(u)) for u in t]
        low = D.height(c) + D.ground(c, 0) - 2.0
        pts = [(c - a, low)] + pts + [(c + a, low)]
        l = 0.0
        for (qa, ya), (qb, yb) in zip(pts[:-1], pts[1:]):
            e = np.hypot(qb - qa, yb - ya)
            p = [(-W, D.rel(yb, qb), -qb), (W, D.rel(yb, qb), -qb), (W, D.rel(ya, qa), -qa), (-W, D.rel(ya, qa), -qa)]
            k.face(p, code, uv=[(-W, l + e), (W, l + e), (W, l), (-W, l)])
            l += e
    # Cutwaters on the piers that stand in the river.
    for (c0, a0_, s0, _), (c1, a1_, s1, _) in zip(arches[:-1], arches[1:]):
        qa, qb = c0 + a0_, c1 - a1_
        mid = (qa + qb) / 2
        top = D.rel(D.level + 1.6, mid)
        low = D.ground(mid, 0) - 2.0
        for side in (-1, 1):
            tip = side * (W + (qb - qa) * 0.75)
            A, B, C = (side * W, -qa), (tip, -mid), (side * W, -qb)
            for u, v in ((A, B), (B, C)):
                p = [(u[0], low, u[1]), (v[0], low, v[1]), (v[0], top, v[1]), (u[0], top, u[1])]
                k.face(p if side > 0 else p[::-1], code)
                p = [(u[0], top, u[1]), (v[0], top, v[1]), (side * W, top + 0.9, -mid)]
                k.face(p if side > 0 else p[::-1], coping)
    D.warp(k)


def girder(k, D):
    """Trunk road over the river: steel girders on concrete piers, one deck each way."""
    lod = k.lod
    con = dict(tint=(0.95, 0.95, 0.92))
    for side in (-1, 1):
        xa, xb = side * 3.1, side * 15.3
        x0, x1 = min(xa, xb), max(xa, xb)
        far = D.e + 0.2
        long_box(k, D, x0, x1, -0.42, -0.10, -far, D.L + far, "concrete", skip="", **con)
        far = D.e + 1.0
        for x in (x0, x1 - 0.34):
            long_box(k, D, x, x + 0.34, -0.42, 0.62, -far, D.L + far, "concrete", **con)
            if lod < 2:
                for y in (0.88, 1.12):
                    long_box(k, D, x + 0.12, x + 0.22, y - 0.04, y + 0.04, -far, D.L + far, "galvanised")
                for q in D.cuts(0.3 - far, D.L + far - 0.3, 2.0 if lod == 0 else 4.0):
                    k.box(x + 0.13, x + 0.21, 0.62, 1.16, -q - 0.04, -q + 0.04, "galvanised", skip="b")
        for i in range(4):
            x = x0 + 1.5 + i * (x1 - x0 - 3.0) / 3
            if lod < 2:
                long_box(k, D, x - 0.25, x + 0.25, -0.46, -0.42, 0, D.L, "paint_metal", tint=(0.32, 0.38, 0.36))
                long_box(k, D, x - 0.03, x + 0.03, -1.75, -0.46, 0, D.L, "paint_metal", skip="tb", tint=(0.32, 0.38, 0.36))
                long_box(k, D, x - 0.30, x + 0.30, -1.80, -1.75, 0, D.L, "paint_metal", tint=(0.32, 0.38, 0.36))
                if lod == 0:
                    for q in D.cuts(2, D.L - 2, 2.4):
                        k.box(x - 0.24, x + 0.24, -1.75, -0.46, -q - 0.01, -q + 0.01, "paint_metal", skip="tblr", tint=(0.32, 0.38, 0.36))
            else:
                k.box(x - 0.28, x + 0.28, -1.8, -0.42, -D.L, 0, "paint_metal", skip="t", tint=(0.32, 0.38, 0.36))
        for f in (0.27, 0.73):
            q = D.L * f
            k.box(x0 + 0.4, x1 - 0.4, -2.9, -1.8, -q - 0.7, -q + 0.7, "concrete", **con)
            for i in range(3):
                x = x0 + 1.9 + i * (x1 - x0 - 3.8) / 2
                k.lathe([(0.62, D.ground(q, x) - 2.5), (0.62, -2.9)], {0: 18, 1: 10}.get(lod, 6), "concrete", x, -q, **con)
        for q, s in ((0.0, 1), (D.L, -1)):
            lo = min(D.ground(q + s * v, x) for v in (1, 3, 6) for x in (x0, 0.0, x1)) - 1.5
            block(k, x0 - 0.3, x1 + 0.3, lo, -0.42, q - s * D.e, q + s * 0.7, **con)
    # Wall between the two abutments.
    for q, s in ((0.0, 1), (D.L, -1)):
        block(k, -3.4, 3.4, D.ground(q + s * 3, 0) - 3, -0.6, q - s * D.e, q + s * 0.5, **con)
    D.warp(k)


def block(k, x0, x1, y0, y1, a, b, code="concrete", skip="b", **kw):
    """Solid end of a bridge between the distances a and b."""
    k.box(x0, x1, y0, y1, -max(a, b), -min(a, b), code, skip=skip, **kw)


def quays(D):
    """Houses whose front stands over the river bank beside a bridge: side, distances, depth, top."""
    W = D.half + D.foot + 0.42
    out = []
    for rec in HOUSES:
        if np.hypot(rec["x"] - D.origin[0], rec["z"] - D.origin[2]) > D.L / 2 + 30 or "afloat" in rec:
            continue
        b, c, s = cat.B[rec["type"]], np.cos(rec["yaw"]), np.sin(rec["yaw"])
        q, x = [], []
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            u, v = u * b["w"] / 2, v * b["d"] / 2
            d = np.array([rec["x"] + u * c + v * s, rec["z"] - u * s + v * c])
            i = int(np.argmin(np.hypot(D.X - d[0], D.Z - d[1])))
            q.append(D.q[i] + (d - (D.X[i], D.Z[i])) @ D.T[i])
            x.append(D.T[i, 0] * (d[1] - D.Z[i]) - D.T[i, 1] * (d[0] - D.X[i]))
        side, near = np.sign(x[0]), min(map(abs, x))
        first = min(q) < D.L / 2
        over = max(q) if first else D.L - min(q)
        if near - W < 3.2 and over > 0.3 and over < 12.0:
            out.append((side, -D.e, max(q) + 0.35, near + 3.6, rec["y"]) if first else (side, min(q) - 0.35, D.L + D.e, near + 3.6, rec["y"]))
    return out


def quay(k, D, code):
    """Stone terrace under the front of a house that stands over the bank."""
    W = D.half + D.foot + 0.36
    for side, a, b, deep, floor in quays(D):
        x0, x1 = sorted((side * W, side * deep))
        top = min(D.rel(floor - 0.12, a), D.rel(floor - 0.12, b))
        low = min(D.ground(q, x) for q in np.linspace(a, b, 4) for x in (x0, x1)) - 1.0
        block(k, x0, x1, low, top - 0.16, a, b, code, skip="bt")
        block(k, x0 - 0.07, x1 + 0.07, top - 0.16, top, a - 0.07, b + 0.07, "ashlar", skip="b")


class Passage:
    """The lane below the trunk road crosses it at an angle: the walls of the tunnel and of the
    trench outside keep the same distance from its middle."""
    W = 16.2
    WALL = 1.0

    def __init__(self, D):
        self.D = D
        c = np.array(D.place(D.L / 2, 0.0), float)
        t = np.array([np.interp(D.L / 2, D.q, D.T[:, 0]), np.interp(D.L / 2, D.q, D.T[:, 1])])
        d = next(r for r in NET["roads"] if r["name"] == D.b["over"])["p"][:, :2] - c
        u, v = d @ t, d[:, 1] * t[0] - d[:, 0] * t[1]
        m = np.nonzero(np.abs(v) < 70)[0]
        m = m[np.argsort(v[m])]
        self.v, self.u = v[m], u[m]

    def middle(self, x):
        return self.D.L / 2 + np.interp(x, self.v, self.u)

    def face(self, x, s):
        """Face of the wall x metres beside the axis of the trunk road, at its start (s = 1) or end."""
        return self.middle(x) - s * (self.D.L / 2 - self.WALL)

    def back(self, x, s):
        return self.face(x, s) - s * (self.D.e + self.WALL)

    def trench(self, side, s, n):
        """Pieces of a wall outside: x, top and foot at every corner, as far as the trench is deep."""
        D = self.D
        v = np.linspace(self.W, self.W + 20.0, n) * side
        top = [min(D.ground(self.back(x, s), x) + 0.30, 0.0) for x in v]
        foot = [D.ground(self.face(x, s) + s * 1.6, x) for x in v]
        out = []
        for i in range(len(v) - 1):
            if top[i] - foot[i] < 0.45:
                break
            out.append((v[i], v[i + 1], top[i], max(top[i + 1], foot[i + 1] + 0.12), foot[i] - 1.2, foot[i + 1] - 1.2))
        return out

    def solid(self):
        """All walls for the collision: x, z of both ends, lowest and highest point."""
        D, out = self.D, []
        low = min(D.ground(self.middle(x), x) for x in (-self.W, 0, self.W)) - 1.0
        for s in (1, -1):
            pieces = [(-self.W, 0.0, -0.5, low), (0.0, self.W, -0.5, low)]
            for side in (-1, 1):
                pieces += [(p[0], p[1], min(p[2], p[3]), min(p[4], p[5])) for p in self.trench(side, s, 5)]
            for xa, xb, top, foot in pieces:
                a, b = (D.place(self.face(x, s) - s * 0.25, x) for x in (xa, xb))
                y = min(D.height(self.face(x, s)) for x in (xa, xb))
                out.append([float(v) for v in (a[0], a[1], b[0], b[1], y + foot, y + top)])
        return out


def underpass(k, D):
    """Concrete box that carries the trunk road over a country lane."""
    lod = k.lod
    con = dict(tint=(0.92, 0.92, 0.88))
    way = Passage(D)
    W = way.W
    low = min(D.ground(q, x) for q in D.cuts(0, D.L, 1.0) for x in (-W, 0, W)) - 1.0
    long_box(k, D, -W, W, -0.95, -0.10, -D.e, D.L + D.e, "concrete", step=6, **con)
    for q, s in ((0.0, 1), (D.L, -1)):
        # The whole end down to the lane: the slope of the ground lies inside it.
        n = 6 if lod < 2 else 2
        for i in range(n):
            x0, x1 = -W + 2 * W * i / n, -W + 2 * W * (i + 1) / n
            a, b = way.face(x0, s), way.face(x1, s)
            p = [(x0, low, -a), (x1, low, -b), (x1, -0.95, -b), (x0, -0.95, -a)]
            k.face(p if s < 0 else p[::-1], "concrete", **con)
            if lod == 0:
                k.box(x1 - 0.02, x1 + 0.02, low, -0.95, -b - 0.006, -b + 0.006, "RUBBER", skip="tblr")
        for x in (-W, W):
            a, b = sorted((q - s * D.e, way.face(x, s)))
            p = [(x, low, -a), (x, low, -b), (x, -0.95, -b), (x, -0.95, -a)]
            k.face(p if x > 0 else p[::-1], "concrete", **con)
    for side in (-1, 1):
        x0, x1 = sorted((side * (W - 0.35), side * W))
        far = D.e + 1.7
        long_box(k, D, x0, x1, -1.0, 0.75, -far, D.L + far, "concrete", **con)
        if lod < 2:
            long_box(k, D, x0 + 0.13, x1 - 0.13, 1.06, 1.14, -far, D.L + far, "galvanised")
            for q in D.cuts(0.2 - far, D.L + far - 0.2, 2.0):
                k.box(x0 + 0.13, x1 - 0.13, 0.75, 1.08, -q - 0.04, -q + 0.04, "galvanised", skip="b")
        # The lane runs in a trench through the slope of the embankment. Walls line it as far as
        # it is deep; ivy covers the ground behind their copings.
        for s in (1, -1):
            for xa, xb, ya, yb, da, db in way.trench(side, s, 11 if lod < 2 else 5):
                fa, fb = way.face(xa, s), way.face(xb, s)
                ra, rb = fa - s * 0.45, fb - s * 0.45
                for la, lb, a, b, front in ((da, db, fa, fb, True), (ya - 0.3, yb - 0.3, ra, rb, False)):
                    p = [(xa, la, -a), (xb, lb, -b), (xb, yb, -b), (xa, ya, -a)]
                    k.face(p if (s * side < 0) == front else p[::-1], "concrete", **con)
                for code, a, b, a1, b1, drop in (("concrete", fa, fb, ra, rb, 0.0), ("ivy", ra, rb, way.back(xa, s), way.back(xb, s), 0.22)):
                    p = [(xa, ya - drop, -a), (xb, yb - drop, -b), (xb, yb - drop, -b1), (xa, ya - drop, -a1)]
                    k.face(p if s * side < 0 else p[::-1], code, **(con if code == "concrete" else dict(tint=(0.80, 0.78, 0.62))))
    if lod < 2:
        for x in np.linspace(-W + 3, W - 3, 5):
            q = way.middle(x)
            k.box(x - 0.6, x + 0.6, -1.02, -0.95, -q - 0.09, -q + 0.09, "LAMP", skip="t", par=0.55)
    D.warp(k)


def overpass(k, D):
    """Slender concrete bridge over the trunk road."""
    lod = k.lod
    con = dict(tint=(1.0, 1.0, 0.96))
    W = D.half + D.foot + 0.75
    q = D.cuts(-1.0, D.L + 1.0, 3.0 if lod < 2 else 10.0)
    prof = [(-W, -0.02), (-W, -0.32), (-W * 0.52, -0.62), (-W * 0.42, -1.45), (W * 0.42, -1.45), (W * 0.52, -0.62), (W, -0.32), (W, -0.02)]
    for a, b in zip(q[:-1], q[1:]):
        for (x0, y0), (x1, y1) in zip(prof[:-1], prof[1:]):
            k.face([(x0, y0, -a), (x0, y0, -b), (x1, y1, -b), (x1, y1, -a)][::-1], "concrete", **con)
    for side in (-1, 1):
        x0, x1 = sorted((side * (W - 0.30), side * W))
        long_box(k, D, x0, x1, -0.10, 0.42, -2.5, D.L + 2.5, "concrete", **con)
        if lod < 2:
            for y in (0.72, 1.02):
                long_box(k, D, x0 + 0.11, x1 - 0.11, y - 0.035, y + 0.035, -2.5, D.L + 2.5, "galvanised")
            for c in D.cuts(-2.4, D.L + 2.4, 2.0 if lod == 0 else 4.0):
                k.box(x0 + 0.11, x1 - 0.11, 0.42, 1.04, -c - 0.04, -c + 0.04, "galvanised", skip="b")
    for f in (0.5, 0.5 - 14.9 / D.L, 0.5 + 14.9 / D.L):
        c = D.L * f
        if not 1.5 < c < D.L - 1.5:
            continue
        g = D.ground(c, 0) - 1.5
        n = {0: 18, 1: 10}.get(lod, 6)
        for x in (-W * 0.34, W * 0.34):
            k.lathe([(0.45, g), (0.45, -1.45)], n, "concrete", x, -c, **con)
        k.box(-W * 0.62, W * 0.62, -1.75, -1.40, -c - 0.55, -c + 0.55, "concrete", **con)
        if lod < 2 and f == 0.5:
            k.box(-W * 0.6, W * 0.6, g, g + 2.4, -c - 0.7, -c + 0.7, "concrete", skip="b", **con)
    for c, s in ((0.0, 1), (D.L, -1)):
        k.box(-W, W, D.ground(c + s * 3, 0) - 2.0, -0.6, -c - 0.6, -c + 0.6, "concrete", **con)
    D.warp(k)


def sleepers(k, D, a, b, y):
    """Timbers and running rails from distance a to b; y: top of the timbers."""
    if k.lod < 2:
        for q in np.arange(a + 0.3, b, 0.62 if k.lod == 0 else 1.24):
            k.box(-1.3, 1.3, y - 0.16, y, -q - 0.13, -q + 0.13, "timber", tint=(0.7, 0.66, 0.62))
    else:
        long_box(k, D, -1.3, 1.3, y - 0.16, y, a, b, "timber", tint=(0.55, 0.52, 0.5))
    for s in (-1, 1):
        x = s * 0.75
        long_box(k, D, x - 0.035, x + 0.035, y + 0.11, y + 0.15, a, b, "CHROME", skip="b")
        if k.lod < 2:
            long_box(k, D, x - 0.012, x + 0.012, y + 0.02, y + 0.11, a, b, "rust", skip="tb")
            long_box(k, D, x - 0.07, x + 0.07, y, y + 0.02, a, b, "rust", skip="b")


def truss(k, D):
    """Railway bridge: two riveted trusses on masonry piers."""
    lod = k.lod
    X, H = 2.75, 6.2
    steel = dict(tint=(0.30, 0.17, 0.12))
    bays = 2 * max(int(round(D.L / 11.0)), 2)
    p = D.L / bays
    lo, hi = -0.75, H - 0.75
    mid = bays // 2
    for s in (-1, 1):
        for h, a, b in ((lo, 0, D.L), (hi, p * 0.9, D.L - p * 0.9)):
            long_box(k, D, s * X - 0.22, s * X + 0.22, h - 0.24, h + 0.24, a, b, "paint_metal", step=p, **steel)
        for i in range(bays + 1):
            q = i * p
            inner = 0 < i < bays
            if inner:
                k.box(s * X - 0.13, s * X + 0.13, lo, hi, -q - 0.13, -q + 0.13, "paint_metal", skip="tb", **steel)
            if i < bays:
                if i == 0 or i == bays - 1:
                    a, b = ((lo, q), (hi, q + p)) if i == 0 else ((hi, q), (lo, q + p))
                    k.beam((s * X, a[0], -a[1]), (s * X, b[0], -b[1]), 0.40, 0.42, "paint_metal", caps=False, **steel)
                else:
                    a, b = ((hi, q), (lo, q + p)) if i < mid else ((lo, q), (hi, q + p))
                    k.beam((s * X, a[0], -a[1]), (s * X, b[0], -b[1]), 0.24, 0.26, "paint_metal", caps=False, **steel)
            if lod == 0 and inner:
                for y in (lo, hi):
                    k.box(min(s * X, s * (X - 0.25)) - 0.0, max(s * X, s * (X - 0.25)), y - 0.42, y + 0.42, -q - 0.5, -q + 0.5, "paint_metal", **steel)
                    k.box(min(s * X, s * (X + 0.24)), max(s * X, s * (X + 0.24)), y - 0.42, y + 0.42, -q - 0.5, -q + 0.5, "paint_metal", **steel)
    for i in range(1, bays):
        q = i * p
        k.box(-X, X, hi - 0.12, hi + 0.12, -q - 0.10, -q + 0.10, "paint_metal", **steel)
        if lod < 2 and i < bays - 1:
            for s in (-1, 1):
                k.beam((-s * X, hi, -q), (s * X, hi, -q - p), 0.12, 0.10, "paint_metal", caps=False, **steel)
    if lod < 2:
        for q in (p, D.L - p):
            # Portal frames where the train enters.
            for s in (-1, 1):
                k.beam((s * X, hi - 1.5, -q), (s * (X - 1.5), hi, -q), 0.16, 0.16, "paint_metal", caps=False, **steel)
            k.box(-X, X, hi - 0.5, hi + 0.2, -q - 0.12, -q + 0.12, "paint_metal", **steel)
    for i in range(bays + 1):
        q = min(max(i * p, 0.15), D.L - 0.15)
        k.box(-X, X, -0.85, -0.25, -q - 0.16, -q + 0.16, "paint_metal", **steel)
    for x in (-0.75, 0.75):
        long_box(k, D, x - 0.14, x + 0.14, -0.35, 0.26, 0, D.L, "paint_metal", **steel)
    if lod < 2:
        for x0, x1 in ((-2.45, -1.45), (1.45, 2.45)):
            long_box(k, D, x0, x1, -0.05, 0.02, 0, D.L, "planks", tint=(0.6, 0.6, 0.6))
    sleepers(k, D, -D.e - 2.0, D.L + D.e + 2.0, 0.42)
    # Ballast on the approaches up to the bridge.
    for a, b in ((-D.e - 2.0, 0.0), (D.L, D.L + D.e + 2.0)):
        prof = [(-2.5, -0.1), (-1.6, 0.36), (1.6, 0.36), (2.5, -0.1)]
        for (x0, y0), (x1, y1) in zip(prof[:-1], prof[1:]):
            k.face([(x0, y0, -a), (x1, y1, -a), (x1, y1, -b), (x0, y0, -b)], "ballast")
    for c in ([0.0, D.L] if D.L < 60 else [0.0, D.L / 2, D.L]):
        s = 1 if c == 0 else -1
        g = min(D.ground(c + s * 5, x) for x in (-4, 0, 4)) - 2.0
        k.box(-4.1, 4.1, g, -1.05, -c - 1.1, -c + 1.1, "rubble", tint=(0.8, 0.78, 0.76))
        k.box(-4.3, 4.3, -1.35, -1.05, -c - 1.3, -c + 1.3, "ashlar")
        if c in (0.0, D.L):
            # Solid end up to the ballast, with low walls beside the track.
            block(k, -4.1, 4.1, g, -0.12, c - s * 1.1, c - s * (D.e + 0.2), "rubble", tint=(0.8, 0.78, 0.76))
            for x in (-4.1, 3.5):
                block(k, x, x + 0.6, -0.3, 0.75, c - s * 0.4, c - s * (D.e + 1.2), "rubble", tint=(0.8, 0.78, 0.76))
                block(k, x - 0.06, x + 0.66, 0.75, 0.87, c - s * 0.36, c - s * (D.e + 1.24), "ashlar", skip="")
    D.warp(k)


def dam(k, D):
    """Concrete gravity dam with a gated spillway, crest road and two gatehouses."""
    lod = k.lod
    con = dict(tint=(0.98, 0.97, 0.93))
    crest, batter = D.height(D.L / 2), 0.72
    up, down = -3.6, 3.6
    c0, bay_w, bays = D.L * 0.52, 8.0, 6
    s0, s1 = c0 - bays * bay_w / 2, c0 + bays * bay_w / 2
    sill, lip = -3.9, -5.2
    stations = sorted({float(v) for v in D.cuts(-7.0, s0, 5.0 if lod < 2 else 14)} | {float(v) for v in D.cuts(s0, s1, bay_w)} | {float(v) for v in D.cuts(s1, D.L + 7.0, 5.0 if lod < 2 else 14)})

    def toe(q, top):
        """Where the sloping face meets the ground: (x, y)."""
        y = top
        for _ in range(80):
            x = down + (top - y) * batter
            g = D.ground(q, x)
            if y <= g - 1.0:
                break
            y -= 0.6
        return down + (top - y) * batter, y
    # Which side of the crest lane the river leaves on: +1 right of travel, -1 left.
    away = np.array(D.place(D.L / 2, 60.0)) - d.DAM["center"]
    side = 1 if away @ np.array([-d.DAM["axis"][1], d.DAM["axis"][0]]) > 0 else -1

    def quad(p, code, **kw):
        """Points in (x downstream, y, distance)."""
        q = [(x * side, y, -s) for x, y, s in p]
        k.face(q if side > 0 else q[::-1], code, **kw)
    for a, b in zip(stations[:-1], stations[1:]):
        spill = a >= s0 - 0.01 and b <= s1 + 0.01
        top = lip if spill else -2.6
        (xa, ya), (xb, yb) = toe(a, top), toe(b, top)
        ga, gb = (D.ground(v, up * side) - 1.5 for v in (a, b))
        if spill:
            # Rounded lip, then the chute.
            prof = [(-1.2, sill), (0.6, sill + 0.05), (2.2, sill - 0.45), (down, lip)]
            for (x0, y0), (x1, y1) in zip(prof[:-1], prof[1:]):
                quad([(x0, y0, a), (x1, y1, a), (x1, y1, b), (x0, y0, b)], "concrete", **con)
            quad([(up, gb, b), (up, ga, a), (up, sill, a), (up, sill, b)], "concrete", **con)
            quad([(up, sill, a), (-1.2, sill, a), (-1.2, sill, b), (up, sill, b)], "concrete", **con)
        else:
            quad([(up, gb, b), (up, ga, a), (up, 0.0, a), (up, 0.0, b)], "concrete", **con)
            quad([(down, top, a), (down, 0.0, a), (down, 0.0, b), (down, top, b)][::-1], "concrete", **con)
        n = 5 if lod == 0 else (3 if lod == 1 else 1)
        for i in range(n):
            f0, f1 = i / n, (i + 1) / n
            p = [(down + (xa - down) * f1, top + (ya - top) * f1, a), (down + (xb - down) * f1, top + (yb - top) * f1, b), (down + (xb - down) * f0, top + (yb - top) * f0, b), (down + (xa - down) * f0, top + (ya - top) * f0, a)]
            quad(p, "concrete", ao=0.93 if (int(a) // 5 + i) % 3 == 0 else 1.0, **con)
        if lod < 2 and not spill:
            # Contraction joints.
            quad([(xa + 0.02, ya, a + 0.05), (down + 0.02, top, a + 0.05), (down + 0.02, top, a - 0.05), (xa + 0.02, ya, a - 0.05)][::-1], "RUBBER", tint=(2, 2, 2))
    # Spillway piers, gates and falling water.
    for i in range(bays + 1):
        q = s0 + i * bay_w
        x0, x1 = sorted(((up - 1.8) * side, (down + 0.6) * side))
        k.box(x0, x1, sill - 1.5, -0.55, -q - 0.55, -q + 0.55, "concrete", **con)
        if i in (0, bays):
            # Training walls down the chute.
            x1, y1 = toe(q, lip)
            for z in (-0.4, 0.4):
                p = [(down, lip - 0.6, q + z), (x1, y1, q + z), (x1, y1 + 2.4, q + z), (down, lip + 1.7, q + z)]
                quad(p if z < 0 else p[::-1], "concrete", **con)
            quad([(down, lip + 1.7, q - 0.4), (x1, y1 + 2.4, q - 0.4), (x1, y1 + 2.4, q + 0.4), (down, lip + 1.7, q + 0.4)], "concrete", **con)
    for i in range(bays):
        q0, q1 = s0 + i * bay_w + 0.55, s0 + (i + 1) * bay_w - 0.55
        lift = {2: 0.55, 3: 0.75}.get(i, 0.0)
        x0, x1 = sorted((-1.9 * side, -1.6 * side))
        k.box(x0, x1, sill + lift, -1.1 + lift, -q1, -q0, "paint_metal", tint=(0.20, 0.30, 0.34))
        if lod < 2:
            for y in (0.35, 1.2, 2.05):
                x0, x1 = sorted((-1.6 * side, -1.3 * side))
                k.box(x0, x1, sill + lift + y, sill + lift + y + 0.18, -q1, -q0, "paint_metal", tint=(0.17, 0.26, 0.30))
        if lift:
            # Sheet of water over the lip and down the face.
            xe, ye = toe((q0 + q1) / 2, lip)
            prof = [(-1.3, sill + 0.35), (0.6, sill + 0.30), (2.3, sill - 0.10), (down + 0.15, lip + 0.18)]
            n = 6 if lod < 2 else 2
            prof += [(down + 0.15 + (xe - down) * j / n, lip + 0.18 + (ye - lip) * j / n) for j in range(1, n + 1)]
            l = 0.0
            for (xa, ya), (xb, yb) in zip(prof[:-1], prof[1:]):
                e = np.hypot(xb - xa, yb - ya)
                quad([(xa, ya, q0), (xb, yb, q0), (xb, yb, q1), (xa, ya, q1)], "FALL", uv=[(q0, l), (q0, l + e), (q1, l + e), (q1, l)])
                l += e
    # Crest: slab, walkways, parapets, lamps.
    long_box(k, D, up - 0.25, down + 0.25, -0.62, -0.06, -7.0, D.L + 7.0, "concrete", step=8, **con)
    for s in (-1, 1):
        x0, x1 = sorted((s * 3.25, s * 3.6))
        long_box(k, D, x0, x1, -0.06, 1.02, -7.0, D.L + 7.0, "concrete", step=8, skip="b", **con)
        long_box(k, D, x0 - 0.05, x1 + 0.05, 1.02, 1.12, -7.0, D.L + 7.0, "concrete", step=8, **con)
        a, b = sorted((s * D.half, s * 3.25))
        long_box(k, D, a, b, -0.06, 0.12, -7.0, D.L + 7.0, "slabs", step=8, skip="b")
    if lod < 2:
        for i, q in enumerate(np.arange(6, D.L - 2, 18.0)):
            s = 1 if i % 2 else -1
            k.lathe([(0.06, 0.12), (0.045, 4.2)], 7 if lod == 0 else 4, "galvanised", s * 3.05, -q)
            k.box(min(s * 3.05, s * 2.3), max(s * 3.05, s * 2.3), 4.18, 4.26, -q - 0.08, -q + 0.08, "galvanised")
            k.box(min(s * 2.75, s * 2.3), max(s * 2.75, s * 2.3), 4.12, 4.18, -q - 0.07, -q + 0.07, "LAMP", skip="t", par=1.0)
    # Gatehouses on the lake side.
    for q in (s0 - 5.5, s1 + 5.5):
        gx = (up - 2.6) * side
        base = max(D.ground(q, gx) - 1.0, -45.0)
        k.box(gx - 2.6, gx + 2.6, base, 0.12, -q - 2.8, -q + 2.8, "concrete", **con)
        with k.at(gx, 0.12, -q, np.pi / 2 if side > 0 else -np.pi / 2):
            w, h = 2.4, 5.4
            for c in range(4):
                with k.at(0, 0, 0, c * np.pi / 2):
                    with k.on_wall((w, -w), (-w, -w), 0.0) as L:
                        entry = c == 0
                        x, y, ww, hh = (L / 2 - 0.45, 0.0, 0.9, 2.1) if entry else (L / 2 - 0.5, 1.9, 1.0, 2.0)
                        panel(k, L, 0, h, [hole(x, y, ww, hh)], "ashlar")
                        if entry:
                            door(k, x, y, ww, hh, "plank", step=False, wall="ashlar")
                        else:
                            window(k, x, y, ww, hh, "sash", wall="ashlar")
                        k.box(-0.12, L + 0.12, h, h + 0.35, -0.3, 0.14, "ashlar")
            for c in range(4):
                with k.at(0, h + 0.35, 0, c * np.pi / 2):
                    k.face([(-w - 0.15, 0, w + 0.15), (w + 0.15, 0, w + 0.15), (0, 2.1, 0)], "ROOF")
            k.lathe([(0.05, h + 2.3), (0.03, h + 3.6), (0.0, h + 3.7)], 6, "RUBBER")
    D.warp(k)


def plan():
    """Every deck in table order (see s8_tables.decks)."""
    out = []
    for road in NET["roads"]:
        for b in road["bridges"]:
            out.append(Deck(road, b))
    return out


DECKS = plan()


def builder(whole):
    D = Deck(whole.road, whole.b, True)
    style, wide = D.b["style"], D.b.get("water_half") or 3.0
    if style == "dam":
        return lambda k: dam(k, D)
    if style == "underpass":
        return lambda k: underpass(k, D)
    if style == "overpass":
        return lambda k: overpass(k, whole)
    if D.kind == "rail":
        return lambda k: truss(k, D)
    if D.kind == "highway":
        return lambda k: girder(k, D)
    code = "ashlar" if D.road["name"] in TOWN else ("brick_dark" if D.kind == "main" else "rubble")
    if style == "river" and D.L > 34:
        pier = 2.0
        a = (D.L - 3.0 - 2 * pier) / 6
        c = D.L / 2
        spans = [(c - 2 * a - pier, a * 0.96), (c, a * 1.04), (c + 2 * a + pier, a * 0.96)]
        return lambda k: (masonry(k, D, spans, code, "ashlar", 1.0), quay(k, D, code))
    a = min(wide + 0.9, D.L / 2 - 0.9)
    return lambda k: masonry(k, D, [(D.L / 2, a)], code, "ashlar", 0.75 if D.kind == "lane" else 0.95, "ashlar" if D.kind != "lane" else "rubble")


ALL = {f"deck_{i:02d}": builder(D) for i, D in enumerate(DECKS)}
OPTIONS = {n: dict(floor=False, reach=6.0, errors=(0.06, 0.22)) for n in ALL}


def carriageway(D):
    """Road surface and pavements on the deck in the format of the paving shader."""
    P, N, U, U2, C, I = [], [], [], [], [], []
    count = 0
    q = D.cuts(0.0, D.L, 2.0)
    s0 = D.lo - np.floor(D.lo / 720.0) * 720.0
    y = D.height(q)

    def strip(x0, x1, u0, u1, y0, y1, kind, par, flag, n=(0, 1, 0)):
        nonlocal count
        m = len(q)
        for x, u, dy in ((x0, u0, y0), (x1, u1, y1)):
            X, Z = D.place(q, x)
            P.append(np.column_stack([X - D.origin[0], y + dy, Z - D.origin[2]]))
            if kind == 17:
                U.append(np.column_stack([s0 + q, np.full(m, dy)]))
            else:
                U.append(np.column_stack([np.full(m, u), s0 + q]))
            t = np.column_stack([np.interp(q, D.q, D.T[:, 0]), np.interp(q, D.q, D.T[:, 1])])
            nn = np.column_stack([-t[:, 1] * n[0], np.full(m, n[1]), t[:, 0] * n[0]])
            N.append(nn)
            U2.append(np.tile([kind, par], (m, 1)))
            C.append(np.tile([255, flag * 255, 0, 255], (m, 1)))
        i = np.arange(m - 1)
        a, b = count + i, count + m + i
        f = np.concatenate([np.column_stack([a, b, a + 1]), np.column_stack([b, b + 1, a + 1])])
        # Clockwise from the front, as Godot wants it.
        p = np.vstack(P)
        g = np.cross(p[f[0, 1]] - p[f[0, 0]], p[f[0, 2]] - p[f[0, 0]])
        want = N[-1][0]
        I.append(f if g @ want < 0 else f[:, ::-1])
        count += 2 * m
    if D.b["style"] == "dam":
        strip(-D.half, D.half, -D.half, D.half, 0, 0, 5, D.half, 0)
    elif D.kind == "highway":
        for s in (-1, 1):
            for a, b in ((3.44, 9.2), (9.2, 14.96)):
                strip(s * a, s * b, a - 9.2, b - 9.2, 0, 0, 0, D.half, 0)
    elif D.kind != "rail":
        for a, b in ((-D.half, 0.0), (0.0, D.half)):
            strip(a, b, a, b, 0, 0, KIND[D.kind], D.half, 0)
        if D.foot:
            for s in (-1, 1):
                strip(s * D.half, s * (D.half + D.foot + 0.05), 0.0, D.foot, 0.12, 0.17, 16, 1.0, 1 if D.kind == "high_street" else 0)
                strip(s * D.half, s * D.half, 0, 0, -0.05, 0.12, 17, 0.0, 0, (-s, 0, 0))
        else:
            for s in (-1, 1):
                strip(s * D.half, s * (D.half + 0.10), 0.0, 0.1, 0.0, 0.0, 16, 1.0, 0)
    if not P:
        return None
    import meshpack
    return meshpack.surface(np.vstack(P), np.vstack(I).ravel(), np.vstack(N), np.vstack(U), np.vstack(U2), np.vstack(C).astype(np.uint8))


def main():
    import meshpack
    out = {f"deck_{i:02d}": carriageway(D) for i, D in enumerate(DECKS)}
    meshpack.write("deck_roads", {k: [v] for k, v in out.items() if v is not None}, "res://models/world/ground/decks.res")


if __name__ == "__main__":
    main()
