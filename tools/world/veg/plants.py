"""Everything green that is not a tree: shrubs, hedges, bracken, reeds, flowers, maize,
stumps and boulders."""
import numpy as np

from mesh import BARK, CELLS, CLUMP, PLAIN, Plant, unit
from trees import crown_light

UP = np.array([0.0, 1.0, 0.0])


def ribbons(plant, lod, base, heading, length, width, lift, color, phase=0.3, ao0=0.45, ao1=1.0, segs=3, droop=0.5, sway=0.8, seed=1, tip=0.05, soft=0.75, twist=0.35, foot=1.0):
    """Curved blades that grow out of the ground. lift 1 stands upright, 0 lies flat. `foot`: how
    wide they are where they begin; the middle is always full."""
    rng = np.random.default_rng(seed)
    n = len(base)
    b = lambda a: np.broadcast_to(np.asarray(a, float), (n,))
    length, width, lift, droop = b(length), b(width), b(lift), b(droop)
    t = np.linspace(0, 1, segs + 1)
    pitch = np.arcsin(np.clip(lift, 0, 1))[:, None] - droop[:, None] * t[None] ** 1.3 * 1.9
    step = (length / segs)[:, None]
    h = np.concatenate([np.zeros((n, 1)), np.cumsum(np.cos(pitch[:, 1:]) * step, 1)], 1)
    y = np.concatenate([np.zeros((n, 1)), np.cumsum(np.sin(pitch[:, 1:]) * step, 1)], 1)
    d = np.stack([np.cos(heading), np.zeros(n), np.sin(heading)], 1)
    side = unit(np.stack([-d[:, 2], np.zeros(n), d[:, 0]], 1) + d * rng.normal(0, twist, (n, 1)))
    w = width[:, None] * 0.5 * np.maximum(1 - t[None] ** 2.0, tip) * np.minimum(foot + 2 * (1 - foot) * t[None], 1)
    mid = base[:, None] + d[:, None] * h[..., None] + UP * y[..., None]
    P = np.stack([mid - side[:, None] * w[..., None], mid + side[:, None] * w[..., None]], 2)
    face = np.cross(side[:, None], np.gradient(mid, axis=1))
    face = unit(face)
    face *= np.where(face[..., 1:2] < 0, -1, 1)
    N = unit(face * (1 - soft) + UP * soft + d[:, None] * 0.25)
    N = np.stack([N, N], 2)
    k = (np.arange(segs)[None] * 2 + (np.arange(n) * (segs + 1) * 2)[:, None]).ravel()
    T = np.concatenate([np.stack([k, k + 1, k + 2], 1), np.stack([k + 1, k + 3, k + 2], 1)])
    m = (segs + 1) * 2
    tt = np.tile(np.repeat(t, 2), n)
    code = np.repeat(np.broadcast_to(np.asarray(color, float), (n,)), m)
    plant.add(lod, P.reshape(-1, 3), N.reshape(-1, 3), np.stack([np.tile([0.0, 1.0], n * (segs + 1)), tt], 1), code, np.repeat(np.broadcast_to(phase, (n,)), m), ao0 + (ao1 - ao0) * tt ** 0.8, np.repeat(rng.random(n), m), sway * tt ** 1.5, 0, T)
    return mid[:, -1]


