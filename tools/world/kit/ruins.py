"""Derelict places and landmarks. Footprints follow catalogue.py."""
from industry import *


def ragged(L, base, amp, seed, step=0.7, left=None, right=None):
    """Broken wall top as a polyline, the same at every detail level."""
    rng = np.random.default_rng(seed)
    n = max(int(L / step), 2)
    x = np.linspace(0, L, n + 1)
    y = np.full(n + 1, float(base)) if np.isscalar(base) else np.interp(x, np.linspace(0, L, len(base)), base)
    y = y + rng.normal(0, amp, n + 1)
    if left is not None:
        y[0] = left
    if right is not None:
        y[-1] = right
    pts = [(0.0, y[0])]
    for i in range(1, n + 1):
        # Stones break off in steps.
        c = x[i] - (x[1] - x[0]) * rng.uniform(0.2, 0.8)
        pts += [(c, pts[-1][1]), (c, y[i])]
    pts.append((L, pts[-1][1]))
    return pts


def rubble(k, x, z, r, h, seed, code="rubble", n=26):
    """Heap of fallen stone: a mound with loose blocks."""
    rng = np.random.default_rng(seed)
    m = {0: 10, 1: 7}.get(k.lod, 5)
    q = np.arange(m) / m * 2 * np.pi
    ring = lambda f, y: [(x + r * f * (1 + 0.18 * np.sin(3 * a + seed)) * np.cos(a), y, z + r * f * (1 + 0.18 * np.sin(3 * a + seed)) * np.sin(a)) for a in q]
    a, b, top = ring(1.0, -0.15), ring(0.55, h * 0.62), (x, h, z)
    for i in range(m):
        j = (i + 1) % m
        k.face([a[j], a[i], b[i], b[j]], code)
        k.face([b[j], b[i], top], code)
    if k.lod == 0:
        for i in range(n):
            t, d = rng.uniform(0, 2 * np.pi), r * np.sqrt(rng.uniform(0.1, 1.7))
            s = rng.uniform(0.10, 0.26)
            y = max(h * (1 - d / r), 0) * 0.8
            with k.at(x + d * np.cos(t), y, z + d * np.sin(t), rng.uniform(0, 6), rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5)):
                k.box(-s, s, -s * 0.5, s * 0.5, -s * 0.7, s * 0.7, code)


def timbers(k, items, code="timber", t=0.16):
    if k.lod < 2:
        for a, b in items:
            k.beam(a, b, t, t * 1.2, code)


def ruin_shell(k, name, tops, front, back=(), left=(), right=(), t=0.38, code="WALL", inn="plaster", seed=3, floor="floor"):
    """Roofless walls. tops: base heights of F, B, L, R walls."""
    x0, x1, z0, z1 = size(name)
    for i, (w, base, holes) in enumerate((("F", tops[0], front), ("B", tops[1], back), ("L", tops[2], left), ("R", tops[3], right))):
        a, b = FRAMES[w][0](x0, x1, z0, z1)
        L = np.hypot(b[0] - a[0], b[1] - a[1])
        line = ragged(L, base, 0.22, seed + i)
        hi = lambda x: np.interp(x, [p[0] for p in line], [p[1] for p in line])
        keep = []
        for c, y, ww, hh in holes:
            u = FRAMES[w][1](c, x0, x1, z0, z1)
            top = min(hi(u - ww / 2), hi(u + ww / 2), hi(u)) - 0.12
            if top > y + 0.4:
                keep.append((u - ww / 2, u + ww / 2, max(y, G0), min(y + hh, top)))
        thick(k, a, b, G0, line, keep, t, code, inn, "rubble", open_dark=False)
    if floor:
        k.face([(x0, 0.03, z1), (x1, 0.03, z1), (x1, 0.03, z0), (x0, 0.03, z0)], floor, tint=(0.55, 0.52, 0.48))
    return x0, x1, z0, z1


