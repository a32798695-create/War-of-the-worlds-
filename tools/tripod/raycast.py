"""Fast closest-hit rays against triangles, for occlusion and texture baking.

A bounding volume hierarchy built by the binned surface area heuristic, compiled
by numba and run on all cores.
"""
import math
import os

import numba
import numpy as np

numba.set_num_threads(max(1, min(numba.config.NUMBA_NUM_THREADS, int(os.environ.get("BAKE_THREADS", "4")))))
BINS = 12


class Scene:
    """Triangles (n, 3, 3) with one integer group each (for filtered rays)."""

    def __init__(self, tris, group=None):
        t = np.asarray(tris, np.float64)
        self.order, self.box, self.first, self.count = _build(t.min(1), t.max(1), t.mean(1))
        t = t[self.order]
        self.group = np.zeros(len(t), np.int32) if group is None else np.asarray(group, np.int32)[self.order]
        self.a, self.e1, self.e2 = t[:, 0].copy(), (t[:, 1] - t[:, 0]).copy(), (t[:, 2] - t[:, 0]).copy()

    def closest(self, o, d, far, group=None, front=False):
        """Distance and triangle index per ray, (inf, -1) for a miss. `front`
        ignores faces seen from behind."""
        o, d = np.asarray(o, np.float64), np.asarray(d, np.float64)
        far = np.broadcast_to(np.asarray(far, np.float64), (len(o),)).copy()
        g = np.full(len(o), -1, np.int32) if group is None else np.asarray(group, np.int32)
        t, i = _closest(o, d, far, g, front, self.box, self.first, self.count, self.a, self.e1, self.e2, self.group)
        return t, np.where(i >= 0, self.order[i], -1)

    def occlusion(self, pos, nrm, rays, dist, bias=0.012):
        """1 where nothing is near, 0 where every direction is blocked close by."""
        i = np.arange(rays) + 0.5
        r = np.sqrt(i / rays)
        a = i * 2.399963229728653
        dirs = np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - i / rays)], 1)
        turn = np.random.default_rng(3).random(len(pos)) * 2 * math.pi
        return _occlusion(np.asarray(pos, np.float64), np.asarray(nrm, np.float64), dirs, turn, dist, bias, self.box, self.first, self.count, self.a, self.e1, self.e2)


@numba.njit(cache=True)
def _build(lo, hi, cen):
    n = len(lo)
    order = np.arange(n)
    box = np.empty((2 * n + 1, 6))
    first, count = np.zeros(2 * n + 1, np.int64), np.zeros(2 * n + 1, np.int64)
    todo = np.empty((256, 3), np.int64)
    todo[0] = (0, 0, n)
    top, used = 1, 1
    bn = np.empty(BINS, np.int64)
    bb = np.empty((BINS, 6))
    right = np.empty(BINS)
    while top > 0:
        top -= 1
        node, s, e = todo[top]
        b = box[node]
        b[:3], b[3:] = 1e18, -1e18
        cl, ch = np.full(3, 1e18), np.full(3, -1e18)
        for q in range(s, e):
            i = order[q]
            for x in range(3):
                b[x], b[x + 3] = min(b[x], lo[i, x]), max(b[x + 3], hi[i, x])
                cl[x], ch[x] = min(cl[x], cen[i, x]), max(ch[x], cen[i, x])
        size = b[3:] - b[:3]
        area = size[0] * size[1] + size[1] * size[2] + size[2] * size[0]
        best, axis, cut = 1e30, -1, 0
        if e - s > 2:
            for x in range(3):
                if ch[x] - cl[x] < 1e-6:
                    continue
                k = BINS * 0.99999 / (ch[x] - cl[x])
                bn[:] = 0
                bb[:, :3], bb[:, 3:] = 1e18, -1e18
                for q in range(s, e):
                    i = order[q]
                    c = int((cen[i, x] - cl[x]) * k)
                    bn[c] += 1
                    for y in range(3):
                        bb[c, y], bb[c, y + 3] = min(bb[c, y], lo[i, y]), max(bb[c, y + 3], hi[i, y])
                acc = np.array([1e18, 1e18, 1e18, -1e18, -1e18, -1e18])
                m = 0
                for c in range(BINS - 1, 0, -1):
                    m += bn[c]
                    for y in range(3):
                        acc[y], acc[y + 3] = min(acc[y], bb[c, y]), max(acc[y + 3], bb[c, y + 3])
                    w = np.maximum(acc[3:] - acc[:3], 0.0)
                    right[c] = m * (w[0] * w[1] + w[1] * w[2] + w[2] * w[0]) if m else 1e30
                acc = np.array([1e18, 1e18, 1e18, -1e18, -1e18, -1e18])
                m = 0
                for c in range(BINS - 1):
                    m += bn[c]
                    for y in range(3):
                        acc[y], acc[y + 3] = min(acc[y], bb[c, y]), max(acc[y + 3], bb[c, y + 3])
                    if m == 0 or m == e - s:
                        continue
                    w = np.maximum(acc[3:] - acc[:3], 0.0)
                    cost = m * (w[0] * w[1] + w[1] * w[2] + w[2] * w[0]) + right[c + 1]
                    if cost < best:
                        best, axis, cut = cost, x, c
        if axis < 0 or (e - s <= 6 and best >= area * (e - s - 0.9)):
            first[node], count[node] = s, e - s
            continue
        k = BINS * 0.99999 / (ch[axis] - cl[axis])
        i, j = s, e - 1
        while i <= j:
            if int((cen[order[i], axis] - cl[axis]) * k) <= cut:
                i += 1
            else:
                order[i], order[j] = order[j], order[i]
                j -= 1
        first[node], count[node] = used, 0
        todo[top] = (used, s, i)
        todo[top + 1] = (used + 1, i, e)
        top += 2
        used += 2
    return order, box[:used].copy(), first[:used].copy(), count[:used].copy()