def discs(plant, lod, at, radius, color, normal=None, sides=6, sway=0.8, phase=0.3, seed=2, ao=1.0, dish=0.25):
    """Flower heads and umbels: small polygons."""
    rng = np.random.default_rng(seed)
    n = len(at)
    nrm = unit(UP + rng.normal(0, 0.35, (n, 3))) if normal is None else unit(normal)
    x = unit(np.cross(nrm, [1.0, 0.02, 0.03]))
    z = np.cross(nrm, x)
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    r = np.broadcast_to(np.asarray(radius, float), (n,))[:, None, None]
    ring = at[:, None] + (x[:, None] * np.cos(a)[None, :, None] + z[:, None] * np.sin(a)[None, :, None]) * r
    P = np.concatenate([at[:, None] - nrm[:, None] * r * dish, ring], 1)
    m = sides + 1
    N = np.repeat(unit(nrm * 0.6 + UP * 0.4)[:, None], m, 1)
    f = np.arange(sides)
    tri = np.stack([np.zeros(sides, int), 1 + (f + 1) % sides, 1 + f], 1)
    T = (tri[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 3)
    code = np.repeat(np.broadcast_to(np.asarray(color, float), (n,)), m)
    plant.add(lod, P.reshape(-1, 3), N.reshape(-1, 3), np.zeros((n * m, 2)) + 0.5, code, phase, ao, np.repeat(rng.random(n), m), sway, 0, T)


def spots(rng, n, radius, power=0.5):
    a, r = rng.uniform(0, 2 * np.pi, n), radius * rng.random(n) ** power
    return np.column_stack([np.cos(a) * r, np.full(n, -0.03), np.sin(a) * r]), a


# --- Shrubs -----------------------------------------------------------------------------------------

def blooms(plant, lod, at, out, radius, color, seed=4):
    """Open roses: a whorl of five petals and a smaller, steeper one in it."""
    rng = np.random.default_rng(seed)
    P, N, A, R, T = [], [], [], [], []
    for c, d, r in zip(at, unit(out), np.broadcast_to(radius, (len(at),))):
        x = unit(np.cross(d, [0.3, 0.1, 1.0]))
        z = np.cross(d, x)
        for count, long, wide, rise, turn in ((5, 1.0, 0.62, 0.28, 0.0), (4, 0.55, 0.40, 0.55, 0.6)):
            for a in turn + np.arange(count) / count * 2 * np.pi + rng.normal(0, 0.12, count):
                e, f = x * np.cos(a) + z * np.sin(a), z * np.cos(a) - x * np.sin(a)
                T += [[len(P), len(P) + 1, len(P) + 2], [len(P), len(P) + 2, len(P) + 3]]
                P += [c, c + (e * long * 0.62 - f * wide + d * rise * 0.6) * r, c + (e * long + d * rise) * r, c + (e * long * 0.62 + f * wide + d * rise * 0.6) * r]
                N += [d, unit(d - f * 0.5), unit(d + e * 0.4), unit(d + f * 0.5)]
                A += [0.35, 0.85, 1.0, 0.85]
                R += [rng.random()] * 4
    n = len(P)
    plant.add(lod, np.array(P), np.array(N) + UP * 0.35, np.full((n, 2), 0.5), PLAIN[color], 0.3, A, R, 0.6, 0, np.array(T))


def heads(plant, lod, at, out, radius, color, count, seed=4):
    """Round heads of many small flowers, like a hydrangea's."""
    rng = np.random.default_rng(seed)
    k = np.arange(count)
    up = 1 - (k + 0.5) / count * 0.95
    a = k * 2.399963
    dome = np.stack([np.sqrt(1 - up ** 2) * np.cos(a), up, np.sqrt(1 - up ** 2) * np.sin(a)], 1)
    P, N, A, R = [], [], [], []
    for c, d, r in zip(at, unit(out), np.broadcast_to(radius, (len(at),))):
        x = unit(np.cross(d, [0.3, 0.1, 1.0]))
        n = unit(dome @ np.array([x, d, np.cross(d, x)]) + rng.normal(0, 0.12, (count, 3)))
        e = unit(np.cross(n, rng.normal(0, 1, (count, 3))))
        f, s = np.cross(n, e), r * 1.9 / np.sqrt(count)
        P.append(((c + n * r * 0.8)[:, None] + np.stack([e, f, -e, -f], 1) * s).reshape(-1, 3))
        N.append(np.repeat(n + UP * 0.35, 4, 0))
        A.append(np.repeat(0.45 + 0.55 * up, 4))
        R.append(np.repeat(rng.random(count), 4))
    m = len(at) * count
    plant.add(lod, np.concatenate(P), np.concatenate(N), np.full((m * 4, 2), 0.5), PLAIN[color], 0.3, np.concatenate(A), np.concatenate(R), 0.6, 0, (np.array([[0, 1, 2], [0, 2, 3]])[None] + (np.arange(m) * 4)[:, None, None]).reshape(-1, 3))


def shrub(seed, height, radius, cell, counts, size, extra=None, stems=5, shape=0.55, low=0.46, flat_bottom=0.12, flowers=None, rough=0.35, crown=0.6):
    """A leafy mound on several stems."""
    rng = np.random.default_rng(seed)
    p = Plant(3)
    c = np.array([0, height * 0.40, 0])
    p.center = c
    light = crown_light(c, np.array([radius, height * 0.62, radius]), low)
    n = max(counts)
    v = unit(rng.normal(0, 1, (n, 3)) * np.array([1, 0.9, 1]))
    a = np.arctan2(v[:, 2], v[:, 0])
    k = rng.uniform(0, 6.3, 2)
    lump = 1 + rough * (0.5 * np.sin(3 * a + k[0]) + 0.5 * np.sin(5 * a + k[1] + v[:, 1] * 4))
    r = (0.50 + 0.42 * rng.random(n) ** shape) * lump
    at = c + v * r[:, None] * np.array([radius, height * 0.55, radius])
    at[:, 1] = np.maximum(at[:, 1], flat_bottom)
    axis = unit(v * np.array([1, 0.6, 1]) + np.array([0, 0.5, 0]) + rng.normal(0, 0.35, (n, 3)))
    ref = unit(v * 0.7 + UP * 0.5 + rng.normal(0, 0.45, (n, 3)))
    cells = np.full(n, CELLS.index(cell))
    if extra:
        cells[rng.random(n) < extra[1]] = CELLS.index(extra[0])
    for lod, count in enumerate(counts):
        s = size * (1.0, 1.75, 2.5)[lod] * rng.uniform(0.75, 1.2, count)
        q = slice(0, count)
        b = at[q] - axis[q] * s[:, None] * 0.55
        b[:, 1] = np.maximum(b[:, 1], 0.02)
        kind = np.where((cells[q] == CELLS.index("bare")) & (lod > 0), CELLS.index(cell), cells[q])
        p.cards(lod, b, axis[q], ref[q], s, s, kind + (CLUMP if lod else 0), light(at[q]), 0.25 + 0.5 * np.clip(b[:, 1] / height, 0, 1), (a[q] * 0.159) % 1, np.random.default_rng(3), folded=lod == 0, crown=crown, fold=0.4)
    for j in range(stems):
        g = 2 * np.pi * (j + rng.uniform(-0.3, 0.3)) / stems
        t = np.linspace(0, 1, 4)
        end = np.array([np.cos(g) * radius * 0.55, height * 0.62, np.sin(g) * radius * 0.55])
        line = np.outer(t, end) + np.array([0, 1, 0]) * (np.sin(t * np.pi) * height * 0.08)[:, None]
        line[0, 1] = -0.06
        for lod, k in enumerate((slice(None), slice(None, None, 3))):
            p.tube(lod, line[k], (np.linspace(0.022, 0.008, 4) * (0.6 + height * 0.4))[k], 4 - lod, BARK["furrowed"], 0.2, 0.45, np.linspace(0, 0.3, 4)[k])
    if flowers:
        color, count, rad = flowers
        w = unit(rng.normal(0, 1, (count, 3)))
        w[:, 1] = np.abs(w[:, 1]) * 0.9 + 0.1
        q = c + unit(w) * np.array([radius, height * 0.60, radius]) * rng.uniform(0.86, 1.04, (count, 1))
        for lod, few in ((0, count), (1, count * 2 // 3)):
            (blooms if color == "red" else heads)(p, lod, q[:few], w[:few] + UP * 0.3, rad * rng.uniform(0.8, 1.2, few), color, **({} if color == "red" else dict(count=12)))
        discs(p, 2, q[: count // 3], rad * 1.5, PLAIN[color], normal=w[: count // 3] + UP * 0.3, sides=5, sway=0.6)
    return p


def bracken(seed=5):
    rng = np.random.default_rng(seed)
    p = Plant(3)
    p.center = np.array([0, -0.4, 0])
    n = 9
    for lod, (count, segs) in enumerate(((n, 4), (6, 2), (4, 1))):
        for k in range(count):
            a = 2 * np.pi * (k + rng.uniform(-0.25, 0.25)) / count
            d = np.array([np.cos(a), 0, np.sin(a)])
            l, w = rng.uniform(0.85, 1.25), rng.uniform(0.62, 0.80) * (1, 1.15, 1.5)[lod]
            t = np.linspace(0, 1, segs + 1)
            pitch = 1.22 - 1.15 * t ** 1.2 + rng.normal(0, 0.08)
            line = np.concatenate([np.zeros((1, 3)), np.cumsum((d * np.cos(pitch[1:, None]) + UP * np.sin(pitch[1:, None])) * l / segs, 0)])
            side = np.array([-d[2], 0, d[0]])
            c = CELLS.index("fern")
            u0, v0 = (c % 4) / 4, (c // 4) / 8
            P = np.stack([line - side * w / 2 - UP * 0.05, line + side * w / 2 - UP * 0.05], 1).reshape(-1, 3)
            UV = np.stack([np.tile([u0 + 0.004, u0 + 0.246], segs + 1), np.repeat(v0 + 0.123 - 0.121 * t, 2)], 1)
            i = np.arange(segs) * 2
            T = np.concatenate([np.stack([i, i + 2, i + 1], 1), np.stack([i + 1, i + 2, i + 3], 1)])
            N = unit(np.repeat(d[None] * 0.35, len(P), 0) + UP)
            tt = np.repeat(t, 2)
            p.add(lod, P, N, UV, 100 + c, k / count, 0.45 + 0.55 * tt, rng.random(), 0.2 + 0.7 * tt, 1, T)
    return p


def stump():
    p = Plant(3)
    rng = np.random.default_rng(8)
    y = np.array([-0.2, 0.0, 0.16, 0.42])
    for lod, sides in enumerate((12, 7, 5)):
        ph = rng.uniform(0, 6, 2) if lod == 0 else ph  # noqa: F821
        f = lambda pts, a: 1 + 0.7 * np.exp(-np.maximum(pts[:, 1:2], 0) / 0.12) * (0.8 + 0.5 * np.cos(4 * a[None] + ph[0])) + 0.05 * np.cos(3 * a[None] + ph[1])
        p.tube(lod, np.column_stack([y * 0.05, y, y * 0]), np.array([0.27, 0.27, 0.25, 0.24]), sides, BARK["furrowed"], 0, np.array([0.5, 0.6, 0.85, 1.0]), 0, flare=f, cap=True)
    return p


# --- Hedges: pieces along +X, bent over the ground by hedge.gdshader ------------------------------------

def leaf_wall(p, lod, kind, length, tile, high, half, top, light):
    """The body of a hedge, dressed in the picture of dense leaves (clumps.py): both sides, the rounded
    shoulders, the top and the two ends. `high`: heights of its edges, `half`: half the width there,
    `top`: how tall it is along x, `light`: how much of it gets to each edge."""
    cell = CELLS.index({"box": "fern", "hawthorn": "bare"}[kind]) + CLUMP
    cu, cv = cell % 4 / 4, cell // 4 / 8
    nx = round(length / tile)
    X = np.linspace(0, length, nx + 1)
    P, N, UV, A, T = [], [], [], [], []

    def quad(pts, nrm, u, v, ao):
        T.append([[0, 1, 2], [0, 2, 3]] + np.full((2, 3), len(P)))
        P.extend(pts); N.extend(nrm); A.extend(ao)
        UV.extend((cu + 0.001 + 0.248 * a, cv + 0.1245 - 0.124 * b) for a, b in zip(u, v))
    # The same at both ends of a piece.
    swell = lambda x, i: 1 + 0.06 * np.sin(x / length * 2 * np.pi + i * 1.9) + 0.04 * np.sin(x / length * 4 * np.pi + i * 4.0)
    at = lambda x, i, s: (x, high[i] * top(x) if i else -0.1, s * half[i] * swell(x, i))
    up = [0.30, 0.35, 0.80, 2.2] if len(high) == 4 else [0.30, 0.30, 0.35, 0.80, 2.2]
    v = [(min(a % tile, tile), min(a % tile + (b - a), tile)) for a, b in zip(high, high[1:])]
    for i in range(len(high) - 1):
        lo, hi = np.array(v[i]) / tile
        for a in range(nx):
            # Now and then the picture is turned round, so that it does not repeat.
            u = (0, 1, 1, 0) if (a * 7 + i * 3) % 5 < 3 else (1, 0, 0, 1)
            for s in (-1, 1):
                quad([at(X[a], i, s), at(X[a + 1], i, s), at(X[a + 1], i + 1, s), at(X[a], i + 1, s)], [(0, up[i], s)] * 2 + [(0, up[i + 1], s)] * 2, u, (lo, lo, hi, hi), [light[i]] * 2 + [light[i + 1]] * 2)
        for x, s in ((0.0, -1), (length, 1)):
            a, b = half[i] / tile, half[i + 1] / tile
            quad([at(x, i, -1), at(x, i, 1), at(x, i + 1, 1), at(x, i + 1, -1)], [(s, 0.3, 0)] * 4, (0.5 - a, 0.5 + a, 0.5 + b, 0.5 - b), (lo, lo, hi, hi), [light[i]] * 2 + [light[i + 1]] * 2)
    k = min(2 * half[-1] / tile, 1)
    for a in range(nx):
        quad([at(X[a], -1, 1), at(X[a + 1], -1, 1), at(X[a + 1], -1, -1), at(X[a], -1, -1)], [(0, 1, 0.15)] * 2 + [(0, 1, -0.15)] * 2, (0, 1, 1, 0), (0, 0, k, k), [light[-1]] * 4)
    P = np.array(P, float)
    p.add(lod, P, N, UV, 132 + CELLS.index(kind), 0.0, A, 0.0667, hedge_swing(P[:, 1], high[-1]), 1, np.concatenate(T))


def hedge_swing(y, height):
    return 0.12 + 0.33 * np.clip(y / height, 0, 1)


def hedge(seed, length, width, height, cells, counts, size, tile, ragged=0.0):
    """A wall of leaves and the sprigs that stand out of it. cells: [(name, share), ...], the first is
    what the wall is made of. counts: sprigs per level, `size` their length."""
    rng = np.random.default_rng(seed)
    p = Plant(3)
    names, share = [c[0] for c in cells], np.array([c[1] for c in cells], float)
    n, hw = max(counts), width / 2
    top = lambda x: 1 + (0.02 + 0.09 * ragged) * np.sin(np.asarray(x) / length * 4 * np.pi + 1.0)
    form = lambda t: hw * np.interp(t, [0, 0.5, 0.90, 0.985], [0.68, 0.80, 0.70, 0.40])
    high = [0.0] + [tile * k for k in range(1, 9) if tile * k < 0.78 * height] + [0.90 * height, 0.985 * height]
    # Even over the sides and the top, whose edges need them most.
    q1, q2, q3 = [(np.arange(n) * a + b) % 1 for a, b in ((0.8191725, 0.3), (0.6710436, 0.7), (0.5497005, 0.1))]
    area = np.array([height, height, width * (3.0 - 1.2 * ragged)])
    face = np.searchsorted(np.cumsum(area / area.sum()), q3)
    x, side = q1 * length, np.where(face == 0, -1.0, 1.0)
    y = np.where(face == 2, 0.97, 0.10 + 0.80 * q2) * height * top(x)
    z = np.where(face == 2, (q2 - 0.5) * 1.3 * hw, side * form(y / height))
    nrm = unit(np.stack([np.zeros(n), np.where(face == 2, 1.0, 0.18), np.where(face == 2, (q2 - 0.5) * 1.6, side)], 1))
    lean = np.where(face == 2, 0.6, 0.34 + 0.35 * ragged)[:, None]
    axis = unit(nrm * lean + UP * 0.75 + rng.normal(0, 0.28 + 0.14 * ragged, (n, 3)))
    ref = unit(nrm + UP * 0.2 + rng.normal(0, 0.25, (n, 3)))
    long = size * rng.uniform(0.75, 1.2, n) * np.where(face == 2, 0.8, 1.0)
    # Twigs begin inside the wall.
    sunk = np.where(face == 2, 0.42, 0.24)
    if ragged:
        shoots = (face == 2) & (rng.random(n) < 0.5 * ragged)
        sunk[shoots] = 0.12
        long[shoots] *= 1.35
    cell = np.array([CELLS.index(names[i]) for i in rng.choice(len(names), n, p=share / share.sum())])
    if ragged:
        cell = np.where((y < 0.55) & (rng.random(n) < 0.45), CELLS.index("bramble"), cell)
    # The two ends, which show wherever a hedge stops: one sprig over the other, first of all.
    m = 2 * int(np.ceil(height / size))
    e, s = np.arange(m) // 2, np.where(np.arange(m) % 2, 1.0, -1.0)
    first = lambda a, b: np.concatenate([b, a])
    x, y, z = first(x, np.where(s > 0, length, 0.0)), first(y, (0.12 + 0.80 * e / max(m // 2 - 1, 1)) * height), first(z, np.where((e + (s > 0)) % 2, 0.24, -0.24) * hw)
    nrm = first(nrm, unit(np.stack([s, np.full(m, 0.2), np.zeros(m)], 1)))
    axis, ref = first(axis, unit(np.stack([s * 0.30, np.full(m, 0.8), -0.5 * z[:m] / hw], 1))), first(ref, nrm[:m] + rng.normal(0, 0.15, (m, 3)))
    long, sunk, cell = first(long, np.full(m, max(size, 1.5 * width * 0.62))), first(sunk, np.full(m, 0.30)), first(cell, np.full(m, CELLS.index(names[0])))
    ao = 0.62 + 0.38 * np.clip(y / height, 0, 1) ** 0.8
    for lod, count in enumerate(counts):
        q = slice(0, count + m)
        s = long[q] * np.where(np.arange(count + m) < m, 1.0, (1.0, 1.0, 1.35)[lod])
        b = np.stack([x, y, z], 1)[q] - axis[q] * (s * sunk[q])[:, None]
        b[:, 1] = np.maximum(b[:, 1], 0.0)
        p.cards(lod, b, axis[q], ref[q], s, s, cell[q] + CLUMP, ao[q], hedge_swing(b[:, 1], height), (x[q] * 0.37) % 1, np.random.default_rng(3), folded=False, crown=0.0)
        # Outward normals: the sheet should read as one leafy wall.
        part = list(p.parts[lod][-1])
        part[1] = unit(np.repeat(nrm[q], 4, 0) + part[1] * 0.35 + UP * 0.25).astype(np.float32)
        p.parts[lod][-1] = tuple(part)
        leaf_wall(p, lod, names[0], length, tile, high, [form(h / height) for h in high], top, 0.42 + 0.42 * np.array(high) / height)
    return p


# --- Herbs ------------------------------------------------------------------------------------------------

def reed():
    p = Plant(2)
    for lod, (n, segs, w) in enumerate(((13, 3, 1.0), (6, 2, 1.9))):
        rng = np.random.default_rng(3)
        b, a = spots(rng, n, 0.42)
        l = rng.uniform(1.5, 2.3, n)
        end = ribbons(p, lod, b, a, l, 0.013 * w, 0.985, PLAIN["reed"], segs=segs, droop=0.05, seed=4, tip=0.6, ao0=0.35)
        # The plume: rising threads, buff over brown, all leaning to the same side.
        m = n * (6 if lod == 0 else 3)
        k = np.arange(m) % n
        q = end[k] - UP * (0.26 * (np.arange(m) // n + 0.5) / (m // n) - 0.02)[:, None]
        ribbons(p, lod, q, a[k] + rng.normal(0, 0.55, m), rng.uniform(0.14, 0.25, m) * (1.0 + 0.25 * lod), 0.019 * w, 0.97, np.where(np.arange(m) // n % 3 < 2, PLAIN["wood"], PLAIN["dock"]), segs=2 - lod, droop=0.42 - 0.12 * lod, seed=5, tip=0.2, foot=0.3, ao0=0.8, sway=1.0)
        m = n * (3 if lod == 0 else 2)
        k = np.arange(m) % n
        q = b[k] + UP * (l[k] * np.random.default_rng(31).uniform(0.12, 0.75, m))[:, None]
        ribbons(p, lod, q, rng.uniform(0, 6.3, m), rng.uniform(0.35, 0.65, m), 0.020 * w, 0.75, np.where(rng.random(m) < 0.35, PLAIN["reed_green"], PLAIN["reed"]), segs=2, droop=0.55, seed=6, ao0=0.6)
    return p


def cattail():
    p = Plant(2)
    for lod, (n, w) in enumerate(((16, 1.0), (7, 2.0))):
        rng = np.random.default_rng(13)
        b, a = spots(rng, n, 0.33)
        ribbons(p, lod, b, a, rng.uniform(1.1, 1.8, n), 0.020 * w, 0.96, np.where(rng.random(n) < 0.5, PLAIN["reed_green"], PLAIN["reed"]), segs=3 - lod, droop=0.16, seed=14, ao0=0.35)
        k = 4 if lod == 0 else 2
        b, a = spots(rng, k, 0.22)
        h = rng.uniform(1.35, 1.75, k)
        end = ribbons(p, lod, b, a, h, 0.012 * w, 0.995, PLAIN["reed"], segs=1, droop=0.02, tip=0.9, seed=15)
        for e in end:
            y = np.array([-0.24, -0.22, -0.03, 0.0])
            p.tube(lod, e + np.outer(y, UP), np.array([0.006, 0.017, 0.017, 0.003]) * (1 + 0.5 * lod), 5 if lod == 0 else 3, PLAIN["cattail"], 0.3, 0.9, 0.8)
    return p


def rush():
    p = Plant(2)
    for lod, (n, w) in enumerate(((46, 1.0), (16, 2.2))):
        rng = np.random.default_rng(23)
        b, a = spots(rng, n, 0.16)
        ribbons(p, lod, b, a, rng.uniform(0.45, 0.95, n), 0.007 * w, rng.uniform(0.80, 0.99, n), np.where(rng.random(n) < 0.7, PLAIN["rush"], PLAIN["straw"]), segs=2 - lod, droop=0.12, seed=24, ao0=0.30, tip=0.25)
    return p


def tussock():
    p = Plant(2)
    for lod, (n, w) in enumerate(((60, 1.0), (22, 2.1))):
        rng = np.random.default_rng(33)
        b, a = spots(rng, n, 0.20)
        ribbons(p, lod, b, a, rng.uniform(0.40, 0.85, n), 0.008 * w, rng.uniform(0.62, 0.97, n), np.where(rng.random(n) < 0.72, PLAIN["straw"], PLAIN["rush"]), segs=3 - lod, droop=0.45, seed=34, ao0=0.28, tip=0.12)
    return p


def flower(color, height, heads, radius, seed, umbel=1, leaves=10):
    p = Plant(2)
    for lod in range(2):
        rng = np.random.default_rng(seed)
        n = heads if lod == 0 else max(heads // 2, 2)
        b, a = spots(rng, n, 0.26)
        end = ribbons(p, lod, b, a, rng.uniform(0.65, 1.1, n) * height, 0.007 * (1 + lod), 0.97, PLAIN["rush"], segs=2 - lod, droop=0.10, tip=0.8, seed=seed + 1, ao0=0.35)
        if umbel > 1 and lod == 0:
            # A flat plate of small heads on rays: one in the middle, a ring of three, the rest around.
            i = np.tile(np.arange(umbel), n)
            out = np.where(i == 0, 0.0, np.where(i < 4, 0.028, 0.055)) * np.repeat(rng.uniform(0.75, 1.15, n), umbel) * rng.uniform(0.85, 1.15, len(i))
            turn = np.where(i < 4, i * 2.094, i * 6.283 / (umbel - 4)) + np.repeat(rng.uniform(0, 6.3, n), umbel) + rng.uniform(-0.25, 0.25, len(i))
            tilt = np.repeat(rng.normal(0, 0.22, (n, 2)), umbel, 0)
            flat = np.column_stack([np.cos(turn) * out, np.sin(turn) * out])
            g = np.repeat(end, umbel, 0) + np.column_stack([flat[:, 0], (flat * tilt).sum(1) - 2.5 * out ** 2 + 0.03, flat[:, 1]])
            discs(p, lod, g, radius * rng.uniform(0.75, 1.2, len(g)), PLAIN[color], sides=5, seed=seed, dish=-0.35)
            k = np.flatnonzero(i >= 4)[::2]
            ribbons(p, lod, np.repeat(end, umbel, 0)[k], turn[k], np.hypot(out[k], 0.03), 0.003, 0.03 / np.hypot(out[k], 0.03), PLAIN["rush"], segs=1, droop=0.0, tip=0.8, seed=seed + 3, ao0=0.8)
        else:
            # Further away two heads stand for five.
            m = 1 if umbel == 1 else 2
            g = np.repeat(end, m, 0) + np.column_stack([rng.normal(0, 0.05, n * m), rng.normal(0, 0.03, n * m), rng.normal(0, 0.05, n * m)]) * (m > 1)
            discs(p, lod, g, (radius * 1.15 if umbel == 1 else radius * 2.4) * rng.uniform(0.8, 1.2, len(g)), PLAIN[color], sides=6 - lod, seed=seed)
        m = leaves if lod == 0 else 4
        b, a = spots(rng, m, 0.24)
        ribbons(p, lod, b, a, rng.uniform(0.14, 0.30, m), 0.022 * (1 + lod * 0.8), rng.uniform(0.4, 0.85, m), PLAIN["rush"], segs=2, droop=0.5, seed=seed + 2, ao0=0.35)
    return p


def heather():
    p = Plant(2)
    for lod, (n, w) in enumerate(((54, 1.0), (18, 2.0))):
        rng = np.random.default_rng(43)
        b, a = spots(rng, n, 0.30)
        end = ribbons(p, lod, b, a, rng.uniform(0.20, 0.42, n), 0.014 * w, rng.uniform(0.65, 0.98, n), np.where(rng.random(n) < 0.45, PLAIN["heather"], PLAIN["dock"]), segs=2 - lod, droop=0.12, seed=44, ao0=0.25, tip=0.5)
        k = rng.random(n) < 0.7
        ribbons(p, lod, end[k] - UP * 0.09, a[k], 0.12, 0.024 * w, 0.95, PLAIN["heather"], segs=1, droop=0.1, seed=45, ao0=0.9, tip=0.3)
    return p


def dock():
    """Rusty seed stalks over a few tired leaves: each stalk a spire of small spikes."""
    p = Plant(2)
    for lod in range(2):
        rng = np.random.default_rng(53)
        n = 4 - lod
        b, a = spots(rng, 4, 0.12)
        b, a, l = b[:n], a[:n], rng.uniform(0.65, 1.0, 4)[:n]
        end = ribbons(p, lod, b, a, l, 0.009 * (1 + 0.5 * lod), 0.985, PLAIN["dock"], segs=2 - lod, droop=0.05, tip=0.7, seed=54)
        # The spire itself, seen from two sides, then spikes that leave the stalk steeply.
        low = b + (end - b) * 0.48
        for turn in range(2 - lod):
            ribbons(p, lod, low, a + turn * 1.571, l * 0.56, 0.030 + 0.012 * lod, 0.995, PLAIN["dock"], segs=3 - lod, droop=0.03, tip=0.12, foot=0.25, twist=0.05, seed=55, ao0=0.7, sway=0.9)
        m = n * (8 if lod == 0 else 3)
        k = np.arange(m) % n
        t = (0.40 + 0.42 * (np.arange(m) // n) / max(m // n - 1, 1))[:, None] + rng.uniform(-0.03, 0.03, (m, 1))
        ribbons(p, lod, b[k] * (1 - t) + end[k] * t, np.arange(m) * 2.4 + rng.uniform(-0.4, 0.4, m), rng.uniform(0.10, 0.19, m) * (1.25 - 0.7 * (t[:, 0] - 0.4)), 0.020 * (1 + 0.6 * lod), rng.uniform(0.86, 0.95, m), PLAIN["dock"], segs=2, droop=0.10, tip=0.15, foot=0.25, seed=56, ao0=0.75, sway=0.9)
        m = 6 - 2 * lod
        ribbons(p, lod, np.repeat(b[:1], m, 0), np.arange(m) * 6.283 / m, rng.uniform(0.20, 0.36, 6)[:m], 0.06, 0.55, np.where(np.arange(m) % 3, PLAIN["rush"], PLAIN["dock"]), segs=3 - lod, droop=0.6, foot=0.35, seed=57, ao0=0.45)
    return p


def maize():
    """One plant of ripe maize; the rows are laid out by CropLayer."""
    p = Plant(3)
    for lod in range(3):
        rng = np.random.default_rng(63)
        h = 2.15
        line = np.array([[0, -0.05, 0], [0.01, h * 0.5, 0.0], [0.03, h, 0.01]])
        p.tube(lod, line if lod == 0 else line[[0, 2]], np.array([0.014, 0.011, 0.005]) if lod == 0 else np.array([0.014, 0.006]), 4 if lod == 0 else 3, PLAIN["maize"], 0.3, np.array([0.35, 0.7, 1.0]) if lod == 0 else np.array([0.35, 1.0]), np.array([0, 0.3, 0.8]) if lod == 0 else np.array([0, 0.8]))
        n = (9, 6, 3)[lod]
        y = np.linspace(0.35, 1.95, n)
        a = np.arange(n) * np.pi + rng.normal(0, 0.35, n)
        ribbons(p, lod, np.column_stack([y * 0.01, y, y * 0]), a, rng.uniform(0.60, 0.92, n) * np.interp(y, [0.3, 1.0, 2.0], [0.8, 1.0, 0.65]), (0.075, 0.095, 0.15)[lod], 0.78, np.where(rng.random(n) < 0.8, PLAIN["maize"], PLAIN["reed_green"]), segs=(4, 2, 2)[lod], droop=0.78, seed=64, ao0=0.55, sway=0.9, tip=0.03, soft=0.5)
        if lod < 2:
            m = 6 - 3 * lod
            ribbons(p, lod, np.repeat([[0.03, h - 0.03, 0.01]], m, 0), np.arange(m) * 6.28 / m, 0.26, 0.016 * (1 + lod), 0.93, PLAIN["straw"], segs=2 - lod, droop=0.3, seed=65, sway=1.0, ao0=0.9)
        c = np.array([0.0, 1.05, 0.0])
        g = unit(np.array([[0.35, 1.0, 0.1]]))[0]
        s = np.array([0, 0.05, 0.15, 0.22])
        p.tube(lod, c + np.outer(s, g), np.array([0.012, 0.030, 0.026, 0.006]), (5, 3, 3)[lod], PLAIN["cob"], 0.3, 0.8, 0.5)
    return p


# --- Boulders -----------------------------------------------------------------------------------------------

def boulder(seed, stretch, cuts, rough=0.10):
    from raster import icosphere
    from scipy.ndimage import map_coordinates
    p = Plant(3)
    rng = np.random.default_rng(seed)
    grid = rng.normal(0, 1, (10, 10, 10))
    planes = unit(rng.normal(0, 1, (cuts, 3)))
    depth = rng.uniform(0.55, 0.92, cuts)
    for lod, level in enumerate((3, 2, 1)):
        V, F = icosphere(level)
        q = np.array(V, float)
        d = np.ones(len(q))
        for n_, k in zip(planes, depth):
            c = q @ n_
            d = np.where(c > 1e-6, np.minimum(d, k / np.maximum(c, 1e-6)), d)
        s = map_coordinates(grid, ((q * 1.7 + 3.5) % 10).T, order=1, mode="wrap") * 0.65 + map_coordinates(grid, ((q * 4.1 + 1.5) % 10).T, order=1, mode="wrap") * 0.35
        P = q * (d * (1 + rough * s))[:, None] * np.asarray(stretch)
        P[:, 1] = P[:, 1] + stretch[1] * 0.45
        N = np.zeros_like(P)
        g = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        for k in range(3):
            np.add.at(N, F[:, k], g)
        N = unit(N)
        if (N * unit(P - P.mean(0))).sum() < 0:
            N, F = -N, F[:, [0, 2, 1]]
        ao = np.clip(0.45 + 0.75 * P[:, 1] / (stretch[1] * 1.2), 0.35, 1.0)
        p.add(lod, P, N, P[:, [0, 2]], BARK["smooth"], seed * 0.17 % 1, ao, 0.5, 0, 0, F[:, [0, 2, 1]])
    return p


PLANTS = {
    "shrub_round": lambda: [shrub(1, 1.7, 1.05, "box", (120, 48, 18), 0.52)], "shrub_flower": lambda: [shrub(2, 1.45, 0.95, "box", (104, 42, 16), 0.50, flowers=("violet", 26, 0.075))],
    "shrub_rose": lambda: [shrub(3, 1.25, 0.75, "hawthorn", (72, 30, 12), 0.48, extra=("bare", 0.2), flowers=("red", 12, 0.05), low=0.5)], "shrub_wild": lambda: [shrub(4, 2.5, 1.45, "hawthorn", (130, 52, 20), 0.72, extra=("bare", 0.22), stems=7, rough=0.55)],
    "shrub_box": lambda: [shrub(5, 1.0, 0.55, "box", (96, 36, 14), 0.34, rough=0.05, shape=0.2)], "bramble": lambda: [shrub(6, 1.05, 1.45, "bramble", (120, 50, 20), 0.66, rough=0.5, stems=4, extra=("bare", 0.08))],
    "gorse": lambda: [shrub(7, 1.45, 1.10, "gorse", (120, 50, 20), 0.60, rough=0.4, extra=("bare", 0.05))], "fern": lambda: [bracken(), bracken(9)], "stump": lambda: [stump()],
    "hedge_low": lambda: [hedge(11, 2.0, 0.55, 0.92, [("box", 1.0)], (60, 40, 16), 0.42, 2 / 3)], "hedge": lambda: [hedge(12, 3.0, 0.85, 1.72, [("box", 1.0)], (110, 76, 28), 0.52, 0.75)],
    "hedge_field": lambda: [hedge(13, 3.0, 1.35, 1.75, [("hawthorn", 0.90), ("oak", 0.10)], (100, 72, 28), 0.85, 1.0, ragged=1.0)],
    "reed": lambda: [reed()], "cattail": lambda: [cattail()], "rush": lambda: [rush()], "tussock": lambda: [tussock()], "flower_white": lambda: [flower("white", 0.62, 7, 0.0145, 71, umbel=11)],
    "flower_yellow": lambda: [flower("yellow", 0.70, 7, 0.0125, 81, umbel=11)], "flower_violet": lambda: [flower("violet", 0.55, 8, 0.028, 91)], "heather": lambda: [heather()], "dock": lambda: [dock()], "maize": lambda: [maize()],
}
ROCKS = {"boulder_a": lambda: [boulder(1, (1.0, 0.72, 0.85), 9)], "boulder_b": lambda: [boulder(2, (1.0, 0.55, 0.70), 12, 0.08)], "boulder_c": lambda: [boulder(3, (0.85, 1.05, 0.80), 8, 0.12)]}
PLANTS_ALL = {**PLANTS, **ROCKS}
