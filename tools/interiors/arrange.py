"""Finds places for furniture the way people do: big things against the walls first, with room left to walk, then
what stands on them and hangs above them. A plan gives the walls, doors and windows; rooms.py says what a living
room or a kitchen needs; every choice comes from a seed, so a layout is always the same."""
import numpy as np
from scipy import ndimage

import plan

STEP = 0.05
BODY = 0.37                 # what somebody needs to each side of the middle


def piece(name, seed, kw):
    key = (name, seed, tuple(sorted(kw.items())))
    if key not in plan._pieces:
        plan._pieces[key] = plan.Piece(name, seed, kw)
    return plan._pieces[key]


def size(name, seed=0, **kw):
    """Smallest and largest corner of a piece."""
    p = piece(name, seed, kw).P
    return p.min(0), p.max(0)


class Wall:
    """A straight stretch of wall without doors at its ends; s runs from 0 to l with the room on the side of n."""
    def __init__(self, p, q):
        self.p, self.q, self.l = p, q, float(np.linalg.norm(q - p))
        self.t = (q - p) / self.l
        self.n = np.array([-self.t[1], self.t[0]])
        self.yaw = float(np.arctan2(self.n[0], self.n[1]))
        self.windows, self.doors, self.taken = [], [], []        # (s0, s1, sill, top), (s0, s1), (s0, s1, y0, y1)

    def at(self, s, gap=0.0):
        return self.p + self.t * s + self.n * gap

    def is_free(self, a, b, y0, y1):
        return not any(a < d and c < b and y0 < f and e < y1 for c, d, e, f in self.taken)


