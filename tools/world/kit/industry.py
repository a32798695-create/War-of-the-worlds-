"""Ironworks, mills, dam and quarry plant. Footprints and doors follow catalogue.py."""
from farm import *
from shops import cross, lancets, rowwin

IRON = dict(style="iron", room=2, head="arch", depth=0.16)
GATE = lambda c, w=4.2, h=4.6, **kw: ("door", c, 0.0, w, h, "works", dict({"depth": 0.18, "step": False, "code": "TRIM"}, **kw))


def rails(k, pts, h=1.05, code="rust", posts=1.6):
    """Handrail along a path of floor points."""
    if k.lod >= 2:
        return
    p = [np.asarray(q, float) for q in pts]
    for a, b in zip(p[:-1], p[1:]):
        k.beam(a + UP * h, b + UP * h, 0.045, 0.045, code, caps=False)
        if k.lod == 0:
            k.beam(a + UP * h * 0.52, b + UP * h * 0.52, 0.03, 0.03, code, caps=False)
            n = max(int(np.linalg.norm(b - a) / posts), 1)
            for i in range(n + 1):
                q = a + (b - a) * i / n
                k.beam(q, q + UP * h, 0.035, 0.035, code, up=np.array([0, 0, 1.0]), caps=False)


def ladder(k, x, z, y0, y1, out, code="rust", cage=True):
    """Fixed ladder; out = (dx, dz) away from the wall."""
    if k.lod >= 2:
        return
    o = np.array([out[0], 0, out[1]], float)
    s = np.cross(UP, o)
    c = np.array([x, 0, z]) + o * 0.18
    for g in (-0.22, 0.22):
        k.beam(c + s * g + UP * y0, c + s * g + UP * y1, 0.04, 0.04, code, up=o, caps=False)
    if k.lod == 0:
        for y in np.arange(y0 + 0.2, y1, 0.32):
            k.beam(c - s * 0.22 + UP * y, c + s * 0.22 + UP * y, 0.022, 0.022, code, caps=False)
        if cage and y1 - y0 > 5:
            for y in np.arange(y0 + 2.4, y1, 1.6):
                a = np.linspace(-0.5 * np.pi, 0.5 * np.pi, 6)
                ring = [c + s * 0.38 * np.sin(q) + o * (0.62 * np.cos(q) + 0.02) + UP * y for q in a]
                for u, v in zip(ring[:-1], ring[1:]):
                    k.beam(u, v, 0.05, 0.012, code, caps=False)


