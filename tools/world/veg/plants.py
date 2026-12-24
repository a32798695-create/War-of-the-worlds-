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
        discs(p, 0, q, rad * rng.uniform(0.7, 1.2, count), PLAIN[color], normal=w + UP * 0.3, sides=7, sway=0.6)
        discs(p, 1, q[: count // 2], rad * 1.4, PLAIN[color], normal=w[: count // 2] + UP * 0.3, sides=4, sway=0.6)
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

def hedge(seed, length, width, height, cells, counts, size, ragged=0.0, bottom=0.05, core=0.62):
    """cells: [(name, share), ...]. counts: cards per level."""
    rng = np.random.default_rng(seed)
    p = Plant(3)
    names, share = [c[0] for c in cells], np.array([c[1] for c in cells], float)
    n = max(counts)
    hw = width / 2
    area = np.array([height, height, width])
    face = rng.choice(3, n, p=area / area.sum())
    x = (np.arange(n) * 0.6180339 % 1.0) * length
    u = rng.random(n)
    top = height * (1 + ragged * 0.18 * np.sin(x / length * 2 * np.pi * 2 + 1.0))
    y = np.where(face == 2, top, bottom + (top - bottom) * u)
    side = np.where(face == 0, -1.0, 1.0)
    z = np.where(face == 2, (u - 0.5) * width, side * hw)
    nrm = np.stack([np.zeros(n), np.where(face == 2, 1.0, 0.18), np.where(face == 2, (u - 0.5) * 0.9, side)], 1)
    nrm = unit(nrm)
    at = np.stack([x, y, z], 1) + nrm * (rng.normal(-0.02, 0.03 + ragged * 0.13, n))[:, None]
    axis = unit(nrm * 0.55 + UP * np.where(face == 2, 0.5, 0.75)[:, None] + rng.normal(0, 0.45, (n, 3)))
    if ragged:
        shoots = (face == 2) & (rng.random(n) < 0.35 * ragged)
        at[shoots, 1] += rng.uniform(0.05, 0.45, shoots.sum()) * ragged
    ref = unit(nrm + rng.normal(0, 0.30, (n, 3)))
    cell = np.array([CELLS.index(names[i]) for i in rng.choice(len(names), n, p=share / share.sum())])
    if ragged:
        cell = np.where((y < 0.55) & (rng.random(n) < 0.45), CELLS.index("bramble"), cell)
    ao = np.clip(0.52 + 0.48 * np.clip(at[:, 1] / height, 0, 1) ** 0.7, 0, 1)
    for lod, count in enumerate(counts):
        q = slice(0, count)
        s = size * (1.0, 1.75, 2.6)[lod] * rng.uniform(0.75, 1.2, count)
        b = at[q] - axis[q] * s[:, None] * 0.5
        b[:, 1] = np.maximum(b[:, 1], 0.0)
        # Thin twigs seen from afar would close to a brown sheet.
        kind = np.where((cell[q] == CELLS.index("bare")) & (lod > 0), CELLS.index(names[0]), cell[q])
        p.cards(lod, b, axis[q], ref[q], s, s, kind + (CLUMP if lod else 0), ao[q], 0.15 + 0.35 * np.clip(b[:, 1] / height, 0, 1), (x[q] * 0.37) % 1, np.random.default_rng(3), folded=False, crown=0.0)
        # Outward normals: the sheet should read as one leafy wall.
        part = list(p.parts[lod][-1])
        part[1] = unit(np.repeat(nrm[q], 4, 0) + part[1] * 0.35 + UP * 0.25).astype(np.float32)
        p.parts[lod][-1] = tuple(part)
        # Dark inside.
        k, h2 = hw * core, height * (0.90 if not ragged else 0.78)
        X = np.array([0, length])
        P = np.array([[a, yy, zz] for a in X for yy, zz in ((-0.1, -k), (h2, -k * 0.85), (h2, k * 0.85), (-0.1, k))])
        T = np.array([[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7]])
        flat = P[T].reshape(-1, 3)
        N = np.repeat(unit(np.cross(P[T][:, 1] - P[T][:, 0], P[T][:, 2] - P[T][:, 0])), 3, 0)
        p.add(lod, flat, N, flat[:, :2], PLAIN["shade"], 0, 1.0, 0.5, 0, 0, np.arange(30).reshape(-1, 3)[:, [0, 2, 1]])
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
    "hedge_low": lambda: [hedge(11, 2.0, 0.55, 0.92, [("box", 1.0)], (210, 72, 26), 0.34)], "hedge": lambda: [hedge(12, 3.0, 0.85, 1.72, [("box", 0.80), ("beech", 0.20)], (400, 140, 48), 0.46)],
    "hedge_field": lambda: [hedge(13, 3.0, 1.35, 1.75, [("hawthorn", 0.72), ("bare", 0.20), ("oak", 0.08)], (330, 124, 46), 0.72, ragged=1.0)],
    "reed": lambda: [reed()], "cattail": lambda: [cattail()], "rush": lambda: [rush()], "tussock": lambda: [tussock()], "flower_white": lambda: [flower("white", 0.62, 7, 0.0145, 71, umbel=11)],
    "flower_yellow": lambda: [flower("yellow", 0.70, 7, 0.0125, 81, umbel=11)], "flower_violet": lambda: [flower("violet", 0.55, 8, 0.028, 91)], "heather": lambda: [heather()], "dock": lambda: [dock()], "maize": lambda: [maize()],
}
ROCKS = {"boulder_a": lambda: [boulder(1, (1.0, 0.72, 0.85), 9)], "boulder_b": lambda: [boulder(2, (1.0, 0.55, 0.70), 12, 0.08)], "boulder_c": lambda: [boulder(3, (0.85, 1.05, 0.80), 8, 0.12)]}
PLANTS_ALL = {**PLANTS, **ROCKS}
