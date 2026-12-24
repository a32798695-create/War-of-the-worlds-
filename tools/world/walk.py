"""Walk graphs: pavements, verges, crossings and paths inside each settlement."""
import numpy as np

import catalogue as cat
from common import *
from places_lib import BUILT, sample
from s4_land import offset

FOOT = {"high_street": 3.0, "street": 2.1}
KINDS = ("high_street", "street", "main", "country", "lane", "yard", "gravel", "drive", "path", "track")


class Grid:
    """Nearest-point queries on a growing set of points."""

    def __init__(self, cell=12.0):
        self.cell, self.map = cell, {}

    def add(self, i, p):
        self.map.setdefault((int(p[0] // self.cell), int(p[1] // self.cell)), []).append(i)

    def near(self, p, radius):
        k = int(np.ceil(radius / self.cell))
        a, b = int(p[0] // self.cell), int(p[1] // self.cell)
        return [i for u in range(a - k, a + k + 1) for v in range(b - k, b + k + 1) for i in self.map.get((u, v), ())]


class Walk:
    def __init__(self, occ, paved, water_depth, level_xings):
        self.occ, self.paved, self.deep = occ, paved, water_depth
        self.rail = level_xings

    def built(self, p, q):
        """Does the straight line hit a building?"""
        n = max(int(np.hypot(*(q - p)) / 0.8), 1) + 1
        t = np.linspace(0, 1, n)[:, None]
        w = p + (q - p) * t
        r, c = np.clip((w[:, 1] + HALF).astype(int), 0, 8191), np.clip((w[:, 0] + HALF).astype(int), 0, 8191)
        return bool((self.occ[r, c] == BUILT).any())

    def wet(self, p, q):
        w = p + (q - p) * np.linspace(0, 1, 8)[:, None]
        return bool(sample(self.deep, w[:, 0], w[:, 1]).max() > 0.25)

    def build(self, roads, center, radius, extra=(), joined=False):
        """extra: loose polylines (paths over a green); joined: they meet wherever they share a point.
        Returns points (n, 2) and edges (m, 2)."""
        pts, edges, grid = [], set(), Grid()
        on_deck = []

        def add(p, deck=False):
            pts.append(np.array(p, float))
            on_deck.append(deck)
            grid.add(len(pts) - 1, p)
            return len(pts) - 1

        def link(a, b):
            if a != b:
                edges.add((min(a, b), max(a, b)))
        for road in roads:
            kind = road["kind"]
            if kind not in KINDS:
                continue
            p = road["p"]
            inside = np.hypot(p[:, 0] - center[0], p[:, 1] - center[1]) < radius
            if inside.sum() < 5:
                continue
            s = arclength(p)
            foot = FOOT.get(kind, 0.0)
            spans = [(b["at"] - b["half"] - 2, b["at"] + b["half"] + 2) for b in road.get("bridges", ())]
            single = kind in ("path", "drive", "track", "gravel")
            sides = (0,) if single else (-1, 1)
            rows = {}
            for side in sides:
                o = 0.0 if single else road["half"] + (foot * 0.5 if foot else 1.0)
                q = offset(p, o * side) if o else p[:, :2]
                last = None
                ids = {}
                for i in range(0, len(p), 5):
                    if not inside[i]:
                        last = None
                        continue
                    deck = any(a < s[i] < b for a, b in spans)
                    x = q[i]
                    if deck and not foot:
                        x = p[i] + (x - p[i]) * (road["half"] - 0.5) / max(o, 0.1) if o else x
                    d = sample(self.paved, [x[0]], [x[1]])[0]
                    # On somebody else's carriageway, in a wall or in water: skip.
                    r, c = int(x[1] + HALF), int(x[0] + HALF)
                    bad = (not deck) and ((not single and d < -foot - 0.35) or self.occ[r, c] == BUILT or sample(self.deep, [x[0]], [x[1]])[0] > 0.2)
                    if bad:
                        last = None
                        continue
                    k = add(x, deck)
                    ids[i] = k
                    if last is not None:
                        link(last, k)
                    last = k
                rows[side] = ids
            if not single:
                step = 50 if foot else 30
                for i in rows[-1]:
                    if i in rows[1] and i % step == 0 and not on_deck[rows[-1][i]]:
                        link(rows[-1][i], rows[1][i])
        first = len(pts)
        for line in extra:
            last = None
            for x in line:
                same = [i for i in grid.near(x, 0.2) if i >= first and np.hypot(*(pts[i] - x)) < 0.2] if joined else ()
                k = same[0] if same else add(x)
                if last is not None:
                    link(last, k)
                last = k
        if not pts:
            return np.zeros((0, 2)), np.zeros((0, 2), int)
        P = np.array(pts)
        # Loose ends reach for their neighbours around corners and over side streets.
        degree = np.zeros(len(P), int)
        for a, b in edges:
            degree[a] += 1
            degree[b] += 1
        for i in range(len(P)):
            if degree[i] > 1:
                continue
            c = sorted((np.hypot(*(P[j] - P[i])), j) for j in grid.near(P[i], 26.0) if j != i)
            used = 0
            for d, j in c:
                if d > 26 or used >= (2 if d < 13 else 1):
                    break
                if (min(i, j), max(i, j)) in edges or self.built(P[i], P[j]) or (self.wet(P[i], P[j]) and not (on_deck[i] or on_deck[j])):
                    continue
                link(i, j)
                used += 1
        # Join what is still apart, nearest pair first.
        parent = np.arange(len(P))

        def root(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        for a, b in edges:
            parent[root(a)] = root(b)
        for limit, strict in ((30, True), (60, True), (120, True), (60, False)):
            for _ in range(60):
                roots = np.array([root(i) for i in range(len(P))])
                ids, count = np.unique(roots, return_counts=True)
                if len(ids) == 1:
                    break
                main = ids[np.argmax(count)]
                A = np.nonzero(roots == main)[0]
                joined = False
                for g in ids[np.argsort(-count)]:
                    if g == main:
                        continue
                    B = np.nonzero(roots == g)[0]
                    d = np.hypot(P[A][:, None, 0] - P[B][None, :, 0], P[A][:, None, 1] - P[B][None, :, 1])
                    for k in np.argsort(d, axis=None)[:40]:
                        a, b = A[k // len(B)], B[k % len(B)]
                        if d.flat[k] > limit:
                            break
                        if strict and (self.built(P[a], P[b]) or self.wet(P[a], P[b])):
                            continue
                        link(a, b)
                        parent[root(a)] = root(b)
                        joined = True
                        break
                    if joined:
                        break
                if not joined:
                    break
        roots = np.array([root(i) for i in range(len(P))])
        ids, count = np.unique(roots, return_counts=True)
        keep = roots == ids[np.argmax(count)]
        new = np.cumsum(keep) - 1
        E = np.array([(new[a], new[b]) for a, b in sorted(edges) if keep[a] and keep[b]], int)
        return P[keep], E
