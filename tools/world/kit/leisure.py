"""What makes a green, a playground and an allotment: goals, swings, stalls, bandstand,
vegetable rows. Metres, front toward -Z, like props.py."""
import numpy as np

Z_ = np.array([0.0, 0.0, 1.0])
WOOD = "timber"
# Many tints are above one: the plain layers are darker than the thing they stand for.
LEAF = (0.36, 0.62, 0.20)


def ring(n, r, y=0.0, turn=0.0):
    a = np.arange(n) / n * 2 * np.pi + turn
    return np.column_stack([r * np.sin(a), np.full(n, y), r * np.cos(a)])


def goal(k):
    """Youth goal, 5 m wide, with a sagging net."""
    w, h, d = 2.5, 2.1, 1.5
    n = {0: 8, 1: 5}.get(k.lod, 3)
    for x in (-w, w):
        k.tube([(x, -0.3, 0), (x, h, 0)], 0.05, n, "paint_metal", tint=(1.55, 1.55, 1.5))
        if k.lod < 3:
            k.tube([(x, h, 0), (x, h * 0.96, 0.6), (x, 0.0, d)], 0.022, 3, "galvanised")
    k.tube([(-w, h, 0), (w, h, 0)], 0.05, n, "paint_metal", tint=(1.55, 1.55, 1.5))
    if k.lod < 2:
        k.tube([(-w, 0.03, d), (w, 0.03, d)], 0.02, 3, "galvanised")
    if k.lod == 0:
        # The net is made of real cords: nothing here can be seen through. From farther away
        # than this level it would not show.
        cord = dict(tint=(1.05, 1.05, 1.0))
        back = lambda x, f: (x, h * 0.95 * (1 - f), 0.62 + (d - 0.62) * f - 0.10 * np.sin(np.pi * f))
        for x in np.linspace(-w, w, 9)[1:-1]:
            k.tube([(x, h, 0), back(x, 0.0), back(x, 0.5), back(x, 1.0)], 0.009, 3, "canvas", smooth=False, **cord)
        for f in (0.0, 0.27, 0.52, 0.77):
            k.tube([back(-w, f), back(w, f)], 0.009, 3, "canvas", smooth=False, **cord)
        for x in (-w, w):
            for f in (0.27, 0.52, 0.77):
                q = back(x, f)
                k.tube([(x, q[1], 0.0), q], 0.009, 3, "canvas", smooth=False, **cord)
            k.tube([(x, 0.0, 0.55), (x, h * 0.96, 0.55)], 0.009, 3, "canvas", smooth=False, **cord)


def swings(k):
    """Two A frames, a bar and two seats, one of them pushed aside."""
    n = {0: 7, 1: 5}.get(k.lod, 3)
    for x in (-2.1, 2.1):
        for z in (-1.1, 1.1):
            k.tube([(x, -0.2, z), (x * 0.95, 2.4, 0)], 0.045, n, "ACCENT")
        k.tube([(x, 1.0, -0.64), (x, 1.0, 0.64)], 0.03, 3, "ACCENT") if k.lod < 2 else None
    k.tube([(-2.05, 2.4, 0), (2.05, 2.4, 0)], 0.05, n, "ACCENT")
    for x, lean in ((-0.95, 0.10), (0.95, -0.28)):
        seat = np.array([x, 0.52 + 0.5 * lean * lean, 1.9 * lean])
        for s in (-0.22, 0.22):
            k.tube([(x + s, 2.38, 0), seat + (s, 0, 0)], 0.010, 3, "galvanised", tint=(0.6, 0.6, 0.6))
        k.box(seat[0] - 0.24, seat[0] + 0.24, seat[1] - 0.03, seat[1], seat[2] - 0.1, seat[2] + 0.1, "RUBBER")
        k.box(x - 0.45, x + 0.45, 0.0, 0.02, -0.8, 0.8, "gravel", tint=(0.7, 0.62, 0.5), skip="b")