def ruin_house(k):
    """Two-storey house after a fire: walls, a chimney, a few charred beams."""
    x0, x1, z0, z1 = ruin_shell(k, "ruin_house", ([4.9, 3.4, 2.6, 3.8, 5.0], [5.2, 4.6, 2.2, 3.0], [5.0, 6.2, 5.4], [3.0, 5.6, 6.8, 5.2]), [(-1.0, 0, 1.1, 2.15), (2.4, 0.85, 1.2, 1.4), (-3.4, 0.85, 1.1, 1.4), (-3.2, 3.4, 1.0, 1.3)], [(2.2, 0.9, 1.2, 1.3), (-2.4, 0, 1.0, 2.1)], [(0.4, 3.4, 0.9, 1.2)], [(-0.6, 3.4, 0.9, 1.2), (0.8, 0.9, 1.0, 1.3)], code="brick_red", seed=11)
    k.box(x1 - 1.35, x1 - 0.38, 0, 7.0, -0.7, 0.7, "brick_red", skip="b")
    if k.lod < 3:
        k.rect(-0.45, 0.45, 0, 0.01, 0, "SOOT")
        k.box(x1 - 1.45, x1 - 1.30, 0.0, 1.3, -0.45, 0.45, "SOOT", skip="rb")
        rubble(k, -2.6, 1.4, 1.7, 0.9, 5)
        rubble(k, 1.7, 2.4, 1.3, 0.6, 6, "brick_red")
        rubble(k, 1.2, -4.8, 1.2, 0.35, 7, "brick_red", 14)
        timbers(k, [((-4.3, 2.75, 1.0), (4.2, 2.75, 1.0)), ((-4.3, 2.75, -1.2), (0.8, 2.2, -1.0)), ((-3.6, 0.6, 2.0), (1.4, 3.2, 0.4)), ((2.6, 0.1, 1.4), (4.3, 4.4, -0.6)), ((-1.0, 0.15, -0.6), (2.2, 0.5, 1.6))])
        if k.lod < 2:
            k.box(-4.3, -1.6, 2.86, 2.92, 0.9, 3.4, "planks")
    ivy(k, x0 - 0.03, -2.0, 1.6, 3.8, (-1, 0), 4)
    ivy(k, 3.6, z0 - 0.03, 1.8, 2.6, (0, -1), 5)


def ivy(k, x, z, w, h, out, seed):
    """Climbing ivy: a cushion of leaves, thick in the middle, flat at its ragged rim, single
    shoots ahead of the rest. All levels follow the same outline."""
    if k.lod >= 3:
        return
    rng = np.random.default_rng(seed)
    o = np.array([out[0], 0, out[1]], float)
    s = np.cross(UP, o)
    c = np.array([x, 0, z], float)
    ph = rng.uniform(0, 2 * np.pi, 8)
    turning = rng.random() < 0.5
    heart = 0.44 * h

    def rim(a):
        """How far it reaches from its heart in the direction a: 0 to the side, pi / 2 up."""
        # Round above, straight down to a broad foot below.
        high, e = (h - heart, 2.4) if np.sin(a) > 0 else (heart + 0.9, 7.0)
        round_ = ((abs(np.cos(a)) / (w / 2)) ** e + (abs(np.sin(a)) / high) ** e) ** (-1 / e)
        return round_ * (0.80 + 0.13 * np.sin(2 * a + ph[0]) + 0.10 * np.sin(5 * a + ph[1]) + 0.06 * np.sin(11 * a + ph[2]))

    def at(a, f):
        r = rim(a) * f
        u, v = r * np.cos(a), max(heart + r * np.sin(a), -0.3)
        lump = 0.62 + 0.24 * np.sin(3.1 * u + 2.3 * v + ph[4]) + 0.14 * np.sin(6.7 * u - 4.9 * v + ph[5])
        return c + s * u + UP * v + o * (0.015 + min(0.24, 0.09 * w) * lump * (1 - f ** 3))

    def away(a, f):
        """Rounded: at the rim it looks aside."""
        side = s * np.cos(a) + UP * np.sin(a)
        d = 0.05
        p, q = at(a, f), at(a, min(f + d, 1.0) if f < 0.5 else f - d)
        slope = (q - p) @ o / max(np.linalg.norm(q - p), 1e-6) * (1 if f < 0.5 else -1)
        return unit(o - side * slope * 0.8)

    def tone(p, rand=0.0):
        """Green below; what gets the sun has turned in autumn."""
        red = np.clip((p[1] / h - 0.45) * 1.8 + rand, 0, 1) if turning else 0.0
        return np.array([1.0, 1.05, 0.9]) * (1 - red) + np.array([2.6, 0.95, 0.6]) * red

    m, rings = {0: (22, (0.0, 0.35, 0.68, 0.90, 1.0)), 1: (22, (0.0, 0.5, 0.85, 1.0)), 2: (16, (0.0, 0.7, 1.0))}[k.lod]
    A = np.arange(m) / m * 2 * np.pi
    grid = [[(at(a, f), away(a, f), tone(at(a, f), 0.25 * np.sin(4 * a + ph[6]))) for a in A] for f in rings]
    for j in range(len(rings) - 1):
        for i in range(m):
            q = [grid[j][i], grid[j + 1][i], grid[j + 1][(i + 1) % m], grid[j][(i + 1) % m]]
            for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                k.face([e[0] for e in t], "ivy", nrm=[e[1] for e in t], tint=[e[2] for e in t])
    # Shoots along the rim, close to the wall.
    for i in range(int((w + h) * (5.0, 2.5, 1.0)[k.lod])):
        a = rng.uniform(-0.5, np.pi + 0.5)
        turn, i = np.modf(a / (2 * np.pi) % 1.0 * m)
        foot = grid[-1][int(i)][0] * (1 - turn) + grid[-1][(int(i) + 1) % m][0] * turn
        way = unit(s * np.cos(a) + UP * (np.sin(a) + 0.35) + (s * rng.normal() + UP * rng.normal()) * 0.35)
        wide = np.cross(way, o)
        long, broad = rng.uniform(0.14, 0.48), rng.uniform(0.06, 0.13)
        foot = foot + o * rng.uniform(0.004, 0.02) - way * 0.14
        if foot[1] < 0.1:
            continue
        k.face([foot - wide * broad, foot + wide * broad, foot + wide * broad * 0.7 + way * long * 0.7, foot + way * long, foot - wide * broad * 0.8 + way * long * 0.55], "ivy", nrm=[o] * 5, tint=tone(foot, 0.2))


