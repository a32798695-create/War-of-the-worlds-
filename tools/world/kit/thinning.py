"""Takes corners out of a sheet that nobody would miss. Cutting windows and gaps into a body leaves
many slivers; here edges are drawn together, the cheapest first, as long as the surface moves less than
a given distance and the light on it stays the same. Lines between two finishes, creases and open edges
keep their course: a corner on one of them only moves along it, and only where it is straight."""
import heapq

import numpy as np
from numba import njit

from sheets import N, P, Sheet


def thin(sheet, tol=0.0008, turn=7.0, straight=0.0008):
    """tol: metres the surface may move; turn: degrees the light may turn at a corner that goes;
    straight: metres a line may move."""
    if not len(sheet):
        return sheet
    v = sheet.v.copy()
    at = np.round(v[:, :, P].reshape(-1, 3) * 20000).astype(np.int64)
    uniq, first, own = np.unique(at, axis=0, return_index=True, return_inverse=True)
    tri = own.reshape(-1, 3)
    pos = v[:, :, P].reshape(-1, 3)[first]
    ok = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])
    sheet = sheet.pick(ok)
    v, tri = v[ok], tri[ok].tolist()
    look = np.column_stack([sheet.code, np.round(sheet.tint * 200), np.round(sheet.par * 8), sheet.part]).astype(np.int64)
    _, region = np.unique(look, axis=0, return_inverse=True)
    region = region.reshape(-1).tolist()
    nrm = v[:, :, N] / np.maximum(np.linalg.norm(v[:, :, N], axis=2, keepdims=True), 1e-9)
    corner = [[(t, i) for i in range(3)] for t in range(len(tri))]      # whose light and texture a corner has
    fan = [set() for _ in range(len(pos))]
    for t, c in enumerate(tri):
        for i in c:
            fan[i].add(t)
    quad = np.zeros((len(pos), 10))
    n = np.cross(pos[[c[1] for c in tri]] - pos[[c[0] for c in tri]], pos[[c[2] for c in tri]] - pos[[c[0] for c in tri]])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-15)
    d = -(n * pos[[c[0] for c in tri]]).sum(1)
    k = np.column_stack([n[:, 0] ** 2, n[:, 0] * n[:, 1], n[:, 0] * n[:, 2], n[:, 0] * d, n[:, 1] ** 2, n[:, 1] * n[:, 2], n[:, 1] * d, n[:, 2] ** 2, n[:, 2] * d, d ** 2])
    for t, c in enumerate(tri):
        for i in c:
            quad[i] += k[t]
    lim, same = np.cos(np.radians(turn)), np.cos(np.radians(1.2))
    alive = [True] * len(tri)
    version = [0] * len(pos)

    def shared(a, b):
        return fan[a] & fan[b]

    def light(t, i):
        s, j = corner[t][tri[t].index(i)]
        return nrm[s, j]

    def feature(a, b):
        """Whether an edge is a line that has to stay."""
        ts = list(shared(a, b))
        if len(ts) != 2 or region[ts[0]] != region[ts[1]]:
            return True
        s, t = ts
        return light(s, a) @ light(t, a) < same or light(s, b) @ light(t, b) < same

    def ring(a):
        out = set()
        for t in fan[a]:
            out.update(tri[t])
        out.discard(a)
        return out

    def price(a, b):
        """What it costs to draw a into b, or None."""
        near = ring(a)
        lines = [q for q in near if feature(a, q)]
        if lines:
            if len(lines) != 2 or b not in lines:
                return None
            c = lines[0] if lines[1] == b else lines[1]
            u, w = pos[b] - pos[c], pos[a] - pos[c]
            l = np.linalg.norm(u)
            if l < 1e-9 or not 0 < w @ u < l * l or np.linalg.norm(np.cross(u, w)) / l > straight:
                return None
        both = shared(a, b)
        if len(near & ring(b)) != len(both) or not both:
            return None
        q = quad[a] + quad[b]
        x, y, z = pos[b]
        e = q[0] * x * x + 2 * q[1] * x * y + 2 * q[2] * x * z + 2 * q[3] * x + q[4] * y * y + 2 * q[5] * y * z + 2 * q[6] * y + q[7] * z * z + 2 * q[8] * z + q[9]
        if e > tol * tol:
            return None
        for t in fan[a]:
            if t in both:
                # The light where the corner was.
                if light(t, a) @ light(t, b) < lim:
                    return None
                continue
            c = tri[t]
            i = c.index(a)
            if not _fits(pos[a], pos[b], pos[c[(i + 1) % 3]], pos[c[(i + 2) % 3]]):
                return None
        return max(e, 0.0) + 1e-9 * float(np.linalg.norm(pos[a] - pos[b]))

    heap = []

    def offer(a):
        for b in ring(a):
            e = price(a, b)
            if e is not None:
                heapq.heappush(heap, (e, a, b, version[a], version[b]))
    for a in range(len(pos)):
        offer(a)
    while heap:
        _, a, b, va, vb = heapq.heappop(heap)
        if version[a] != va or version[b] != vb or not fan[a]:
            continue
        if price(a, b) is None:
            continue
        both = shared(a, b)
        # Light and texture of b as the triangles beside the edge have them, by finish.
        have = [(region[t], corner[t][tri[t].index(b)]) for t in both]
        for t in list(fan[a]):
            if t in both:
                alive[t] = False
                for q in tri[t]:
                    fan[q].discard(t)
                continue
            i = tri[t].index(a)
            mine = [c for r, c in have if r == region[t]] or [c for _, c in have]
            old = nrm[corner[t][i]]
            corner[t][i] = max(mine, key=lambda c: nrm[c] @ old)
            tri[t][i] = b
            fan[b].add(t)
        fan[a] = set()
        quad[b] += quad[a]
        touched = ring(b) | {b}
        for q in touched:
            version[q] += 1
        for q in touched:
            offer(q)
    keep = np.nonzero(alive)[0]
    out = sheet.pick(keep)
    for m, t in enumerate(keep):
        for i in range(3):
            s, j = corner[t][i]
            out.v[m, i] = v[s, j]
            out.v[m, i, P] = pos[tri[t][i]]
    return out.pick(out.area() > 1e-9)


@njit(cache=True)
def _fits(a, b, c, d):
    """Whether triangle (b, c, d) still faces the way (a, c, d) did, and is no needle."""
    ux, uy, uz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
    vx, vy, vz = d[0] - a[0], d[1] - a[1], d[2] - a[2]
    nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    ux, uy, uz = c[0] - b[0], c[1] - b[1], c[2] - b[2]
    vx, vy, vz = d[0] - b[0], d[1] - b[1], d[2] - b[2]
    mx, my, mz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    n, m = (nx * nx + ny * ny + nz * nz) ** 0.5, (mx * mx + my * my + mz * mz) ** 0.5
    if m < 1e-9:
        return False
    wx, wy, wz = d[0] - c[0], d[1] - c[1], d[2] - c[2]
    longest = max((ux * ux + uy * uy + uz * uz), (vx * vx + vy * vy + vz * vz), (wx * wx + wy * wy + wz * wz)) ** 0.5
    if m / longest < 0.0006 and m < n * 0.8:
        return False
    if n < 1e-10:
        return True
    return nx * mx + ny * my + nz * mz > 0.94 * n * m