def slide(k):
    """Ladder, platform and a steel chute along +Z."""
    for x in (-0.26, 0.26):
        k.tube([(x, -0.2, -1.55), (x, 1.75, -0.75), (x, 2.45, -0.75)], 0.028, 5 if k.lod == 0 else 3, "ACCENT")
        k.tube([(x, 1.7, -0.1), (x, -0.2, 0.15)], 0.028, 5 if k.lod == 0 else 3, "ACCENT")
    for i in range(6 if k.lod < 2 else 3):
        t = (i + 0.7) / (6.5 if k.lod < 2 else 3.3)
        y, z = 1.75 * t, -1.45 + 0.70 * t
        k.box(-0.26, 0.26, y - 0.02, y + 0.02, z - 0.05, z + 0.05, "galvanised")
    k.box(-0.30, 0.30, 1.70, 1.74, -0.78, -0.05, "timber")
    line = [(1.72, -0.05), (1.45, 0.35), (0.62, 1.75), (0.32, 2.45), (0.28, 2.95)]
    for (y0, z0), (y1, z1) in zip(line, line[1:]):
        k.face([(-0.26, y1, z1), (0.26, y1, z1), (0.26, y0, z0), (-0.26, y0, z0)], "CHROME")
        k.face([(-0.26, y0 - 0.02, z0), (0.26, y0 - 0.02, z0), (0.26, y1 - 0.02, z1), (-0.26, y1 - 0.02, z1)], "ACCENT")
        for x in (-0.28, 0.28):
            k.beam((x, y0 + 0.06, z0), (x, y1 + 0.06, z1), 0.04, 0.16, "ACCENT", caps=False)
    for x in (-0.2, 0.2):
        k.box(x - 0.02, x + 0.02, -0.2, 0.28, 2.6, 2.64, "ACCENT")


def climbing_dome(k):
    """Hemisphere of bars to climb on."""
    n = {0: 10, 1: 10}.get(k.lod, 6)
    sides = 5 if k.lod == 0 else 3
    rings = [ring(n, 1.7 * np.cos(a), 1.7 * np.sin(a), 0.5 * i * 2 * np.pi / n) for i, a in enumerate((0.0, 0.45, 0.9))]
    top = np.array([0, 1.72, 0])
    for i, r in enumerate(rings):
        for j in range(n):
            if i:
                k.tube([r[j], r[(j + 1) % n]], 0.022, sides, "ACCENT")
            up = [rings[i + 1][j], rings[i + 1][(j - 1) % n]] if i < 2 else [top]
            for q in up:
                k.tube([r[j], q], 0.022, sides, "ACCENT")


def roundabout(k):
    """Turning platform with bars."""
    n = {0: 16, 1: 10}.get(k.lod, 6)
    k.lathe([(1.15, 0.12), (1.15, 0.18), (0.0, 0.20)], n, "timber")
    k.lathe([(0.0, 0.10), (1.15, 0.12)], n, "SOOT") if k.lod < 2 else None
    k.lathe([(0.06, 0.15), (0.06, 0.85), (0.0, 0.88)], 6, "ACCENT")
    for p in ring(4, 1.0, 0.18):
        q = p * np.array([1, 0, 1])
        k.tube([p, q + (0, 0.78, 0), (0, 0.80, 0)], 0.022, 4 if k.lod == 0 else 3, "ACCENT")


def picnic_table(k):
    n = 5 if k.lod == 0 else 1
    for i in range(n):
        z0 = -0.38 + 0.76 * i / n
        k.box(-0.95, 0.95, 0.72, 0.76, z0, z0 + 0.76 / n - (0.02 if n > 1 else 0), WOOD)
    for s in (-1, 1):
        k.box(-0.95, 0.95, 0.43, 0.47, s * 0.72 - 0.13, s * 0.72 + 0.13, WOOD)
        x = s * 0.62
        for q in (-1, 1):
            k.beam((x, 0, q * 0.70), (x, 0.72, q * 0.26), 0.05, 0.10, WOOD, up=Z_)
        k.box(x - 0.025, x + 0.025, 0.35, 0.43, -0.84, 0.84, WOOD)