def ruin_cottage(k):
    x0, x1, z0, z1 = ruin_shell(k, "ruin_cottage", ([2.0, 2.6, 2.2], [1.4, 2.4, 1.2, 2.2], [2.6, 5.0, 3.0], [2.4, 5.4, 2.8]), [(-0.6, 0, 1.0, 1.95), (2.7, 0.85, 1.1, 1.0), (-3.0, 0.85, 1.1, 1.0)], [(2.6, 0, 0.95, 1.95)], [], [], 0.5, "rubble", "rubble", 21, "straw")
    k.box(x1 - 1.4, x1 - 0.5, 0, 5.6, -0.65, 0.65, "rubble", skip="b")
    rubble(k, -3.0, 0.8, 1.6, 0.8, 8)
    rubble(k, 0.9, 4.3, 1.4, 0.5, 9)
    timbers(k, [((-4.3, 2.0, -0.6), (0.4, 0.2, 0.9)), ((0.8, 0.15, -1.5), (3.6, 2.2, 0.4))])
    ivy(k, x0 - 0.03, 0.4, 2.6, 3.6, (-1, 0), 6)
    ivy(k, 2.0, z1 + 0.03, 2.4, 1.8, (0, 1), 7)


def ruin_barn(k):
    """Barn with half its roof fallen in."""
    x0, x1, z0, z1 = size("ruin_barn")
    L, D = x1 - x0, z1 - z0
    e, r = 4.2, 3.3
    thick(k, (x0, z0), (x0, z1), G0, ragged(D, [4.2, 4.2, 4.0, 2.6, 1.8, 3.4], 0.15, 31, 0.9), [(4.0, 4.8, 1.6, 2.6)], 0.45, "WALL", "rubble", "rubble", False)
    thick(k, (x1, z1), (x1, z0), G0, ragged(D, [3.6, 1.6, 2.4, 4.1, 4.2, 4.2], 0.15, 32, 0.9), [(10.0, 11.2, 1.4, 2.6)], 0.45, "WALL", "rubble", "rubble", False)
    line = [(0, e), (L / 2, e + r), (L, e)]
    thick(k, (x1, z0), (x0, z0), G0, line, [(L / 2 - 1.8, L / 2 + 1.8, G0, 3.6)], 0.45, "WALL", "rubble", "rubble", False)
    thick(k, (x0, z1), (x1, z1), G0, ragged(L, [3.4, 5.6, 7.2, 4.0], 0.2, 33, 0.8), [(L / 2 - 0.5, L / 2 + 0.5, 3.6, 4.8)], 0.45, "WALL", "rubble", "rubble", False)
    # Surviving roof over the front half, torn at the edge.
    edge = [(-0.35, 0.0), (0.2, 0.8), (-0.5, 1.7), (0.4, 2.6), (-0.1, 3.4)]
    s = r / (L / 2)
    for g in (-1, 1):
        ye = e - 0.3 * s
        p = [(g * (L / 2 + 0.3), ye + 0.05, z0 - 0.25)]
        for i, (dz, up) in enumerate(edge):
            f = up / 3.4
            p.append((g * (L / 2 + 0.3) * (1 - f), ye + 0.05 + (e + r - ye) * f, (0.4 if g < 0 else -1.4) + dz * 2.2))
        p.append((0, e + r + 0.05, z0 - 0.25))
        q = p if g < 0 else p[::-1]
        c = np.mean(q, axis=0)
        for i in range(len(q)):
            k.face([q[i], q[(i + 1) % len(q)], c], "ROOF")
            k.face([q[(i + 1) % len(q)] - UP * 0.08, q[i] - UP * 0.08, c - UP * 0.08], "planks", ao=0.6)
    if k.lod < 3:
        for z in np.linspace(z0 + 1.0, z1 - 1.5, 7):
            whole = z < 1.5
            for g in (-1, 1):
                if whole or g < 0 and z < 5:
                    k.beam((g * (L / 2 - 0.2), e - 0.05, z), (0, e + r - 0.1, z), 0.14, 0.18, "timber", caps=False)
            if whole:
                k.beam((x0 + 0.2, e, z), (x1 - 0.2, e, z), 0.18, 0.22, "timber", caps=False)
        timbers(k, [((-3.5, 0.2, 5.0), (1.5, 3.4, 3.2)), ((-1.0, 0.2, 7.0), (3.8, 1.2, 4.6)), ((2.0, 0.3, 2.6), (-3.9, 2.8, 6.4))])
        rubble(k, 1.6, 5.4, 2.0, 0.8, 34)
        rubble(k, x1 + 0.6, 4.6, 1.5, 0.6, 35)
    k.face([(x0, 0.03, z1), (x1, 0.03, z1), (x1, 0.03, z0), (x0, 0.03, z0)], "straw", tint=(0.4, 0.36, 0.3))
    ivy(k, x0 - 0.03, 5.5, 4.0, 3.0, (-1, 0), 9)


