"""Openings in garden fences. A garden from which no way leads to the street gets a small
gate: the ground around a settlement is drawn as a picture of where a person fits, its
connected parts are numbered, and the fence between a sealed part and the outside is cut."""
import numpy as np
from scipy.ndimage import label
from scipy.spatial import cKDTree

from common import log

CELL = 0.25
AGENT = 0.78
GATE = 1.7
# Fence kinds that stop a person: half thickness (as SOLID_RUNS in body_layer.gd).
SOLID = {"panel": 0.06, "wall_stone": 0.24, "wall_low": 0.14, "wall_brick": 0.15, "hedge": 0.42, "hedge_low": 0.28, "hedge_field": 0.55, "railing": 0.10, "chain": 0.06, "mesh_fence": 0.05, "wall_field": 0.28, "guardrail": 0.12}


def single(fences, pieces, lengths):
    """Pieces of all garden fences {kind: [(x, z, yaw, scale)]}. Neighbours who both fenced
    the same line share one fence."""
    rows, line = [], []
    for i, (kind, p) in enumerate(fences):
        for q in pieces(kind, np.asarray(p, float)):
            rows.append((kind, *q))
            line.append(i)
    at = np.array([r[1:4] for r in rows])
    half = np.array([lengths[r[0]] * r[4] / 2 for r in rows])
    t = np.linspace(-0.9, 0.9, 7)
    X, Z = at[:, :1] + np.cos(at[:, 2:]) * half[:, None] * t, at[:, 1:2] - np.sin(at[:, 2:]) * half[:, None] * t
    tree = cKDTree(np.column_stack([X.ravel(), Z.ravel()]))
    keep, out, line = np.ones(len(rows), bool), {}, np.array(line)
    for i in range(len(rows)):
        covered = 0
        for near in tree.query_ball_point(np.column_stack([X[i], Z[i]]), 0.38):
            j = np.unique(np.array(near) // len(t))
            covered += bool(np.any(keep[j] & (line[j] < line[i]) & (np.abs(np.sin(at[j, 2] - at[i, 2])) < 0.2)))
        keep[i] = covered < 5
        if keep[i]:
            out.setdefault(rows[i][0], []).append(rows[i][1:])
    log(f"  garden fences: {len(rows)} pieces, {len(rows) - keep.sum()} laid twice")
    return out


def block(free, x0, z0, x, z, hw, hd, yaw):
    """Marks a turned box as taken."""
    c, s = np.cos(yaw), np.sin(yaw)
    ex, ez = hw * abs(c) + hd * abs(s), hw * abs(s) + hd * abs(c)
    n = free.shape[0]
    a, b = max(int((x - ex - x0) / CELL), 0), min(int((x + ex - x0) / CELL) + 2, n)
    p, q = max(int((z - ez - z0) / CELL), 0), min(int((z + ez - z0) / CELL) + 2, n)
    if a >= b or p >= q:
        return
    X, Z = np.meshgrid(x0 + (np.arange(a, b) + 0.5) * CELL - x, z0 + (np.arange(p, q) + 0.5) * CELL - z)
    free[p:q, a:b] &= ~((np.abs(X * c - Z * s) < hw) & (np.abs(X * s + Z * c) < hd))


def open_up(runs, lengths, boxes, doors, center, radius, name, trunks=()):
    """runs: {kind: [(x, z, yaw, scale)]} with the middle of each piece; changed in place.
    trunks: (x, z) of trees, which can stand in the way of a gate too.
    Returns gates as (x, z, yaw)."""
    R = radius * 1.12 + 40
    x0, z0 = center[0] - R, center[1] - R
    n = int(2 * R / CELL)
    free = np.ones((n, n), bool)
    for x, z, hw, hd, yaw, _ in boxes:
        if abs(x - center[0]) < R + 40 and abs(z - center[1]) < R + 40:
            block(free, x0, z0, x, z, hw + AGENT, hd + AGENT, yaw)
    for x, z in trunks:
        if abs(x - center[0]) < R and abs(z - center[1]) < R:
            block(free, x0, z0, x, z, 0.24 + AGENT, 0.24 + AGENT, 0.0)
    near = []
    for kind, half in SOLID.items():
        for i, (x, z, yaw, k) in enumerate(runs[kind]):
            if abs(x - center[0]) < R and abs(z - center[1]) < R:
                near.append((kind, i, x, z, yaw, k * lengths[kind], half))
                block(free, x0, z0, x, z, k * lengths[kind] / 2 + AGENT, half + AGENT, yaw)
    lab, count = label(free)
    size = np.bincount(lab.ravel())
    size[0] = 0
    street = int(size.argmax())
    root = np.arange(count + 1)

    def find(a):
        while root[a] != a:
            a = root[a]
        return a

    def at(x, z, reach=0.0):
        """Number of the part at a place, or of the nearest within reach."""
        r = int(reach / CELL)
        i, j = int((z - z0) / CELL), int((x - x0) / CELL)
        w = lab[max(i - r, 0):i + r + 1, max(j - r, 0):j + r + 1]
        if not w.any():
            return 0
        p, q = np.nonzero(w)
        k = np.argmin((p + max(i - r, 0) - i) ** 2 + (q + max(j - r, 0) - j) ** 2)
        return int(w[p[k], q[k]])
    # Both sides of every piece long enough for a gate.
    sides = []
    for kind, i, x, z, yaw, l, half in near:
        if l < 1.7:
            continue
        nx, nz = np.sin(yaw), np.cos(yaw)
        o = half + AGENT + 0.3
        a, b = at(x + nx * o, z + nz * o), at(x - nx * o, z - nz * o)
        if a and b and a != b:
            sides.append((a, b, kind, i, x, z, yaw, l))
    gates, cut, sealed = [], {}, 0
    for x, z in doors:
        home = at(x, z, 1.5)
        if not home or find(home) == find(street):
            continue
        sealed += 1
        # First straight out; else through a neighbour that has a way out by then.
        for _ in range(4):
            best = None
            for a, b, kind, i, px, pz, yaw, l in sides:
                ra, rb = find(a), find(b)
                if find(home) not in (ra, rb) or ra == rb or (kind, i) in cut:
                    continue
                far = 0.0 if find(street) in (ra, rb) else 60.0
                d = np.hypot(px - x, pz - z)
                score = far + d + (8.0 if d < 2.5 else 0.0)
                if best is None or score < best[0]:
                    best = (score, a, b, kind, i, px, pz, yaw, l)
            if best is None:
                break
            _, a, b, kind, i, px, pz, yaw, l = best
            cut[(kind, i)] = l
            root[find(a)] = find(b)
            gates.append((px, pz, yaw))
            if find(home) == find(street):
                break
    # The opening goes through whatever stands on that line.
    g = np.array([(x, z, yaw) for x, z, yaw in gates]).reshape(-1, 3)
    for kind in SOLID:
        out = []
        for x, z, yaw, k in runs[kind]:
            l = k * lengths[kind]
            parts = [(-l / 2, l / 2)]
            for gx, gz, gy in g[np.hypot(g[:, 0] - x, g[:, 1] - z) < l / 2 + GATE]:
                dx, dz = gx - x, gz - z
                u, v = dx * np.cos(yaw) - dz * np.sin(yaw), dx * np.sin(yaw) + dz * np.cos(yaw)
                if abs(v) < 0.45 and abs(np.sin(gy - yaw)) < 0.5:
                    parts = [q for a, b in parts for q in ((a, min(b, u - GATE / 2)), (max(a, u + GATE / 2), b)) if q[1] - q[0] > 0.2]
            for a, b in parts:
                o = (a + b) / 2
                out.append((x + np.cos(yaw) * o, z - np.sin(yaw) * o, yaw, (b - a) / lengths[kind]))
        runs[kind] = out
    if sealed:
        log(f"  {name}: {sealed} doors without a way out, {len(gates)} gates cut")
    return gates