def bandstand(k):
    """Eight iron columns on a brick base under a tented roof with a small lantern."""
    n = 8
    base, col, eave = ring(n, 3.4, 0), ring(n, 3.05, 0.75), ring(n, 3.75, 3.35)
    for i in range(n):
        j = (i + 1) % n
        up = lambda p, y: np.array([p[0], y, p[2]])
        k.face([up(base[i], -0.5), up(base[j], -0.5), up(base[j], 0.75), up(base[i], 0.75)], "brick_red")
        k.face([up(base[i], 0.75), up(base[j], 0.75), (0, 0.75, 0)], "planks", tint=(0.8, 0.74, 0.66))
        k.tube([col[i], up(col[i], 3.3)], [0.075, 0.055], {0: 8, 1: 5}.get(k.lod, 3), "TRIM", tint=(0.22, 0.42, 0.32))
        a, b = eave[i], eave[j]
        mid = 0.45
        k.face([a, b, b * (mid, 0, mid) + (0, 4.25, 0), a * (mid, 0, mid) + (0, 4.25, 0)], "slate", tint=(0.75, 0.95, 0.88))
        k.face([a * (mid, 0, mid) + (0, 4.25, 0), b * (mid, 0, mid) + (0, 4.25, 0), (0, 5.15, 0)], "slate", tint=(0.75, 0.95, 0.88))
        k.face([b, a, (0, 3.55, 0)], "planks", tint=(1.25, 1.25, 1.2))
        k.beam(a - (0, 0.12, 0), b - (0, 0.12, 0), 0.05, 0.24, "TRIM", caps=False, tint=(1.1, 1.1, 1.05))
        if k.lod < 2 and i != 4:
            for y in (0.95, 1.6):
                k.beam(up(col[i], y), up(col[j], y), 0.05, 0.05, "TRIM", caps=False, tint=(0.22, 0.42, 0.32))
            if k.lod == 0:
                for t in np.linspace(0.1, 0.9, 8):
                    p = col[i] * (1 - t) + col[j] * t
                    k.box(p[0] - 0.012, p[0] + 0.012, 0.95, 1.6, p[2] - 0.012, p[2] + 0.012, "TRIM", skip="tb", tint=(0.22, 0.42, 0.32))
    for i in range(3):
        k.box(-0.8, 0.8, -0.3, 0.75 - 0.25 * (i + 1) + 0.0, -3.45 - 0.3 * (i + 1), -3.12 - 0.3 * i, "flags", skip="b")
    k.lathe([(0.32, 5.0), (0.28, 5.3), (0.0, 5.65)], 6, "TRIM", tint=(0.22, 0.42, 0.32))
    k.tube([(0, 5.6, 0), (0, 6.2, 0)], 0.02, 4, "RUBBER")