def boarded_house(k):
    """Empty house: boards over the openings, a hole in the roof."""
    x0, x1, z0, z1 = size("boarded_house")
    e, r = 5.1, 2.9
    F = [(-1.0, 0.0, 1.0, 2.1), (2.4, 0.85, 1.2, 1.4), (-3.4, 0.85, 1.2, 1.4), (-3.2, 3.4, 1.05, 1.35), (0, 3.4, 1.05, 1.35), (3.2, 3.4, 1.05, 1.35)]
    B = [(1.6, 0.0, 0.95, 2.05), (-2.0, 0.9, 1.2, 1.3), (-2.6, 3.4, 1.0, 1.3), (2.6, 3.4, 1.0, 1.3)]
    S = [(0.3, 3.5, 0.9, 1.2)]
    rng = np.random.default_rng(5)
    for w, items in (("F", F), ("B", B), ("L", S), ("R", S)):
        a, b = FRAMES[w][0](x0, x1, z0, z1)
        with k.on_wall(a, b, 0.0) as L:
            holes = []
            for c, y, ww, hh in items:
                u = FRAMES[w][1](c, x0, x1, z0, z1)
                holes.append((u - ww / 2, u + ww / 2, y, y + hh))
            panel(k, L, G0, e if w in "FB" else [(0, e), (L / 2, e + r), (L, e)], holes, "WALL")
            for h in holes:
                if k.lod >= 2:
                    k.rect(h[0], h[1], h[2], h[3], 0.02, "planks")
                    continue
                reveal(k, *h, 0.14, "WALL", h[2] > 0.1)
                k.rect(h[0], h[1], h[2], h[3], -0.14, "SOOT")
                n = 5 if h[3] - h[2] < 1.6 else 8
                for i in range(n):
                    if rng.random() < 0.86:
                        y = h[2] + 0.06 + (h[3] - h[2] - 0.2) * i / (n - 1)
                        t = rng.normal(0, 0.05)
                        k.face([(h[0] - 0.1, y - 0.08 - t, 0.02), (h[1] + 0.1, y - 0.08 + t, 0.02), (h[1] + 0.1, y + 0.08 + t, 0.02), (h[0] - 0.1, y + 0.08 - t, 0.02)], "planks", turn=True)
                if h[2] > 0.1:
                    k.box(h[0] - 0.07, h[1] + 0.07, h[2] - 0.075, h[2], -0.05, 0.055, "ashlar", skip="k")
                k.box(h[0] - 0.12, h[1] + 0.12, h[3], h[3] + 0.17, -0.01, 0.022, "ashlar", skip="k")
    s = r / ((z1 - z0) / 2)
    ye, yr, zm = e - 0.28 * s + 0.04, e + r + 0.04, 0.0
    slab(k, [(x0 - 0.1, ye, z1 + 0.28), (x1 + 0.1, ye, z1 + 0.28), (x1 + 0.1, yr, zm), (x0 - 0.1, yr, zm)], 0.1, "ROOF", edges=(0, 1, 3))
    at = lambda x, f: (x, ye + (yr - ye) * f, (z0 - 0.28) * (1 - f))
    hole_ = [at(0.4, 0.42), at(2.3, 0.36), at(2.8, 0.62), at(1.7, 0.84), at(0.2, 0.74)]
    outer = [at(x1 + 0.1, 0), at(x0 - 0.1, 0), at(x0 - 0.1, 1), at(x1 + 0.1, 1)]
    # Slope around the hole, laid out as a fan of pieces.
    ring = [(outer[0], hole_[1], hole_[2]), (outer[0], outer[1], hole_[0]), (outer[0], hole_[0], hole_[1]), (outer[1], outer[2], hole_[4]), (outer[1], hole_[4], hole_[0]), (outer[2], outer[3], hole_[3]), (outer[2], hole_[3], hole_[4]), (outer[3], outer[0], hole_[2]), (outer[3], hole_[2], hole_[3])]
    for t in ring:
        p = [np.array(q) for q in t]
        if np.cross(p[1] - p[0], p[2] - p[0])[1] < 0:
            p = p[::-1]
        k.face(p, "ROOF")
    if k.lod < 2:
        k.face([np.array(q) - UP * 0.5 for q in hole_][::-1] if np.cross(np.array(hole_[1]) - hole_[0], np.array(hole_[2]) - hole_[0])[1] < 0 else [np.array(q) - UP * 0.5 for q in hole_], "SOOT")
        for x in (0.7, 1.4, 2.1):
            k.beam(at(x, 0.30), at(x, 0.90), 0.07, 0.1, "timber", caps=False)
        gutter(k, (x0 + 1.0, ye - 0.35, z0 - 0.33), (x0 - 0.1, ye - 0.03, z0 - 0.33), code="TRIM")
        gutter(k, (x1 + 0.1, ye - 0.03, z0 - 0.33), (x0 + 3.0, ye - 0.08, z0 - 0.33), code="TRIM")
    chimney(k, x0 + 0.45, 0, yr - 0.8, yr + 0.35, 0.62, 1.2, 0)
    ivy(k, x1 + 0.03, 0.8, 3.4, 4.6, (1, 0), 12)


