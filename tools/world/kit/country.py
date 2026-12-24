"""Places in the country with a character of their own: autumn fair, airfield, windmill, wind
turbines, caravan site, sawmill, sports ground, boats. Metres, front toward -Z; footprints and
entrances follow catalogue.py."""
from scipy.interpolate import PchipInterpolator

from farm import *
from homes import *
from vehicles import car_a, car_b, car_c
from yard import heap

# Tints of the pale layers paint_metal, canvas and render.
CREAM, RED, TEAL, GOLD = (1.18, 1.08, 0.88), (0.64, 0.075, 0.06), (0.08, 0.33, 0.36), (0.92, 0.52, 0.08)
WHITEWASH = (1.14, 1.13, 1.08)
WHITE = (1.10, 1.12, 1.15)
BOTTLE = (0.08, 0.33, 0.21)


def ring(n, r, y=0.0, turn=0.0):
    a = np.arange(n) / n * 2 * np.pi + turn
    return np.column_stack([r * np.sin(a), np.full(n, y), r * np.cos(a)])


def few(k, *n):
    """A count by level of detail."""
    return n[min(k.lod, len(n) - 1)]


def bulb(k, x, y, z, r):
    """One lamp of a light string or of a ride: round for those who stand below it."""
    if k.lod == 0:
        k.lathe([(0.0, y - 1.25 * r), (0.72 * r, y - 0.80 * r), (0.95 * r, y - 0.05 * r), (0.38 * r, y + 0.95 * r)], 6, "LAMP", x, z)
    else:
        r *= 0.85
        k.box(x - r, x + r, y - r, y + r, z - r, z + r, "LAMP", skip="bt")