def stall(k):
    """Market stall: trestle, crates of fruit, a striped awning."""
    rng = np.random.default_rng(5)
    for x in (-1.4, 1.4):
        for z, y in ((-0.95, 2.05), (0.95, 2.45)):
            k.tube([(x, 0, z), (x, y, z)], 0.025, 4 if k.lod == 0 else 3, "galvanised")
    n = 8 if k.lod < 2 else 2
    for i in range(n):
        a, b = -1.5 + 3.0 * i / n, -1.5 + 3.0 * (i + 1) / n
        c = dict(code="ACCENT") if i % 2 == 0 else dict(code="canvas", tint=(1.7, 1.66, 1.55))
        q = [(a, 2.02, -1.25), (b, 2.02, -1.25), (b, 2.47, 1.0), (a, 2.47, 1.0)]
        k.face(q[::-1], **c)
        k.face(q, **c)
        f = [(a, 1.80, -1.27), (b, 1.80, -1.27), (b, 2.02, -1.25), (a, 2.02, -1.25)]
        k.face(f[::-1], **c)
        k.face(f, **c)
    k.box(-1.35, 1.35, 0.78, 0.82, -0.8, 0.35, WOOD)
    for flip in (1, -1):
        k.face([(-1.35, 0.1, -0.81), (1.35, 0.1, -0.81), (1.35, 0.79, -0.81), (-1.35, 0.79, -0.81)][::flip], "canvas", tint=(0.55, 0.75, 0.5))
    goods = [(1.7, 0.45, 0.2), (1.5, 1.15, 0.25), (0.5, 0.85, 0.25), (1.6, 0.8, 0.2), (0.75, 0.30, 0.45), (1.3, 1.2, 0.8)]
    for i in range(5):
        x = -1.08 + i * 0.54
        for z in (-0.55, 0.02):
            c = goods[rng.integers(len(goods))]
            y = 0.82 + (0.10 if z > -0.3 else 0.0)
            k.box(x - 0.24, x + 0.24, y, y + 0.14, z - 0.25, z + 0.25, "planks", skip="bt")
            if k.lod == 0:
                for q in range(9):
                    with k.at(x - 0.15 + 0.15 * (q % 3), y + 0.13, z - 0.16 + 0.16 * (q // 3)):
                        k.lathe([(0.075, -0.02), (0.06, 0.05), (0.0, 0.075)], 5, "plaster", tint=c)
            else:
                k.box(x - 0.22, x + 0.22, y + 0.1, y + 0.17, z - 0.23, z + 0.23, "plaster", skip="b", tint=c)
    if k.lod < 2:
        for x, z in ((1.75, 0.2), (-1.8, -0.3), (1.7, -0.45)):
            k.box(x - 0.22, x + 0.22, 0, 0.3, z - 0.3, z + 0.3, "planks", skip="b")


def molehills(k):
    rng = np.random.default_rng(3)
    for i in range(7):
        x, z, r = rng.uniform(-2.2, 2.2), rng.uniform(-1.6, 1.6), rng.uniform(0.15, 0.27)
        with k.at(x, 0, z, rng.uniform(0, 6)):
            k.lathe([(r * 1.25, -0.03), (r * 0.85, r * 0.42), (r * 0.35, r * 0.68), (0, r * 0.72)], {0: 9, 1: 6}.get(k.lod, 4), "gravel", tint=(0.34, 0.25, 0.17))


def leaves(k, x, z, r, h, tint, rng, n=6):
    """A rosette of broad leaves."""
    turn = rng.uniform(0, 6.28)
    for i in range(n):
        a = turn + i / n * 2 * np.pi
        d, s = np.array([np.sin(a), 0, np.cos(a)]), np.array([np.cos(a), 0, -np.sin(a)])
        c = np.array(tint) * rng.uniform(0.75, 1.25)
        p = np.array([x, 0, z])
        q = [p + d * r * 0.08, p + d * r * 0.6 + s * r * 0.42 + (0, h * 0.8, 0), p + d * r * (1.0 + rng.uniform(-0.1, 0.1)) + (0, h, 0), p + d * r * 0.6 - s * r * 0.42 + (0, h * 0.8, 0)]
        k.face(q, "plaster", tint=c, nrm=[(0, 1, 0)] * 4)
        k.face(q[::-1], "plaster", tint=c * 0.8, nrm=[(0, 1, 0)] * 4)


def veg_row(k, kind="cabbage"):
    """Four metres of vegetables."""
    rng = np.random.default_rng(len(kind))
    step, r, h, tint = dict(cabbage=(0.5, 0.27, 0.17, (0.42, 0.72, 0.46)), leek=(0.28, 0.20, 0.42, (0.36, 0.62, 0.34)), chard=(0.42, 0.24, 0.36, (0.30, 0.58, 0.16)))[kind]
    step *= {0: 1.0, 1: 1.3}.get(k.lod, 2.0)
    x = -1.9
    while x < 2.0:
        z = rng.normal(0, 0.03)
        leaves(k, x, z, r * (1.0 if k.lod == 0 else 1.25), h * rng.uniform(0.8, 1.15), tint, rng, {0: 7, 1: 4}.get(k.lod, 3))
        if kind == "cabbage" and k.lod < 2:
            with k.at(x, 0.05, z):
                k.lathe([(0.10, 0.0), (0.11, 0.06), (0.05, 0.13), (0, 0.14)], 6 if k.lod == 0 else 4, "plaster", tint=(0.62, 0.95, 0.55))
        x += step


def bean_poles(k):
    """Crossed canes with the last runner beans."""
    rng = np.random.default_rng(8)
    for i in range(7 if k.lod < 2 else 4):
        x = -1.8 + 3.6 * i / (6 if k.lod < 2 else 3)
        for s in (-1, 1):
            k.tube([(x, -0.1, s * 0.42), (x + 0.03, 2.1, -s * 0.06)], 0.013, 3, WOOD)
            for j in range({0: 9, 1: 4}.get(k.lod, 3)):
                t = rng.uniform(0.05, 0.95)
                with k.at(x + rng.normal(0, 0.10), 2.0 * t, s * 0.42 * (1 - t) - s * 0.05 * t, rng.uniform(0, 6)):
                    c = np.array([0.34, 0.50, 0.14]) if rng.random() < 0.6 else np.array([0.85, 0.70, 0.18])
                    w = 0.16 if k.lod == 0 else 0.24
                    q = [(-w * 0.5, 0, 0), (w * 0.5, 0.02, 0.05), (w * 0.35, w * 1.3, 0.05), (-w * 0.35, w * 1.2, 0)]
                    k.face(q, "plaster", tint=c)
                    k.face(q[::-1], "plaster", tint=c * 0.8)
    k.tube([(-1.95, 2.02, 0), (1.95, 2.02, 0)], 0.012, 3, WOOD)


def compost_bin(k):
    for x in (-0.55, 0.55):
        for z in (-0.5, 0.5):
            k.box(x - 0.04, x + 0.04, -0.1, 0.95, z - 0.04, z + 0.04, WOOD, skip="b")
    for i in range(5 if k.lod < 2 else 2):
        y, t = 0.06 + i * (0.18 if k.lod < 2 else 0.45), 0.12 if k.lod < 2 else 0.36
        for z in (-0.5, 0.5):
            if z > 0 or i < 3:
                k.box(-0.58, 0.58, y, y + t, z - 0.012, z + 0.012, WOOD)
        for x in (-0.55, 0.55):
            k.box(x - 0.012, x + 0.012, y, y + t, -0.5, 0.5, WOOD)
    k.lathe([(0.74, 0.55), (0.5, 0.75), (0.0, 0.92)], 4, "straw", smooth=True, arc=(0.125, 1.125), tint=(0.55, 0.5, 0.35))


def scarecrow(k):
    """Crossed poles in an old coat and hat."""
    k.tube([(0, -0.3, 0), (0, 1.75, 0)], 0.03, 4, WOOD)
    k.tube([(-0.75, 1.42, 0), (0.75, 1.36, 0)], 0.022, 4, WOOD)
    n = 8 if k.lod == 0 else 5
    coat = (0.42, 0.36, 0.28)
    k.lathe([(0.34, 0.62), (0.24, 1.05), (0.22, 1.40), (0.07, 1.5)], n, "canvas", tint=coat)
    k.lathe([(0.0, 0.64), (0.34, 0.62)], n, "SOOT")
    for s in (-1, 1):
        k.beam((s * 0.18, 1.40, 0), (s * 0.70, 1.33, 0), 0.15, 0.17, "canvas", tint=coat)
        k.beam((s * 0.70, 1.33, 0), (s * 0.80, 1.31, 0), 0.10, 0.07, "straw")
    with k.at(0, 1.62, 0):
        k.lathe([(0.0, -0.13), (0.11, -0.06), (0.12, 0.04), (0.0, 0.14)], n, "canvas", tint=(1.2, 1.05, 0.75))
        k.lathe([(0.26, 0.07), (0.12, 0.10), (0.11, 0.24), (0.0, 0.26)], n, "straw", tint=(0.8, 0.7, 0.5))


def cold_frame(k):
    k.face([(-0.7, 0.0, -0.45), (-0.7, 0.0, 0.45), (-0.7, 0.42, 0.45), (-0.7, 0.24, -0.45)], WOOD)
    k.face([(0.7, 0.0, 0.45), (0.7, 0.0, -0.45), (0.7, 0.24, -0.45), (0.7, 0.42, 0.45)], WOOD)
    k.box(-0.7, 0.7, 0, 0.24, -0.47, -0.45, WOOD)
    k.box(-0.7, 0.7, 0, 0.42, 0.45, 0.47, WOOD)
    k.face([(0.68, 0.24, -0.45), (-0.68, 0.24, -0.45), (-0.68, 0.42, 0.45), (0.68, 0.42, 0.45)], "GLASS")
    for x in (-0.68, 0.0, 0.68):
        k.beam((x, 0.25, -0.46), (x, 0.43, 0.46), 0.04, 0.03, "TRIM", caps=False)


def wheelbarrow(k):
    k.face([(-0.28, 0.32, -0.5), (0.28, 0.32, -0.5), (0.22, 0.30, 0.35), (-0.22, 0.30, 0.35)][::-1], "galvanised")
    for s in (-1, 1):
        q = [(s * 0.26, 0.30, -0.45), (s * 0.20, 0.30, 0.32), (s * 0.30, 0.62, 0.42), (s * 0.40, 0.58, -0.62)]
        k.face(q, "galvanised"); k.face(q[::-1], "galvanised")
        k.tube([(s * 0.05, 0.2, -0.75), (s * 0.24, 0.30, -0.1), (s * 0.28, 0.55, 0.95)], 0.02, 3, WOOD)
        k.tube([(s * 0.22, 0.3, 0.2), (s * 0.24, 0.0, 0.34)], 0.018, 3, "RUBBER")
    q = [(-0.40, 0.58, -0.62), (0.40, 0.58, -0.62), (0.27, 0.31, -0.46), (-0.27, 0.31, -0.46)]
    k.face(q, "galvanised"); k.face(q[::-1], "galvanised")
    with k.at(0, 0.2, -0.78, 0, 0, np.pi / 2):
        k.lathe([(0.0, -0.04), (0.19, -0.04), (0.19, 0.04), (0.0, 0.04)], 10 if k.lod == 0 else 6, "RUBBER")
    k.lathe([(0.30, 0.5), (0.12, 0.72), (0, 0.76)], 6, "gravel", tint=(0.34, 0.25, 0.17))


def allotment(k, beds, back):
    """One gardener's plot, 7 x 10 m: strips of soil planted in rows, his things at the far
    end (+Z). One model, so that a field of them is a handful of pictures to draw."""
    n = {0: 10, 1: 5}.get(k.lod, 2)
    rng = np.random.default_rng(len(back) + 7)
    for i, row in enumerate(beds):
        x = -2.3 + i * 2.3
        # Soil, a little raised, uneven.
        z = np.linspace(-4.6, 2.6, n + 1)
        y = 0.10 + 0.05 * rng.random(n + 1)
        for a in range(n):
            c = (0.30, 0.22, 0.15)
            k.face([(x - 0.42, y[a + 1], z[a + 1]), (x + 0.42, y[a + 1], z[a + 1]), (x + 0.42, y[a], z[a]), (x - 0.42, y[a], z[a])], "gravel", tint=c)
            for s in (-1, 1):
                q = [(x + s * 0.42, y[a], z[a]), (x + s * 0.42, y[a + 1], z[a + 1]), (x + s * 0.72, -0.12, z[a + 1]), (x + s * 0.72, -0.12, z[a])]
                k.face(q[::-s], "gravel", tint=c)
        for half, kind in enumerate(row):
            if kind is None:
                continue
            with k.at(x, 0.10, -2.85 + 3.75 * half, np.pi / 2):
                kind(k)
    for what, x, z, yaw in back:
        with k.at(x, 0, z, yaw):
            what(k)


CABBAGE, LEEK, CHARD = (lambda k: veg_row(k, "cabbage")), (lambda k: veg_row(k, "leek")), (lambda k: veg_row(k, "chard"))
PLOTS = dict(
    allotment_a=lambda k: allotment(k, [(CABBAGE, CHARD), (bean_poles, bean_poles), (LEEK, CABBAGE)], [(compost_bin, 2.4, 3.9, 0.1), (cold_frame, -2.2, 3.8, 0.0)]),
    allotment_b=lambda k: allotment(k, [(LEEK, None), (CABBAGE, CABBAGE), (CHARD, LEEK)], [(scarecrow, -2.3, 1.2, 0.3), (wheelbarrow, 0.2, 3.9, 1.9), (compost_bin, -2.5, 4.1, 0.0)]),
    allotment_c=lambda k: allotment(k, [(bean_poles, None), (None, CHARD), (CABBAGE, LEEK)], [(cold_frame, 1.8, 3.8, 0.05), (wheelbarrow, -1.0, 3.6, 0.4)]))

LEISURE = dict(goal=goal, swings=swings, slide=slide, climbing_dome=climbing_dome, roundabout=roundabout, picnic_table=picnic_table, bandstand=bandstand, stall=stall, molehills=molehills,
               cabbages=lambda k: veg_row(k, "cabbage"), leeks=lambda k: veg_row(k, "leek"), chard=lambda k: veg_row(k, "chard"), bean_poles=bean_poles, compost_bin=compost_bin, scarecrow=scarecrow, cold_frame=cold_frame, wheelbarrow=wheelbarrow)
LEISURE.update(PLOTS)