def ruin_chapel(k):
    """Roofless chapel with its east window still standing."""
    x0, x1, z0, z1 = size("ruin_chapel")
    L, D = x1 - x0, z1 - z0
    t = 0.7

    def wall(a, b, line, windows, door_=None):
        holes = [(x, x + w, y, y + h) for x, y, w, h in windows]
        thick(k, a, b, G0, line, holes, t, "rubble", "rubble", "rubble", False)
        with k.on_wall(a, b, 0.0):
            for x, y, w, h in windows:
                arched(k, x, y, w, h, t, "rubble", fill=None, mullions=0, frame="ashlar")
                if k.lod < 2:
                    # Spandrels on the inside, tracery stump.
                    p = arch_points(x, y, w, h, 3)
                    m = len(p) // 2
                    for i in range(m):
                        k.face([(x, y + h, -t), (p[i + 1][0], p[i + 1][1], -t), (p[i][0], p[i][1], -t)], "rubble")
                        j = len(p) - 1 - i
                        k.face([(x + w, y + h, -t), (p[j][0], p[j][1], -t), (p[j - 1][0], p[j - 1][1], -t)], "rubble")
                    if w > 1.5:
                        k.box(x + w / 2 - 0.09, x + w / 2 + 0.09, y, y + h * 0.62, -t / 2 - 0.1, -t / 2 + 0.1, "ashlar", skip="b")
    wall((x1, z0), (x0, z0), ragged(L, [6.4, 8.4, 7.2, 8.2], 0.3, 41), [(L / 2 - 1.0, 0.0, 2.0, 3.4)])
    wall((x0, z0), (x0, z1), ragged(D, [5.2, 5.4, 4.6, 3.0, 5.0, 5.4], 0.3, 42), [(3.2, 1.5, 1.1, 2.6), (7.6, 1.5, 1.1, 2.2) if False else (3.2, 1.5, 1.1, 2.6), (13.4, 1.5, 1.1, 2.6)][::2])
    wall((x1, z1), (x1, z0), ragged(D, [5.4, 4.4, 2.4, 1.2, 1.8, 5.0], 0.25, 43), [(2.8, 1.5, 1.1, 2.4)])
    wall((x0, z1), (x1, z1), [(0, 5.6), (1.2, 5.6), (1.2, 7.4), (2.4, 7.4), (2.4, 9.2), (L / 2 - 0.4, 9.2), (L / 2 - 0.4, 10.4), (L / 2 + 0.8, 10.4), (L / 2 + 0.8, 8.8), (L - 1.4, 8.8), (L - 1.4, 6.2), (L, 6.2)], [(L / 2 - 1.4, 2.0, 2.8, 5.2)])
    rubble(k, 2.6, -2.2, 1.8, 0.8, 44)
    rubble(k, x1 + 0.8, 1.0, 1.7, 0.9, 45)
    rubble(k, -2.4, 3.0, 1.1, 0.4, 46)
    k.face([(x0, 0.02, z1), (x1, 0.02, z1), (x1, 0.02, z0), (x0, 0.02, z0)], "flags", tint=(0.55, 0.58, 0.46))
    if k.lod < 2:
        k.box(-1.0, 1.0, 0.0, 0.95, z1 - 2.6, z1 - 1.7, "ashlar", skip="b")
    ivy(k, x0 - 0.03, 2.0, 4.6, 4.4, (-1, 0), 14)
    ivy(k, 2.4, z1 + 0.03, 3.4, 6.0, (0, 1), 15)