def bulbs(k, a, b, n, r=0.07):
    """Row of lamps between two points."""
    if k.lod > 1:
        return
    a, b = np.asarray(a, float), np.asarray(b, float)
    for i in range(n if k.lod == 0 else (n + 1) // 2):
        bulb(k, *(a + (b - a) * (i + 0.5) / (n if k.lod == 0 else (n + 1) // 2)), r)


def striped(k, pts, n, code, tints, **kw):
    """Quad cut into n stripes from the edge pts[0]-pts[3] to the edge pts[1]-pts[2]."""
    p = np.asarray(pts, float)
    for i in range(n):
        a, b = i / n, (i + 1) / n
        k.face([p[0] + (p[1] - p[0]) * a, p[0] + (p[1] - p[0]) * b, p[3] + (p[2] - p[3]) * b, p[3] + (p[2] - p[3]) * a], code, tint=tints[i % len(tints)], **kw)


# --- The autumn fair -----------------------------------------------------------------------------

# Both turn, see WorldRotors: what goes round is a model of its own with its origin in the hub.
HUB, REACH, CARS = 17.6, 14.6, 14


def big_wheel(k):
    """Two A frames, deck and pay box of the big wheel; wheel_ring() turns between the frames."""
    s = few(k, 5, 4, 3, 3)
    for z in (-1.35, 1.35):
        for x in (-7.6, 7.6):
            k.tube([(x, -0.3, z * 2.4), (0, HUB, z * 1.25)], 0.20, s, "paint_metal", tint=TEAL)
        if k.lod < 2:
            k.beam((-3.9, 9.0, z * 1.86), (3.9, 9.0, z * 1.86), 0.12, 0.16, "paint_metal", tint=TEAL, caps=False)
    k.tube([(0, HUB, -2.0), (0, HUB, 2.0)], 0.42, few(k, 10, 8, 5), "paint_metal", tint=GOLD, caps=True)
    # Boarding deck and pay box.
    k.box(-4.6, 4.6, -0.5, 0.75, -3.2, 3.2, "planks", skip="b")
    k.box(-0.9, 0.9, 0.75, 2.9, -3.1, -1.9, "paint_metal", tint=RED, skip="b") if k.lod < 3 else None
    if k.lod < 2:
        for i in range(3):
            k.box(-1.6, 1.6, -0.3, 0.55 - 0.22 * i, -3.5 - 0.3 * i, -3.2 - 0.3 * i, "planks", skip="b")
        for x0, x1 in ((-4.5, -1.7), (1.7, 4.5)):
            k.beam((x0, 1.75, -3.1), (x1, 1.75, -3.1), 0.05, 0.05, "paint_metal", tint=CREAM)
            for x in np.linspace(x0, x1, 5):
                k.box(x - 0.025, x + 0.025, 0.75, 1.75, -3.125, -3.075, "paint_metal", skip="tb", tint=CREAM)


def wheel_ring(k):
    """The wheel itself, 15 m in radius, with hanging cars under little roofs that stay upright."""
    n, R = few(k, 28, 20, 14, 12), REACH
    for z in (-1.35, 1.35):
        c = np.array([0, 0, z])
        rim = ring(n, 1.0) @ np.array([[1, 0, 0], [0, 0, 0], [0, 1, 0]])
        for i in range(n):
            j = (i + 1) % n
            k.beam(c + rim[i] * R, c + rim[j] * R, 0.12, 0.16, "paint_metal", caps=False, tint=CREAM, up=np.array([0, 0, 1.0]))
            if k.lod < 2:
                k.beam(c + rim[i] * R * 0.86, c + rim[j] * R * 0.86, 0.07, 0.09, "paint_metal", caps=False, tint=CREAM, up=np.array([0, 0, 1.0]))
        # Lamps, seen from all over the valley at night: larger where the wheel is smaller.
        m = few(k, 28, 28, 20, 14)
        for i in range(m):
            a = i / m * 2 * np.pi
            bulb(k, np.sin(a) * (R + 0.05), np.cos(a) * (R + 0.05), z * 1.06, (0.15, 0.20, 0.28, 0.42)[k.lod])
        m = few(k, 14, 14, 7, 6)
        for i in range(m):
            a = i / m * 2 * np.pi
            d = np.array([np.sin(a), np.cos(a), 0])
            k.tube([c + d * 0.7, c + d * R], 0.05 if k.lod < 2 else 0.09, 3, "paint_metal", tint=RED if i % 2 else CREAM)
    if k.lod == 0:
        for i in range(CARS):
            a = (i + 0.5) / CARS * 2 * np.pi
            k.tube([(np.sin(a) * 13.2, np.cos(a) * 13.2, -1.35), (np.sin(a) * 13.2, np.cos(a) * 13.2, 1.35)], 0.04, 3, "paint_metal", tint=CREAM)
    for i in range(CARS):
        a = i / CARS * 2 * np.pi
        x, y = np.sin(a) * R, np.cos(a) * R
        t = (RED, TEAL, GOLD)[i % 3]
        k.ride = 16.0 + i
        if k.lod >= 3:
            k.box(x - 0.9, x + 0.9, y - 1.9, y - 0.3, -0.8, 0.8, "paint_metal", tint=t)
            continue
        k.box(x - 0.85, x + 0.85, y - 2.0, y - 1.15, -0.75, 0.75, "paint_metal", tint=t)
        q = [(x - 0.95, y - 0.25, 0.85), (x + 0.95, y - 0.25, 0.85), (x + 0.95, y - 0.25, -0.85), (x - 0.95, y - 0.25, -0.85)]
        for u, v in ((0, 1), (1, 2), (2, 3), (3, 0)):
            k.face([q[u], q[v], (x, y + 0.12, 0)], "canvas", tint=t if u % 2 else CREAM)
        k.face(q[::-1], "canvas", tint=CREAM)
        if k.lod < 2:
            for sx in (-0.8, 0.8):
                for sz in (-0.7, 0.7):
                    k.box(x + sx - 0.025, x + sx + 0.025, y - 1.15, y - 0.25, sz - 0.025, sz + 0.025, "paint_metal", skip="tb", tint=CREAM)
    k.ride = 0.0


def horse(k, x, y, z, yaw, tint):
    """Galloping wooden horse on its pole."""
    with k.at(x, y, z, yaw):
        if k.lod < 2:
            k.tube([(0, -1.1, 0), (0, 2.4, 0)], 0.03, 4, "CHROME")
        k.tube([(0, 0.02, -0.55), (0, 0.08, -0.1), (0, 0.05, 0.45), (0, 0.10, 0.62)], [0.17, 0.21, 0.20, 0.10], few(k, 6, 5, 3), "paint_metal", tint=tint, caps=k.lod < 2)
        k.tube([(0, 0.10, -0.45), (0, 0.55, -0.78), (0, 0.66, -0.86)], [0.15, 0.10, 0.09], few(k, 5, 4, 3), "paint_metal", tint=tint)
        k.tube([(0, 0.70, -0.76), (0, 0.42, -1.12)], [0.10, 0.06], few(k, 5, 4, 3), "paint_metal", tint=tint, caps=True)
        if k.lod < 2:
            for sx, z0, z1, z2 in ((-0.1, -0.45, -0.85, -0.62), (0.1, -0.42, -0.72, -0.95), (-0.1, 0.45, 0.62, 0.95), (0.1, 0.48, 0.78, 0.70)):
                k.tube([(sx, -0.02, z0), (sx, -0.32, z1), (sx, -0.62, z2)], [0.075, 0.05, 0.035], 4 if k.lod == 0 else 3, "paint_metal", tint=tint)
            k.tube([(0, 0.12, 0.6), (0, 0.0, 0.88), (0, -0.35, 0.95)], [0.03, 0.06, 0.02], 3, "paint_metal", tint=(0.2, 0.12, 0.08))
            k.box(-0.19, 0.19, 0.20, 0.27, -0.24, 0.16, "paint_metal", tint=RED)


def carousel(k):
    """The step around the roundabout; carousel_top() turns on it."""
    n = few(k, 20, 14, 10, 8)
    k.lathe([(5.75, -0.4), (5.75, 0.20), (4.6, 0.22)], n, ["planks", "planks"], smooth=False, tint=(0.8, 0.8, 0.8))


def carousel_top(k):
    """Platform with horses, mirrors in the middle and a striped tent roof."""
    n = few(k, 20, 14, 10, 8)
    k.lathe([(5.0, 0.0), (5.0, 0.42), (0.0, 0.44)], n, ["planks", "planks"], smooth=False)
    k.lathe([(1.25, 0.4), (1.25, 3.6)], few(k, 10, 8, 6), ["CHROME"], smooth=False)
    if k.lod < 2:
        k.lathe([(1.32, 0.4), (1.32, 0.9)], 10, "paint_metal", smooth=False, tint=RED)
        k.lathe([(1.32, 3.1), (1.36, 3.7)], 10, "paint_metal", smooth=False, tint=GOLD)
    rim, low = ring(n, 5.35, 4.05), ring(n, 5.35, 3.45)
    for i in range(n):
        j = (i + 1) % n
        t = (RED, CREAM)[i % 2]
        k.face([rim[i], rim[j], (0, 6.4, 0)], "canvas", tint=t)
        k.face([low[i], low[j], rim[j], rim[i]], "paint_metal", tint=(CREAM, GOLD)[i % 2])
        k.face([rim[j], rim[i], (0, 4.3, 0)], "canvas", tint=(0.9, 0.85, 0.75))
        if k.lod < 2:
            bulb(k, low[i][0], 3.42, low[i][2], 0.10)
    k.lathe([(0.22, 6.3), (0.30, 6.55), (0.0, 7.0)], 6, "paint_metal", tint=GOLD)
    m = few(k, 12, 12, 8, 0)
    tones = (CREAM, (0.45, 0.22, 0.10), (0.95, 0.95, 1.0), (0.10, 0.09, 0.09))
    for i in range(m):
        a = i / m * 2 * np.pi
        for r, o in ((4.15, 0.0), (2.75, 0.5)) if k.lod < 2 else ((4.15, 0.0),):
            b = a + o / m * 2 * np.pi
            # Every horse gallops in its own time.
            k.ride = 40.0 + (i * 5 + int(r)) % 12
            horse(k, r * np.sin(b), 1.45 + 0.22 * np.sin(3 * b + r), r * np.cos(b), b + np.pi / 2, tones[(i + int(r)) % 4])
    k.ride = 0.0


def big_top(k):
    """Striped tent on two masts, open in front."""
    X, Z, n = 11.0, 8.0, few(k, 6, 4, 2, 1)
    e, top = 3.4, 9.4
    masts = [np.array([-4.0, top, 0]), np.array([4.0, top, 0])]
    corner = lambda i: np.array([X * np.cos(i), 0, Z * np.sin(i)])
    m = few(k, 24, 16, 10, 8)
    a = np.arange(m) / m * 2 * np.pi - np.pi / 2 + np.pi / m
    ring_ = [corner(q) for q in a]
    for i in range(m):
        p, q = ring_[i], ring_[(i + 1) % m]
        t = (RED, CREAM)[i % 2]
        door = abs((a[i] + a[(i + 1) % m] % (2 * np.pi)) / 2 + np.pi / 2) < 0.3 or i == m - 1
        P, Q = p + UP * e, q + UP * e
        mp, mq = masts[0 if p[0] < -0.01 else 1], masts[0 if q[0] < -0.01 else 1]
        # The cloth sags between eave and mast.
        steps = few(k, 4, 3, 1, 1)
        rows = []
        for s in range(steps + 1):
            f = s / steps
            sag = 1.25 * np.sin(np.pi * f) * (steps > 1)
            rows.append((P + (mp - P) * f - UP * sag, Q + (mq - Q) * f - UP * sag))
        for (u0, v0), (u1, v1) in zip(rows, rows[1:]):
            if np.linalg.norm(u1 - v1) < 1e-6:
                k.face([v0, u0, u1], "canvas", tint=t)
                k.face([u0, v0, u1], "canvas", tint=t, ao=0.7)
            else:
                k.face([v0, u0, u1, v1], "canvas", tint=t)
                k.face([u0, v0, v1, u1], "canvas", tint=t, ao=0.7)
        if not door:
            k.face([q - UP * 0.4, p - UP * 0.4, P, Q], "canvas", tint=(CREAM, RED)[i % 2])
            k.face([p - UP * 0.4, q - UP * 0.4, Q, P], "canvas", tint=(CREAM, RED)[i % 2], ao=0.6)
        k.face([Q - UP * 0.45, P - UP * 0.45, P + UP * 0.02, Q + UP * 0.02], "canvas", tint=GOLD)
        if k.lod < 2:
            k.tube([p - UP * 0.3, P], 0.045, 4, "timber")
            out = p * 1.24
            k.tube([P, (out[0], 0, out[2])], 0.012, 3, "RUBBER", tint=(4, 4, 3.6))
    for c in masts:
        k.tube([(c[0], -0.3, 0), (c[0], top + 1.6, 0)], 0.11, few(k, 8, 5, 3), "timber")
        if k.lod < 3:
            k.face([(c[0], top + 1.55, 0), (c[0], top + 0.95, 0), (c[0] + 1.5, top + 1.2, 0.2)], "canvas", tint=TEAL)
            k.face([(c[0] + 1.5, top + 1.2, 0.2), (c[0], top + 0.95, 0), (c[0], top + 1.55, 0)], "canvas", tint=TEAL)
    k.face([masts[1] + UP * 0.02 + (0, 0, 0.3), masts[1] + UP * 0.02 - (0, 0, 0.3), masts[0] + UP * 0.02 - (0, 0, 0.3), masts[0] + UP * 0.02 + (0, 0, 0.3)], "canvas", tint=CREAM)
    if k.lod < 2:
        # Benches in rows and a low ring.
        for z in (2.4, 3.6, 4.8):
            for x in (-4.6, 0.0, 4.6):
                k.box(x - 1.9, x + 1.9, 0.40 + (z - 2.4) * 0.22, 0.46 + (z - 2.4) * 0.22, z - 0.18, z + 0.18, "timber", skip="b")
                for s in (-1.6, 1.6):
                    k.box(x + s - 0.05, x + s + 0.05, 0, 0.40 + (z - 2.4) * 0.22, z - 0.14, z + 0.14, "timber", skip="tb")
        k.lathe([(2.6, 0), (2.6, 0.35), (2.45, 0.35), (2.45, 0)], 14, "paint_metal", 0, -1.2, tint=RED, smooth=False)


def helter_skelter(k):
    """Lighthouse of planks with a slide winding round it."""
    n = few(k, 12, 10, 8, 6)
    tones = (CREAM, RED)
    for i in range(6 if k.lod < 3 else 2):
        m = 6 if k.lod < 3 else 2
        r0, r1 = 2.0 - 0.75 * i / m, 2.0 - 0.75 * (i + 1) / m
        k.lathe([(r0, 10.2 * i / m - (0.3 if i == 0 else 0)), (r1, 10.2 * (i + 1) / m)], n, "paint_metal", tint=tones[i % 2])
    k.lathe([(1.25, 10.2), (1.75, 10.3), (1.75, 10.45), (0.0, 10.45)], n, "planks") if k.lod < 3 else None
    for p in ring(few(k, 8, 6, 4, 0), 1.5, 10.45) if k.lod < 3 else []:
        k.tube([p, p + UP * 1.9], 0.05, 3, "paint_metal", tint=CREAM)
    k.lathe([(2.0, 12.3), (1.0, 13.3), (0.0, 14.4)], n, "canvas", tint=GOLD)
    k.lathe([(0.0, 12.4), (2.0, 12.3)], n, "canvas", tint=CREAM) if k.lod < 2 else None
    turns, steps = 2.4, few(k, 40, 24, 12, 8)
    line = []
    for i in range(steps + 1):
        f = i / steps
        a, y = f * turns * 2 * np.pi, 10.1 * (1 - f) + 0.25
        r = 1.62 + 0.75 * f
        line.append((np.array([np.sin(a), 0, np.cos(a)]), y, r))
    for (d0, y0, r0), (d1, y1, r1) in zip(line, line[1:]):
        q = lambda d, r, y: d * r + UP * y
        w = 0.72
        k.face([q(d0, r0, y0), q(d0, r0 + w, y0), q(d1, r1 + w, y1), q(d1, r1, y1)], "CHROME", tint=(1, 0.95, 0.8))
        k.face([q(d1, r1, y1 - 0.06), q(d1, r1 + w, y1 - 0.06), q(d0, r0 + w, y0 - 0.06), q(d0, r0, y0 - 0.06)], "paint_metal", tint=TEAL)
        k.face([q(d0, r0 + w, y0 - 0.06), q(d1, r1 + w, y1 - 0.06), q(d1, r1 + w, y1 + 0.32), q(d0, r0 + w, y0 + 0.32)], "paint_metal", tint=TEAL)
        k.face([q(d1, r1 + w, y1), q(d0, r0 + w, y0), q(d0, r0 + w, y0 + 0.32), q(d1, r1 + w, y1 + 0.32)], "paint_metal", tint=GOLD)
    if k.lod < 2:
        k.box(-0.5, 0.5, 0, 2.1, -2.12, -1.8, "SOOT", skip="kb")
        bulbs(k, (-1.4, 10.38, -1.05), (1.4, 10.38, -1.05), 6)


def fair_booth(k):
    """Game booth: counter, shelves with prizes, striped awning."""
    x, z = 2.1, 1.35
    k.box(-x, x, 0, 0.95, -z, -z + 0.10, "paint_metal", skip="b", tint=RED)
    k.box(-x - 0.05, x + 0.05, 0.95, 1.02, -z - 0.22, -z + 0.30, "timber")
    k.box(-x, x, 0, 2.75, z - 0.08, z, "paint_metal", skip="b", tint=TEAL)
    for s in (-1, 1):
        k.box(s * x - 0.05, s * x + 0.05, 0, 2.75, -z, z, "paint_metal", skip="b", tint=CREAM)
        # Painted boards outside: a skirt, a gilt line, bright stripes above.
        if k.lod < 3:
            with k.on_wall((s * (x + 0.055), s * z), (s * (x + 0.055), -s * z), 0.0) as L:
                striped(k, [(0, 0.95, 0), (L, 0.95, 0), (L, 2.75, 0), (0, 2.75, 0)], few(k, 9, 9, 5), "paint_metal", (TEAL, CREAM))
                k.rect(0, L, 0.0, 0.95, 0, "paint_metal", tint=RED)
                if k.lod < 2:
                    k.box(0, L, 0.92, 1.0, 0, 0.03, "paint_metal", skip="klr", tint=GOLD)
                    for i in range(2):
                        c = L * (0.25 + 0.5 * i)
                        k.face([(c, 0.12, 0.008), (c + 0.30, 0.46, 0.008), (c, 0.80, 0.008), (c - 0.30, 0.46, 0.008)], "paint_metal", tint=GOLD)
    n = few(k, 8, 6, 4, 2)
    striped(k, [(x + 0.15, 2.55, -z - 0.95), (-x - 0.15, 2.55, -z - 0.95), (-x - 0.15, 3.25, 0.1), (x + 0.15, 3.25, 0.1)], n, "canvas", (RED, CREAM))
    striped(k, [(-x - 0.15, 2.85, z + 0.1), (x + 0.15, 2.85, z + 0.1), (x + 0.15, 3.25, 0.1), (-x - 0.15, 3.25, 0.1)], n, "canvas", (RED, CREAM))
    if k.lod < 3:
        striped(k, [(x + 0.15, 2.30, -z - 0.97), (-x - 0.15, 2.30, -z - 0.97), (-x - 0.15, 2.57, -z - 0.95), (x + 0.15, 2.57, -z - 0.95)], n, "canvas", (CREAM, RED))
        k.face([(-x - 0.15, 2.53, -z - 0.95), (x + 0.15, 2.53, -z - 0.95), (x + 0.15, 3.23, 0.1), (-x - 0.15, 3.23, 0.1)], "canvas", tint=(0.8, 0.6, 0.5))
    if k.lod < 2:
        bulbs(k, (-x, 2.24, -z - 0.9), (x, 2.24, -z - 0.9), 9, 0.05)
        for y in (1.15, 1.75, 2.3):
            k.box(-x + 0.05, x - 0.05, y, y + 0.03, z - 0.42, z - 0.08, "timber")
            for i in range(few(k, 9, 5)):
                w = k.rng.uniform(0.10, 0.17)
                q = -x + 0.35 + i * (2 * x - 0.7) / (few(k, 9, 5) - 1)
                k.box(q - w, q + w, y + 0.03, y + 0.03 + w * 2.2, z - 0.36, z - 0.16, "paint_metal", skip="bk", tint=((0.9, 0.25, 0.3), (0.2, 0.5, 0.9), GOLD, (0.3, 0.7, 0.2), (1.0, 0.5, 0.8))[int(k.rng.integers(5))])


def light_string(k):
    """Lamps and pennants on a sagging line between two poles, 12.2 m."""
    for x in (-6.1, 6.1) if k.lod < 2 else ():
        k.tube([(x, -0.3, 0), (x, 4.7, 0)], [0.05, 0.035], few(k, 6, 4, 3), "timber", tint=(1.3, 1.2, 1.05))
    n = few(k, 12, 6, 3)
    line = lambda f: (-6.1 + 12.2 * f, 4.55 - 0.95 * 4 * f * (1 - f), 0.0)
    pts = [line(i / n) for i in range(n + 1)]
    k.tube(pts, 0.012, 3, "RUBBER") if k.lod < 2 else None
    colours = (RED, CREAM, (0.10, 0.42, 0.52), (0.95, 0.62, 0.10))
    for i in range(few(k, 12, 6, 4)):
        a, b = line((i + 0.12) / few(k, 12, 6, 4)), line((i + 0.62) / few(k, 12, 6, 4))
        q = [a, b, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 0.36, 0.05)]
        k.face(q, "canvas", tint=tuple(np.array(colours[i % 4]) * 1.5))
        k.face(q[::-1], "canvas", tint=tuple(np.array(colours[i % 4]) * 1.5))
        c = line((i + 0.86) / few(k, 12, 6, 4))
        s = 0.055 if k.lod < 2 else 0.09
        bulb(k, c[0], c[1] - 0.05 - s, 0.0, 1.15 * s)


def dodgems(k):
    """Bumper cars under a flat roof on posts."""
    X, Z = 9.0, 6.0
    k.box(-X, X, -0.4, 0.35, -Z, Z, "planks", skip="b")
    k.face([(-X + 1.2, 0.37, Z - 1.2), (X - 1.2, 0.37, Z - 1.2), (X - 1.2, 0.37, -Z + 1.2), (-X + 1.2, 0.37, -Z + 1.2)], "paint_metal", tint=(0.35, 0.36, 0.38))
    k.box(-X - 0.3, X + 0.3, 4.2, 4.35, -Z - 0.3, Z + 0.3, "corrugated")
    for s in (-1, 1):
        striped(k, [(X + 0.32, 3.45, -Z - 0.34), (-X - 0.32, 3.45, -Z - 0.34), (-X - 0.32, 4.75, -Z - 0.34), (X + 0.32, 4.75, -Z - 0.34)] if s < 0 else [(-X - 0.32, 3.45, Z + 0.34), (X + 0.32, 3.45, Z + 0.34), (X + 0.32, 4.75, Z + 0.34), (-X - 0.32, 4.75, Z + 0.34)], few(k, 12, 9, 6, 3), "paint_metal", (TEAL, CREAM, RED))
        k.face([(s * (X + 0.33), 3.45, s * -(Z + 0.33)), (s * (X + 0.33), 3.45, s * (Z + 0.33)), (s * (X + 0.33), 4.6, s * (Z + 0.33)), (s * (X + 0.33), 4.6, s * -(Z + 0.33))][::-1], "paint_metal", tint=RED)
    for x in np.linspace(-X + 0.2, X - 0.2, few(k, 5, 5, 4, 2)):
        for z in (-Z + 0.2, Z - 0.2):
            k.box(x - 0.09, x + 0.09, 0.3, 4.2, z - 0.09, z + 0.09, "paint_metal", skip="tb", tint=GOLD)
    if k.lod < 2:
        for z in (-Z - 0.42,):
            bulbs(k, (-X, 3.5, z), (X, 3.5, z), 18, 0.06)
        for i in range(9):
            with k.at(k.rng.uniform(-6.4, 6.4), 0.38, (-3.2, 0.0, 3.2)[i % 3] + k.rng.uniform(-0.6, 0.6), k.rng.uniform(0, 6.28)):
                t = (RED, TEAL, GOLD, (0.05, 0.10, 0.50))[i % 4]
                k.box(-0.62, 0.62, 0.06, 0.28, -1.0, 1.0, "RUBBER", skip="b")
                k.face([(0.52, 0.28, -0.9), (-0.52, 0.28, -0.9), (-0.46, 0.72, -0.35), (0.46, 0.72, -0.35)], "paint_metal", tint=t)
                k.box(-0.52, 0.52, 0.28, 0.72, -0.35, 0.0, "paint_metal", skip="bt", tint=t)
                k.box(-0.52, 0.52, 0.28, 0.95, 0.45, 0.88, "paint_metal", skip="b", tint=t)
                k.tube([(0, 0.9, 0.8), (0, 3.7, 1.0)], 0.02, 3, "galvanised")


# --- Wind, wood and air ---------------------------------------------------------------------------

def windmill(k):
    """Whitewashed tower mill; its sails turn on their own (sails())."""
    n = few(k, 16, 12, 8, 6)
    k.lathe([(3.75, -0.6), (3.65, 0.35), (3.35, 0.36), (2.25, 11.8), (2.42, 12.1)], n, ["rubble", "rubble", "render", "render"], tint=WHITEWASH)
    k.lathe([(4.6, 3.55), (4.6, 3.67), (3.0, 3.70)], n, "planks") if k.lod < 3 else None
    if k.lod < 2:
        k.lathe([(3.0, 3.5), (4.6, 3.53)], n, "planks", ao=0.5)
        m = few(k, 16, 10)
        for a, b in zip(ring(m, 4.5, 3.6), np.roll(ring(m, 4.5, 3.6), -1, 0)):
            k.beam(a + UP * 0.95, b + UP * 0.95, 0.06, 0.06, "timber", caps=False)
            k.box(a[0] - 0.03, a[0] + 0.03, 3.6, 4.55, a[2] - 0.03, a[2] + 0.03, "timber", skip="tb")
        for p in ring(8, 4.4, 3.5):
            k.beam(p * np.array([1, 1, 1]), p * np.array([0.72, 0.62, 0.72]), 0.10, 0.12, "timber", caps=False)
    k.lathe([(2.62, 11.95), (2.62, 12.3), (2.35, 13.4), (1.5, 14.35), (0.0, 14.8)], n, "planks", tint=(0.42, 0.40, 0.40))
    k.tube([(0, 12.9, -1.2), (0, 13.05, -3.1)], 0.22, few(k, 8, 6, 4), "timber", caps=True)
    k.beam((0, 13.2, 1.8), (0, 12.6, 4.4), 0.16, 0.20, "timber")
    for y, yaw in ((1.9, 0.9), (1.9, -0.9), (5.4, 0.0), (5.4, 2.0), (5.4, -2.0), (8.4, 0.35), (8.4, 2.6), (8.4, -2.2)):
        r = 3.35 - 1.1 * y / 11.8
        with k.at(0, 0, 0, yaw):
            k.box(-0.42, 0.42, y, y + 1.05, -r - 0.02, -r + 0.3, "GLASS" if k.lod else "TRIM", skip="kb" if k.lod else "b")
            if k.lod == 0:
                k.face([(0.36, y + 0.06, -r - 0.03), (-0.36, y + 0.06, -r - 0.03), (-0.36, y + 0.99, -r - 0.03), (0.36, y + 0.99, -r - 0.03)], "GLASS")
    k.box(-0.62, 0.62, 0, 2.15, -3.72, -3.1, "DOOR", skip="b") if k.lod < 3 else None


def sails(k):
    """Four lattice arms about the z axis, seen from -Z; the hub is at the origin."""
    for i in range(4):
        with k.at(roll=i * np.pi / 2):
            k.beam((0, 0.0, 0), (0, 9.2, 0), 0.17, 0.17, "timber", caps=k.lod < 2, up=np.array([0, 0, 1.0]))
            if k.lod >= 2:
                for q in ([(1.45, 1.6, 0.05), (0.05, 1.6, 0.05), (0.05, 9.1, 0.05), (1.45, 9.1, 0.05)],):
                    k.face(q, "timber", tint=(0.8, 0.76, 0.7))
                    k.face(q[::-1], "timber", tint=(0.8, 0.76, 0.7))
                continue
            for x in (0.75, 1.45):
                k.box(x - 0.03, x + 0.03, 1.6, 9.1, 0.0, 0.05, "timber", skip="tb")
            for y in np.linspace(1.6, 9.1, few(k, 16, 9)):
                k.box(-0.35, 1.48, y - 0.03, y + 0.03, 0.0, 0.05, "timber", skip="lr")
            # What is left of the canvas.
            a, b = ((2.0, 5.2), (4.4, 9.0), (1.7, 8.4), (6.2, 8.9))[i]
            for q in ([(1.4, a, -0.03), (0.1, a + 0.4, -0.03), (0.1, b, -0.03), (1.4, b - 0.5, -0.03)],):
                k.face(q, "canvas", tint=(1.05, 0.98, 0.85))
                k.face(q[::-1], "canvas", tint=(1.05, 0.98, 0.85))
    k.tube([(0, 0, -0.35), (0, 0, 0.5)], 0.34, few(k, 8, 6, 4), "rust", caps=True)


def turbine(k):
    """Tower and gondola of a wind turbine; the blades are turbine_blades()."""
    n = few(k, 16, 10, 7, 5)
    white = WHITE
    k.lathe([(2.6, -0.6), (2.6, 0.25), (2.05, 0.25)], n, "concrete") if k.lod < 3 else None
    k.lathe([(2.05, 0.2), (1.62, 28.0), (1.15, 61.0)], n, "paint_metal", tint=white)
    k.box(-1.35, 1.35, 60.8, 63.6, -2.6, 5.4, "paint_metal", tint=white)
    if k.lod < 2:
        k.box(-1.2, 1.2, 63.6, 63.75, -2.2, 5.0, "paint_metal", tint=(0.8, 0.8, 0.82), skip="b")
        k.box(-0.14, 0.14, 63.7, 64.3, 4.3, 4.6, "REDLAMP")
        k.box(-0.55, 0.55, 0.3, 2.5, -2.18, -1.6, "paint_metal", tint=(0.6, 0.66, 0.7))


def turbine_blades(k):
    """Three blades about the z axis, hub at the origin."""
    white = WHITE
    k.tube([(0, 0, 1.0), (0, 0, -0.6), (0, 0, -1.7), (0, 0, -2.1)], [1.05, 1.15, 0.75, 0.15], few(k, 10, 8, 5), "paint_metal", tint=white, caps=True)
    prof = [(1.0, 0.55, 0.50, 0.9), (4.5, 1.25, 0.34, 0.55), (13.0, 0.80, 0.20, 0.25), (22.0, 0.48, 0.12, 0.10), (27.5, 0.16, 0.05, 0.04)]
    if k.lod:
        prof = [prof[0], prof[1], prof[-2] if k.lod < 2 else prof[2], prof[-1]]
    for i in range(3):
        with k.at(roll=i * 2 * np.pi / 3):
            rings = []
            for y, w, t, twist in prof:
                c, s = np.cos(twist), np.sin(twist)
                q = [(-0.45 * w, 0), (0, -t / 2), (1.1 * w, 0), (0, t / 2)]
                rings.append([np.array([u * c - v * s, y, -0.7 + u * s + v * c]) for u, v in q])
            for a, b in zip(rings, rings[1:]):
                for j in range(4):
                    m = (j + 1) % 4
                    k.face([a[j], a[m], b[m], b[j]], "paint_metal", tint=white)


def sawmill(k):
    """Long open shed with saw bench, rollers and boards."""
    X, Z, e, r = 5.0, 12.0, 4.6, 1.9
    for z in np.linspace(-Z + 0.3, Z - 0.3, few(k, 6, 6, 4, 2)):
        for x in (-X + 0.2, X - 0.2):
            k.box(x - 0.13, x + 0.13, -0.4, e, z - 0.13, z + 0.13, "timber", skip="tb")
        truss(k, -X, X, e, r, z)
    slopes(k, -X, X, -Z, Z, e, r, 0.7, 0.6, code="corrugated_rust", board="timber")
    k.face([(-X, 0.02, Z), (X, 0.02, Z), (X, 0.02, -Z), (-X, 0.02, -Z)], "concrete", tint=(0.8, 0.74, 0.66))
    with k.on_wall((X, Z), (X, 0.0)) as L:
        panel(k, L, 0, e, [], "planks", tint=(0.8, 0.78, 0.75))
    with k.on_wall((-X, 0.0), (-X, Z)) as L:
        panel(k, L, 0, e, [(3.0, 6.0, 1.2, 2.6)], "planks", tint=(0.8, 0.78, 0.75))
    k.box(-1.0, 1.0, 0.0, 0.85, -9.5, 6.0, "rust" if k.lod < 2 else "timber", skip="b")
    if k.lod < 3:
        k.tube([(-0.2, 1.15, -9.0), (-0.2, 1.15, -2.4)], 0.32, few(k, 8, 6, 4), "timber", caps=True, tint=(1.05, 0.85, 0.62))
        for i, x in enumerate((-0.55, 0.0, 0.5)):
            k.box(x - 0.2, x + 0.2, 0.85, 0.92 + 0.05 * i, -0.6, 5.6, "timber", skip="b", tint=(1.5, 1.25, 0.9))
    if k.lod < 2:
        with k.at(0.05, 1.0, -1.6, 0, 0, np.pi / 2):
            k.cyl(0, 0, 0.72, -0.012, 0.012, few(k, 20, 10), "CHROME", bottom=True)
        for z in np.arange(-9, 6, 0.9):
            k.tube([(-0.95, 0.90, z), (0.95, 0.90, z)], 0.05, few(k, 6, 4), "galvanised")
        for x, z, h in ((-3.4, -8.5, 1.2), (-3.4, -4.5, 0.8), (3.2, 4.0, 1.5), (3.2, 8.5, 1.0), (-3.2, 8.8, 1.3)):
            plank_pile(k, x, z, 1.1, 3.6, h)


def plank_pile(k, x, z, w, l, h):
    n = max(int(h / 0.25), 1) if k.lod == 0 else 1
    for i in range(n):
        y0, y1 = h * i / n, h * (i + 1) / n - (0.05 if n > 1 else 0)
        t = k.rng.uniform(1.1, 1.6)
        k.box(x - w / 2, x + w / 2, y0, y1, z - l / 2, z + l / 2, "planks", skip="b" if i == 0 else "", tint=(t, t * 0.85, t * 0.62))


def plank_stack(k):
    for x, z, h in ((-1.4, 0.0, 1.9), (0.3, 0.1, 1.4), (1.8, -0.1, 2.1)):
        plank_pile(k, x, z, 1.25, 4.2, h)


def log_deck(k):
    """A long pile of trunks, butts to the front."""
    n = few(k, 8, 6, 4, 3)
    rng = np.random.default_rng(3)
    if k.lod >= 3:
        k.box(-5.6, 5.6, 0, 1.6, -2.3, 2.3, "timber", tint=(0.6, 0.5, 0.42))
        k.box(-3.6, 3.6, 1.6, 2.6, -2.2, 2.2, "timber", tint=(0.6, 0.5, 0.42))
        return
    y, m = 0.32, 16
    while m > 5:
        for i in range(m):
            r = rng.uniform(0.27, 0.36)
            x = (i - (m - 1) / 2) * 0.70 + rng.normal(0, 0.03)
            if k.lod >= 2 and i % 2:
                continue
            q = r * (1.5 if k.lod >= 2 else 1)
            a, b = -2.3 + rng.normal(0, 0.12), 2.3 + rng.normal(0, 0.12)
            k.tube([(x, y, a), (x, y, b)], q, n, "timber", tint=(0.62, 0.48, 0.38))
            for z, f in ((a, 1), (b, -1)):
                c = ring(n, q)
                pts = [(x + p[0], y + p[2], z) for p in c]
                k.face(pts[::-1] if f > 0 else pts, "timber", tint=(1.55, 1.25, 0.85))
        y += 0.56
        m -= 2


def hangar(k):
    """Arched airfield hangar, one leaf of its door gone."""
    X, Z, H = 13.0, 15.0, 8.6
    n = few(k, 16, 10, 6, 5)
    a = np.linspace(0, np.pi, n + 1)
    p = [np.array([-X * np.cos(q), H * np.sin(q) ** 0.8, 0]) for q in a]
    u = np.concatenate([[0], np.cumsum([np.linalg.norm(b - c) for b, c in zip(p, p[1:])])])
    bays = few(k, 5, 4, 2, 1)
    for i in range(n):
        for j in range(bays):
            z0, z1 = -Z + 2 * Z * j / bays, -Z + 2 * Z * (j + 1) / bays
            if (i, j) in ((3, 1), (n - 5, 3), (n // 2, 2)) and k.lod < 2:
                continue
            q = [p[i] + (0, 0, z1), p[i + 1] + (0, 0, z1), p[i + 1] + (0, 0, z0), p[i] + (0, 0, z0)]
            uv = [(z1, u[i]), (z1, u[i + 1]), (z0, u[i + 1]), (z0, u[i])]
            code = "corrugated_rust" if (i * 7 + j * 3) % 5 < 2 else "corrugated"
            k.face(q, code, uv=uv, tint=(0.72, 0.78, 0.70))
            k.face([(c[0] * 0.985, c[1] * 0.985, c[2]) for c in q[::-1]], code, uv=uv[::-1], tint=(0.6, 0.62, 0.58), ao=0.7)
    line = [(0.0, 0.0)] + [(c[0] + X, c[1]) for c in p[1:-1]] + [(2 * X, 0.0)]
    thick(k, (-X, Z - 0.1), (X, Z - 0.1), -0.02, line, [(X - 1.0, X + 1.0, 0.0, 2.3)] if k.lod < 2 else [], 0.15, "corrugated", "corrugated", open_dark=False)
    thick(k, (X, -Z + 0.5), (-X, -Z + 0.5), -0.02, line, [(X - 8.6, X + 8.6, -0.02, 5.6)], 0.15, "corrugated", "corrugated")
    for x0, x1 in ((3.4, 8.4), (-10.8, -6.2)) if k.lod < 3 else ((3.4, 8.4),):
        k.box(x0, x1, 0.05, 5.5, -Z - 0.15, -Z + 0.02, "corrugated", tint=(0.55, 0.62, 0.55))
    k.face([(-X, 0.015, Z), (X, 0.015, Z), (X, 0.015, -Z), (-X, 0.015, -Z)], "slabs", tint=(0.72, 0.70, 0.66))
    if k.lod < 2:
        for z in np.linspace(-Z + 1.5, Z - 1.5, 6):
            q = [c * 0.965 + (0, 0, z) for c in p]
            for s, t in zip(q[:-1], q[1:]):
                k.beam(s, t, 0.12, 0.22, "rust", up=-np.array([(s[0] + t[0]) / 2, (s[1] + t[1]) / 2, 0]), caps=False)
        for x, z in ((-9.0, 9.0), (-9.4, 5.0), (9.6, 10.2)):
            k.box(x - 0.8, x + 0.8, 0, 1.3, z - 0.8, z + 0.8, "planks", skip="b")


def control_tower(k):
    """Two floors of flaking render, an outside stair and a glazed cab on top."""
    X, Z = 4.2, 4.2
    side(k, "F", -X, X, -Z, Z, 6.4, [("door", -2.2, 0.0, 1.1, 2.1, "plank", {}), ("win", 1.4, 1.0, 1.8, 1.2, "casement", {}), ("win", -2.0, 4.1, 1.8, 1.3, "casement", {}), ("win", 1.6, 4.1, 1.8, 1.3, "casement", {})], "WALL", plinth=0)
    for w in "BLR":
        side(k, w, -X, X, -Z, Z, 6.4, [("win", -1.6, 1.0, 1.6, 1.2, "casement", {}), ("win", 1.7, 4.1, 1.8, 1.3, "casement", {})], "WALL", plinth=0)
    flat_roof(k, -X, X, -Z, Z, 6.0, 0.4)
    c = 2.3
    k.box(-c, c, 6.0, 7.0, -c, c, "paint_metal", skip="b", tint=(0.70, 0.78, 0.70))
    k.box(-c - 0.12, c + 0.12, 7.0, 8.4, -c - 0.12, c + 0.12, "DARKGLASS", skip="tb")
    k.box(-c - 0.5, c + 0.5, 8.4, 8.6, -c - 0.5, c + 0.5, "concrete")
    if k.lod < 2:
        for sx in (-1, 0, 1):
            for z in (-c - 0.14, c + 0.14):
                k.box(sx * c - 0.05, sx * c + 0.05, 7.0, 8.4, z - 0.03, z + 0.03, "TRIM", skip="tb")
                k.box(z - 0.03, z + 0.03, 7.0, 8.4, sx * c - 0.05, sx * c + 0.05, "TRIM", skip="tb")
        for i in range(14):
            k.box(X + 0.05, X + 1.0, 0.42 * i, 0.42 * i + 0.06, Z - 0.3 - 0.45 * i, Z + 0.05 - 0.45 * i, "galvanised", tint=(0.6, 0.55, 0.5))
        for x in (X + 0.06, X + 1.0):
            k.beam((x, 0.0, Z), (x, 5.9, Z - 6.3), 0.05, 0.18, "rust")
            k.beam((x, 1.0, Z), (x, 6.9, Z - 6.3), 0.04, 0.04, "rust")
        k.tube([(1.6, 8.6, 1.6), (1.6, 11.6, 1.6)], 0.04, 4, "galvanised")


def lost_plane(k):
    """A small freight plane that never left again: flat tyres, one engine gone."""
    n = few(k, 12, 9, 6, 5)
    skin, faded = (0.78, 0.82, 0.82), (0.40, 0.46, 0.46)
    with k.at(0, 0.15, 0, 0, 0.055, 0.02):
        body = [((0, 1.75, -7.4), 0.12), ((0, 1.80, -6.9), 0.62), ((0, 1.95, -5.6), 1.05), ((0, 2.0, -3.0), 1.22), ((0, 2.0, 2.0), 1.20), ((0, 2.35, 5.4), 0.72), ((0, 2.75, 8.2), 0.22)]
        k.tube([b[0] for b in body], [b[1] for b in body], n, "paint_metal", tint=skin, caps=True)
        k.box(-0.78, 0.78, 2.55, 3.05, -6.0, -5.1, "DARKGLASS", skip="b") if k.lod < 3 else None
        for s in (-1, 1):
            for i in range(few(k, 6, 6, 0, 0)):
                z = -3.6 + i * 0.95
                k.face([(s * 1.225, 2.05, z - 0.2 * s), (s * 1.225, 2.05, z + 0.2 * s), (s * 1.18, 2.5, z + 0.2 * s), (s * 1.18, 2.5, z - 0.2 * s)][::-1], "DARKGLASS")
        # Wings: thin boxes that taper, one drooping.
        for s, tip in ((-1, 1.05), (1, 2.05)):
            q0 = [(0.9 * s, 1.35, -1.9), (0.9 * s, 1.35, 1.1), (0.9 * s, 1.75, 0.2), (0.9 * s, 1.78, -1.5)]
            q1 = [(10.2 * s, tip - 0.08, -0.9), (10.2 * s, tip - 0.08, 0.4), (10.2 * s, tip + 0.06, 0.0), (10.2 * s, tip + 0.08, -0.7)]
            for i in range(4):
                j = (i + 1) % 4
                f = [q0[i], q0[j], q1[j], q1[i]]
                k.face(f if s < 0 else f[::-1], "paint_metal", tint=skin if i % 2 else faded)
            k.face(q1 if s < 0 else q1[::-1], "paint_metal", tint=skin)
            if s > 0 or k.lod < 2:
                e = 3.4 * s
                y = 1.75 if s > 0 else 1.45
                k.tube([(e, y, -3.4), (e, y, -2.9), (e, y + 0.05, -0.4), (e, y + 0.2, 0.9)], [0.35, 0.55, 0.52, 0.1], few(k, 9, 7, 5), "paint_metal" if s > 0 else "rust", tint=skin if s > 0 else (1, 1, 1), caps=True)
                if s > 0:
                    for a in (0.4, 0.4 + 2 * np.pi / 3, 0.4 + 4 * np.pi / 3):
                        d = np.array([np.sin(a), np.cos(a), 0])
                        k.beam(np.array([e, y, -3.5]) + d * 0.1, np.array([e, y, -3.5]) + d * 1.35, 0.16, 0.05, "SOOT")
        # Tail.
        k.face([(0.06, 2.6, 5.9), (0.06, 2.75, 8.3), (0.06, 5.0, 8.8), (0.06, 5.0, 7.7)][::-1], "paint_metal", tint=RED)
        k.face([(-0.06, 2.6, 5.9), (-0.06, 2.75, 8.3), (-0.06, 5.0, 8.8), (-0.06, 5.0, 7.7)], "paint_metal", tint=RED)
        for s in (-1, 1):
            f = [(0.1 * s, 2.85, 6.7), (0.1 * s, 2.85, 8.1), (3.3 * s, 2.95, 8.2), (3.3 * s, 2.95, 7.4)]
            k.face(f if s > 0 else f[::-1], "paint_metal", tint=skin)
            k.face(f[::-1] if s > 0 else f, "paint_metal", tint=faded)
    if k.lod < 2:
        for x in (-2.6, 2.6):
            k.beam((x, 0.3, -0.6), (x, 1.5, -0.4), 0.14, 0.14, "galvanised")
            with k.at(x, 0.36, -0.6, 0, 0, np.pi / 2):
                k.cyl(0, 0, 0.42, -0.14, 0.14, few(k, 10, 7), "RUBBER", bottom=True)


def windsock(k):
    k.tube([(0, -0.3, 0), (0, 6.2, 0)], [0.07, 0.04], few(k, 6, 4, 3), "TRIM", tint=(1.1, 1.1, 1.1))
    pts = [np.array([0.25, 6.05, 0]), np.array([1.1, 5.95, 0.1]), np.array([1.9, 5.65, 0.15]), np.array([2.6, 5.15, 0.1])]
    rad = [0.36, 0.31, 0.25, 0.18]
    for i in range(3):
        for flip in (False, True):
            n = few(k, 8, 6, 4)
            c = ring(n, 1.0)
            for j in range(n):
                m = (j + 1) % n
                q = [pts[i] + (0, c[j][0] * rad[i], c[j][2] * rad[i]), pts[i] + (0, c[m][0] * rad[i], c[m][2] * rad[i]), pts[i + 1] + (0, c[m][0] * rad[i + 1], c[m][2] * rad[i + 1]), pts[i + 1] + (0, c[j][0] * rad[i + 1], c[j][2] * rad[i + 1])]
                k.face(q[::-1] if flip else q, "canvas", tint=((1.5, 0.5, 0.15), CREAM)[i % 2], ao=0.6 if flip else 1.0)


def observatory(k):
    """Whitewashed drum with a dome whose slit stands open."""
    n = few(k, 24, 16, 10, 8)
    k.lathe([(4.6, -0.6), (4.6, 0.4), (4.35, 0.4), (4.35, 4.4), (4.6, 4.5), (4.6, 4.75)], n, ["rubble", "rubble", "render", "TRIM", "TRIM"], tint=WHITEWASH)
    a = np.linspace(0, np.pi / 2, few(k, 7, 5, 4, 3))
    k.lathe([(4.4 * np.cos(q), 4.75 + 4.4 * np.sin(q)) for q in a], n, "galvanised", tint=(1.05, 1.12, 1.10))
    if k.lod < 3:
        for q0, q1 in zip(a[:-1], a[1:]):
            r0, r1 = 4.46 * np.cos(q0), 4.46 * np.cos(q1)
            y0, y1 = 4.75 + 4.46 * np.sin(q0), 4.75 + 4.46 * np.sin(q1)
            if q0 < 0.2:
                continue
            k.face([(0.6, y0, -r0), (-0.6, y0, -r0), (-0.6, y1, -r1), (0.6, y1, -r1)], "SOOT")
        k.tube([(0, 7.2, -1.8), (0, 8.6, -4.2)], 0.38, few(k, 10, 8, 5), "paint_metal", caps=True, tint=(0.75, 0.70, 0.62))
        k.box(-0.6, 0.6, 0.4, 2.6, -4.5, -4.1, "DOOR", skip="kb")
        k.box(-1.1, 1.1, -0.4, 0.38, -5.4, -4.3, "ashlar", skip="b")


# --- Holidays by the lake ------------------------------------------------------------------------------

def caravan(k):
    """Touring caravan on its jockey wheel."""
    x, z0, z1, h = 1.08, -2.5, 2.4, 2.5
    prof = [(z0 + 0.25, 0.42), (z0, 0.95), (z0 + 0.10, 1.75), (z0 + 0.62, h), (z1 - 0.55, h), (z1 - 0.05, 1.85), (z1, 0.95), (z1 - 0.2, 0.42)]
    if k.lod >= 2:
        prof = [(z0 + 0.1, 0.42), (z0 + 0.35, h), (z1 - 0.3, h), (z1 - 0.05, 0.42)]
    for (za, ya), (zb, yb) in zip(prof, prof[1:]):
        k.face([(x, ya, za), (-x, ya, za), (-x, yb, zb), (x, yb, zb)], "paint_metal", tint=(1.08, 1.07, 1.0))
    c = [(q[0], q[1]) for q in prof]
    for s in (-1, 1):
        pts = [(s * x, y, z) for z, y in c]
        k.face(pts if s > 0 else pts[::-1], "paint_metal", tint=(1.08, 1.07, 1.0))
        k.face([(s * (x + 0.006), 0.85, -2.35), (s * (x + 0.006), 0.85, 2.3), (s * (x + 0.006), 1.02, 2.3), (s * (x + 0.006), 1.02, -2.35)][::-s], "ACCENT") if k.lod < 3 else None
        for a, b in (((-1.9, -0.75), (0.75, 1.9)) if s < 0 else ((-1.9, -0.9), (1.0, 1.9))):
            k.face([(s * (x + 0.01), 1.25, a), (s * (x + 0.01), 1.25, b), (s * (x + 0.01), 1.95, b), (s * (x + 0.01), 1.95, a)][::-s], "GLASS")
        if k.lod < 2:
            with k.at(s * (x - 0.12), 0.32, 0.15, 0, 0, np.pi / 2):
                k.cyl(0, 0, 0.32, -0.09, 0.09, few(k, 12, 8), "RUBBER", bottom=True)
    if k.lod < 2:
        k.face([(0.72, 1.2, z0 - 0.005), (-0.72, 1.2, z0 - 0.005), (-0.72, 1.72, z0 + 0.09), (0.72, 1.72, z0 + 0.09)], "GLASS")
        k.box(-x - 0.03, -x, 0.45, 2.2, -0.45, 0.25, "TRIM", tint=(0.9, 0.9, 0.86))
        k.box(-x - 0.55, -x - 0.05, 0.0, 0.22, -0.4, 0.2, "planks", skip="b")
        for s in (-0.5, 0.5):
            k.beam((s, 0.42, z0 + 0.3), (0, 0.45, z0 - 1.05), 0.06, 0.08, "galvanised")
        k.tube([(0.12, 0.0, z0 - 0.85), (0.12, 0.6, z0 - 0.85)], 0.03, 4, "galvanised")
        k.box(-0.3, 0.3, h, h + 0.12, -0.3, 0.3, "TRIM", skip="b")


def awning(k):
    """Awning of a caravan with folding table and chairs."""
    p = [(-1.5, 2.2, 0.0), (1.5, 2.2, 0.0), (1.5, 1.9, -2.2), (-1.5, 1.9, -2.2)]
    striped(k, [(1.5, 1.9, -2.2), (-1.5, 1.9, -2.2), (-1.5, 2.2, 0.0), (1.5, 2.2, 0.0)], few(k, 6, 4, 2), "canvas", (TEAL, CREAM))
    k.face(p, "canvas", tint=(0.8, 0.85, 0.8), ao=0.7)
    if k.lod < 2:
        for x in (-1.45, 1.45):
            k.tube([(x, 0, -2.15), (x, 1.9, -2.15)], 0.02, 4, "galvanised")
        k.box(-0.45, 0.45, 0.68, 0.71, -1.5, -0.8, "TRIM")
        for x in (-0.4, 0.4):
            for z in (-1.45, -0.85):
                k.box(x - 0.012, x + 0.012, 0, 0.68, z - 0.012, z + 0.012, "galvanised", skip="tb")
        for x, y in ((-0.95, 1.2), (0.95, -1.4)):
            with k.at(x, 0, -1.15, y):
                k.box(-0.24, 0.24, 0.40, 0.43, -0.22, 0.22, "canvas", tint=RED)
                k.box(-0.24, 0.24, 0.43, 0.88, 0.20, 0.23, "canvas", tint=RED)
                for s in (-0.22, 0.22):
                    k.beam((s, 0, -0.22), (s, 0.43, 0.22), 0.02, 0.02, "galvanised")
                    k.beam((s, 0, 0.22), (s, 0.43, -0.22), 0.02, 0.02, "galvanised")


def tent(k):
    """Ridge tent with a fly sheet, door tied back."""
    w, l, h = 1.15, 1.55, 1.45
    for s in (-1, 1):
        q = [(s * (w + 0.25), 0.06, l + 0.1), (s * (w + 0.25), 0.06, -l - 0.1), (0, h, -l - 0.1), (0, h, l + 0.1)]
        k.face(q if s > 0 else q[::-1], "ACCENT", tint=(1.7, 1.7, 1.7))
        k.face(q[::-1] if s > 0 else q, "ACCENT", tint=(1.4, 1.4, 1.4), ao=0.7)
    k.face([(-w, 0, l), (w, 0, l), (0, h - 0.06, l)], "canvas", tint=(1.0, 0.92, 0.75))
    k.face([(-0.25, 0, -l), (-w, 0, -l), (0, h - 0.06, -l)], "canvas", tint=(1.0, 0.92, 0.75))
    k.face([(w, 0, -l), (0.42, 0, -l), (0, h - 0.06, -l)], "canvas", tint=(1.0, 0.92, 0.75))
    k.face([(-w, 0.02, l), (w, 0.02, l), (w, 0.02, -l), (-w, 0.02, -l)][::1], "canvas", tint=(0.3, 0.32, 0.36))
    if k.lod < 2:
        for z in (-l - 0.1, l + 0.1):
            k.tube([(0, 0, z), (0, h + 0.05, z)], 0.02, 4, "galvanised")
            k.tube([(0, h, z), (0, 0, z * 1.9)], 0.008, 3, "RUBBER", tint=(5, 5, 4))


def jetty(k):
    """Boards on posts out over the water, 14 m long toward -Z. Deck at 0."""
    n = few(k, 28, 1, 1)
    for i in range(n):
        z0 = -14.0 + 14.0 * i / n
        t = k.rng.uniform(0.75, 1.05)
        k.box(-0.95, 0.95, -0.06, 0.0, z0, z0 + 14.0 / n - (0.03 if n > 1 else 0), "timber" if k.lod == 0 else "planks", tint=(t, t * 0.97, t * 0.92), skip="" if k.lod else "")
    for z in np.linspace(-13.7, -0.6, few(k, 6, 5, 3)):
        for x in (-0.88, 0.88):
            top = 0.85 if (x > 0 and z < -1) else 0.10
            k.tube([(x, -3.2, z), (x, top, z)], 0.085, few(k, 7, 5, 3), "timber", caps=True, tint=(0.6, 0.55, 0.5))
        k.box(-0.95, 0.95, -0.2, -0.06, z - 0.05, z + 0.05, "timber", tint=(0.6, 0.55, 0.5)) if k.lod < 2 else None
    k.beam((0.88, 0.8, -13.7), (0.88, 0.8, -3.0), 0.05, 0.08, "timber") if k.lod < 2 else None


def hull(k, half, deep, code, tint, inside=True, fine=4):
    """Boat along z: half breadths at stations (z, half width, keel height, rim height). The planks run
    round from station to station, so they are shaded round."""
    half = np.array(half, float)
    if k.lod < 2:
        z = np.unique(np.concatenate([np.linspace(a, b, few(k, 4, 3)) for a, b in zip(half[:-1, 0], half[1:, 0])]))
        half = np.column_stack([z] + [PchipInterpolator(half[:, 0], half[:, c])(z) for c in (1, 2, 3)])
    a = np.linspace(-np.pi / 2, np.pi / 2, 2 * fine - 1)
    G = np.array([[(w * np.sin(t), keel + (rim - keel) * (1 - np.cos(t)) ** 0.8, z) for t in a] for z, w, keel, rim in half])
    n = np.cross(np.gradient(G, axis=0), np.gradient(G, axis=1))
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
    n *= np.where((n * (G - G.mean(1, keepdims=True))).sum(2, keepdims=True).mean() < 0, -1, 1)
    for s in range(len(G) - 1):
        for i in range(len(a) - 1):
            at = [(s, i), (s, i + 1), (s + 1, i + 1), (s + 1, i)]
            f = [G[q] for q in at]
            k.face(f, code, tint=tint, nrm=[n[q] for q in at])
            if inside:
                k.face([p + UP * 0.03 for p in f[::-1]], code, tint=(tint[0] * 0.7, tint[1] * 0.7, tint[2] * 0.7), ao=0.8, nrm=[-n[q] for q in at[::-1]])
    return G


def rowing_boat(k):
    """Clinker dinghy, 3.8 m, with oars. The water line is at 0."""
    f = few(k, 5, 4, 3)
    s = [(-2.0, 0.04, 0.05, 0.62), (-1.5, 0.42, -0.10, 0.50), (-0.6, 0.70, -0.16, 0.42), (0.6, 0.74, -0.16, 0.40), (1.5, 0.62, -0.10, 0.44), (1.85, 0.50, 0.0, 0.47)]
    s = s if k.lod < 2 else [s[0], s[2], s[3], s[5]]
    hull(k, s, 0, "ACCENT", (1.5, 1.5, 1.5), fine=f)
    k.face([(0.5, 0.0, 1.85), (0.5, 0.47, 1.85), (-0.5, 0.47, 1.85), (-0.5, 0.0, 1.85)][::-1], "timber")
    k.face([(0.5, 0.0, 1.83), (0.5, 0.47, 1.83), (-0.5, 0.47, 1.83), (-0.5, 0.0, 1.83)], "timber")
    if k.lod < 2:
        for z, w in ((-0.9, 0.62), (0.2, 0.72), (1.35, 0.60)):
            k.box(-w, w, 0.22, 0.26, z - 0.13, z + 0.13, "timber", tint=(1.2, 1.0, 0.75))
        for x in (-0.3, 0.34):
            k.beam((x, 0.32, -1.2), (x + 0.1, 0.34, 1.3), 0.045, 0.045, "timber", tint=(1.3, 1.1, 0.8))


def sail_boat(k):
    """Small yacht at its mooring, sail furled. The water line is at 0."""
    f = few(k, 6, 4, 3)
    s = [(-3.4, 0.05, 0.25, 1.05), (-2.4, 0.62, -0.05, 0.92), (-0.8, 1.08, -0.25, 0.82), (1.0, 1.15, -0.25, 0.80), (2.4, 0.95, -0.10, 0.82), (3.1, 0.80, 0.10, 0.85)]
    s = s if k.lod < 2 else [s[0], s[2], s[4], s[5]]
    hull(k, s, 0, "paint_metal", WHITE, inside=False, fine=f)
    k.face([(-0.8, 0.1, 3.1), (0.8, 0.1, 3.1), (0.8, 0.85, 3.1), (-0.8, 0.85, 3.1)], "paint_metal", tint=WHITE)
    top = [(z, w, r) for z, w, _, r in s]
    for (za, wa, ra), (zb, wb, rb) in zip(top, top[1:]):
        k.face([(-wa, ra, za), (-wb, rb, zb), (wb, rb, zb), (wa, ra, za)], "planks", tint=(1.2, 1.0, 0.75))
    k.box(-0.62, 0.62, 0.82, 1.25, -1.5, 0.9, "paint_metal", skip="b", tint=(1.25, 1.27, 1.30))
    k.box(-0.63, 0.63, 0.98, 1.14, -1.3, 0.7, "DARKGLASS", skip="tb") if k.lod < 2 else None
    k.tube([(0, 0.8, -1.0), (0, 8.4, -1.0)], [0.055, 0.03], few(k, 6, 4, 3), "galvanised", tint=(1.2, 1.2, 1.2))
    k.tube([(0, 1.75, -0.95), (0, 1.7, 2.3)], 0.10 if k.lod < 2 else 0.12, few(k, 6, 5, 3), "canvas", caps=True, tint=(0.35, 0.5, 0.9))
    if k.lod < 2:
        for p in ((0, 1.05, -3.35), (0, 0.85, 3.05), (-1.0, 0.8, -0.8), (1.0, 0.8, -0.8)):
            k.tube([(0, 8.3, -1.0), p], 0.012, 3, "galvanised")


def barge(k):
    """River barge, 15 m, with a wheelhouse and tarpaulins over the hold. Water line at 0."""
    f, dark = few(k, 7, 5, 3), (0.05, 0.075, 0.095)
    s = [(-7.7, 0.10, 0.45, 1.42), (-7.2, 0.95, 0.0, 1.25), (-6.4, 1.52, -0.25, 1.10), (-5.0, 1.9, -0.4, 1.0), (5.0, 1.9, -0.4, 1.0), (6.8, 1.6, -0.2, 1.15), (7.4, 1.2, 0.2, 1.25)]
    G = hull(k, s, 0, "paint_metal", dark, inside=False, fine=f)
    k.face(G[0][::-1], "paint_metal", tint=dark)
    k.face([(-1.2, 0.2, 7.4), (1.2, 0.2, 7.4), (1.2, 1.25, 7.4), (-1.2, 1.25, 7.4)], "paint_metal", tint=dark)
    s = [(g[-1][2], g[-1][0], 0, g[-1][1]) for g in G]
    if k.lod < 3:
        # A rubbing strake along the rim, and a white line under it.
        for side in (-1, 1):
            for a, b in zip(G[:-1], G[1:]):
                p, q = (g[-1] * (side, 1, 1) for g in (a, b))
                k.beam(p, q, 0.10, 0.14, "timber", caps=False, tint=(0.55, 0.42, 0.30))
    for (za, wa, _, ra), (zb, wb, _, rb) in zip(s, s[1:]):
        k.face([(-wa, ra - 0.05, za), (-wb, rb - 0.05, zb), (wb, rb - 0.05, zb), (wa, ra - 0.05, za)], "planks", tint=(0.8, 0.72, 0.62))
    n = few(k, 6, 4, 2)
    for i in range(n):
        z0, z1 = -4.6 + 6.6 * i / n, -4.6 + 6.6 * (i + 1) / n
        t = ((0.45, 0.62, 0.50), (0.40, 0.55, 0.45))[i % 2]
        for s_ in (-1, 1):
            q = [(s_ * 1.45, 1.0, z1), (s_ * 1.45, 1.0, z0), (0, 1.85, z0), (0, 1.85, z1)]
            k.face(q if s_ > 0 else q[::-1], "canvas", tint=t)
    k.face([(1.45, 1.0, -4.6), (-1.45, 1.0, -4.6), (0, 1.85, -4.6)], "canvas", tint=(0.42, 0.58, 0.47))
    k.face([(-1.45, 1.0, 2.0), (1.45, 1.0, 2.0), (0, 1.85, 2.0)], "canvas", tint=(0.42, 0.58, 0.47))
    k.box(-1.25, 1.25, 0.95, 2.95, 3.4, 5.9, "paint_metal", skip="b", tint=CREAM)
    k.box(-1.45, 1.45, 2.95, 3.05, 3.2, 6.1, "paint_metal", tint=RED)
    k.box(-1.27, 1.27, 1.9, 2.6, 3.65, 5.65, "GLASS", skip="tb")
    if k.lod < 2:
        for x in (-1.26, 0.0, 1.26):
            for z in (3.38, 5.92):
                k.box(x - 0.06, x + 0.06, 1.8, 2.7, z - 0.02, z + 0.02, "TRIM", skip="tb")
        k.tube([(0.9, 3.0, 5.4), (0.9, 3.9, 5.4)], 0.09, 6, "SOOT")
        for z in (-6.0, -2.0, 2.4, 6.4):
            for x in (-1.0, 1.0):
                w = np.interp(z, [q[0] for q in s], [q[1] for q in s]) + 0.10
                with k.at(x * w, 0.72, z, 0, 0, np.pi / 2):
                    k.cyl(0, 0, 0.30, -0.10, 0.10, few(k, 9, 6), "RUBBER", bottom=True)


# --- Sport and village things ---------------------------------------------------------------------------

def grandstand(k):
    """Small covered stand of a works football club."""
    X, d = 11.0, 5.4
    steps = few(k, 5, 5, 1, 1)
    for i in range(steps):
        z0, z1 = -d / 2 + d * i / steps * 0.85, d / 2
        k.box(-X, X, 0.5 + 0.42 * i, 0.5 + 0.42 * (i + 1) if steps > 1 else 2.6, z0, z1, "concrete", skip="b")
        if k.lod < 2:
            k.box(-X + 0.4, X - 0.4, 0.92 + 0.42 * i + 0.28, 0.92 + 0.42 * i + 0.34, z0 + 0.35, z0 + 0.70, "ACCENT")
            for x in np.linspace(-X + 0.8, X - 0.8, 8):
                k.box(x - 0.04, x + 0.04, 0.92 + 0.42 * i, 1.22 + 0.42 * i, z0 + 0.45, z0 + 0.6, "ACCENT", skip="tb")
    k.box(-X, X, -0.4, 0.5, -d / 2, d / 2, "brick_red", skip="bt")
    k.box(-X, X, 0.0, 6.2, d / 2, d / 2 + 0.12, "corrugated", tint=(0.55, 0.75, 0.62))
    for s in (-1, 1):
        q = [(s * X, 0, d / 2), (s * X, 0, -d / 2), (s * X, 2.6, -d / 2), (s * X, 6.2, d / 2)]
        k.face(q if s > 0 else q[::-1], "corrugated", tint=(0.55, 0.75, 0.62))
        k.face(q[::-1] if s > 0 else q, "corrugated", tint=(0.5, 0.65, 0.55), ao=0.7)
    slab(k, [(X + 0.3, 5.5, -d / 2 - 1.0), (-X - 0.3, 5.5, -d / 2 - 1.0), (-X - 0.3, 6.3, d / 2 + 0.2), (X + 0.3, 6.3, d / 2 + 0.2)], 0.12, "corrugated", "corrugated", "TRIM")
    for x in np.linspace(-X + 0.3, X - 0.3, few(k, 5, 5, 3, 2)):
        k.box(x - 0.08, x + 0.08, 0.0, 5.5, -d / 2 - 0.1, -d / 2 + 0.06, "paint_metal", skip="tb", tint=CREAM)
    if k.lod < 3:
        k.box(-5.0, 5.0, 5.75, 6.6, -d / 2 - 0.9, -d / 2 - 0.82, "ACCENT")


def floodlight(k):
    k.tube([(0, -0.4, 0), (0, 15.0, 0)], [0.17, 0.10], few(k, 8, 5, 3), "galvanised")
    k.box(-1.3, 1.3, 14.4, 16.2, -0.10, 0.02, "galvanised", tint=(0.7, 0.7, 0.72))
    for i in range(2):
        for j in range(3):
            x, y = -0.85 + 0.85 * j, 14.85 + 0.85 * i
            k.box(x - 0.32, x + 0.32, y - 0.3, y + 0.3, -0.34, -0.10, "LAMP", skip="f")


def market_cross(k):
    """Stepped base, shaft and a worn lantern head."""
    for i in range(3 if k.lod < 3 else 1):
        r = 1.7 - 0.45 * i
        k.lathe([(r, 0.3 * i - (0.3 if i == 0 else 0.0)), (r, 0.3 * (i + 1)), (0.0, 0.3 * (i + 1))], 8, "ashlar", smooth=False)
    k.box(-0.36, 0.36, 0.9, 1.5, -0.36, 0.36, "ashlar", skip="b")
    k.lathe([(0.20, 1.5), (0.13, 4.1), (0.26, 4.2), (0.26, 4.3)], few(k, 8, 6, 4), "ashlar", smooth=False)
    k.box(-0.26, 0.26, 4.3, 4.95, -0.26, 0.26, "ashlar", skip="b")
    k.lathe([(0.40, 4.95), (0.0, 5.6)], 4, "ashlar", smooth=False)


def village_pump(k):
    k.box(-0.5, 0.5, -0.2, 0.18, -0.5, 0.5, "ashlar", skip="b")
    k.lathe([(0.15, 0.18), (0.13, 1.15), (0.19, 1.2), (0.17, 1.35), (0.0, 1.55)], few(k, 10, 7, 4), "paint_metal", tint=BOTTLE)
    k.tube([(0, 1.0, -0.1), (0, 1.0, -0.42), (0, 0.86, -0.46)], 0.045, few(k, 6, 4, 3), "paint_metal", tint=BOTTLE)
    k.tube([(0.1, 1.2, 0), (0.45, 1.3, 0.05), (0.52, 0.72, 0.1)], 0.022, few(k, 5, 4, 3), "RUBBER")
    k.box(-0.65, 0.65, 0.0, 0.45, -1.15, -0.55, "ashlar", skip="b")
    k.face([(-0.55, 0.40, -0.65), (0.55, 0.40, -0.65), (0.55, 0.40, -1.05), (-0.55, 0.40, -1.05)], "WATER")


def phone_box(k):
    """Telephone kiosk of our own valley: green iron, round-headed panes."""
    g = BOTTLE
    k.box(-0.46, 0.46, 0.0, 0.14, -0.46, 0.46, "paint_metal", skip="b", tint=(0.2, 0.2, 0.2))
    if k.lod >= 2:
        k.box(-0.43, 0.43, 0.14, 2.35, -0.43, 0.43, "paint_metal", skip="b", tint=g)
        for x in (-1, 1):
            k.face([(x * 0.44, 0.5, -x * 0.3), (x * 0.44, 0.5, x * 0.3), (x * 0.44, 2.0, x * 0.3), (x * 0.44, 2.0, -x * 0.3)][::-1], "GLASS")
        k.face([(0.3, 0.5, -0.44), (-0.3, 0.5, -0.44), (-0.3, 2.0, -0.44), (0.3, 2.0, -0.44)], "GLASS")
        return
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box(sx * 0.43 - 0.045, sx * 0.43 + 0.045, 0.14, 2.2, sz * 0.43 - 0.045, sz * 0.43 + 0.045, "paint_metal", skip="b", tint=g)
    k.box(-0.43, 0.43, 0.14, 2.2, 0.40, 0.44, "paint_metal", tint=g)
    for yaw in (0, np.pi / 2, -np.pi / 2):
        with k.at(yaw=yaw):
            k.box(-0.40, 0.40, 0.14, 0.62, -0.44, -0.40, "paint_metal", tint=g)
            k.box(-0.40, 0.40, 2.0, 2.2, -0.44, -0.40, "paint_metal", tint=g)
            k.face([(0.40, 0.62, -0.42), (-0.40, 0.62, -0.42), (-0.40, 2.0, -0.42), (0.40, 2.0, -0.42)], "GLASS")
            if k.lod == 0:
                for x in (-0.13, 0.13):
                    k.box(x - 0.012, x + 0.012, 0.62, 2.0, -0.436, -0.41, "paint_metal", skip="tb", tint=g)
                for y in (0.96, 1.31, 1.66):
                    k.box(-0.40, 0.40, y - 0.012, y + 0.012, -0.436, -0.41, "paint_metal", skip="lr", tint=g)
    k.box(-0.50, 0.50, 2.2, 2.38, -0.50, 0.50, "paint_metal", tint=g)
    k.lathe([(0.60, 2.38), (0.35, 2.55), (0.0, 2.62)], few(k, 8, 4), "paint_metal", smooth=False, tint=g)
    k.box(-0.36, 0.36, 2.22, 2.35, -0.515, -0.50, "LAMP")
    k.box(-0.2, 0.2, 1.05, 1.65, 0.28, 0.40, "RUBBER") if k.lod == 0 else None


def notice_board(k):
    for x in (-0.75, 0.75):
        k.box(x - 0.05, x + 0.05, -0.2, 1.9, -0.05, 0.05, "timber", skip="b")
    k.box(-0.70, 0.70, 0.85, 1.75, -0.03, 0.03, "timber", tint=(0.6, 0.5, 0.42))
    slab(k, [(0.95, 1.86, -0.32), (-0.95, 1.86, -0.32), (-0.95, 2.08, 0.0), (0.95, 2.08, 0.0)], 0.03, "tiles", edges=())
    slab(k, [(-0.95, 1.86, 0.32), (0.95, 1.86, 0.32), (0.95, 2.08, 0.0), (-0.95, 2.08, 0.0)], 0.03, "tiles", edges=())
    if k.lod < 2:
        for i in range(few(k, 7, 4)):
            x, y = -0.5 + 0.33 * (i % 4), 1.42 if i < 4 else 1.02
            t = ((1.4, 1.38, 1.25), (1.4, 1.2, 0.5), (0.8, 1.2, 1.4), (1.4, 0.8, 0.7))[i % 4]
            w, h = k.rng.uniform(0.09, 0.14), k.rng.uniform(0.11, 0.16)
            k.face([(x + w, y - h + 0.08, -0.034), (x - w, y - h + 0.08, -0.034), (x - w, y + h + 0.08, -0.034), (x + w, y + h + 0.08, -0.034)], "TRIM", tint=t)


def cafe_table(k):
    """Round table under a parasol with three chairs."""
    n = few(k, 12, 8, 6)
    k.lathe([(0.0, 0.70), (0.42, 0.71), (0.42, 0.74), (0.0, 0.75)], n, "galvanised", tint=(1.1, 1.1, 1.1))
    k.tube([(0, 0, 0), (0, 2.45, 0)], 0.025, 4 if k.lod < 2 else 3, "timber")
    m = 8 if k.lod < 2 else 6
    eave = ring(m, 1.35, 2.12)
    for i in range(m):
        j = (i + 1) % m
        k.face([eave[i], eave[j], (0, 2.55, 0)], "canvas", tint=(RED, CREAM)[i % 2])
        k.face([eave[j], eave[i], (0, 2.50, 0)], "canvas", tint=(0.8, 0.7, 0.6), ao=0.75)
    k.lathe([(0.26, 0.0), (0.22, 0.08), (0.0, 0.10)], n, "concrete") if k.lod < 2 else None
    for a in (0.3, 2.5, 4.3):
        with k.at(0.85 * np.sin(a), 0, 0.85 * np.cos(a), a + k.rng.normal(0, 0.3)):
            k.box(-0.2, 0.2, 0.43, 0.46, -0.2, 0.2, "ACCENT")
            k.box(-0.2, 0.2, 0.62, 0.86, 0.19, 0.21, "ACCENT")
            if k.lod < 2:
                for x in (-0.18, 0.18):
                    k.box(x - 0.012, x + 0.012, 0, 0.45, -0.19, -0.166, "ACCENT", skip="tb")
                    k.box(x - 0.012, x + 0.012, 0, 0.86, 0.176, 0.2, "ACCENT", skip="tb")


def flower_tub(k):
    """Half barrel full of asters and pansies."""
    n = few(k, 10, 7, 5)
    k.lathe([(0.32, 0.0), (0.40, 0.25), (0.37, 0.44), (0.32, 0.42), (0.0, 0.40)], n, "timber", tint=(0.8, 0.66, 0.5))
    k.lathe([(0.405, 0.12), (0.41, 0.17)], n, "SOOT") if k.lod == 0 else None
    rng = np.random.default_rng(9)
    tones = [(1.0, 0.18, 0.55), (1.2, 0.80, 0.08), (0.85, 0.06, 0.05), (0.36, 0.12, 0.80), (1.25, 1.22, 1.18)]
    k.lathe([(0.36, 0.40), (0.42, 0.56), (0.26, 0.74), (0.0, 0.78)], n, "leaves", tint=(0.38, 1.25, 1.0))
    for i in range(few(k, 26, 10, 0)):
        a, r = rng.uniform(0, 6.28), 0.42 * np.sqrt(rng.random())
        y = 0.80 - 0.9 * r * r + rng.uniform(-0.02, 0.05)
        s = few(k, 0.045, 0.075)
        x, z = r * np.sin(a), r * np.cos(a)
        up = unit(np.array([x, 0.35, z]))
        u = unit(np.cross(up, [0.3, 0.1, 1.0])) * s
        v = unit(np.cross(up, u)) * s
        c = np.array([x, y, z])
        k.face([c - u - v, c + u - v, c + u + v, c - u + v] if np.dot(np.cross(u, v), up) > 0 else [c - u + v, c + u + v, c + u - v, c - u - v], "render", tint=tones[i % 5])


def pumpkins(k):
    """A few square metres of a pumpkin field."""
    rng = np.random.default_rng(21)
    n = few(k, 9, 6, 5)
    for i in range(9):
        x, z, r = rng.uniform(-1.8, 1.8), rng.uniform(-1.8, 1.8), rng.uniform(0.15, 0.27)
        t = rng.uniform(0.85, 1.15)
        k.lathe([(0.0, 0.0), (r * 0.8, r * 0.15), (r, r * 0.75), (r * 0.72, r * 1.35), (0.05, r * 1.36)] if k.lod < 2 else [(r * 0.7, 0.0), (r, r * 0.75), (0.0, r * 1.4)], n, "render", x, z, tint=(1.05 * t, 0.33 * t, 0.035))
        k.tube([(x, r * 1.3, z), (x + 0.03, r * 1.3 + 0.09, z + 0.02)], 0.02, 3, "timber", tint=(0.6, 0.7, 0.35)) if k.lod == 0 else None
    for i in range(few(k, 34, 12, 0)):
        x, z, s = rng.uniform(-2, 2), rng.uniform(-2, 2), rng.uniform(0.10, 0.19) * (1 if k.lod == 0 else 1.6)
        y, a = rng.uniform(0.06, 0.24), rng.uniform(0, 6.28)
        c, q = np.array([x, y, z]), np.array([np.cos(a), 0.15, np.sin(a)]) * s
        w = np.array([-np.sin(a), 0.1, np.cos(a)]) * s
        g = rng.uniform(0.7, 1.2)
        k.face([c - q - w, c - q + w, c + q + w, c + q - w], "leaves", tint=(0.50 * g, 1.35 * g, 1.1 * g))


def road_works(k):
    """Barriers, cones and a heap of gravel around a hole."""
    for x, z, yaw in ((-1.9, -1.4, 0), (0.3, -1.4, 0), (1.7, 0.3, np.pi / 2), (-3.1, 0.3, np.pi / 2)):
        with k.at(x, 0, z, yaw):
            striped(k, [(1.0, 0.75, -0.02), (-1.0, 0.75, -0.02), (-1.0, 1.0, -0.02), (1.0, 1.0, -0.02)], few(k, 6, 4, 2), "paint_metal", (RED, WHITE))
            striped(k, [(-1.0, 0.75, 0.02), (1.0, 0.75, 0.02), (1.0, 1.0, 0.02), (-1.0, 1.0, 0.02)], few(k, 6, 4, 2), "paint_metal", (RED, WHITE))
            for s in (-0.85, 0.85):
                k.beam((s, 0, -0.25), (s, 1.02, 0), 0.05, 0.05, "galvanised")
                k.beam((s, 0, 0.25), (s, 1.02, 0), 0.05, 0.05, "galvanised")
            k.box(-0.06, 0.06, 1.0, 1.16, -0.06, 0.06, "LAMP") if k.lod < 2 else None
    for x, z in ((-3.8, -2.0), (-1.2, -2.7), (1.4, -2.6), (2.9, -1.2), (2.8, 1.3)):
        k.lathe([(0.17, 0.0), (0.17, 0.03), (0.11, 0.04), (0.02, 0.62)], few(k, 9, 6, 4), "paint_metal", x, z, tint=(1.0, 0.20, 0.03))
        k.lathe([(0.088, 0.22), (0.060, 0.38)], few(k, 9, 6, 4), "paint_metal", x, z, tint=WHITE) if k.lod < 2 else None
    k.box(-2.3, 0.9, 0.0, 0.03, -0.6, 1.2, "SOOT", skip="b")
    m = few(k, 9, 6, 5)
    k.lathe([(1.2, -0.05), (0.7, 0.45), (0.0, 0.8)], m, "gravel", -4.6, 0.8, tint=(0.75, 0.62, 0.48))


def digger(k):
    """Tracked excavator, bucket on the ground."""
    y = (0.95, 0.52, 0.05)
    for s in (-1, 1):
        k.box(s * 1.05 - 0.28, s * 1.05 + 0.28, 0.12, 0.78, -1.6, 1.6, "RUBBER", tint=(1.3, 1.2, 1.1))
        if k.lod < 2:
            for z in np.linspace(-1.5, 1.5, 9):
                k.box(s * 1.05 - 0.30, s * 1.05 + 0.30, 0.02, 0.12, z - 0.10, z + 0.10, "RUBBER")
                k.box(s * 1.05 - 0.30, s * 1.05 + 0.30, 0.78, 0.84, z - 0.10, z + 0.10, "RUBBER")
    k.box(-0.8, 0.8, 0.4, 0.85, -1.0, 1.0, "SOOT")
    k.box(-1.25, 1.25, 0.9, 1.75, -0.3, 2.1, "paint_metal", tint=y)
    k.box(-1.2, 1.2, 1.75, 2.05, 0.7, 2.0, "paint_metal", tint=y, skip="b")
    k.box(-1.25, -0.25, 0.9, 2.75, -1.4, 0.4, "paint_metal", tint=(0.35, 0.35, 0.36), skip="b")
    k.box(-1.27, -0.23, 1.55, 2.6, -1.42, 0.3, "DARKGLASS", skip="tb")
    k.box(-1.3, -0.2, 2.72, 2.8, -1.45, 0.45, "paint_metal", tint=y)
    b = [np.array([0.35, 1.5, -0.6]), np.array([0.35, 3.9, -2.6]), np.array([0.35, 3.2, -4.5]), np.array([0.35, 1.2, -4.9])]
    k.beam(b[0], b[1], 0.34, 0.46, "paint_metal", tint=y)
    k.beam(b[1], b[2], 0.32, 0.42, "paint_metal", tint=y)
    k.beam(b[2] + UP * 0.25, b[3], 0.28, 0.34, "paint_metal", tint=y)
    if k.lod < 2:
        k.tube([(0.35, 1.7, -1.3), (0.35, 3.1, -2.4)], 0.07, 5, "CHROME")
        k.tube([(0.35, 4.0, -2.9), (0.35, 3.5, -4.4)], 0.06, 5, "CHROME")
    k.box(-0.1, 0.8, 0.35, 1.25, -5.2, -4.5, "rust")
    if k.lod < 2:
        for x in np.linspace(-0.02, 0.72, 4):
            k.beam((x, 0.4, -4.5), (x, 0.22, -4.15), 0.08, 0.08, "rust")


def polytunnel(k):
    """Hoops under milky film, 5 x 18 m."""
    X, Z, H = 2.5, 9.0, 2.6
    n = few(k, 10, 7, 5, 4)
    a = np.linspace(0, np.pi, n + 1)
    p = [np.array([-X * np.cos(q), H * np.sin(q) ** 0.75, 0]) for q in a]
    tint = (1.20, 1.26, 1.28)
    for q0, q1 in zip(p, p[1:]):
        k.face([q0 + (0, 0, Z), q1 + (0, 0, Z), q1 + (0, 0, -Z), q0 + (0, 0, -Z)], "canvas", tint=tint)
    for z, f in ((-Z, 1), (Z, -1)):
        pts = [q + (0, 0, z) for q in p]
        k.face(pts if f > 0 else pts[::-1], "canvas", tint=(1.05, 1.10, 1.12))
    if k.lod < 2:
        for z in np.linspace(-Z, Z, 10):
            for q0, q1 in zip(p, p[1:]):
                k.beam(q0 * 1.012 + (0, 0, z), q1 * 1.012 + (0, 0, z), 0.05, 0.02, "galvanised", caps=False, up=np.array([(q0[0] + q1[0]), (q0[1] + q1[1]), 0]))
        k.box(-0.7, 0.7, 0, 2.0, -Z - 0.03, -Z, "SOOT", skip="kb", tint=(1, 1, 1))
        k.box(-0.8, 0.8, 0, 2.1, -Z - 0.02, -Z + 0.01, "timber", skip="b")


def beehives(k):
    """Four painted hives on a bench of blocks."""
    tones = (CREAM, (0.28, 0.52, 0.72), (1.05, 0.70, 0.18), (0.36, 0.60, 0.32))
    for i, t in enumerate(tones):
        x = (i - 1.5) * 0.95
        with k.at(x, 0, k.rng.uniform(-0.1, 0.1), k.rng.uniform(-0.1, 0.1)):
            if k.lod < 2:
                for s in (-0.2, 0.2):
                    k.box(s - 0.08, s + 0.08, 0, 0.25, -0.22, 0.22, "concrete", skip="tb")
            y = 0.25
            for j in range((2, 3, 2, 3)[i] if k.lod < 2 else 1):
                h = 0.26 if k.lod < 2 else 0.26 * (2, 3, 2, 3)[i]
                k.box(-0.24, 0.24, y, y + h - 0.008, -0.27, 0.27, "paint_metal", tint=t)
                y += h
            k.box(-0.28, 0.28, y, y + 0.08, -0.31, 0.31, "galvanised")
            k.box(-0.14, 0.14, 0.26, 0.285, -0.36, -0.27, "timber")


def haycock(k):
    """Hand-built haystack around a pole."""
    n = few(k, 12, 8, 6, 5)
    k.lathe([(1.55, -0.1), (1.75, 0.7), (1.5, 1.9), (0.75, 3.1), (0.12, 3.7)], n, "straw", tint=(0.92, 0.84, 0.66))
    k.tube([(0, 3.5, 0), (0.03, 4.4, 0)], 0.045, few(k, 5, 4, 3), "timber")


def stooks(k):
    """Sheaves leaning together, four stooks to a piece."""
    n = few(k, 7, 5, 4)
    for x, z in ((-2.4, -1.7), (2.1, -2.0), (-1.9, 2.2), (2.5, 1.8)):
        with k.at(x, 0, z, k.rng.uniform(0, 6.28)):
            if k.lod >= 2:
                k.lathe([(0.55, 0.0), (0.22, 0.95), (0.34, 1.25)], n, "straw", tint=(1.05, 0.90, 0.62))
                continue
            for i in range(5):
                a = i / 5 * 6.28
                d = np.array([np.sin(a), 0, np.cos(a)])
                k.tube([d * 0.48, d * 0.10 + UP * 0.88, d * -0.06 + UP * 1.25], [0.25, 0.12, 0.24], n, "straw", tint=tuple(np.array([1.05, 0.90, 0.62]) * k.rng.uniform(0.85, 1.1)))


def pressed(k, make, tone, seed, x, y, z, turn, roll):
    """A real car as the press leaves it: the roof down on the doors, every panel a little bent."""
    first = len(k.P)
    make(k, wheels=False, details=False)
    g = np.random.default_rng(seed)
    a, fold = g.uniform(0, 2 * np.pi, 6), g.uniform(-0.5, 0.5)
    # Bonnet, boot, roof, both sides, both ends: some of them have no paint left.
    rusty = g.random(7) < 0.40
    c, s_ = np.cos(turn), np.sin(turn)
    e, f = np.cos(roll), np.sin(roll)
    m = np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]]) @ np.array([[e, -f, 0], [f, e, 0], [0, 0, 1]])
    swap = {CODE["DARKGLASS"]: "SOOT", CODE["GLASS"]: "SOOT", CODE["LAMP"]: "SOOT", CODE["REDLAMP"]: "SOOT", CODE["PLATE"]: "SOOT", CODE["CHROME"]: "rust"}
    for i in range(first, len(k.P)):
        p = k.P[i]
        h = p[:, 1]
        # How much of the bending a point feels: nothing at the sill, all of it at the roof.
        loose = np.clip((h - 0.2) / 0.9, 0, 1)
        q = np.column_stack([
            p[:, 0] + loose * (0.055 * np.sin(2.3 * p[:, 2] + a[0]) + 0.025 * np.sin(6.1 * p[:, 2] + 4 * h + a[1])),
            np.interp(h, (0.0, 0.18, 0.92, 1.46), (0.0, 0.0, 0.52, 0.70)) - loose * (0.09 * np.exp(-((p[:, 2] - fold) / 0.45) ** 2) + 0.030 * np.sin(4.3 * p[:, 2] + a[2]) * np.cos(2.6 * p[:, 0] + a[3])),
            p[:, 2] + 0.05 * np.sin(2.9 * p[:, 0] + a[4]) + loose * 0.04 * np.sin(5.2 * p[:, 0] + a[5])]) @ m.T + (x, y, z)
        # Bent sheet has no round highlights any more.
        n = unit(np.cross(q, np.roll(q, -1, 0)).sum(0))
        k.P[i], k.N[i] = q, np.tile(n, (len(q), 1))
        inward = q.mean(0) - q
        k.Q[i] = q + inward * np.minimum(0.5, 1.1 / np.maximum(np.linalg.norm(inward, axis=1, keepdims=True), 1e-6))
        code = int(k.U2[i][0, 0])
        if code == CODE["PAINT"]:
            o, way = p.mean(0), np.abs(unit(np.cross(p, np.roll(p, -1, 0)).sum(0)))
            panel = (5 if o[2] < 0 else 6) if way[2] > 0.7 else ((0 if o[2] < -0.9 else 1 if o[2] > 1.3 else 2) if way[1] > 0.6 else 3 if o[0] < 0 else 4)
            k.U2[i][:, 0] = CODE["rust" if rusty[panel] else "paint_metal"]
            k.C[i][:, :3] = 0.9 if rusty[panel] else tone
        elif code in swap:
            k.U2[i][:, 0] = CODE[swap[code]]
            k.C[i][:, :3] = 1.0


def scrap_cars(k):
    """Three pressed cars in a pile. The lowest one has sunk into dirt, rust and small bits."""
    heap(k, 1.0, 0.30, "rust", 21, sx=1.28, sz=2.62, rough=0.3, tint=(0.40, 0.42, 0.46))
    tones = ((0.42, 0.10, 0.07), (0.16, 0.25, 0.33), (0.62, 0.56, 0.42))
    for i, make in enumerate((car_c, car_a, car_b)):
        pressed(k, make, tones[i], 11 + i, k.rng.uniform(-0.12, 0.12), i * 0.66, k.rng.uniform(-0.15, 0.15), k.rng.uniform(-0.12, 0.12) + (np.pi if i == 1 else 0), k.rng.uniform(-0.035, 0.035))


def scrap_crane(k):
    """Old crawler crane with a magnet on its rope."""
    for s in (-1, 1):
        k.box(s * 1.3 - 0.32, s * 1.3 + 0.32, 0.05, 0.95, -2.0, 2.0, "RUBBER", tint=(1.4, 1.2, 1.0))
    k.box(-1.0, 1.0, 0.6, 1.1, -1.2, 1.2, "SOOT")
    k.box(-1.5, 1.5, 1.1, 3.1, -0.8, 2.9, "paint_metal", tint=(0.75, 0.24, 0.05), skip="b")
    k.box(-1.55, -0.3, 1.3, 3.4, -2.0, -0.6, "paint_metal", tint=(0.75, 0.24, 0.05))
    k.box(-1.57, -0.28, 2.1, 3.1, -2.02, -0.8, "DARKGLASS", skip="tb")
    tip = np.array([0.5, 13.2, -9.4])
    for x in (0.15, 0.85):
        for o in (0.0, 0.7):
            k.beam((x, 1.6 + o, -0.8), tip + (x - 0.5) * np.array([0.4, 0, 0]), 0.09, 0.09, "rust", caps=False)
    if k.lod < 2:
        for i in range(few(k, 14, 8)):
            f = i / few(k, 14, 8)
            a = np.array([0.15, 1.6, -0.8]) * (1 - f) + (tip - (0.14, 0, 0)) * f
            b = np.array([0.85, 2.3, -0.8]) * (1 - f) + (tip + (0.14, 0, 0)) * f
            k.beam(a, b, 0.05, 0.05, "rust", caps=False)
    k.tube([tip, (0.5, 3.4, -9.4)], 0.03, 3, "RUBBER")
    k.tube([tip, (0.5, 3.6, 2.6)], 0.03, 3, "RUBBER")
    k.cyl(0.5, -9.4, 0.85, 2.9, 3.4, few(k, 14, 8, 6, 5), "rust", bottom=True)


def orchard_set(k):
    """Ladder against nothing much, crates of apples: stands between the rows."""
    for s in (-0.25, 0.25):
        k.beam((s, 0, 0.0), (s * 0.7, 2.6, 0.9), 0.05, 0.07, "timber")
    for i in range(few(k, 7, 4, 0)):
        f = (i + 0.6) / few(k, 7, 4)
        w = 0.25 - 0.075 * f
        k.box(-w, w, 2.6 * f - 0.02, 2.6 * f + 0.02, 0.9 * f - 0.03, 0.9 * f + 0.03, "timber")
    k.beam((0, 0, 1.75), (0, 2.5, 0.88), 0.05, 0.05, "timber")
    rng = np.random.default_rng(8)
    for x, y, z, t in ((1.1, 0, -0.3, (0.72, 0.08, 0.05)), (1.1, 0.34, -0.3, (1.0, 0.72, 0.10)), (1.75, 0, -0.1, (0.72, 0.08, 0.05)), (-1.2, 0, 0.5, (0.50, 0.78, 0.09))):
        k.box(x - 0.28, x + 0.28, y, y + 0.30, z - 0.2, z + 0.2, "timber", skip="b", tint=(1.1, 0.9, 0.65))
        k.box(x - 0.25, x + 0.25, y + 0.28, y + 0.33, z - 0.17, z + 0.17, "render", skip="b", tint=t)
        for i in range(few(k, 10, 0)):
            u, v = rng.uniform(-0.2, 0.2), rng.uniform(-0.13, 0.13)
            k.lathe([(0.045, y + 0.32), (0.0, y + 0.385)], 5, "render", x + u, z + v, tint=t)


def hop_row(k):
    """Four metres of poles and strings with the last bines."""
    k.box(-0.06, 0.06, -0.2, 4.4, -0.06, 0.06, "timber", skip="b")
    k.tube([(-2, 4.3, 0), (2, 4.3, 0)], 0.012, 3, "RUBBER") if k.lod < 2 else None
    rng = np.random.default_rng(31)
    for i in range(few(k, 4, 4, 3)):
        x = -1.5 + i * (1.0 if k.lod < 2 else 1.5)
        r = rng.uniform(0.24, 0.38)
        n = few(k, 6, 5, 4)
        prof = [(0.06, 0.05), (r * 0.55, 0.7), (r * 0.45, 1.3), (r * 0.9, 2.0), (r * 0.7, 2.7), (r * 1.3, 3.5), (r * 0.9, 4.1), (0.05, 4.45)] if k.lod < 2 else [(0.1, 0.1), (r, 2.4), (r * 1.1, 3.6), (0.05, 4.45)]
        k.lathe(prof, n, "leaves", x, rng.uniform(-0.1, 0.1), tint=tuple(np.array([0.95, 1.9, 1.5]) * rng.uniform(0.75, 1.05)))


ALL = {f.__name__: f for f in (big_wheel, wheel_ring, carousel, carousel_top, big_top, helter_skelter, fair_booth, light_string, dodgems, windmill, sails, turbine, turbine_blades, sawmill, plank_stack, log_deck, hangar, control_tower, lost_plane, windsock, observatory,
                               caravan, awning, tent, jetty, rowing_boat, sail_boat, barge, grandstand, floodlight, market_cross, village_pump, phone_box, notice_board, cafe_table, flower_tub, pumpkins, road_works, digger,
                               polytunnel, beehives, haycock, stooks, scrap_cars, scrap_crane, orchard_set, hop_row)}
OPTIONS = {"turbine_blades": dict(ao=False), "sails": dict(floor=False), "wheel_ring": dict(floor=False)}