@numba.njit(cache=True, fastmath=True)
def _enter(box, i, ox, oy, oz, ix, iy, iz, best):
    a, b = (box[i, 0] - ox) * ix, (box[i, 3] - ox) * ix
    lo, hi = min(a, b), max(a, b)
    a, b = (box[i, 1] - oy) * iy, (box[i, 4] - oy) * iy
    lo, hi = max(lo, min(a, b)), min(hi, max(a, b))
    a, b = (box[i, 2] - oz) * iz, (box[i, 5] - oz) * iz
    lo, hi = max(lo, min(a, b), 0.0), min(hi, max(a, b), best)
    return lo if lo <= hi else 1e30


@numba.njit(cache=True)
def _trace(ox, oy, oz, dx, dy, dz, far, group, front, box, first, count, a, e1, e2, groups, stack):
    ix = 1.0 / (dx if abs(dx) > 1e-12 else 1e-12)
    iy = 1.0 / (dy if abs(dy) > 1e-12 else 1e-12)
    iz = 1.0 / (dz if abs(dz) > 1e-12 else 1e-12)
    best, hit = far, -1
    if _enter(box, 0, ox, oy, oz, ix, iy, iz, best) > best:
        return best, hit
    stack[0] = 0
    n = 1
    while n > 0:
        n -= 1
        i = stack[n]
        if count[i] > 0:
            for k in range(first[i], first[i] + count[i]):
                if group >= 0 and groups[k] != group:
                    continue
                px = dy * e2[k, 2] - dz * e2[k, 1]
                py = dz * e2[k, 0] - dx * e2[k, 2]
                pz = dx * e2[k, 1] - dy * e2[k, 0]
                det = e1[k, 0] * px + e1[k, 1] * py + e1[k, 2] * pz
                if (det < 1e-14) if front else (abs(det) < 1e-14):
                    continue
                inv = 1.0 / det
                tx, ty, tz = ox - a[k, 0], oy - a[k, 1], oz - a[k, 2]
                u = (tx * px + ty * py + tz * pz) * inv
                if u < -1e-7 or u > 1.0000001:
                    continue
                qx = ty * e1[k, 2] - tz * e1[k, 1]
                qy = tz * e1[k, 0] - tx * e1[k, 2]
                qz = tx * e1[k, 1] - ty * e1[k, 0]
                v = (dx * qx + dy * qy + dz * qz) * inv
                if v < -1e-7 or u + v > 1.0000001:
                    continue
                t = (e2[k, 0] * qx + e2[k, 1] * qy + e2[k, 2] * qz) * inv
                if 0.0 < t < best:
                    best, hit = t, k
            continue
        l, r = first[i], first[i] + 1
        tl, tr = _enter(box, l, ox, oy, oz, ix, iy, iz, best), _enter(box, r, ox, oy, oz, ix, iy, iz, best)
        if tl > tr:
            l, r, tl, tr = r, l, tr, tl
        if tr <= best:
            stack[n] = r
            n += 1
        if tl <= best:
            stack[n] = l
            n += 1
    return best, hit


@numba.njit(parallel=True, cache=True)
def _closest(o, d, far, group, front, box, first, count, a, e1, e2, groups):
    n = len(o)
    t, idx = np.empty(n), np.empty(n, np.int64)
    blocks = (n + 1023) // 1024
    for b in numba.prange(blocks):
        stack = np.empty(96, np.int64)
        for i in range(b * 1024, min(n, (b + 1) * 1024)):
            best, hit = _trace(o[i, 0], o[i, 1], o[i, 2], d[i, 0], d[i, 1], d[i, 2], far[i], group[i], front, box, first, count, a, e1, e2, groups, stack)
            t[i], idx[i] = (best if hit >= 0 else np.inf), hit
    return t, idx


@numba.njit(parallel=True, cache=True)
def _occlusion(pos, nrm, dirs, turn, dist, bias, box, first, count, a, e1, e2):
    n = len(pos)
    out = np.empty(n)
    none = np.zeros(1, np.int32)
    blocks = (n + 255) // 256
    for b in numba.prange(blocks):
        stack = np.empty(96, np.int64)
        for i in range(b * 256, min(n, (b + 1) * 256)):
            nx, ny, nz = nrm[i, 0], nrm[i, 1], nrm[i, 2]
            s = 1.0 if nz >= 0 else -1.0
            k = -1.0 / (s + nz)
            m = nx * ny * k
            t0, t1, t2 = 1 + s * nx * nx * k, s * m, -s * nx
            b0, b1, b2 = m, s + ny * ny * k, -ny
            ct, st = math.cos(turn[i]), math.sin(turn[i])
            ox, oy, oz = pos[i, 0] + nx * bias, pos[i, 1] + ny * bias, pos[i, 2] + nz * bias
            occ = 0.0
            for r in range(len(dirs)):
                x = dirs[r, 0] * ct - dirs[r, 1] * st
                y = dirs[r, 0] * st + dirs[r, 1] * ct
                z = dirs[r, 2]
                h, hit = _trace(ox, oy, oz, x * t0 + y * b0 + z * nx, x * t1 + y * b1 + z * ny, x * t2 + y * b2 + z * nz, dist, -1, False, box, first, count, a, e1, e2, none, stack)
                if hit >= 0:
                    occ += 1.0 - (h / dist) ** 0.7 * 0.85
            out[i] = 1.0 - occ / len(dirs)
    return out