def castle_keep(k):
    """Broken tower house on a hill."""
    x0, x1, z0, z1 = size("castle_keep")
    t, L = 2.1, x1 - x0
    slit = lambda u, y: (u - 0.2, u + 0.2, y, y + 1.5)
    for i, (a, b, tops, holes) in enumerate((((x1, z0), (x0, z0), [7.0, 8.6, 9.6, 12.6, 12.0], [(L / 2 - 1.1, L / 2 + 1.1, G0, 3.0), slit(11.2, 5.0)]), ((x0, z0), (x0, z1), [13.0, 14.6, 15.2, 15.6], [slit(4.0, 5.0), slit(10.4, 5.0), (6.6, 8.2, 9.0, 11.2)]),
                                                   ((x0, z1), (x1, z1), [16.6, 16.8, 15.6, 14.0, 10.0], [slit(3.8, 5.0), (6.6, 8.2, 9.0, 11.2), slit(11.4, 5.0)]), ((x1, z1), (x1, z0), [9.6, 7.6, 5.0, 6.2, 7.4], [slit(4.6, 2.4), slit(10.4, 2.4)]))):
        thick(k, a, b, G0, ragged(L, tops, 0.45, 51 + i, 1.1), holes, t, "rubble", "rubble", "rubble", False)
        if k.lod < 2:
            with k.on_wall(a, b, 0.0) as W:
                k.box(-0.2, W + 0.2, G0, 1.1, 0, 0.35, "rubble", skip="kb") if i else None
                k.box(-0.12, W + 0.12, 7.9, 8.15, 0, 0.12, "ashlar", skip="k") if i in (1, 2) else None
    if k.lod < 2:
        # Joist holes, a stair fragment, floor corbels.
        for x in np.linspace(x0 + 3, x1 - 3, 6):
            k.box(x - 0.18, x + 0.18, 7.8, 8.2, z1 - t - 0.35, z1 - t, "ashlar", skip="f")
        for i in range(10):
            k.box(x0 + t, x0 + t + 1.5, 0, 0.35 * (i + 1), z0 + t + i * 0.42, z0 + t + (i + 1) * 0.42, "rubble", skip="bl")
    rubble(k, 3.0, 1.5, 2.8, 1.5, 55, n=40)
    rubble(k, x1 + 1.4, -1.0, 2.6, 1.3, 56, n=36)
    k.face([(x0, 0.03, z1), (x1, 0.03, z1), (x1, 0.03, z0), (x0, 0.03, z0)], "gravel", tint=(0.6, 0.62, 0.5))
    ivy(k, -2.5, z1 + 0.03, 5.0, 7.5, (0, 1), 16)
    ivy(k, x0 - 0.03, -3.0, 4.0, 6.0, (-1, 0), 17)


def castle_wall(k):
    x0, x1, _, _ = size("castle_wall")
    line = ragged(x1 - x0, [2.2, 4.6, 5.4, 4.8, 3.2, 1.4], 0.35, 61, 0.9)
    thick(k, (x1, -1.1), (x0, -1.1), G0 - 0.4, line, [], 2.2, "rubble", "rubble", "rubble")
    for x, h in ((x0, line[-1][1]), (x1, line[0][1])):
        s = 1 if x > 0 else -1
        p = [(x, G0 - 0.4, 1.1), (x, G0 - 0.4, -1.1), (x, h, -1.1), (x, h, 1.1)]
        k.face(p if s > 0 else p[::-1], "rubble")
    rubble(k, x0 - 0.8, -0.4, 1.7, 0.7, 62)
    rubble(k, x1 - 0.6, 1.6, 1.5, 0.6, 63)
    ivy(k, 1.0, 1.13, 4.0, 3.2, (0, 1), 18)


def standing_stone(k):
    rng = np.random.default_rng(71)
    n, m = (9, 7) if k.lod == 0 else ((6, 4) if k.lod == 1 else (5, 3))
    base = np.random.default_rng(72).normal(0, 1, (4, 3))
    P = []
    for j in range(m + 1):
        f = j / m
        y = -0.6 + 3.8 * f
        w, d = 0.78 * (1 - 0.35 * f ** 2.2), 0.42 * (1 - 0.4 * f ** 2)
        ring = []
        for i in range(n):
            a = i / n * 2 * np.pi
            b = 1 + 0.10 * np.sin(3 * a + 4 * f + 1.3) + 0.07 * np.sin(5 * a - 6 * f)
            sq = 1 / max(abs(np.cos(a)) ** 3 + abs(np.sin(a)) ** 3, 1e-6) ** (1 / 3)
            ring.append(np.array([w * np.cos(a) * b * sq + 0.10 * f, y + 0.12 * np.cos(a) * f, d * np.sin(a) * b * sq]))
        P.append(ring)
    for j in range(m):
        for i in range(n):
            k.face([P[j][(i + 1) % n], P[j][i], P[j + 1][i], P[j + 1][(i + 1) % n]], "concrete", tint=(0.62, 0.64, 0.60))
    c = np.mean(P[m], axis=0) + UP * 0.12
    for i in range(n):
        k.face([P[m][(i + 1) % n], P[m][i], c], "concrete", tint=(0.52, 0.56, 0.46))


