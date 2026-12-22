"""Fast closest-hit rays against triangles, for occlusion and texture baking.

A bounding volume hierarchy over Morton-sorted triangles, compiled by numba and
run on all cores: a few million rays per second.
"""
import math
import os

import numba
import numpy as np

numba.set_num_threads(max(1, min(numba.config.NUMBA_NUM_THREADS, int(os.environ.get("BAKE_THREADS", "4")))))
LEAF = 4


def _spread(v):
    v = v.astype(np.uint64) & np.uint64(0x3FF)
    for shift, mask in ((16, 0x30000FF), (8, 0x300F00F), (4, 0x30C30C3), (2, 0x9249249)):
        v = (v | (v << np.uint64(shift))) & np.uint64(mask)
    return v


class Scene:
    """Triangles (n, 3, 3) with one integer group each (for filtered rays)."""

    def __init__(self, tris, group=None):
        tris = np.asarray(tris, np.float64)
        c = tris.mean(1)
        lo, span = c.min(0), np.ptp(c, axis=0).max() + 1e-9
        q = np.clip((c - lo) / span * 1023, 0, 1023).astype(np.int64)
        code = _spread(q[:, 0]) | (_spread(q[:, 1]) << np.uint64(1)) | (_spread(q[:, 2]) << np.uint64(2))
        self.order = np.argsort(code, kind="stable")
        t = tris[self.order]
        self.group = (np.zeros(len(t), np.int32) if group is None else np.asarray(group, np.int32)[self.order])
        self.a, self.e1, self.e2 = t[:, 0].copy(), (t[:, 1] - t[:, 0]).copy(), (t[:, 2] - t[:, 0]).copy()
        leaves = 1
        while leaves * LEAF < len(t):
            leaves *= 2
        self.leaves = leaves
        self.box = _boxes(t, leaves)

    def closest(self, o, d, far, group=None, front=False):
        """Distance and triangle index per ray, (inf, -1) for a miss. `front`
        ignores faces seen from behind."""
        o, d = np.asarray(o, np.float64), np.asarray(d, np.float64)
        far = np.broadcast_to(np.asarray(far, np.float64), (len(o),)).copy()
        g = np.full(len(o), -1, np.int32) if group is None else np.asarray(group, np.int32)
        t, i = _closest(o, d, far, g, front, self.box, self.leaves, self.a, self.e1, self.e2, self.group)
        return t, np.where(i >= 0, self.order[i], -1)

    def occlusion(self, pos, nrm, rays, dist, bias=0.012):
        """1 where nothing is near, 0 where every direction is blocked close by."""
        i = np.arange(rays) + 0.5
        r = np.sqrt(i / rays)
        a = i * 2.399963229728653
        dirs = np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - i / rays)], 1)
        turn = np.random.default_rng(3).random(len(pos)) * 2 * math.pi
        return _occlusion(np.asarray(pos, np.float64), np.asarray(nrm, np.float64), dirs, turn, dist, bias, self.box, self.leaves, self.a, self.e1, self.e2)


@numba.njit(cache=True)
def _boxes(t, leaves):
    n = 2 * leaves - 1
    box = np.empty((n, 6))
    for i in range(n - 1, -1, -1):
        lo0 = lo1 = lo2 = 1e18
        hi0 = hi1 = hi2 = -1e18
        if i >= leaves - 1:
            s = (i - leaves + 1) * LEAF
            for k in range(s, min(s + LEAF, len(t))):
                for v in range(3):
                    x, y, z = t[k, v, 0], t[k, v, 1], t[k, v, 2]
                    lo0, lo1, lo2 = min(lo0, x), min(lo1, y), min(lo2, z)
                    hi0, hi1, hi2 = max(hi0, x), max(hi1, y), max(hi2, z)
        else:
            for c in (2 * i + 1, 2 * i + 2):
                lo0, lo1, lo2 = min(lo0, box[c, 0]), min(lo1, box[c, 1]), min(lo2, box[c, 2])
                hi0, hi1, hi2 = max(hi0, box[c, 3]), max(hi1, box[c, 4]), max(hi2, box[c, 5])
        box[i, 0], box[i, 1], box[i, 2], box[i, 3], box[i, 4], box[i, 5] = lo0, lo1, lo2, hi0, hi1, hi2
    return box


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
def _trace(ox, oy, oz, dx, dy, dz, far, group, front, box, leaves, a, e1, e2, groups, stack):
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
        if i >= leaves - 1:
            s = (i - leaves + 1) * LEAF
            for k in range(s, min(s + LEAF, len(a))):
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
        l, r = 2 * i + 1, 2 * i + 2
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
def _closest(o, d, far, group, front, box, leaves, a, e1, e2, groups):
    n = len(o)
    t, idx = np.empty(n), np.empty(n, np.int64)
    blocks = (n + 1023) // 1024
    for b in numba.prange(blocks):
        stack = np.empty(96, np.int64)
        for i in range(b * 1024, min(n, (b + 1) * 1024)):
            best, hit = _trace(o[i, 0], o[i, 1], o[i, 2], d[i, 0], d[i, 1], d[i, 2], far[i], group[i], front, box, leaves, a, e1, e2, groups, stack)
            t[i], idx[i] = (best if hit >= 0 else np.inf), hit
    return t, idx


@numba.njit(parallel=True, cache=True)
def _occlusion(pos, nrm, dirs, turn, dist, bias, box, leaves, a, e1, e2):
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
                h, hit = _trace(ox, oy, oz, x * t0 + y * b0 + z * nx, x * t1 + y * b1 + z * ny, x * t2 + y * b2 + z * nz, dist, -1, False, box, leaves, a, e1, e2, none, stack)
                if hit >= 0:
                    occ += 1.0 - (h / dist) ** 0.7 * 0.85
            out[i] = 1.0 - occ / len(dirs)
    return out
