"""Stage 3: road and rail network. Joins the designed lines into a graph, finds a
smooth height profile for everything at once, adds bridges, then grades the land."""
import heapq
import pickle

import numpy as np
import scipy.sparse as sp
from scipy.ndimage import binary_dilation, find_objects, gaussian_filter, gaussian_filter1d, label
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

import design as d
import design_roads as dr
from common import *

STEP = 2.0
SNAP = {"highway": 0, "rail": 0, "siding": 0, "slip": 14, "path": 16}
LARGE = 1e6


@njit(cache=True)
def _route(h, wet, cell, r0, c0, r1, c1, limit):
    """Least-cost path over the ground: steep grades and side slopes cost dearly."""
    rows, cols = h.shape
    cost = np.full((rows, cols), np.inf)
    came = np.full((rows, cols), -1, np.int64)
    MR = np.array([-1, -1, -1, 0, 0, 1, 1, 1, -2, -2, -1, -1, 1, 1, 2, 2])
    MC = np.array([-1, 0, 1, -1, 1, -1, 0, 1, -1, 1, -2, 2, -2, 2, -1, 1])
    heap = [(0.0, np.int64(r0 * cols + c0))]
    cost[r0, c0] = 0.0
    while len(heap) > 0:
        f, i = heapq.heappop(heap)
        r, c = i // cols, i % cols
        if r == r1 and c == c1:
            break
        if f > cost[r, c] + 1e-9:
            continue
        for k in range(16):
            a, b = r + MR[k], c + MC[k]
            if a < 1 or b < 1 or a >= rows - 1 or b >= cols - 1:
                continue
            l = cell * np.sqrt(MR[k] ** 2 + MC[k] ** 2)
            g = abs(h[a, b] - h[r, c]) / l / limit
            gx = (h[a, b + 1] - h[a, b - 1]) / (2 * cell)
            gz = (h[a + 1, b] - h[a - 1, b]) / (2 * cell)
            side = np.sqrt(gx * gx + gz * gz)
            e = l * (1.0 + 14.0 * max(0.0, g - 0.75) ** 2 + 5.0 * side + (60.0 if wet[a, b] else 0.0))
            if cost[r, c] + e < cost[a, b]:
                cost[a, b] = cost[r, c] + e
                came[a, b] = i
                heapq.heappush(heap, (cost[a, b], np.int64(a * cols + b)))
    out = [np.int64(r1 * cols + c1)]
    while out[-1] != r0 * cols + c0 and came[out[-1] // cols, out[-1] % cols] >= 0:
        out.append(came[out[-1] // cols, out[-1] % cols])
    return np.array(out[::-1])


# Sixteen directions in order round the circle, as steps in cells.
WAYS = np.array([(-2, 0), (-2, 1), (-1, 1), (-1, 2), (0, 2), (1, 2), (1, 1), (2, 1), (2, 0), (2, -1), (1, -1), (1, -2), (0, -2), (-1, -2), (-1, -1), (-2, -1)])


@njit(cache=True)
def _wind(h, wet, cell, r0, c0, r1, c1, limit, ways):
    """Like _route, but turns cost as well and none is tighter than 45 degrees a step: steep
    slopes are climbed in long traverses with wide hairpins."""
    rows, cols = h.shape
    cost = np.full((rows, cols, 16), np.inf)
    came = np.full((rows, cols, 16), -1, np.int64)
    heap = [(0.0, np.int64((r0 * cols + c0) * 16 + k)) for k in range(16)]
    cost[r0, c0, :] = 0.0
    last = np.int64(-1)
    while len(heap) > 0:
        f, i = heapq.heappop(heap)
        r, c, w = i // 16 // cols, i // 16 % cols, i % 16
        if abs(r - r1) + abs(c - c1) <= 1:
            last = i
            break
        if f > cost[r, c, w] + 1e-9:
            continue
        for t in range(-2, 3):
            k = (w + t) % 16
            a, b = r + ways[k, 0], c + ways[k, 1]
            if a < 1 or b < 1 or a >= rows - 1 or b >= cols - 1:
                continue
            l = cell * np.sqrt(ways[k, 0] ** 2 + ways[k, 1] ** 2)
            g = abs(h[a, b] - h[r, c]) / l / limit
            gx = (h[a, b + 1] - h[a, b - 1]) / (2 * cell)
            gz = (h[a + 1, b] - h[a - 1, b]) / (2 * cell)
            side = np.sqrt(gx * gx + gz * gz)
            e = l * (1.0 + 40.0 * max(0.0, g - 0.9) ** 2 + 2.0 * side + wet[a, b]) + 7.0 * abs(t)
            if f + e < cost[a, b, k]:
                cost[a, b, k] = f + e
                came[a, b, k] = i
                heapq.heappush(heap, (f + e, np.int64((a * cols + b) * 16 + k)))
    out = [last]
    while came[out[-1] // 16 // cols, out[-1] // 16 % cols, out[-1] % 16] >= 0:
        out.append(came[out[-1] // 16 // cols, out[-1] // 16 % cols, out[-1] % 16])
    return np.array(out[::-1]) // 16


def wind(a, b, limit):
    """A road up a steep slope from a to b."""
    cell, m = 8.0, N // 4
    h = gaussian_filter(load("s2_height").reshape(m, 4, m, 4).mean((1, 3)).astype(np.float64), 1.2)
    w = (load("s2_water") > load("s2_height")).reshape(m, 4, m, 4).mean((1, 3)) > 0.12
    # Rivers may be crossed, but no bend comes close to one: it might lie above the road.
    w = np.where(w, 60.0, np.where(binary_dilation(w, iterations=4), 6.0, 0.0))
    ix = lambda v: int(np.clip(round((v + HALF - 3) / cell), 2, m - 3))
    pad = int(260 / cell)
    c0, c1 = max(min(ix(a[0]), ix(b[0])) - pad, 0), min(max(ix(a[0]), ix(b[0])) + pad, m)
    r0, r1 = max(min(ix(a[1]), ix(b[1])) - pad, 0), min(max(ix(a[1]), ix(b[1])) + pad, m)
    path = _wind(h[r0:r1, c0:c1], w[r0:r1, c0:c1], cell, ix(a[1]) - r0, ix(a[0]) - c0, ix(b[1]) - r0, ix(b[0]) - c0, limit, WAYS)
    cols = c1 - c0
    q = np.column_stack([(path % cols + c0) * cell - HALF + 3, (path // cols + r0) * cell - HALF + 3]).astype(float)
    q = gaussian_filter1d(resample(q, 6.0), 1.8, axis=0, mode="nearest")
    return [tuple(v) for v in resample(q, 18.0)[1:-1]]


_coarse = {}


def route(points, limit, span):
    """Replace the legs span[0]..span[1] of a control polyline by routed ones."""
    if not _coarse:
        c = 8
        h = load("s2_height")
        w = load("s2_water") > h
        n = N // c * c
        _coarse["h"] = h[:n, :n].reshape(n // c, c, n // c, c).mean((1, 3)).astype(np.float64)
        _coarse["w"] = w[:n, :n].reshape(n // c, c, n // c, c).mean((1, 3)) > 0.12
    h, w, cell = _coarse["h"], _coarse["w"], 16.0
    m = h.shape[0]
    out = [points[0]]
    for i in range(len(points) - 1):
        a, b = points[i], points[i + 1]
        if not (span[0] <= i < span[1]):
            out.append(b)
            continue
        pad = 420.0
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        ix = lambda v: int(np.clip(round((v + HALF - 7) / cell), 1, m - 2))
        c0, c1, r0, r1 = max(ix(x0 - pad) - 1, 0), min(ix(x1 + pad) + 2, m), max(ix(z0 - pad) - 1, 0), min(ix(z1 + pad) + 2, m)
        path = _route(h[r0:r1, c0:c1], w[r0:r1, c0:c1], cell, ix(a[1]) - r0, ix(a[0]) - c0, ix(b[1]) - r0, ix(b[0]) - c0, limit)
        cols = c1 - c0
        q = np.column_stack([(path % cols + c0) * cell - HALF + 7, (path // cols + r0) * cell - HALF + 7]).astype(float)
        if len(q) > 6:
            q = gaussian_filter1d(q, 1.6, axis=0, mode="nearest")
            q = resample(q, 34.0)
            out.extend(map(tuple, q[1:-1]))
        out.append(b)
    return out


def bend(p, i, j, corner=None):
    """Replaces the samples i..j by one curve that leaves and arrives in the old directions."""
    i, j = max(i, 1), min(j, len(p) - 2)
    a, b = p[i, :2], p[j, :2]
    t = np.linspace(0, 1, max(int(np.hypot(*(b - a)) / STEP), 6) + 1)[:, None]
    if corner is None:
        out, back = a - p[i - 1, :2], p[j + 1, :2] - b
        k = np.hypot(*(b - a))
        out, back = out / np.hypot(*out) * k, back / np.hypot(*back) * k
        q = (2 * t ** 3 - 3 * t ** 2 + 1) * a + (t ** 3 - 2 * t ** 2 + t) * out + (3 * t ** 2 - 2 * t ** 3) * b + (t ** 3 - t ** 2) * back
    else:
        q = (1 - t) ** 2 * a + 2 * t * (1 - t) * corner + t ** 2 * b
    return resample(np.vstack([p[:i, :2], q, p[j + 1:, :2]]), STEP)


def straighten(p, name):
    """Routed roads must pass their design points exactly. Where one lies off the best way, the road
    ran up to it and back on its own tracks, or turned on the spot: such spurs are cut off and
    sharp corners rounded."""
    p = resample(p[:, :2], STEP)
    while True:
        pairs = [(min(q), max(q)) for q in cKDTree(p).query_pairs(9.0) if 14 < abs(q[0] - q[1]) < 200]
        if not pairs:
            break
        i, j = max(pairs, key=lambda q: q[1] - q[0])
        log(f"  {name}: spur of {(j - i) * STEP:.0f} m cut off at {p[(i + j) // 2].round()}")
        p = bend(p, i - 15, j + 15)
    while True:
        v = np.diff(p, axis=0)
        v /= np.maximum(np.hypot(*v.T), 1e-9)[:, None]
        turn = (v[4:] * v[:-4]).sum(1)
        k = int(np.argmin(turn)) + 2
        if turn.min() > 0.5:
            return p
        log(f"  {name}: corner of {np.degrees(np.arccos(turn.min())):.0f} degrees rounded at {p[k].round()}")
        p = bend(p, k - 9, k + 9, p[k])


class Road:
    def __init__(self, spec, index):
        self.name, self.kind, self.index = spec["name"], spec["kind"], index
        self.spec = spec
        self.k = dr.KINDS[self.kind]
        self.half = self.k["half"]
        self.closed = bool(spec.get("closed"))
        pts = spec["pts"]
        if "route" in spec:
            pts = route(pts, self.k["grade"], spec["route"])
        elif "wind" in spec:
            limit, first = spec["wind"]
            legs = [list(pts[:first + 1])] + [wind(p, q, limit) + [q] for p, q in zip(pts[first:-1], pts[first + 1:])]
            pts = [p for leg in legs for p in leg]
        pts = np.array(pts, float)
        if self.closed:
            p = catmull(pts, STEP, closed=True)
            p[-1] = p[0]
        else:
            p = catmull(pts, STEP)
            if ("route" in spec or "wind" in spec) and not PLAN:
                p = straighten(p, self.name)
        self.p = p
        self.nodes = {}          # sample index -> node id
        self.bridges = []

    def s(self):
        return arclength(self.p)


def nearest_on(p, x, z):
    a, b = p[:-1, :2], p[1:, :2]
    q = np.array([x, z])
    ab = b - a
    t = np.clip(((q - a) * ab).sum(1) / np.maximum((ab ** 2).sum(1), 1e-9), 0, 1)
    c = a + ab * t[:, None]
    dist = np.hypot(*(c - q).T)
    i = int(np.argmin(dist))
    return dist[i], i + t[i], c[i]


def snap_ends(roads):
    for r in roads:
        if r.closed:
            continue
        reach = SNAP.get(r.kind, 30)
        for end in (0, -1):
            x, z = r.p[end, :2]
            best = None
            for o in roads:
                if o is r or o.kind in ("highway", "rail", "siding", "slip", "path") or (r.kind == "highway"):
                    continue
                dist, i, c = nearest_on(o.p, x, z)
                if dist < reach and (best is None or dist < best[0]):
                    best = (dist, o, c)
            if best is None:
                continue
            shift = best[2] - r.p[end, :2]
            s = r.s()
            u = s if end == 0 else s[-1] - s
            fall = smoothstep(max(30.0, 4 * best[0]), 0, u)
            r.p[:, 0] += shift[0] * fall
            r.p[:, 1] += shift[1] * fall
            r.p[end, :2] = best[2]
        r.p = resample(r.p, STEP)


def crossings(p, q):
    """All intersections of two polylines as (index in p, index in q, x, z)."""
    out = []
    pb = (p[:, 0].min(), p[:, 0].max(), p[:, 1].min(), p[:, 1].max())
    qb = (q[:, 0].min(), q[:, 0].max(), q[:, 1].min(), q[:, 1].max())
    if pb[0] > qb[1] or qb[0] > pb[1] or pb[2] > qb[3] or qb[2] > pb[3]:
        return out
    d1 = np.diff(p[:, :2], axis=0)
    d2 = np.diff(q[:, :2], axis=0)
    for i in range(len(d1)):
        a = p[i, :2]
        w = q[:-1, :2] - a
        den = d1[i, 0] * d2[:, 1] - d1[i, 1] * d2[:, 0]
        ok = np.abs(den) > 1e-9
        t = np.where(ok, (w[:, 0] * d2[:, 1] - w[:, 1] * d2[:, 0]) / np.where(ok, den, 1), -1)
        u = np.where(ok, (w[:, 0] * d1[i, 1] - w[:, 1] * d1[i, 0]) / np.where(ok, den, 1), -1)
        for j in np.nonzero((t >= 0) & (t < 1) & (u >= 0) & (u < 1))[0]:
            c = a + d1[i] * t[j]
            out.append((i + t[j], j + u[j], c[0], c[1]))
    return out


def insert_point(p, idx, xz):
    """Make sample round(idx) pass exactly through xz. Returns the sample index."""
    i = int(round(idx))
    i = min(max(i, 0), len(p) - 1)
    p[i, :2] = xz
    return i


def build_graph(roads):
    """Nodes at joined ends and level crossings of roads."""
    nodes = []

    def node_for(x, z):
        for i, n in enumerate(nodes):
            if np.hypot(n[0] - x, n[1] - z) < 5.0:
                return i
        nodes.append((x, z))
        return len(nodes) - 1

    grade = []          # grade separated: (upper road, index, lower road, index)
    level = []          # rail over road at the same height
    drivable = [r for r in roads if r.kind not in ("rail", "siding")]
    for a in range(len(drivable)):
        r = drivable[a]
        if not r.closed:
            for end in (0, len(r.p) - 1):
                n = node_for(*r.p[end, :2])
                r.nodes[end] = n
    for a in range(len(roads)):
        for b in range(a + 1, len(roads)):
            r, q = roads[a], roads[b]
            for i, j, x, z in crossings(r.p, q.p):
                kinds = {r.kind, q.kind}
                if "siding" in kinds:
                    continue
                if "highway" in kinds:
                    h, o = (r, q) if r.kind == "highway" else (q, r)
                    hi, oi = (i, j) if r.kind == "highway" else (j, i)
                    if o.kind == "slip":
                        continue
                    if h.name in o.spec.get("under", []):
                        grade.append((h, hi, o, oi))
                    else:
                        grade.append((o, oi, h, hi))
                    continue
                if "rail" in kinds:
                    t, o = (r, q) if r.kind == "rail" else (q, r)
                    ti, oi = (i, j) if r.kind == "rail" else (j, i)
                    level.append((t, ti, o, oi))
                    continue
                n = node_for(x, z)
                for o, k in ((r, i), (q, j)):
                    # Two roads that meet at an end may cross there twice.
                    if PLAN or not any(m == n and abs(e - k) < 4 for e, m in o.nodes.items()):
                        o.nodes[insert_point(o.p, k, nodes[n])] = n
    # Ends that sit on another road: give that road the node too.
    for r in drivable:
        if r.closed:
            continue
        for end in (0, len(r.p) - 1):
            n = r.nodes[end]
            x, z = nodes[n]
            r.p[end, :2] = (x, z)
            for o in drivable:
                if o is r or o.kind in ("highway",):
                    continue
                if n in o.nodes.values():
                    continue
                dist, i, _ = nearest_on(o.p, x, z)
                if dist < 6.0:
                    o.nodes[insert_point(o.p, i, (x, z))] = n
    # Slip roads merge with the highway: a graph link, no new geometry.
    links = []
    hw = [r for r in drivable if r.kind == "highway"]
    for r in drivable:
        if r.kind != "slip":
            continue
        end = len(r.p) - 1
        for h in hw:
            dist, i, _ = nearest_on(h.p, *r.p[end, :2])
            if dist < 30:
                hi = int(round(i))
                n = h.nodes.get(hi)
                if n is None:
                    nodes.append(tuple(h.p[hi, :2]))
                    n = len(nodes) - 1
                    h.nodes[hi] = n
                links.append((r.nodes[end], n, r, end, h, hi))
    return nodes, grade, level, links


def standing(water, h):
    """Pools and ponds: every sheet of water of one level that no stream feeds."""
    lab, count = label((water > -1000) & (water > h - 0.05))
    out = []
    for i, box in enumerate(find_objects(lab)):
        m = lab[box] == i + 1
        lv = water[box][m]
        if m.sum() < 20000 and lv.max() - lv.min() < 0.02:
            box = tuple(slice(max(q.start - 6, 0), min(q.stop + 6, N)) for q in box)
            out.append((box, lab[box] == i + 1, float(lv.max())))
    return out


def drain(h, water, roads):
    """Fills pools that lie on a slope or in the way of the railway."""
    marsh = load("s2_marsh")
    h, water = h.copy(), water.copy()
    line = PolylineField(12.0)
    for r in roads:
        if r.kind == "rail":
            line.add(r.p[:, :2])
    gone = 0
    for box, m, lv in standing(water, h):
        g = h[box]
        ring = binary_dilation(m, iterations=4) & ~m
        slope = marsh[box][m].max() > 0.25 and (g[ring].max() - lv > 3.0 or lv - g[ring].min() > 1.0)
        if not slope and line.dist[box][m].min() > 11.0:
            continue
        hole = binary_dilation(m, iterations=3)
        q = np.where(hole, g[ring].mean(), g).astype(np.float64)
        for _ in range(400):
            q[1:-1, 1:-1] = np.where(hole[1:-1, 1:-1], 0.25 * (q[2:, 1:-1] + q[:-2, 1:-1] + q[1:-1, 2:] + q[1:-1, :-2]), q[1:-1, 1:-1])
        h[box] = q
        water[box] = np.where(hole, -1e5, water[box])
        gone += 1
    log(gone, "pools drained")
    return h, water


def stop_at_shore(roads, h, water):
    """A track that leads to a lake ends beside it, not in it."""
    for r in roads:
        if r.kind != "track":
            continue
        deep = sample(water, r.p[:, 0], r.p[:, 1]) > sample(h, r.p[:, 0], r.p[:, 1]) - 0.05
        k = len(r.p)
        while k > 20 and deep[k - 6:k].any():
            k -= 1
        if k < len(r.p):
            log(f"  {r.name} ends {(len(r.p) - k) * STEP:.0f} m earlier, at the water")
            r.p = r.p[:k]


def causeways(roads, h, water):
    """Tracks through the marsh run on low banks, a step above the pools beside them."""
    pools = np.full(h.shape, -1e5, np.float32)
    for box, m, lv in standing(water, h):
        pools[box] = np.where(m, lv, pools[box])
    for r in roads:
        if r.kind not in ("track", "gravel", "lane"):
            continue
        t = np.gradient(r.p[:, :2], axis=0)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        need = np.full(len(r.p), -1e5)
        for o in np.arange(-r.half - 13, r.half + 13.1, 1.0):
            c = np.clip(np.round((r.p[:, 0] - t[:, 1] * o + HALF) / CELL).astype(int), 0, N - 1)
            k = np.clip(np.round((r.p[:, 1] + t[:, 0] * o + HALF) / CELL).astype(int), 0, N - 1)
            need = np.maximum(need, pools[k, c] + 0.42)
        if (need <= r.h).all():
            continue
        s = r.s()
        up = np.max(need[None, :] - 0.06 * np.abs(s[:, None] - s[None, :]), axis=1)
        new = np.maximum(r.h, up)
        soft = gaussian_filter1d(new, 3.0)
        log(f"  {r.name}: raised by up to {(new - r.h).max():.1f} m on {(new > r.h + 0.02).sum() * STEP:.0f} m beside pools")
        r.h = np.maximum(np.where(new > r.h, soft, r.h), need)


def solve_heights(roads, grade, level, links, courses, terrain, water):
    offs = np.cumsum([0] + [len(r.p) for r in roads])
    total = offs[-1]
    target = np.zeros(total)
    wd = np.ones(total)
    rows, cols, vals, rhs = [], [], [], []
    eq = 0

    def add(idx, coef, value, weight):
        nonlocal eq
        for i, c in zip(idx, coef):
            rows.append(eq)
            cols.append(i)
            vals.append(c * weight)
        rhs.append(value * weight)
        eq += 1

    for r, o in zip(roads, offs):
        p = r.p
        if r.kind == "siding":
            wd[o:o + len(p)] = 1.0
        tan = np.gradient(p[:, :2], axis=0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-9)
        nrm = np.column_stack([-tan[:, 1], tan[:, 0]])
        w = r.half + (9.2 if r.kind == "highway" else 0)
        t = np.mean([sample(terrain, p[:, 0] + nrm[:, 0] * k, p[:, 1] + nrm[:, 1] * k) for k in (-w, -w / 2, 0, w / 2, w)], axis=0)
        target[o:o + len(p)] = t
        r.ground = t
        lam = r.k["smooth"]
        ws = (lam / (2 * np.pi * STEP)) ** 2
        n = len(p)
        i = np.arange(1, n - 1) + o
        e = np.arange(len(i)) + eq
        rows.extend(np.repeat(e, 3))
        cols.extend(np.column_stack([i - 1, i, i + 1]).ravel())
        vals.extend(np.tile([ws, -2 * ws, ws], len(i)))
        rhs.extend(np.zeros(len(i)))
        eq += len(i)
        if r.closed:
            add([o, o + n - 1], [1, -1], 0, LARGE ** 0.5)
            add([o + n - 2, o, o + 1], [ws, -2 * ws, ws], 0, 1)
    # Shared nodes.
    seen = {}
    for r, o in zip(roads, offs):
        for i, n in r.nodes.items():
            if n in seen:
                add([seen[n], o + i], [1, -1], 0, 300)
            else:
                seen[n] = o + i
    off = {id(r): o for r, o in zip(roads, offs)}
    for a, b, r, i, h, hi in links:
        add([off[id(r)] + i, off[id(h)] + hi], [1, -1], 0, 200)
    for t, ti, r, ri in level:
        for k in (-2, -1, 0, 1, 2):
            add([off[id(t)] + int(round(ti)), off[id(r)] + min(max(int(round(ri)) + k, 0), len(r.p) - 1)], [1, -1], 0, 60)
    for up, ui, lo, li in grade:
        gap = 6.4 if lo.kind == "highway" else 5.6
        i, j = off[id(up)] + int(round(ui)), off[id(lo)] + int(round(li))
        reach = 8 if lo.kind == "highway" else 3
        for k in range(-reach, reach + 1, 2):
            add([i + k, j], [1, -1], gap, 120)
        far = int((84 if lo.kind == "highway" else 60) / STEP)
        wd[max(off[id(up)], i - far):i + far] = 0.0
        if lo.kind != "highway":
            wd[max(off[id(lo)], j - far):j + far] = 0.02
        half = (17.5 if lo.kind == "highway" else lo.half + 1.2)
        ang = angle_between(up.p, ui, lo.p, li)
        up.bridges.append(dict(at=ui, half=half / ang + 2.0, over=lo.name, style="overpass" if lo.kind == "highway" else "underpass",
                               lower=(lo, li), angle=ang))
    # Water.
    for r, o in zip(roads, offs):
        if r.spec.get("bridge") == "dam":
            c = np.array(d.DAM["center"])
            u = np.array(d.DAM["axis"])
            a = np.abs((r.p[:, :2] - c) @ u)
            on = a < d.DAM["length"] / 2 + 8
            for i in np.nonzero(on)[0]:
                add([o + i], [1], d.DAM["crest"], 60)
            wd[o + np.nonzero(on)[0]] = 0
            r.dam = on
            continue
        for name, c in courses.items():
            for i, j, x, z in crossings(r.p, c):
                j0 = min(int(j), len(c) - 1)
                lv, hw = c[j0, 2], c[j0, 3]
                big = name in ("corrow", "upper")
                ang = angle_between(r.p, i, c, j)
                clear = {True: 4.6, False: 1.35}[big]
                if r.kind in ("rail", "highway"):
                    clear = 6.0 if big else 2.4
                if r.kind == "path":
                    clear = 3.4 if big else 0.9
                if r.kind in ("track", "gravel") and not big:
                    clear = 1.0
                if name == "upper":
                    clear = 2.6
                half = (hw + (4.5 if big else 1.5)) / ang
                i0 = o + int(round(i))
                k = int(np.ceil(half / STEP)) + 1
                for m in range(max(i0 - k, o), min(i0 + k, o + len(r.p) - 1) + 1):
                    add([m], [1], max(lv + clear, 0), 25)
                far = k + int((26 if big else 7) / STEP)
                wd[max(o, i0 - far):min(i0 + far, o + len(r.p))] *= 0.03
                r.bridges.append(dict(at=i, half=half, over=name, style="river" if big else "stream", level=lv, water_half=hw, angle=ang))
    A0 = (rows, cols, vals, rhs, eq)
    h = None
    for it in range(14):
        rr = np.concatenate([np.array(rows), np.arange(total) + eq])
        cc = np.concatenate([np.array(cols), np.arange(total)])
        w = np.sqrt(wd) + 1e-4
        vv = np.concatenate([np.array(vals, float), w])
        A = sp.csr_matrix((vv, (rr, cc)), shape=(eq + total, total))
        b = np.concatenate([np.array(rhs, float), target * w])
        h = spsolve((A.T @ A).tocsc(), A.T @ b)
        worst = 0.0
        for r, o in zip(roads, offs):
            if r.kind == "siding":
                continue
            g = np.abs(np.gradient(h[o:o + len(r.p)], STEP))
            lim = r.k["grade"]
            over = np.clip(g / lim / 0.92, 1.0, 3.0)
            m = gaussian_filter(over, 40 if r.kind in ("highway", "rail") else 8)
            worst = max(worst, float((g / lim).max()))
            wd[o:o + len(r.p)] /= np.where(m > 1.01, m ** (1.5 if r.kind == "rail" else 3), 1.0)
        log(f"  heights pass {it + 1}: steepest is {worst:.2f} x its limit")
    for r, o in zip(roads, offs):
        r.h = h[o:o + len(r.p)].copy()
    line = next((r for r in roads if r.kind == "rail"), None)
    for r in roads:
        if r.kind == "siding":
            r.h = np.array([np.interp(nearest_on(line.p, *q[:2])[1], np.arange(len(line.p)), line.h) for q in r.p]) - 0.02


def angle_between(p, i, q, j):
    a = p[min(int(i) + 1, len(p) - 1), :2] - p[int(min(i, len(p) - 2)), :2]
    b = q[min(int(j) + 1, len(q) - 1), :2] - q[int(min(j, len(q) - 2)), :2]
    c = abs(a[0] * b[1] - a[1] * b[0]) / max(np.hypot(*a) * np.hypot(*b), 1e-9)
    return max(c, 0.35)


FLAT = {"highway": 17.0, "slip": 4.4, "rail": 3.6, "siding": 3.4, "main": 5.2, "country": 4.0, "high_street": 7.2, "street": 5.6, "lane": 2.6,
        "yard": 6.0, "gravel": 2.5, "track": 1.9, "path": 1.1}
SLOPE = {"highway": 0.42, "slip": 0.45, "rail": 0.55, "siding": 0.3, "main": 0.40, "country": 0.36, "high_street": 0.10, "street": 0.12,
         "lane": 0.40, "yard": 0.12, "gravel": 0.36, "track": 0.30, "path": 0.35}


def grade_land(h, roads, water):
    """Cut and fill so that every road sits in the ground, low ranks first."""
    order = sorted(roads, key=lambda r: r.k["rank"])
    h = h.copy()
    for r in order:
        p, rh = r.p, r.h
        flat, slope = FLAT[r.kind], SLOPE[r.kind]
        reach = flat + (90.0 if r.kind in ("highway", "rail") else 46.0)
        pad = reach + 4
        c0, c1 = np.clip([int((p[:, 0].min() - pad + HALF) / CELL), int((p[:, 0].max() + pad + HALF) / CELL) + 2], 0, N)
        r0, r1 = np.clip([int((p[:, 1].min() - pad + HALF) / CELL), int((p[:, 1].max() + pad + HALF) / CELL) + 2], 0, N)
        s = (slice(r0, r1), slice(c0, c1))
        f = PolylineField(reach, -HALF + c0 * CELL, -HALF + r0 * CELL, CELL, r1 - r0, c1 - c0)
        f.add(p[:, :2])
        near = f.dist < reach
        lv = np.interp(f.idx, np.arange(len(p)), rh)
        off = np.zeros(len(p), bool)
        for b in r.bridges:
            k = b["half"] / STEP
            i0, i1 = int(np.floor(b["at"] - k)), int(np.ceil(b["at"] + k))
            off[max(i0, 0):i1 + 1] = True
        if hasattr(r, "dam"):
            # Behind the end of the wall the lane lies in the hillside again.
            off |= r.dam if PLAN else r.dam & (r.ground < r.h - 0.3)
        if getattr(r, "tunnel", None) is not None:
            off[r.tunnel:] = True
        gone = np.interp(f.idx, np.arange(len(p)), off.astype(float)) > 0.5
        g = h[s]
        o = np.maximum(f.dist - flat, 0)
        # Gentle first metre, then the full batter.
        reachup = np.where(o < 3, o * slope * 0.5, slope * (o - 1.5)) + (0.0011 * o * o if slope < 0.2 else 0)
        crown = lv - 0.02
        if r.kind in ("country", "main", "lane"):
            crown = crown - 0.10 * smoothstep(r.half + 0.4, flat, f.dist)
        if r.k["walk"] > 0:
            crown = crown + 0.10 * smoothstep(r.half + 0.2, r.half + r.k["walk"], f.dist)
        if r.kind == "highway":
            crown = crown - 0.35 * np.clip(1 - f.dist / 2.6, 0, 1)
        out = np.clip(g, crown - reachup, crown + reachup)
        h[s] = np.where(near & ~gone, out, g).astype(np.float32)
    return h


# Decks reach further than the opening they span: the ground is a grid of 2 m and needs up to
# 2.8 m to rise from the bank to the road (see approaches.py).
REACH = dict(river=4.0, stream=4.0, underpass=7.6)


def deck_half(r, b, g):
    """Half the length of a deck. One across the trunk road ends where the slopes of the cutting
    have come up to its own road."""
    if b["style"] in REACH:
        return b["half"] + REACH[b["style"]]
    s = r.s()
    most = b["half"]
    t = np.gradient(r.p[:, :2], axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    for side in (-1, 1):
        q = np.arange(b["half"], 70.0, 0.5)
        at = b["at"] * STEP + side * q
        x, z, tx, tz, h = (np.interp(at, s, v) for v in (r.p[:, 0], r.p[:, 1], t[:, 0], t[:, 1], r.h))
        low = np.min([sample(g, x - tz * o, z + tx * o) for o in (-r.half - 0.8, 0.0, r.half + 0.8)], axis=0)
        gap = np.nonzero(h - low > 0.25)[0]
        if len(gap):
            most = max(most, float(q[gap[-1]]) + 2.5)
    return most


def dam_deck(r):
    """The road along the top of the dam counts as a bridge. Positions are in metres."""
    if r.spec.get("bridge") != "dam":
        return []
    lo, hi = d.DAM["deck"]
    return [dict(at=(lo + hi) / 2, half=(hi - lo) / 2, open=(hi - lo) / 2, over="dam", style="dam", angle=1.0, level=d.ISLEY_LEVEL, water_half=None)]


def main():
    h = load("s2_height")
    water = load("s2_water")
    z = np.load(cache_path("s2_courses.npz"))
    courses = {k.replace("_", " "): z[k] for k in z.files}
    specs = (dr.planned() if PLAN else list(dr.R)) + [dict(name=f"Siding {i + 1}", kind="siding", pts=p) for i, p in enumerate(dr.SIDINGS)]
    roads = [Road(s, i) for i, s in enumerate(specs)]
    snap_ends(roads)
    if not PLAN:
        h, water = drain(h, water, roads)
        stop_at_shore(roads, h, water)
    nodes, grade, level, links = build_graph(roads)
    log(len(roads), "roads,", len(nodes), "nodes,", len(grade), "grade separations,", len(level), "level crossings")
    solve_heights(roads, grade, level, links, courses, h, water)
    # The line runs into the western hills through a tunnel.
    line = next(r for r in roads if r.kind == "rail")
    deep = (line.ground - line.h > 12.5) & (line.p[:, 0] < -2720)
    line.tunnel = int(np.argmax(deep)) if deep.any() else None
    if line.tunnel:
        log("tunnel portal at", line.p[line.tunnel].round(1), "rail", round(float(line.h[line.tunnel]), 1), "ground", round(float(line.ground[line.tunnel]), 1))
    if not PLAN:
        causeways(roads, h, water)
    g = grade_land(h, roads, water)
    for r in roads:
        for b in r.bridges:
            b["deck"] = deck_half(r, b, g)
    # Water wins over embankments.
    import s2_water as w2
    keep = water.copy()
    for name in d.STREAMS:
        w2.carve(g, water, courses[name], "stream")
    w2.carve(g, water, courses["corrow"], "river")
    water = np.maximum(water, keep)
    save("s3_height", g.astype(np.float32))
    save("s3_water", water.astype(np.float32))
    out = []
    for r in roads:
        out.append(dict(name=r.name, kind=r.kind, p=r.p[:, :2].copy(), h=r.h, ground=r.ground, closed=r.closed, nodes=dict(r.nodes), half=r.half,
                        tunnel=getattr(r, "tunnel", None), spec={k: v for k, v in r.spec.items() if k != "pts"},
                        bridges=dam_deck(r) + [dict(at=float(b["at"]) * STEP, half=b["deck"], open=b["half"], over=b["over"], style=b["style"], angle=b["angle"], level=b.get("level"),
                                      water_half=b.get("water_half")) for b in r.bridges]))
    lv = [dict(rail=t.name, ri=float(ti), road=r.name, i=float(i), pos=tuple(r.p[int(round(i)), :2]), h=float(r.h[int(round(i))])) for t, ti, r, i in level]
    pickle.dump(dict(roads=out, nodes=nodes, links=[(a, b) for a, b, *_ in links], level=lv, metres=True), open(cache_path("s3_network.pkl"), "wb"))
    tot = {}
    for r in roads:
        tot[r.kind] = tot.get(r.kind, 0) + r.s()[-1]
        for b in r.bridges:
            i = int(round(min(max(b["at"], 0), len(r.p) - 1)))
            print(f"   bridge {r.name:22s} over {b['over']:20s} {b['deck'] * 2:5.1f} m  deck {r.h[i]:6.1f}  under {b.get('level') or 0:6.1f}")
    log({k: round(v / 1000, 1) for k, v in tot.items()}, "km")


if __name__ == "__main__":
    main()