def radio_mast(k):
    """Guyed lattice mast on the hill."""
    H, w = 63.0, 0.55
    c = [np.array([w * np.cos(a), 0, w * np.sin(a)]) for a in (np.pi / 2, np.pi * 7 / 6, np.pi * 11 / 6)]
    k.box(-1.0, 1.0, -0.8, 0.5, -1.0, 1.0, "concrete", skip="b")
    for p in c:
        k.beam(p + UP * 0.4, p + UP * H, 0.10, 0.10, "PAINT", up=np.array([0, 0, 1.0]), caps=False, tint=(1.2, 0.5, 0.4))
    n = {0: 63, 1: 21, 2: 9}.get(k.lod, 6)
    for i in range(n):
        y0, y1 = 0.5 + (H - 0.5) * i / n, 0.5 + (H - 0.5) * (i + 1) / n
        for j in range(3):
            p, q = c[j], c[(j + 1) % 3]
            white = int(y0 / 7) % 2
            t = dict(tint=(2.4, 2.4, 2.4) if white else (1.6, 0.4, 0.3))
            (k.beam(p + UP * y0, q + UP * y1, 0.05, 0.05, "PAINT", caps=False, **t) if i % 2 else k.beam(q + UP * y0, p + UP * y1, 0.05, 0.05, "PAINT", caps=False, **t))
            if k.lod == 0:
                k.beam(p + UP * y1, q + UP * y1, 0.04, 0.04, "PAINT", caps=False, **t)
    for j, a in enumerate((np.pi / 2, np.pi * 7 / 6, np.pi * 11 / 6)):
        for y, r in ((22, 14.0), (42, 22.0), (60, 22.0)):
            e = np.array([r * np.cos(a), 0.2, r * np.sin(a)])
            top = c[j] + UP * y
            m = (top + e) / 2 - UP * (1.0 + y * 0.02)
            k.tube([top, m, e], 0.022 if k.lod < 2 else 0.035, 3, "galvanised")
            if k.lod < 2:
                k.box(e[0] - 0.5, e[0] + 0.5, -0.6, 0.35, e[2] - 0.5, e[2] + 0.5, "concrete", skip="b")
    for y, s in ((48, 1), (52, -1)):
        if k.lod < 3:
            k.lathe([(0.0, 0.0), (0.5, 0.06), (0.85, 0.22)], 12 if k.lod == 0 else 7, "TRIM", 0.9 * s, 0) if False else None
            k.box(s * 0.4 if s > 0 else -1.2, 1.2 if s > 0 else -0.4, y, y + 1.4, -0.25, 0.25, "galvanised")
    for y in (31, 63):
        k.lathe([(0.0, y), (0.22, y + 0.05), (0.22, y + 0.45), (0.0, y + 0.55)], 6, "REDLAMP", 0.0, 0.0, par=1.0)
    if k.lod < 3:
        k.box(2.2, 5.0, -0.4, 2.6, -1.4, 1.4, "concrete", skip="b")
        k.box(2.0, 5.2, 2.6, 2.75, -1.6, 1.6, "felt")
        with k.on_wall((5.0, -1.4), (2.2, -1.4), 0.0) as L:
            leaf(k, 0.4, 0.0, 0.9, 2.0, 0.02, "plank", "rust")


def fire_tower(k):
    """Forest lookout on four splayed legs."""
    H = 13.4
    at = lambda s, y: np.array([s[0] * (2.35 - 0.75 * y / H), y, s[1] * (2.35 - 0.75 * y / H)])
    legs = [(sx, sz) for sx in (-1, 1) for sz in (-1, 1)]
    for s in legs:
        k.beam(at(s, -0.5), at(s, H), 0.24, 0.24, "timber", up=np.array([0, 0, 1.0]), caps=False)
    lv = np.linspace(0, H, 5)
    for i in range(4):
        for p, q in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            k.beam(at(p, lv[i + 1]), at(q, lv[i + 1]), 0.14, 0.18, "timber", caps=False)
            if k.lod < 3:
                k.beam(at(p, lv[i]), at(q, lv[i + 1]), 0.10, 0.12, "timber", caps=False)
                if k.lod < 2:
                    k.beam(at(q, lv[i]), at(p, lv[i + 1]), 0.10, 0.12, "timber", caps=False)
    if k.lod < 3:
        # Zigzag stair inside the legs.
        for i in range(4):
            y0, y1 = lv[i], lv[i + 1]
            s = 1 if i % 2 else -1
            a, b = np.array([-1.0 * s, y0, 0.55 * s]), np.array([1.0 * s, y1, 0.55 * s])
            for dz in (-0.35, 0.35):
                k.beam(a + [0, 0, dz], b + [0, 0, dz], 0.06, 0.2, "timber", caps=False)
            n = 13 if k.lod == 0 else 5
            for j in range(n):
                p = a + (b - a) * (j + 0.5) / n
                k.box(p[0] - 0.13, p[0] + 0.13, p[1] - 0.02, p[1] + 0.02, p[2] - 0.35, p[2] + 0.35, "planks")
            k.box(min(b[0], b[0] + 0.4 * s), max(b[0], b[0] + 0.4 * s), y1 - 0.05, y1, -0.9, 0.9, "planks")
    k.box(-2.5, 2.5, H, H + 0.16, -2.5, 2.5, "planks")
    c = 1.7
    for a, b in (((c, -c), (-c, -c)), ((-c, -c), (-c, c)), ((-c, c), (c, c)), ((c, c), (c, -c))):
        with k.on_wall(a, b, H + 0.16) as L:
            k.rect(0, L, 0, 0.95, 0, "planks")
            glass(k, 0.12, L - 0.12, 0.95, 2.05, -0.02, bars(3, 1), 0)
            k.box(0, L, 2.05, 2.3, -0.05, 0.02, "planks", skip="k")
            for x in (0.06, L - 0.06):
                k.box(x - 0.06, x + 0.06, 0.9, 2.1, -0.05, 0.02, "timber", skip="ktb")
    r = [(-2.35, H + 2.4, -2.35), (2.35, H + 2.4, -2.35), (2.35, H + 2.4, 2.35), (-2.35, H + 2.4, 2.35)]
    for i in range(4):
        slab(k, [r[(i + 1) % 4], r[i], (0, H + 3.9, 0)], 0.08, "ROOF", edges=(0,))
    a = [(-2.4, -2.4), (2.4, -2.4), (2.4, 2.4), (-2.4, 2.4), (-2.4, -2.4)]
    rails(k, [(x, H + 0.16, z) for x, z in a], 1.05, "timber", 1.2)
    k.beam((0, H + 3.8, 0), (0, H + 5.4, 0), 0.05, 0.05, "rust", up=np.array([0, 0, 1.0]))