def lattice(k, a, b, w, d, bays, code="rust", t=0.1, up=(0, 1, 0)):
    """Box girder of angle iron from a to b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    ax = unit(b - a)
    u = unit(np.asarray(up, float) - ax * np.dot(up, ax))
    s = np.cross(ax, u)
    c = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    at = lambda q, i: a + (b - a) * q + s * c[i][0] * w / 2 + u * c[i][1] * d / 2
    for i in range(4):
        k.beam(at(0, i), at(1, i), t, t, code, up=u, caps=False)
    if k.lod >= 2:
        return
    n = bays if k.lod == 0 else max(bays // 2, 1)
    for j in range(n):
        for i in range(4):
            m = (i + 1) % 4
            p, q = (i, m) if j % 2 else (m, i)
            k.beam(at(j / n, p), at((j + 1) / n, q), t * 0.55, t * 0.55, code, caps=False)
            if k.lod == 0:
                k.beam(at(j / n, i), at(j / n, m), t * 0.55, t * 0.55, code, caps=False)


def pipe(k, pts, r, code="rust", flanges=True):
    n = {0: 10, 1: 7, 2: 4}.get(k.lod, 4)
    k.tube(pts, r, n, code)
    if k.lod == 0 and flanges:
        for p, q in zip(pts[:-1], pts[1:]):
            p, q = np.asarray(p, float), np.asarray(q, float)
            l = np.linalg.norm(q - p)
            for i in range(int(l / 4.5)):
                m = p + (q - p) * (i + 0.5) * 4.5 / l
                d = unit(q - p) * 0.05
                k.tube([m - d, m + d], r * 1.22, n, code, caps=True)


def hall_a(k):
    """Sawtooth-roofed rolling mill."""
    x0, x1, z0, z1 = size("hall_a")
    e, n, rise = 11.6, 6, 5.2
    D = z1 - z0
    F = [GATE(-8.0, 5.2, 5.6), GATE(12.0, 5.2, 5.6)] + rowwin(3, -4.2, 8.2, 1.6, 2.6, 4.2, **IRON) + rowwin(8, x0 + 0.5, x1 - 0.5, 7.4, 2.8, 2.9, **IRON) + rowwin(2, x0 + 0.6, -11.6, 1.6, 2.6, 4.2, **IRON)
    side(k, "F", x0, x1, z0, z1, e, F, "WALL", plinth=0.6, bands=(6.6,))
    side(k, "B", x0, x1, z0, z1, e, rowwin(8, x0 + 0.5, x1 - 0.5, 7.4, 2.8, 2.9, **IRON) + rowwin(8, x0 + 0.5, x1 - 0.5, 1.6, 2.6, 4.2, **IRON), "WALL", plinth=0.6)
    # The long walls end in teeth: steep glazed face to the north.
    teeth, back = [], []
    for i in range(n):
        a, b = D * i / n, D * (i + 1) / n
        teeth += [(a, e), (a + 1.4, e + rise)] if i == 0 else [(a, e), (a + 1.4, e + rise)]
    teeth.append((D, e))
    back = [(D - x, y) for x, y in teeth[::-1]]
    W = rowwin(12, z0 + 0.5, z1 - 0.5, 1.8, 2.6, 3.8, **IRON) + rowwin(12, z0 + 0.5, z1 - 0.5, 7.2, 2.6, 2.8, **IRON)
    side(k, "L", x0, x1, z0, z1, teeth, W, "WALL", plinth=0.6)
    side(k, "R", x0, x1, z0, z1, back, W, "WALL", plinth=0.6)
    for i in range(n):
        a, b = z0 + D * i / n, z0 + D * (i + 1) / n
        slab(k, [(x0 - 0.15, e + 0.02, b), (x1 + 0.15, e + 0.02, b), (x1 + 0.15, e + rise, a + 1.4), (x0 - 0.15, e + rise, a + 1.4)], 0.15, "ROOF", edge="rust", edges=(1, 3))
        with k.at(0, 0, 0):
            q = [(x1, e + 0.1, a + 0.02), (x0, e + 0.1, a + 0.02), (x0, e + rise, a + 1.38), (x1, e + rise, a + 1.38)]
            w, h = x1 - x0, np.hypot(rise, 1.36)
            k.face(q, "GLASS", uv=[(0, h), (w, h), (w, 0), (0, 0)], tint=(1, min(h / 6, 1), 0.0), par=2)
            if k.lod < 2:
                m = 20 if k.lod == 0 else 10
                for j in range(m + 1):
                    x = x0 + (x1 - x0) * j / m
                    k.beam((x, e + 0.1, a - 0.01), (x, e + rise, a + 1.35), 0.09, 0.07, "rust", caps=False)
                for f in (0.33, 0.66):
                    k.beam((x0, e + 0.1 + (rise - 0.1) * f, a + 1.36 * f), (x1, e + 0.1 + (rise - 0.1) * f, a + 1.36 * f), 0.08, 0.08, "rust", caps=False)
            k.box(x0 - 0.1, x1 + 0.1, e + rise - 0.05, e + rise + 0.12, a + 1.25, a + 1.65, "galvanised", skip="b")
    piers(k, x0, x1, z0, z1, e, 8, 12)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L / 2, 6.75, 7.0, 41, 0.05, 1.3)
        for x in (12.0, 32.0 - 4.0):
            lantern(k, x - 0.2, 6.1, 0, 1.6)


def piers(k, x0, x1, z0, z1, e, nx, nz, w=0.45, d=0.18, code="WALL"):
    """Brick piers between the bays and a corbelled head."""
    if k.lod >= 3:
        return
    for a, b, n in (((x1, z0), (x0, z0), nx), ((x0, z1), (x1, z1), nx), ((x0, z0), (x0, z1), nz), ((x1, z1), (x1, z0), nz)):
        with k.on_wall(a, b, 0.0) as L:
            for i in range(n + 1):
                x = L * i / n
                k.box(x - w / 2, x + w / 2, G0, e, 0, d, code, skip="kbt")
            if k.lod < 2:
                k.box(-d, L + d, e - 0.55, e - 0.1, 0, d + 0.05, "WALL2", skip="kb")


def hall_b(k):
    """Casting hall with a raised lantern roof and glowing gable windows."""
    x0, x1, z0, z1 = size("hall_b")
    e, r = 11.0, 5.6
    L = x1 - x0
    F = [GATE(0, 6.4, 7.2)] + rowwin(2, x0 + 0.4, -3.8, 1.6, 2.5, 5.4, **IRON) + rowwin(2, 3.8, x1 - 0.4, 1.6, 2.5, 5.4, **IRON) + [win(x, 11.4, 2.2, 2.6, **IRON) for x in (-3.4, 0, 3.4)]
    side(k, "F", x0, x1, z0, z1, (e, e + r), F, "WALL", plinth=0.6)
    side(k, "B", x0, x1, z0, z1, (e, e + r), rowwin(6, x0 + 0.4, x1 - 0.4, 1.6, 2.5, 5.4, **IRON) + [win(x, 11.4, 2.2, 2.6, **IRON) for x in (-3.4, 0, 3.4)], "WALL", plinth=0.6)
    W = rowwin(12, z0 + 0.6, z1 - 0.6, 1.8, 2.8, 6.4, **IRON)
    side(k, "L", x0, x1, z0, z1, e, W, "WALL", plinth=0.6)
    side(k, "R", x0, x1, z0, z1, e, W, "WALL", plinth=0.6)
    top = slopes(k, x0, x1, z0, z1, e, r, 0.35, 0.3, 0.14, "ROOF", "rust")
    piers(k, x0, x1, z0, z1, e, 6, 12)
    # Lantern along the ridge.
    lw, ly, lh = 3.2, e + r * (1 - 3.2 / (L / 2)), 3.0
    a, b = z0 + 4, z1 - 4
    for s in (-1, 1):
        ends = ((s * lw, a), (s * lw, b)) if s < 0 else ((s * lw, b), (s * lw, a))
        with k.on_wall(*ends, 0.0) as D:
            k.rect(0, D, ly - 0.1, ly + lh, 0, "SOOT")
            n = 7 if k.lod == 0 else (3 if k.lod == 1 else 0)
            for i in range(n):
                y = ly + 0.25 + i * (lh - 0.2) / n
                h = (lh - 0.2) / n
                k.face([(0, y, 0.16), (D, y, 0.16), (D, y + h * 0.7, 0.0), (0, y + h * 0.7, 0.0)], "corrugated_rust")
            if n == 0:
                k.rect(0, D, ly, ly + lh, 0.02, "corrugated_rust", tint=(0.6, 0.6, 0.6))
    for z, yaw in ((a, np.pi), (b, 0.0)):
        with k.at(0, 0, z, yaw):
            k.face([(-lw, ly - 0.1, 0), (lw, ly - 0.1, 0), (lw, ly + lh, 0), (0, ly + lh + 1.4, 0), (-lw, ly + lh, 0)], "corrugated_rust")
    slopes(k, -lw, lw, a, b, ly + lh, 1.4, 0.4, 0.3, 0.1, "ROOF", "rust")
    if k.lod < 3:
        for z in (-18, 0, 18):
            k.lathe([(0.75, ly + 2.0), (0.75, 18.2), (0.95, 18.2), (0.95, 18.5), (0.7, 18.5)], 12 if k.lod == 0 else 7, "rust", lw + 2.4, z)


def furnace_house(k):
    """Blast furnace: shell on columns, stoves, skip incline, gas mains."""
    n = {0: 24, 1: 14, 2: 9}.get(k.lod, 8)
    # Cast house at the foot.
    x0, x1, z0, z1 = -11.0, 5.0, -15.0, 4.0
    F = [GATE(-6.0, 5.0, 5.2), win(-1.0, 1.6, 2.4, 3.6, **IRON), win(2.6, 1.6, 2.4, 3.6, **IRON)]
    side(k, "F", x0, x1, z0, z1, (8.6, 12.6), F, "corrugated_rust", plinth=1.4, plinth_code="WALL")
    side(k, "B", x0, x1, z0, z1, (8.6, 12.6), [], "corrugated_rust", plinth=1.4, plinth_code="WALL")
    side(k, "L", x0, x1, z0, z1, 8.6, rowwin(4, z0, z1, 2.0, 2.6, 3.6, **IRON), "corrugated_rust", plinth=1.4, plinth_code="WALL")
    side(k, "R", x0, x1, z0, z1, 8.6, [], "corrugated_rust", plinth=1.4, plinth_code="WALL")
    slopes(k, x0, x1, z0, z1, 8.6, 4.0, 0.5, 0.4, 0.12, "corrugated_rust", "rust")
    if k.lod < 3:
        k.box(-4.6, -1.4, 12.2, 14.0, -13, 2, "corrugated_rust", skip="b")
        k.box(-5.0, -1.0, 14.0, 14.15, -13.4, 2.4, "corrugated_rust")
    # Furnace stack.
    fx, fz = -1.0, 7.4
    k.lathe([(4.3, G0), (4.3, 5.0), (3.5, 6.4), (3.9, 9.6), (3.1, 18.2), (2.5, 20.4), (2.5, 22.2), (1.7, 23.6), (1.2, 26.0)], n, ["brick_dark", "rust", "rust", "rust", "rust", "rust", "rust", "rust"], fx, fz)
    if k.lod < 3:
        k.lathe([(4.35, 7.0), (4.75, 7.0), (4.75, 7.9), (4.35, 7.9)], n, "rust", fx, fz)
        for y in (12.0, 18.4, 22.3):
            r = 5.0
            k.lathe([(3.0, y), (r, y), (r, y + 0.12), (3.0, y + 0.12)], n, "galvanised", fx, fz)
            if k.lod < 2:
                a = np.linspace(0, 2 * np.pi, 13)
                rails(k, [(fx + (r - 0.1) * np.sin(q), y + 0.12, fz + (r - 0.1) * np.cos(q)) for q in a], 1.1, "rust", 2.4)
        for q in np.arange(8) / 8 * 2 * np.pi if k.lod < 2 else ():
            x, z = fx + 4.7 * np.sin(q), fz + 4.7 * np.cos(q)
            k.beam((x, G0, z), (x, 22.0, z), 0.34, 0.34, "rust", up=np.array([0, 0, 1.0]), caps=False)
            if k.lod == 0:
                x2, z2 = fx + 3.7 * np.sin(q), fz + 3.7 * np.cos(q)
                k.tube([(fx + 4.55 * np.sin(q), 7.0, fz + 4.55 * np.cos(q)), (fx + 4.3 * np.sin(q), 6.3, fz + 4.3 * np.cos(q)), (x2, 5.9, z2)], 0.16, 6, "rust")
    # Top gear and downcomer.
    k.box(fx - 2.0, fx + 2.0, 25.9, 26.2, fz - 2.0, fz + 2.0, "galvanised")
    k.box(fx - 1.6, fx + 1.6, 26.2, 29.0, fz - 1.4, fz + 1.4, "corrugated_rust", skip="b")
    k.lathe([(0.5, 29.0), (0.5, 31.0), (0.7, 31.0), (0.7, 31.3), (0.0, 31.3)], 8, "rust", fx, fz)
    pipe(k, [(fx + 1.4, 24.6, fz), (fx + 3.4, 26.4, fz), (fx + 5.4, 25.6, fz), (fx + 9.0, 13.5, fz - 3.0), (fx + 9.4, 9.5, fz - 3.6)], 0.75)
    # Hot stoves in a row.
    for i in range(3):
        sx, sz = 8.6, -10.6 + i * 6.4
        k.lathe([(2.5, G0), (2.5, 15.6), (2.1, 16.9), (1.2, 17.7), (0.0, 18.0)], n, "rust", sx, sz)
        if k.lod < 2:
            for y in (4.0, 8.0, 12.0):
                k.lathe([(2.5, y), (2.6, y + 0.06), (2.6, y + 0.2), (2.5, y + 0.26)], n, "rust", sx, sz)
            k.lathe([(2.5, 15.2), (3.2, 15.2), (3.2, 15.3), (2.5, 15.3)], n, "galvanised", sx, sz)
    pipe(k, [(8.6, 3.2, -13.2), (8.6, 3.2, -13.9), (5.8, 3.2, -13.9), (5.8, 3.2, 5.0), (fx + 4.5, 7.4, fz)], 0.6)
    if k.lod < 2:
        rails(k, [(5.6, 15.3, -13.2), (5.6, 15.3, 4.8)], 1.1)
        k.box(5.4, 6.2, 15.18, 15.3, -13.4, 5.0, "galvanised")
        ladder(k, 11.1, -4.2, 0.2, 16.2, (1, 0))
    # Skip bridge from the stock house.
    a, b = np.array([fx, 0.6, 15.0]), np.array([fx, 26.6, fz + 1.8])
    lattice(k, a, b, 1.8, 1.4, 14, "rust", 0.16)
    k.box(fx - 1.9, fx + 1.9, G0, 3.6, 12.4, 15.0, "WALL", skip="b")


def brick_block(k, name, floors, e, r, bays_x, bays_z, y0=1.1, h=1.7, w=1.25, F=(), B=(), hip=0.0, st=None, axis="z", over=0.3):
    """Many-windowed brick block, as used for mills and warehouses."""
    x0, x1, z0, z1 = size(name)
    st = st or dict(style="iron_small", room=2, head="arch", depth=0.14)
    fh = (e - 0.4) / floors
    keep = lambda items, extra: list(extra) + [i for i in items if not any(abs(i[1] - q[1]) < (i[3] + q[3]) / 2 + 0.25 and i[2] < q[2] + q[4] + 0.2 and i[2] + i[4] > q[2] for q in extra)]
    across = [i for f in range(floors) for i in rowwin(bays_x, x0 + 0.4, x1 - 0.4, y0 + f * fh, w, h, **st)]
    along = [i for f in range(floors) for i in rowwin(bays_z, z0 + 0.4, z1 - 0.4, y0 + f * fh, w, h, **st)]
    top = shell(k, x0, x1, z0, z1, e, r, keep(across, F), keep(across, B), along, along, axis=axis, hip=hip, over=over, verge=0.05, plinth=0.6, pipes=((1, -1), (-1, 1), (1, 1), (-1, -1)))
    if k.lod < 2:
        for a, b in (((x1, z0), (x0, z0)), ((x0, z1), (x1, z1)), ((x0, z0), (x0, z1)), ((x1, z1), (x1, z0))):
            with k.on_wall(a, b, 0.0) as L:
                for f in range(1, floors):
                    k.box(0, L, f * fh + 0.15, f * fh + 0.32, 0, 0.05, "WALL2", skip="klr")
    return top, fh


def warehouse_a(k):
    x0, x1, z0, z1 = size("warehouse_a")
    F = [GATE(-4.0, 3.6, 3.7), GATE(4.0, 3.6, 3.7), GATE(0.0, 1.8, 2.3, step=False), ]
    F[2] = ("door", 0.0, 4.6, 1.9, 2.3, "works", dict(depth=0.12, step=False, code="TRIM"))
    top, _ = brick_block(k, "warehouse_a", 2, 6.6, 3.0, 5, 9, 1.3, 1.6, 1.4, F, [GATE(0, 4.0, 3.8)])
    hoist(k, 0.0, 7.6, z0)


def hoist(k, x, y, z):
    if k.lod < 2:
        k.beam((x, y, z + 0.4), (x, y, z - 1.5), 0.18, 0.26, "rust")
        k.box(x - 0.9, x + 0.9, y + 0.3, y + 0.4, z - 1.6, z + 0.1, "corrugated_rust")
        if k.lod == 0:
            k.tube([(x, y, z - 1.2), (x, y - 2.0, z - 1.2)], 0.018, 4, "RUBBER")
            k.lathe([(0.0, y - 2.35), (0.12, y - 2.2), (0.0, y - 2.0)], 6, "rust", x, z - 1.2)


def warehouse_b(k):
    """Steel shed on a brick base."""
    x0, x1, z0, z1 = size("warehouse_b")
    e, r = 7.4, 3.6
    F = [GATE(5.0, 5.0, 5.2), GATE(-5.0, 5.0, 5.2), dor(0.0, 1.0, 2.1, "plank")]
    for w, items, top in (("F", F, (e, e + r)), ("B", [GATE(0, 5.0, 5.2)], (e, e + r)), ("L", rowwin(6, z0 + 1, z1 - 1, 4.6, 4.6, 1.5, "iron", room=2, head=None, sill=None), e), ("R", rowwin(6, z0 + 1, z1 - 1, 4.6, 4.6, 1.5, "iron", room=2, head=None, sill=None), e)):
        side(k, w, x0, x1, z0, z1, top, items, "corrugated", plinth=1.6, plinth_code="WALL")
    slopes(k, x0, x1, z0, z1, e, r, 0.35, 0.3, 0.12, "corrugated", "galvanised", gut=True)
    if k.lod < 3:
        for z in np.linspace(z0 + 5, z1 - 5, 5):
            k.lathe([(0.45, e + r - 0.1), (0.45, e + r + 0.4), (0.75, e + r + 0.4), (0.75, e + r + 0.95), (0.2, e + r + 1.1)], 10 if k.lod == 0 else 6, "galvanised", 0, z)
    if k.lod < 2:
        for z in (-12, -4, 4, 12):
            for s in (-1, 1):
                a = [(s * 3.0, e + r * 0.75 + 0.11, z + 1.5), (s * 9.0, e + r * 0.25 + 0.11, z + 1.5), (s * 9.0, e + r * 0.25 + 0.11, z), (s * 3.0, e + r * 0.75 + 0.11, z)]
                k.face(a if s > 0 else a[::-1], "corrugated", tint=(1.35, 1.35, 1.25))
        with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
            for x in (4.4, 9.6, 14.4, 19.6):
                lantern(k, x, 5.6, 0.0, 1.4)


def mill_a(k):
    """Four-storey mill with a hoist tower."""
    x0, x1, z0, z1 = size("mill_a")
    F = [("door", -3.0, 0.0, 2.6, 2.8, "works", dict(depth=0.15, step=False, code="TRIM"))] + [("door", 3.2, y, 1.6, 2.2, "works", dict(depth=0.12, step=False, code="TRIM")) for y in (0.0, 3.9, 7.1, 10.2)]
    top, fh = brick_block(k, "mill_a", 4, 13.1, 3.1, 5, 10, 1.0, 1.75, 1.25, F, [dor(3, 1.2, 2.2, "plank")])
    hoist(k, 3.2, 13.0, z0)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        if k.lod < 2:
            for y in (3.8, 7.0, 10.1):
                k.box(x1 - 3.2 - 1.1, x1 - 3.2 + 1.1, y - 0.12, y, 0, 0.7, "planks", skip="k")
    # Stair tower at the back corner.
    tx0, tx1, tz0, tz1 = x1 - 3.6, x1 + 0.6, z1 - 5.0, z1 + 0.6
    for w in "FBLR":
        items = [win((tx0 + tx1) / 2 if w in "FB" else (tz0 + tz1) / 2, y, 1.0, 1.7, style="iron_small", room=2, head="arch") for y in (2.4, 5.8, 9.0, 12.4)] if w in "BR" else []
        side(k, w, tx0, tx1, tz0, tz1, 16.0, items, "WALL", plinth=0.6)
    k.lathe([(3.3, 15.95), (0.0, 18.6)], 4, "ROOF", (tx0 + tx1) / 2, (tz0 + tz1) / 2, smooth=False, arc=(0.125, 1.125)) if False else flat_roof(k, tx0, tx1, tz0, tz1, 15.6, 0.7)


def works_office(k):
    x0, x1, z0, z1 = size("works_office")
    e = 8.6
    st = dict(surround="ashlar", depth=0.15)
    fl = lambda y, h, n=9: [w for i, w in enumerate(rowwin(n, x0 + 0.3, x1 - 0.3, y, 1.25, h, "sash", **st)) if not (y < 2 and i == n // 2)]
    F = [dor(0, 1.5, 2.4, "six", fan=0.7, twin=True, depth=0.3, surround="ashlar")] + fl(0.95, 1.8) + fl(5.0, 1.75)
    B = rowwin(9, x0, x1, 5.0, 1.2, 1.6) + [w for w in rowwin(9, x0, x1, 1.0, 1.2, 1.6) if abs(w[1] - 6.2) > 1.0] + [dor(6.2, 1.0, 2.1, "plank")]
    S = rowwin(3, z0, z1, 5.0, 1.2, 1.6) + rowwin(3, z0, z1, 1.0, 1.2, 1.6)
    top = shell(k, x0, x1, z0, z1, e, 2.8, F, B, S, S, hip=1.0, over=0.45, plinth=0.6, detail=lambda L: dentils(k, L, e - 0.24))
    # Central gable with a clock.
    from shops import clock_face
    with k.on_wall((3.2, z0 - 0.25), (-3.2, z0 - 0.25), 0.0) as L:
        panel(k, L, 7.7, [(0, 8.9), (L / 2, 11.4), (L, 8.9)], [], "WALL")
        with k.at(L / 2, 0, 0):
            clock_face(k, 0.75, 9.35)
        k.box(-0.1, L + 0.1, 7.55, 7.75, -0.3, 0.12, "ashlar")
    for s in (-1, 1):
        q = [(s * 3.4, 8.75, z0 - 0.45), (s * 3.4, 8.75, z0 + 2.4), (0, 11.55, z0 + 2.4), (0, 11.55, z0 - 0.45)]
        slab(k, q if s < 0 else q[::-1], 0.12, "ROOF", edge="ashlar", edges=(0, 3))
        k.face([(s * 3.2, 7.7, z0 - 0.25), (s * 3.2, 7.7, z0 + 1.5), (s * 3.2, 8.9, z0 + 1.5), (s * 3.2, 8.9, z0 - 0.25)][::1 if s < 0 else -1], "WALL")
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L / 2, 4.05, 4.2, 41, 0.05, 0.8)
        lantern(k, L / 2 - 1.3, 2.3, 0, 1.3)
        lantern(k, L / 2 + 1.3, 2.3, 0, 1.3)
    for x in (-10, -3.5, 3.5, 10):
        chimney(k, x, 1.2, e, top + 1.0, 1.1, 0.7, 3)


def gatehouse(k):
    x0, x1, z0, z1 = size("gatehouse")
    F = [dor(0.0, 0.95, 2.05, "glazed"), win(-1.7, 0.95, 1.3, 1.3, "plate"), win(1.7, 0.95, 1.3, 1.3, "plate")]
    S = [win(0, 0.95, 1.8, 1.3, "triple")]
    shell(k, x0, x1, z0, z1, 2.7, 1.1, F, [win(0, 1.2, 1.0, 1.0, "casement")], S, S, hip=1.0, over=0.45)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        lantern(k, L / 2 + 0.85, 2.05, 0)


def boiler_house(k):
    x0, x1, z0, z1 = size("boiler_house")
    F = [GATE(3.0, 3.8, 4.4)] + [win(x, 1.6, 2.2, 5.6, **IRON) for x in (-4.6, -1.4)]
    W = rowwin(4, z0 + 0.4, z1 - 0.4, 1.6, 2.6, 5.6, **IRON)
    top = shell(k, x0, x1, z0, z1, 9.4, 3.2, F, rowwin(4, x0 + 0.4, x1 - 0.4, 1.6, 2.0, 5.6, **IRON), W, W, axis="z", hip=0.0, over=0.3, verge=0.05, plinth=0.6)
    piers(k, x0, x1, z0, z1, 9.4, 3, 4)
    if k.lod < 3:
        k.box(-1.4, 1.4, top - 0.6, top + 1.2, -6, 6, "corrugated_rust", skip="b")
        k.box(-1.8, 1.8, top + 1.2, top + 1.35, -6.4, 6.4, "corrugated_rust")
        for x, z in ((-4.4, 5.5), (-4.4, -3.0)):
            k.lathe([(0.55, 9.8), (0.55, 16.5), (0.72, 16.5), (0.72, 16.8)], 12 if k.lod == 0 else 7, "rust", x, z)
    pipe(k, [(x1 + 0.1, 6.6, 6.0), (x1 + 0.9, 6.6, 6.0), (x1 + 0.9, 6.6, z1 + 0.8), (0, 6.6, z1 + 0.8), (0, 6.6, z1)], 0.4)


def stack_(k, r0, r1, h, base, code="brick_red"):
    """Tapering brick chimney on a square plinth, corbelled at the head."""
    n = {0: 28, 1: 16, 2: 10}.get(k.lod, 8)
    k.box(-base, base, G0, 3.4, -base, base, code, skip="bt")
    k.box(-base - 0.15, base + 0.15, 3.4, 3.9, -base - 0.15, base + 0.15, "ashlar", skip="")
    m = 6
    prof = [(r0 + (r1 - r0) * (i / m) ** 0.9, 3.9 + (h - 6.2) * i / m) for i in range(m + 1)]
    k.lathe(prof + [(r1 * 1.10, h - 1.9), (r1 * 1.24, h - 1.3), (r1 * 1.24, h - 0.5), (r1 * 1.08, h - 0.2), (r1 * 1.08, h)], n, [code] * m + ["brick_dark", "ashlar", "brick_dark", "brick_dark", "brick_dark"])
    k.lathe([(r1 * 1.08, h), (r1 * 0.72, h), (r1 * 0.72, h - 2.5)], n, ["brick_dark", "SOOT"])
    k.face([(r1 * 0.72 * np.sin(q), h - 2.4, r1 * 0.72 * np.cos(q)) for q in np.arange(8) / 8 * 2 * np.pi], "SOOT")
    if k.lod < 2:
        for i in range(1, 9):
            f = i / 9
            r = r0 + (r1 - r0) * f ** 0.9
            y = 3.9 + (h - 6.2) * f
            k.lathe([(r + 0.0, y - 0.1), (r + 0.05, y - 0.1), (r + 0.05, y + 0.1), (r, y + 0.1)], n, "rust")
        ladder(k, 0, -(r0 + 0.02), 3.9, 7.0, (0, -1), cage=False)
        with k.on_wall((base, -base), (-base, -base), 0.0) as L:
            k.rect(L / 2 - 0.5, L / 2 + 0.5, 0.0, 1.7, 0.02, "rust")
    if k.lod == 0:
        # Climbing irons.
        for i in range(int((h - 6) / 0.9)):
            y = 4.4 + i * 0.9
            r = r0 + (r1 - r0) * ((y - 3.9) / (h - 6.2)) ** 0.9 if y - 3.9 < h - 6.2 else r1
            k.box(-0.18, 0.18, y, y + 0.03, -r - 0.14, -r + 0.02, "rust", skip="f")
    k.lathe([(0.12, h - 0.1), (0.12, h + 0.35), (0.0, h + 0.42)], 6, "REDLAMP", r1 * 0.95, 0, par=1.0)


def chimney_a(k):
    stack_(k, 2.9, 1.75, 62.0, 3.6)


def chimney_b(k):
    stack_(k, 2.0, 1.25, 41.0, 2.5, "brick_buff")


def tank(k, r, h, roof, code, stairs=True, bands=3):
    n = {0: 40, 1: 22, 2: 12}.get(k.lod, 10)
    k.lathe([(r + 0.25, G0), (r + 0.25, 0.25), (r, 0.25), (r, h), (r + 0.12, h), (r + 0.12, h + 0.12), (r * 0.5, h + roof * 0.75), (0.0, h + roof)], n, ["concrete", "concrete", code, code, code, "galvanised", "galvanised"])
    if k.lod < 2:
        for i in range(1, bands + 1):
            y = h * i / (bands + 1)
            k.lathe([(r, y - 0.05), (r + 0.05, y), (r, y + 0.05)], n, code)
        a = np.linspace(0, 2 * np.pi, 25)
        rails(k, [((r + 0.05) * np.sin(q), h + 0.12, (r + 0.05) * np.cos(q)) for q in a], 1.0, "rust", 3.0)
        if stairs:
            turn = 4.2 / r * 1.6
            m = int(h / (0.24 if k.lod == 0 else 0.7))
            old = None
            for i in range(m + 1):
                q = np.pi + turn * i / m
                d = np.array([np.sin(q), 0, np.cos(q)])
                y = 0.2 + (h - 0.1) * i / m
                p0, p1 = d * r + UP * y, d * (r + 0.85) + UP * y
                if old is not None:
                    k.face([old[0], old[1], p1, p0][::-1] if False else [p0, old[0], old[1], p1], "galvanised")
                    k.face([p1, old[1], old[0], p0], "galvanised")
                    k.beam(old[1] + UP * 1.0, p1 + UP * 1.0, 0.04, 0.04, "rust", caps=False)
                    if k.lod == 0 and i % 5 == 0:
                        k.beam(p1, p1 + UP, 0.03, 0.03, "rust", up=d, caps=False)
                old = (p0, p1)
        pipe(k, [(r - 0.1, 0.9, 0.0), (r + 1.0, 0.9, 0.0), (r + 1.0, G0, 0.0)], 0.22)


def tank_a(k):
    tank(k, 8.7, 10.2, 1.2, "PAINT")


def tank_b(k):
    tank(k, 4.3, 13.2, 1.4, "PAINT", True, 5)


def gasholder(k):
    """Telescopic gas holder in its guide frame."""
    n = {0: 40, 1: 24, 2: 14}.get(k.lod, 12)
    r, h = 14.6, 12.5
    k.lathe([(16.2, G0), (16.2, 1.6), (15.4, 1.6)], n, "brick_dark")
    k.lathe([(15.4, 1.6), (15.4, 6.6), (15.1, 6.6), (r, 6.6), (r, h), (r * 0.75, h + 1.0), (r * 0.4, h + 1.65), (0.0, h + 1.9)], n, "rust")
    m = 14
    for i in range(m):
        q0, q1 = i / m * 2 * np.pi, (i + 1) / m * 2 * np.pi
        p, q = np.array([16.6 * np.sin(q0), 0, 16.6 * np.cos(q0)]), np.array([16.6 * np.sin(q1), 0, 16.6 * np.cos(q1)])
        k.beam(p - UP * 0.5, p + UP * 20.5, 0.42, 0.42, "TRIM", up=p, caps=False)
        if k.lod < 3:
            for y in (7.6, 14.0, 20.4):
                k.beam(p + UP * y, q + UP * y, 0.22, 0.42, "TRIM", caps=False)
        if k.lod < 2:
            k.lathe([(0.32, 20.5), (0.4, 20.9), (0.0, 21.4)], 6, "TRIM", p[0], p[2])
            for a, b in ((0.6, 7.6), (7.6, 14.0), (14.0, 20.4)):
                k.beam(p + UP * a, q + UP * b, 0.05, 0.05, "TRIM", caps=False)
                k.beam(q + UP * a, p + UP * b, 0.05, 0.05, "TRIM", caps=False)
    if k.lod < 2:
        for y in (3.2, 4.9, 8.2, 10.2):
            rr = 15.4 if y < 6 else r
            k.lathe([(rr, y - 0.06), (rr + 0.06, y), (rr, y + 0.06)], n, "rust")


def water_tower(k):
    n = {0: 28, 1: 16, 2: 10}.get(k.lod, 8)
    legs = [(sx, sz) for sx in (-1, 1) for sz in (-1, 1)]
    at = lambda s, y: np.array([s[0] * (4.0 - 1.0 * y / 18.0), y, s[1] * (4.0 - 1.0 * y / 18.0)])
    lv = (0.0, 6.0, 12.0, 18.0)
    for s in legs:
        k.beam(at(s, -0.5), at(s, 18.2), 0.32, 0.32, "rust", up=np.array([0, 0, 1.0]), caps=False)
        if k.lod < 2:
            p = at(s, 0)
            k.box(p[0] - 0.6, p[0] + 0.6, -0.6, 0.35, p[2] - 0.6, p[2] + 0.6, "concrete", skip="b")
    for a, b in zip(lv[:-1], lv[1:]):
        for p, q in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            k.beam(at(p, b), at(q, b), 0.18, 0.2, "rust", caps=False)
            if k.lod < 3:
                k.beam(at(p, a), at(q, b), 0.07, 0.07, "rust", caps=False)
                k.beam(at(q, a), at(p, b), 0.07, 0.07, "rust", caps=False)
    k.lathe([(0.0, 17.2), (1.4, 17.5), (2.9, 18.5), (3.8, 20.0), (3.8, 25.0), (4.1, 25.0), (4.1, 25.15), (0.0, 27.2)], n, ["PAINT"] * 5 + ["galvanised"] * 2)
    k.tube([(0, -0.3, 0), (0, 17.4, 0)], 0.34, 8 if k.lod < 2 else 5, "PAINT")
    k.lathe([(3.8, 19.9), (4.7, 19.9), (4.7, 20.02), (3.8, 20.02)], n, "galvanised")
    if k.lod < 2:
        a = np.linspace(0, 2 * np.pi, 17)
        rails(k, [(4.6 * np.sin(q), 20.02, 4.6 * np.cos(q)) for q in a], 1.05, "rust", 1.9)
        ladder(k, 3.55, 3.2, 0.3, 20.8, (1, 0))
    k.lathe([(0.1, 27.1), (0.1, 27.6), (0.0, 27.7)], 6, "REDLAMP", par=1.0)


def pipe_rack(k):
    for z in (-11, 0, 11):
        for x in (-1.3, 1.3):
            k.beam((x, G0, z), (x, 7.0, z), 0.24, 0.24, "rust", up=np.array([0, 0, 1.0]), caps=False)
        for y in (4.4, 6.6):
            k.beam((-1.6, y, z), (1.6, y, z), 0.2, 0.26, "rust")
        if k.lod < 2:
            k.beam((-1.3, 0.3, z), (1.3, 4.3, z), 0.08, 0.08, "rust", caps=False)
    for x, y, r, c in ((-1.05, 4.95, 0.36, "rust"), (-0.2, 4.8, 0.24, "PAINT"), (0.45, 4.78, 0.2, "galvanised"), (1.1, 4.85, 0.28, "rust"), (-0.8, 7.05, 0.42, "galvanised"), (0.3, 6.95, 0.26, "rust"), (1.0, 6.9, 0.18, "PAINT")):
        pipe(k, [(x, y, -12.2), (x, y, 12.2)], r, c)
    if k.lod < 2:
        for x in (-1.5, 1.5):
            k.beam((x, 6.2, -12), (x, 6.2, 12), 0.1, 0.2, "rust", caps=False)
        pipe(k, [(1.1, 4.85, 4.0), (1.9, 4.85, 4.0), (1.9, G0, 4.0)], 0.16)


def conveyor(k):
    """Covered belt rising towards +z."""
    a, b = np.array([0, 1.6, -16.5]), np.array([0, 13.4, 16.8])
    d = unit(b - a)
    L = np.linalg.norm(b - a)
    w, h = 1.2, 2.2
    pitch = -np.arcsin(d[1])
    with k.at(a[0], a[1], a[2], 0.0, pitch):
        k.box(-w, w, 0, h, 0, L, "corrugated_rust", skip="t", turn=False)
        k.face([(-w - 0.15, h, L), (0, h + 0.55, L), (0, h + 0.55, 0), (-w - 0.15, h, 0)], "corrugated_rust")
        k.face([(0, h + 0.55, L), (w + 0.15, h, L), (w + 0.15, h, 0), (0, h + 0.55, 0)], "corrugated_rust")
        k.face([(-w, h, L), (w, h, L), (0, h + 0.55, L)], "corrugated_rust")
        k.face([(w, h, 0), (-w, h, 0), (0, h + 0.55, 0)], "corrugated_rust")
        if k.lod < 2:
            for i in range(6):
                z = 3 + i * (L - 6) / 5
                for s in (-1, 1):
                    f = [(s * (w + 0.01), 1.0, z - 0.6), (s * (w + 0.01), 1.0, z + 0.6), (s * (w + 0.01), 1.7, z + 0.6), (s * (w + 0.01), 1.7, z - 0.6)]
                    k.face(f if s < 0 else f[::-1], "GLASS", uv=[(0, 0.7), (1.2, 0.7), (1.2, 0), (0, 0)], tint=(0.2, 0.12, bars(3, 1)), par=2)
        lattice(k, (0, -0.45, 0), (0, -0.45, L), 2.2, 0.8, 16, "rust", 0.12) if k.lod < 2 else None
    for f in (0.36, 0.7, 0.97):
        p = a + (b - a) * f
        for x in (-1.1, 1.1):
            k.beam((x * 1.5, G0, p[2]), (x, p[1] - 0.6, p[2]), 0.26, 0.26, "rust", up=np.array([0, 0, 1.0]), caps=False)
        if k.lod < 2:
            m = p[1] / 2
            k.beam((-1.35, m, p[2]), (1.35, m, p[2]), 0.12, 0.12, "rust", caps=False)
            k.beam((-1.6, 0.2, p[2]), (1.3, m, p[2]), 0.08, 0.08, "rust", caps=False)
    k.box(-1.8, 1.8, G0, 3.2, -17.0, -14.8, "corrugated_rust", skip="b")


def gantry_crane(k):
    """Travelling crane over the stock yard."""
    H = 12.4
    for x in (-12.6, 12.6):
        for s in (-1, 1):
            k.beam((x, 0.5, s * 3.8), (x, H, s * 1.2), 0.42, 0.42, "PAINT", up=np.array([1.0, 0, 0]), caps=False)
        k.box(x - 0.35, x + 0.35, 0.15, 0.75, -4.3, 4.3, "PAINT")
        if k.lod < 3:
            k.beam((x, 5.6, -2.7), (x, 5.6, 2.7), 0.22, 0.26, "PAINT", caps=False)
            k.beam((x, 0.7, -3.8), (x, 5.6, 2.6), 0.12, 0.12, "PAINT", caps=False)
        if k.lod < 2:
            for z in (-3.6, 3.6):
                k.box(x - 0.42, x + 0.42, 0.0, 0.5, z - 0.5, z + 0.5, "rust")
            k.box(x - 0.09, x + 0.09, -0.15, 0.14, -6.5, 6.5, "rust")
        else:
            k.box(x - 0.09, x + 0.09, -0.15, 0.14, -6.5, 6.5, "rust")
    for z in (-1.25, 1.25):
        lattice(k, (-13.4, H + 0.9, z), (13.4, H + 0.9, z), 0.7, 1.6, 18, "PAINT", 0.15)
    if k.lod < 3:
        x = 4.2
        k.box(x - 1.2, x + 1.2, H + 1.75, H + 3.0, -1.5, 1.5, "PAINT")
        k.box(-1.0 - 11.0, -11.0 + 1.0, H - 1.6, H + 0.1, 1.7, 3.2, "PAINT")
        with k.on_wall((-12.0, 3.21), (-10.0, 3.21), 0.0):
            glass(k, 0.15, 1.85, H - 1.05, H - 0.2, 0.01, bars(2, 1), 2)
        k.tube([(x, H + 1.8, 0.3), (x, 5.2, 0.05)], 0.03, 4, "RUBBER")
        k.tube([(x, H + 1.8, -0.3), (x, 5.2, -0.05)], 0.03, 4, "RUBBER")
        k.box(x - 0.3, x + 0.3, 4.4, 5.2, -0.16, 0.16, "rust")
        k.lathe([(1.0, 3.7), (1.0, 4.1), (0.2, 4.3)], 12 if k.lod == 0 else 7, "rust", x, 0)
        if k.lod < 2:
            rails(k, [(-13.2, H + 1.75, -1.7), (13.2, H + 1.75, -1.7)], 1.0)
            ladder(k, -12.6, 4.0, 0.8, H + 1.0, (0, 1), cage=False)


def crusher(k):
    """Quarry crushing house: sheeted tower over a concrete base."""
    x0, x1, z0, z1 = size("crusher")
    side(k, "F", x0, x1, z0, z1, 5.0, [GATE(4.0, 3.6, 4.0)], "concrete", plinth=0)
    for w in "BLR":
        side(k, w, x0, x1, z0, z1, 5.0, [], "concrete", plinth=0)
    a, b, c, d = x0 + 0.6, x1 - 2.0, z0 + 1.2, z1 - 0.6
    for w in "FBLR":
        n = 3
        items = rowwin(n, a if w in "FB" else c, b if w in "FB" else d, 8.6, 1.8, 1.3, "iron_small", room=2, head=None, sill=None)
        top = [(0, 13.0), (b - a, 16.4)] if w == "B" else ([(0, 16.4), (b - a, 13.0)] if w == "F" else (13.0 if w == "L" else 16.4))
        top = [(0, 16.4), (b - a, 13.0)] if w == "F" else top
        side(k, w, a, b, c, d, top, items, "corrugated_rust", y0=5.0, plinth=0)
    slab(k, [(a - 0.3, 12.95, c - 0.3), (a - 0.3, 12.95, d + 0.3), (b + 0.3, 16.5, d + 0.3), (b + 0.3, 16.5, c - 0.3)], 0.12, "corrugated_rust", edge="rust")
    k.face([(x0, 5.0, z1), (x1, 5.0, z1), (x1, 5.0, z0), (x0, 5.0, z0)], "concrete")
    rails(k, [(x1 - 0.1, 5.0, z1 - 0.1), (x1 - 0.1, 5.0, z0 + 0.1), (x0 + 0.1, 5.0, z0 + 0.1)], 1.05)
    if k.lod < 3:
        for x in (-3.5, 0.5):
            k.lathe([(0.5, 5.4), (1.5, 7.0), (1.5, 8.2)], 4, "rust", x, z0 + 0.2, smooth=False, arc=(0.125, 1.125))
        ladder(k, x1 - 0.8, z0, 0.2, 6.0, (0, -1), cage=False)
        k.lathe([(0.4, 13), (0.4, 17.0), (0.0, 17.2)], 8, "galvanised", -2, 3)


def hopper(k):
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box(sx * 3.2 - 0.35, sx * 3.2 + 0.35, G0, 5.6, sz * 3.2 - 0.35, sz * 3.2 + 0.35, "concrete", skip="b")
    k.box(-3.9, 3.9, 5.4, 6.0, -3.9, 3.9, "concrete")
    k.box(-3.7, 3.7, 6.0, 10.6, -3.7, 3.7, "rust", skip="bt")
    k.lathe([(0.75, 2.9), (3.7 * 1.38, 5.5)], 4, "rust", smooth=False, arc=(0.125, 1.125))
    if k.lod < 3:
        for i in range(5):
            x = -3.7 + i * 7.4 / 4
            for z in (-3.7, 3.7):
                k.box(x - 0.08, x + 0.08, 6.0, 10.6, z - 0.12, z + 0.12, "rust", skip="tb")
                k.box(z - 0.12, z + 0.12, 6.0, 10.6, x - 0.08, x + 0.08, "rust", skip="tb")
        slab(k, [(-4.0, 10.6, 4.0), (4.0, 10.6, 4.0), (4.0, 11.6, -4.0), (-4.0, 11.6, -4.0)], 0.1, "corrugated_rust", edge="rust")
        k.face([(3.7, 10.6, -3.7), (-3.7, 10.6, -3.7), (-3.7, 11.55, -3.7), (3.7, 11.55, -3.7)], "corrugated_rust")
        ladder(k, 3.7, 0, 0.2, 11.0, (1, 0))
        k.face([(-3.0, 0.02, 3.0), (3.0, 0.02, 3.0), (3.0, 0.02, -3.0), (-3.0, 0.02, -3.0)], "gravel")


def powerhouse(k):
    """Generator hall below the dam."""
    x0, x1, z0, z1 = size("powerhouse")
    e = 10.6
    tall = dict(style="iron", room=2, depth=0.3, head=None, sill="concrete")
    F = [GATE(-10.0 - 5.6, 3.4, 4.4), dor(12.0 + 4.6, 1.4, 2.3, "glazed", twin=True, fan=0.5)]
    xs = [i for i in np.linspace(-11.5, 13.0, 8)]
    F = [GATE(-15.6, 3.8, 4.6), dor(16.6, 1.4, 2.3, "glazed", twin=True, fan=0.5)] + [win(x, 1.6, 2.0, 6.8, **tall) for x in xs]
    side(k, "F", x0, x1, z0, z1, e, F, "concrete", plinth=0.8, plinth_code="ashlar")
    side(k, "B", x0, x1, z0, z1, e, rowwin(9, x0 + 1, x1 - 1, 1.6, 2.0, 6.8, **tall), "concrete", plinth=0.8, plinth_code="ashlar")
    side(k, "L", x0, x1, z0, z1, e, rowwin(3, z0 + 0.5, z1 - 0.5, 1.6, 2.0, 6.8, **tall), "concrete", plinth=0.8, plinth_code="ashlar")
    side(k, "R", x0, x1, z0, z1, e, rowwin(3, z0 + 0.5, z1 - 0.5, 1.6, 2.0, 6.8, **tall), "concrete", plinth=0.8, plinth_code="ashlar")
    flat_roof(k, x0, x1, z0, z1, e - 0.5, 0.9, 0.4, "concrete", "concrete")
    if k.lod < 3:
        for a, b, n in (((x1, z0), (x0, z0), 9), ((x0, z1), (x1, z1), 9), ((x0, z0), (x0, z1), 3), ((x1, z1), (x1, z0), 3)):
            with k.on_wall(a, b, 0.0) as L:
                for i in range(n + 1):
                    x = L * i / n
                    k.box(x - 0.35, x + 0.35, G0, e + 0.2, 0, 0.35, "concrete", skip="kb")
                k.box(-0.4, L + 0.4, 9.0, 9.4, 0, 0.45, "concrete", skip="k")
        k.box(-8, 8, e + 0.3, e + 2.4, -3, 3, "concrete", skip="b")
        k.box(-8.4, 8.4, e + 2.4, e + 2.6, -3.4, 3.4, "concrete")
        with k.on_wall((8, -3.0), (-8, -3.0), 0.0) as L:
            for i in range(6):
                glass(k, 0.8 + i * 2.5, 2.9 + i * 2.5, e + 0.8, e + 2.0, 0.01, bars(4, 2), 2)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        lantern(k, x1 - 16.6 - 1.2, 2.2, 0, 1.3)
        lantern(k, x1 + 15.6 + 2.5, 3.4, 0, 1.6)


def insulator(k, x, y, z, h=0.9, r=0.13):
    if k.lod >= 2:
        k.beam((x, y, z), (x, y + h, z), 0.1, 0.1, "brick_red", up=np.array([0, 0, 1.0]), tint=(0.4, 0.3, 0.25))
        return
    n = max(int(h / 0.16), 2)
    p = []
    for i in range(n):
        p += [(r * 0.5, y + h * i / n), (r, y + h * (i + 0.3) / n), (r * 0.5, y + h * (i + 0.6) / n)]
    k.lathe(p + [(0.0, y + h)], 8 if k.lod == 0 else 5, "tiles", x, z, tint=(0.55, 0.42, 0.36))


def transformer(k, x, z):
    k.box(x - 2.4, x + 2.4, G0, 0.25, z - 2.0, z + 2.0, "concrete", skip="b")
    k.box(x - 1.5, x + 1.5, 0.25, 3.0, z - 0.9, z + 0.9, "PAINT", skip="b")
    if k.lod < 3:
        for s in (-1, 1):
            m = 9 if k.lod == 0 else 3
            for i in range(m):
                q = x - 1.35 + 2.7 * i / (m - 1)
                g = 0.05 if k.lod == 0 else 0.35
                k.box(q - g, q + g, 0.5, 2.7, z + s * 0.9 if s > 0 else z - 1.55, z + 1.55 if s > 0 else z - 0.9, "PAINT", skip="b")
        k.tube([(x - 1.2, 3.75, z), (x + 1.2, 3.75, z)], 0.32, 10 if k.lod == 0 else 6, "PAINT", caps=True)
        k.box(x - 0.08, x + 0.08, 3.0, 3.5, z - 0.08, z + 0.08, "PAINT")
    for q in (-1.0, 0.0, 1.0):
        insulator(k, x + q, 3.0, z - 0.6, 1.5, 0.17)


def substation(k):
    """Switchyard: transformers, busbar gantries, control hut."""
    x0, x1, z0, z1 = size("substation")
    k.face([(x0, 0.03, z1), (x1, 0.03, z1), (x1, 0.03, z0), (x0, 0.03, z0)], "gravel", tint=(0.9, 0.9, 0.9))
    for x in (-7, 1):
        transformer(k, x, 2)
    for z in (-8.0, -3.0, 7.5):
        for x in (-12.0, -3.0, 6.0):
            lattice(k, (x, -0.3, z), (x, 7.6, z), 0.5, 0.5, 7, "galvanised", 0.09, up=(0, 0, 1))
        lattice(k, (-12.4, 7.6, z), (6.4, 7.6, z), 0.5, 0.5, 16, "galvanised", 0.09)
        for x in (-10.0, -7.5, -5.0, -1.0, 1.5, 4.0):
            insulator(k, x, 6.2, z, 1.15, 0.12)
    if k.lod < 3:
        for x in (-10.0, -7.5, -5.0, -1.0, 1.5, 4.0):
            k.tube([(x, 6.15, -8.0), (x, 5.95, -5.5), (x, 6.15, -3.0), (x, 5.7, 2.2), (x, 6.15, 7.5)], 0.025, 4, "galvanised")
        for x in (-9.5, -4.5, -1.5, 3.5):
            k.box(x - 0.5, x + 0.5, 0, 0.5, -6.2, -5.0, "concrete", skip="b")
            k.box(x - 0.4, x + 0.4, 0.5, 2.2, -6.0, -5.2, "galvanised", skip="b")
            for q in (-0.28, 0.28):
                insulator(k, x + q, 2.2, -5.6, 1.4, 0.13)
    a, b, c, d = 6.8, 13.2, 3.8, 8.2
    side(k, "F", a, b, c, d, 3.3, [dor(8.2, 1.0, 2.1, "plank"), win(11.2, 1.2, 1.6, 1.1, "barred")], "WALL")
    side(k, "B", a, b, c, d, 3.3, [win(10, 1.2, 1.6, 1.1, "barred")], "WALL")
    side(k, "L", a, b, c, d, 3.3, [], "WALL")
    side(k, "R", a, b, c, d, 3.3, [], "WALL")
    flat_roof(k, a, b, c, d, 3.1, 0.3, 0.2)
    with k.on_wall((b, c), (a, c), 0.0) as L:
        sign_flat(k, L - 2.6, 1.7, 1.0, 43, 0.03)
        lantern(k, L - 0.7, 2.2, 0)


def signal_box(k):
    x0, x1, z0, z1 = size("signal_box")
    side(k, "F", x0, x1, z0, z1, 3.0, [], "WALL", plinth=0.3)
    side(k, "B", x0, x1, z0, z1, 3.0, [dor(2.0, 0.85, 2.0, "plank"), win(-1.2, 1.0, 1.0, 1.0, "iron_small", room=2)], "WALL", plinth=0.3)
    side(k, "L", x0, x1, z0, z1, 3.0, [], "WALL", plinth=0.3)
    side(k, "R", x0, x1, z0, z1, 3.0, [], "WALL", plinth=0.3)
    st = dict(head=None, sill=None, depth=0.05)
    side(k, "F", x0, x1, z0, z1, 5.7, rowwin(4, x0 + 0.1, x1 - 0.1, 3.95, 1.4, 1.5, "cottage", **st), "clapboard", y0=3.0, plinth=0)
    side(k, "B", x0, x1, z0, z1, 5.7, rowwin(4, x0 + 0.1, x1 - 0.1, 3.95, 1.4, 1.5, "cottage", **st), "clapboard", y0=3.0, plinth=0)
    side(k, "L", x0, x1, z0, z1, (5.7, 7.2), rowwin(3, z0 + 0.1, z1 - 0.1, 3.95, 1.2, 1.5, "cottage", **st), "clapboard", y0=3.0, plinth=0)
    side(k, "R", x0, x1, z0, z1, (5.7, 7.2), [dor(-1.2, 0.85, 2.0, "glazed", y=3.2, step=False, head=None)], "clapboard", y0=3.0, plinth=0)
    gable_roof(k, x0, x1, z0, z1, 5.7, 1.5, 0.4, 0.35)
    if k.lod < 3:
        # Outside stair on the right.
        k.box(x1, x1 + 1.0, 3.08, 3.2, z0 + 0.2, z0 + 2.0, "planks")
        for i in range(12 if k.lod == 0 else 5):
            f = i / (12 if k.lod == 0 else 5)
            k.box(x1 + 0.05, x1 + 0.95, 3.1 * (1 - f) - 0.05, 3.1 * (1 - f), z0 + 2.0 + f * 3.2, z0 + 2.3 + f * 3.2, "planks")
        for x in (x1 + 0.05, x1 + 0.95):
            k.beam((x, 3.1, z0 + 2.0), (x, 0.0, z0 + 5.2), 0.06, 0.25, "planks", caps=False)
        rails(k, [(x1 + 0.95, 3.2, z0 + 0.25), (x1 + 0.95, 3.2, z0 + 2.0), (x1 + 0.95, 0.0, z0 + 5.2)], 1.0, "TRIM", 1.1)
    chimney(k, x0 + 0.5, 1.2, 6.0, 7.9, 0.5, 0.5, 1)


ALL = dict(hall_a=hall_a, hall_b=hall_b, furnace_house=furnace_house, warehouse_a=warehouse_a, warehouse_b=warehouse_b, mill_a=mill_a, works_office=works_office, gatehouse=gatehouse, boiler_house=boiler_house, chimney_a=chimney_a,
           chimney_b=chimney_b, tank_a=tank_a, tank_b=tank_b, gasholder=gasholder, water_tower=water_tower, pipe_rack=pipe_rack, conveyor=conveyor, gantry_crane=gantry_crane, crusher=crusher, hopper=hopper, powerhouse=powerhouse,
           substation=substation, signal_box=signal_box)
OPTIONS = dict(gatehouse=dict(errors=(0.045, 0.13)), signal_box=dict(errors=(0.045, 0.13)), substation=dict(errors=(0.06, 0.18)), pipe_rack=dict(errors=(0.06, 0.2)))