class Room:
    """One room with what already stands in it."""
    def __init__(self, h, room, seed=0):
        self.h, self.room = h, room
        self.rng = np.random.default_rng([seed, room.index, 77])
        self.y0 = room.level()
        self.zones = [z for z in room.zones if abs(z.y0 - self.y0) < 0.05]
        x0, x1, z0, z1 = room.box()
        self.x0, self.z0 = x0 - 0.1, z0 - 0.1
        nx, nz = int((x1 - x0 + 0.2) / STEP) + 1, int((z1 - z0 + 0.2) / STEP) + 1
        self.X, self.Z = np.meshgrid(self.x0 + (np.arange(nx) + 0.5) * STEP, self.z0 + (np.arange(nz) + 0.5) * STEP)
        self.inside, self.head = np.zeros((nz, nx), bool), np.zeros((nz, nx))
        for z in self.zones:
            m = np.ones((nz, nx), bool)
            for i in range(len(z.poly)):
                a, b = z.edge(i)
                d = (b - a) / np.linalg.norm(b - a)
                m &= -(self.Z - a[1]) * d[0] + (self.X - a[0]) * d[1] < 0.012
            top = np.broadcast_to(z.top(self.X, self.Z) - self.y0, m.shape)
            self.head = np.where(m & ~self.inside, top, np.where(m, np.maximum(self.head, top), self.head))
            self.inside |= m
        self.solid = np.zeros((nz, nx), bool)
        self.front, self.keep = self.solid.copy(), self.solid.copy()
        self.targets = []
        for z in self.zones:                    # openings between two parts of a room stay free
            a, b = z.poly.min(0), z.poly.max(0)
            if min(b - a) < 0.25 and len(z.poly) == 4 and len(self.zones) > 1:
                g = np.array([0.70, 0.0] if b[0] - a[0] < b[1] - a[1] else [0.0, 0.70])
                self.keep |= (self.X > a[0] - g[0]) & (self.X < b[0] + g[0]) & (self.Z > a[1] - g[1]) & (self.Z < b[1] + g[1]) & self.inside
        self.walls = self._walls()
        self._openings()
        self.placed = []
        self.centre = np.array([self.X[self.inside].mean(), self.Z[self.inside].mean()])
        self.area = float(self.inside.sum()) * STEP ** 2

    # --- The room itself ------------------------------------------------------------------------------------------

    def _walls(self):
        runs = []
        for z in self.zones:
            for i in range(len(z.poly)):
                p, q = z.edge(i)
                l = np.linalg.norm(q - p)
                t = (q - p) / l
                gaps = sorted((g[0], g[1]) for g in self.h._gaps(z, i))
                at = 0.0
                for a, b in gaps + [(l, l)]:
                    if a - at > 0.05:
                        runs.append([p + t * at, p + t * a, [(k[0] - at, k[1] - at, *k[2:]) for k in z.holes.get(i, []) if k[0] >= at - 0.01 and k[1] <= a + 0.01]])
                    at = max(at, b)
        joined = True
        while joined:
            joined = False
            for a in runs:
                for b in runs:
                    if a is b or np.linalg.norm(a[1] - b[0]) > 0.005:
                        continue
                    ta, tb = (a[1] - a[0]) / np.linalg.norm(a[1] - a[0]), (b[1] - b[0]) / np.linalg.norm(b[1] - b[0])
                    if ta @ tb > 0.999:
                        l = np.linalg.norm(a[1] - a[0])
                        a[2] += [(k[0] + l, k[1] + l, *k[2:]) for k in b[2]]
                        a[1] = b[1]
                        runs = [c for c in runs if c is not b]
                        joined = True
                        break
                if joined:
                    break
        out = []
        for p, q, holes in runs:
            w = Wall(p, q)
            for s0, s1, y0, y1, window in holes:
                y0, y1 = y0 - self.y0, y1 - self.y0
                if window:
                    w.windows.append((s0, s1, y0, y1))
                    w.taken.append((s0 - 0.16, s1 + 0.16, y0 - 0.06, y1 + 0.16))
                else:
                    w.doors.append((s0, s1))
                    w.taken.append((s0 - 0.09, s1 + 0.09, y0, y1 + 0.09))
            out.append(w)
        return out

    def _openings(self):
        """Nothing stands where doors swing and people pass."""
        ways = [(d["middle"], d["normal"], d["width"], d["a"], d["b"]) for d in self.h.doors] + self.h.passages
        for m, n, w, a, b in ways:
            if self.room.index not in (a, b) or abs(m[1] - self.y0 - 1.0) > 0.8:
                continue
            n = np.array([n[0], n[2]])
            c = np.array([m[0], m[2]])
            for s in (-1, 1):
                p = c + n * s * 0.45
                if self._cell(self.inside, p):
                    along, across = (self.X - c[0]) * n[1] - (self.Z - c[1]) * n[0], (self.X - c[0]) * n[0] * s + (self.Z - c[1]) * n[1] * s
                    self.keep |= (np.abs(along) < w / 2 + 0.06) & (across > -0.1) & (across < max(w, 0.7) + 0.16)
                    self.targets.append(c + n * s * 0.62)
        for f in self.h.flights:
            q = np.stack([self.X, np.full(self.X.shape, self.y0), self.Z, np.ones(self.X.shape)], -1) @ f["M"].T
            wide = (q[..., 0] > -0.02) & (q[..., 0] < f["width"] + 0.02)
            deep = f["going"] * f["n"]
            if abs(f["y"] - self.y0) < 0.1:
                self.solid |= wide & (q[..., 2] < 0.05) & (q[..., 2] > -deep + f["going"] - 0.02)
                self.keep |= wide & (q[..., 2] >= 0.0) & (q[..., 2] < 0.85)
                foot = 0.45
            else:
                self.solid |= wide & (q[..., 2] < 0.0) & (q[..., 2] > -deep + f["going"])
                self.keep |= wide & (q[..., 2] <= -deep + 0.2) & (q[..., 2] > -deep - 0.75)
                foot = -deep - 0.3
            p = (np.linalg.inv(f["M"]) @ [f["width"] / 2, 0, foot, 1])[[0, 2]]
            if self._cell(self.inside, p):
                self.targets.append(p)
        self.solid |= self.inside & (self.head < 1.0)

    def _cell(self, grid, p):
        j, i = int((p[1] - self.z0) / STEP), int((p[0] - self.x0) / STEP)
        return 0 <= j < grid.shape[0] and 0 <= i < grid.shape[1] and bool(grid[j, i])

    def _patch(self, x, z, yaw, x0, x1, z0, z1):
        c, s = np.cos(yaw), np.sin(yaw)
        dx, dz = self.X - x, self.Z - z
        u, v = dx * c - dz * s, dx * s + dz * c
        return (u > x0) & (u < x1) & (v > z0) & (v < z1)

    def _walkable(self, solid):
        """Whether all doors, the stairs and what has to be reached are still joined."""
        if len(self.targets) < 2:
            return True
        far = ndimage.distance_transform_edt(self.inside & ~solid & (self.head > 1.7) | self._thresholds()) * STEP
        parts, _ = ndimage.label(far > BODY)
        found = set()
        for p in self.targets:
            near = np.hypot(self.X - p[0], self.Z - p[1]) < 0.34
            v = parts[near & (parts > 0)]
            if not len(v):
                return False
            found.add(int(np.bincount(v).argmax()))
        return len(found) == 1

    def _thresholds(self):
        if not hasattr(self, "_sills"):
            self._sills = np.zeros(self.inside.shape, bool)
            for w in self.walls:
                for a, b in w.doors:
                    c = w.at((a + b) / 2)
                    along, across = (self.X - c[0]) * w.t[0] + (self.Z - c[1]) * w.t[1], (self.X - c[0]) * w.n[0] + (self.Z - c[1]) * w.n[1]
                    self._sills |= (np.abs(along) < (b - a) / 2) & (across < 0.05) & (across > -0.5)
        return self._sills

    def strip(self, w, deep=0.62, high=0.92):
        """Stretches of a wall where something of this depth can stand all along."""
        s = np.arange(0.025, w.l, 0.05)
        ok = np.ones(len(s), bool)
        for d in np.arange(0.06, deep, 0.05):
            q = w.p + np.outer(s, w.t) + w.n * d
            j, i = ((q[:, 1] - self.z0) / STEP).astype(int), ((q[:, 0] - self.x0) / STEP).astype(int)
            ok &= self.inside[j, i] & ~self.solid[j, i] & ~self.keep[j, i] & (self.head[j, i] > high)
        out, at = [], None
        for k, v in enumerate(ok.tolist() + [False]):
            if v and at is None:
                at = k
            elif not v and at is not None:
                a, b = at * 0.05, min(k * 0.05, w.l)
                out.append((0.0 if a < 0.06 else a, w.l if b > w.l - 0.06 else b))
                at = None
        return [q for q in out if q[1] - q[0] > 0.6]

    def lean(self, q):
        """Tells the wall behind a piece placed by hand that it stands there."""
        yaw = q.turn
        for w in self.walls:
            if np.cos(w.yaw - yaw) < 0.99:
                continue
            d = q.at - w.p
            s = float(d @ w.t)
            if -0.05 < float(d @ w.n) < 0.35 and 0 < s < w.l:
                q.wall, q.s = w, s
                w.taken.append((s + q.box[0] - 0.02, s + q.box[1] + 0.02, 0.0, q.box[4] + 0.05))
                return

    # --- Placing ---------------------------------------------------------------------------------------------------------

    def test(self, x, z, yaw, box, clear=0.0, before=False, reach=False):
        """box: x0, x1, z0, z1, height in the frame of the piece. Returns the cells it covers, or None."""
        x0, x1, z0, z1, high = box
        m = self._patch(x, z, yaw, x0 + 0.02, x1 - 0.02, z0 + 0.02, z1 - 0.02)
        if not m.any() or (m & (~self.inside | self.solid | self.keep)).any() or self.head[m].min() < high + 0.02:
            return None
        if not before and (m & self.front).any():
            return None
        ahead = None
        if clear > 0:
            ahead = self._patch(x, z, yaw, x0 + 0.05, x1 - 0.05, z1, z1 + clear)
            if (ahead & (~self.inside | self.solid)).sum() > 0.12 * max(ahead.sum(), 1):
                return None
        extra = []
        if reach:
            c, s = np.cos(yaw), np.sin(yaw)
            u, v = ((x0 + x1) / 2, z1 + 0.40) if reach is True else reach
            extra = [np.array([x + s * v + c * u, z + c * v - s * u])]
        old = self.targets
        self.targets = old + extra
        ok = self._walkable(self.solid | m)
        if not ok:
            self.targets = old
            return None
        if ahead is not None:
            self.front |= ahead
        return m

    def put(self, name, x, z, yaw=0.0, y=0.0, seed=0, solid=None, **kw):
        """Places a piece without asking; solid: cells it covers."""
        q = self.room.put(name, float(x), float(z), float(yaw), y, seed, **kw)
        q.turn, q.at, q.wall, q.s = float(yaw), np.array([float(x), float(z)]), None, 0.0
        if solid is not None:
            self.solid |= solid
        self.placed.append((name, q))
        return q

    def box_of(self, name, seed, kw, height=None):
        a, b = size(name, seed, **kw)
        return [a[0], b[0], min(a[2], 0.0), b[2], b[1] if height is None else height]

    def wall(self, name, clear=0.55, gap=0.02, corner=0.0, centre=0.0, near=None, far=None, toward=None, under=0.0, high=None, seed=0, extra=(0.0, 0.0), before=False, reach=None, only=None, wish=None, where=None, **kw):
        """Best place against a wall. corner, centre, under: how much it likes a corner, the middle of the wall, a
        window; near, far: (point, weight); toward: (point, weight) it looks at; extra: room to its sides."""
        b = self.box_of(name, seed, kw, high)
        reach = clear >= 0.35 if reach is None else reach
        w0, w1 = b[0] - extra[0], b[1] + extra[1]
        gap -= b[2]                                 # some have their middle at the origin
        found = []
        for k, w in enumerate(self.walls):
            if w.l < w1 - w0 + 0.02 or (only is not None and not only(w)):
                continue
            for s in np.arange(-w0 + 0.02, w.l - w1, 0.06).tolist() + [w.l - w1 - 0.02]:
                a, c = s + w0, s + w1
                if not w.is_free(a, c, 0.0, min(b[4], 0.3)) and any(a < d1 + 0.08 and d0 - 0.08 < c for d0, d1 in w.doors):
                    continue
                if where is not None and not where(None, w, s):
                    continue
                score = self.rng.random() * 0.5
                blocked = False
                for s0, s1, sill, top in w.windows:
                    if a < s1 + 0.04 and s0 - 0.04 < c:
                        if b[4] > sill + 0.10:
                            blocked = True
                        score += under if b[4] <= sill + 0.10 else 0
                if blocked:
                    continue
                score += corner * (1.0 - min(min(a, w.l - c) / 0.6, 1.0)) + centre * (1.0 - abs(s + (b[0] + b[1]) / 2 - w.l / 2) / (w.l / 2))
                p = w.at(s, gap)
                m = p + w.n * (b[3] / 2)
                if near is not None:
                    score -= near[1] * np.linalg.norm(m - near[0])
                if far is not None:
                    score += far[1] * np.linalg.norm(m - far[0])
                if toward is not None:
                    d = np.asarray(toward[0]) - m
                    score += toward[1] * float(d @ w.n) / max(np.linalg.norm(d), 0.1)
                if wish is not None:
                    score += wish(m, w, s)
                found.append((score, k, s))
        for score, k, s in sorted(found, reverse=True)[:60]:
            w = self.walls[k]
            p = w.at(s, gap)
            m = self.test(p[0], p[1], w.yaw, [w0, w1, b[2], b[3], b[4]], clear, before, reach)
            if m is None:
                continue
            m = self._patch(p[0], p[1], w.yaw, b[0], b[1], -gap, b[3])
            q = self.put(name, p[0], p[1], w.yaw, 0.0, seed, m, **kw)
            w.taken.append((s + b[0] - 0.02, s + b[1] + 0.02, 0.0, b[4] + 0.05))
            q.wall, q.s, q.box, q.at = w, s, b, p
            return q
        return None

    def free(self, name, places, clear=0.0, high=None, seed=0, before=False, reach=False, grow=0.0, **kw):
        """First of the places (x, z, yaw) where it can stand."""
        b = self.box_of(name, seed, kw, high)
        g = [b[0] - grow, b[1] + grow, b[2] - grow, b[3] + grow, b[4]]
        for x, z, yaw in places:
            if self.test(x, z, yaw, g, clear, before, reach) is not None:
                q = self.put(name, x, z, yaw, 0.0, seed, self._patch(x, z, yaw, *b[:4]), **kw)
                q.box = b
                return q
        return None

    def spread(self, step=0.15):
        """Places all over the room, the most open ones first."""
        far = ndimage.distance_transform_edt(self.inside & ~self.solid & ~self.keep) * STEP
        n = max(int(step / STEP), 1)
        pts = [(far[j, i] + self.rng.random() * 0.1, self.X[j, i], self.Z[j, i]) for j in range(0, far.shape[0], n) for i in range(0, far.shape[1], n) if far[j, i] > 0.3]
        return [(x, z) for _, x, z in sorted(pts, reverse=True)]

    def hang(self, name, y=0.0, near=None, centre=0.0, above=None, seed=0, only=None, gap=0.0, wish=None, deep=False, **kw):
        """On a wall, clear of windows, doors and what stands there. above: a piece it belongs over."""
        a, b = size(name, seed, **kw)
        y0, y1 = a[1] + y, b[1] + y
        found = []
        for k, w in enumerate(self.walls):
            if w.l < b[0] - a[0] + 0.06 or (only is not None and not only(w)):
                continue
            for s in np.arange(0.05 - a[0], w.l - b[0] - 0.03, 0.05):
                if not w.is_free(s + a[0] - 0.03, s + b[0] + 0.03, y0 - 0.02, y1 + 0.02):
                    continue
                p = w.at(s, 0.08)
                j, i = int((p[1] - self.z0) / STEP), int((p[0] - self.x0) / STEP)
                if self.head[j, i] < y1 + 0.03:
                    continue
                score = self.rng.random() * 0.4 + centre * (1.0 - abs(s - w.l / 2) / (w.l / 2))
                if near is not None:
                    score -= near[1] * np.linalg.norm(w.at(s) - near[0])
                if above is not None:
                    if above.wall is not w:
                        continue
                    score -= 6.0 * abs(s - above.s - (above.box[0] + above.box[1]) / 2)
                if wish is not None:
                    score += wish(w.at(s), w, s)
                found.append((score, k, s))
        if not found:
            return None
        cells = None
        for score, k, s in sorted(found, reverse=True)[:40]:
            w = self.walls[k]
            p = w.at(s, gap)
            if not deep:
                break
            # Coats and shelves stand out from the wall: people have to get past.
            cells = self._patch(p[0], p[1], w.yaw, a[0], b[0], 0.0, b[2])
            if self._walkable(self.solid | cells):
                break
            cells = None
        if deep and cells is None:
            return None
        q = self.put(name, p[0], p[1], w.yaw, y, seed, cells, **kw)
        w.taken.append((s + a[0] - 0.05, s + b[0] + 0.05, y0 - 0.03, y1 + 0.03))
        q.wall, q.s, q.box, q.at = w, s, [a[0], b[0], 0.0, b[2], b[1]], p
        return q

    def line(self, on, items, depth=None, most=9, skip=0.0):
        """Small things in a row on top of a piece: (name, kw, half its width) in any order."""
        lo, hi = on.box[0] + 0.05, on.box[1] - 0.05
        z = (depth if depth is not None else (on.box[2] + on.box[3]) / 2)
        items = [i for i in items if self.rng.random() >= skip][:most]
        order = self.rng.permutation(len(items))
        items = [items[i] for i in order]
        while items and sum(2 * i[2] for i in items) > hi - lo:
            items.pop()
        if not items:
            return
        air = (hi - lo - sum(2 * i[2] for i in items)) / len(items)
        x = lo
        for name, kw, half in items:
            x += air / 2 + half
            kw = dict(kw)
            seed = kw.pop("seed", 0)
            on.on(name, float(x + self.rng.uniform(-0.3, 0.3) * air / 2), float(z + self.rng.uniform(-0.02, 0.03)), float(self.rng.uniform(-0.25, 0.25)), 0.0, seed, **kw)
            x += air / 2 + half