def monument(k):
    """Memorial cross on stepped stone, wreaths at the foot."""
    for i, (s, h) in enumerate(((1.7, 0.28), (1.3, 0.56), (0.9, 0.84))):
        k.box(-s, s, -0.5 if i == 0 else h - 0.28, h, -s, s, "ashlar", skip="b")
    k.box(-0.55, 0.55, 0.84, 2.3, -0.55, 0.55, "ashlar", skip="b")
    k.box(-0.68, 0.68, 2.3, 2.45, -0.68, 0.68, "ashlar")
    k.lathe([(0.34, 2.45), (0.24, 5.9)], 8 if k.lod < 2 else 4, "ashlar", smooth=False, arc=(0.0625, 1.0625))
    k.box(-0.2, 0.2, 5.8, 6.4, -0.16, 0.16, "ashlar")
    k.box(-0.62, 0.62, 5.2, 5.55, -0.15, 0.15, "ashlar")
    if k.lod < 2:
        for i in range(4):
            with k.at(0, 0, 0, i * np.pi / 2):
                k.box(-0.42, 0.42, 1.0, 2.1, 0.55, 0.57, "paint_metal", skip="k", tint=(0.10, 0.12, 0.11))
                if i == 2:
                    for x in (-0.55, 0.1, 0.62):
                        a = np.linspace(0, 2 * np.pi, 11)
                        k.tube([(x + 0.2 * np.cos(q), 0.88 + 0.06 + 0.17 * (1 + np.sin(q)), 0.72 + 0.06 * np.sin(q)) for q in a], 0.045, 5, "leaves", tint=(1.2, 0.3, 0.25) if x > 0 else (0.6, 0.9, 0.5))


def well(k):
    n = {0: 16, 1: 10}.get(k.lod, 7)
    k.lathe([(0.95, -0.5), (0.95, 0.85), (1.02, 0.85), (1.02, 0.98), (0.68, 0.98), (0.68, -0.6)], n, ["rubble", "ashlar", "ashlar", "ashlar", "rubble"])
    k.face([(0.68 * np.sin(q), -0.5, 0.68 * np.cos(q)) for q in np.arange(8) / 8 * 2 * np.pi], "WATER")
    for x in (-0.85, 0.85):
        k.box(x - 0.07, x + 0.07, 0.9, 2.15, -0.07, 0.07, "timber", skip="b")
    for s in (-1, 1):
        q = [(-1.15, 2.0, s * 0.85), (1.15, 2.0, s * 0.85), (1.15, 2.7, 0), (-1.15, 2.7, 0)]
        slab(k, q if s > 0 else q[::-1], 0.06, "ROOF")
    if k.lod < 2:
        k.tube([(-0.85, 1.55, 0), (0.95, 1.55, 0)], 0.07, 7, "timber")
        k.tube([(0.95, 1.55, 0), (1.15, 1.55, 0), (1.15, 1.25, 0), (1.3, 1.25, 0)], 0.02, 5, "rust")
        k.tube([(0.1, 1.5, 0.07), (0.1, 1.15, 0.07)], 0.012, 4, "RUBBER")
        k.lathe([(0.11, 0.85), (0.15, 1.13)], 8, "galvanised", 0.1, 0.07)


ALL = dict(ruin_house=ruin_house, ruin_cottage=ruin_cottage, ruin_barn=ruin_barn, boarded_house=boarded_house, ruin_chapel=ruin_chapel, castle_keep=castle_keep, castle_wall=castle_wall, standing_stone=standing_stone, radio_mast=radio_mast,
           fire_tower=fire_tower, monument=monument, well=well)
OPTIONS = dict(radio_mast=dict(errors=(0.06, 0.2)), standing_stone=dict(errors=(0.03, 0.09)), well=dict(errors=(0.02, 0.07)), monument=dict(errors=(0.03, 0.1)))
