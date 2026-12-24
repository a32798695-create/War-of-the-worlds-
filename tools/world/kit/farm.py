"""Barns, sheds, silos and open shelters. Footprints and doors follow catalogue.py."""
from homes import *
from shops import lantern, sign_flat, flat_roof, thick

DARK = (0.62, 0.60, 0.58)


def truss(k, x0, x1, y, rise, z, t=0.16, posts=0.0, code="timber"):
    """Roof truss across the building at depth z."""
    if k.lod >= 2:
        return
    c = (x0 + x1) / 2
    U = np.array([0, 0, 1.0])
    k.beam((x0, y, z), (x1, y, z), t, t * 1.2, code, caps=False)
    if k.lod == 0:
        k.beam((c, y, z), (c, y + rise - 0.1, z), t * 0.8, t * 0.8, code, up=U, caps=False)
        for s, x in ((-1, x0), (1, x1)):
            m = (x + c) / 2
            k.beam((c, y + 0.1, z), (m, y + rise * 0.5, z), t * 0.7, t * 0.8, code, up=U, caps=False)
            k.beam((x + (0.05 if s < 0 else -0.05), y - 1.1, z), (x + (1.0 if s < 0 else -1.0), y, z), t * 0.7, t * 0.8, code, up=U, caps=False)
    if posts:
        for x in (x0 + t, x1 - t):
            k.beam((x, posts, z), (x, y, z), t, t, code, up=U, caps=False)


def bale(k, x, y, z, w=0.95, h=0.42, d=0.46, yaw=0.0):
    with k.at(x, y, z, yaw):
        k.box(-w / 2, w / 2, 0, h, -d / 2, d / 2, "straw", skip="b", tint=tuple(k.rng.uniform(0.85, 1.05) * np.ones(3)))
        if k.lod == 0:
            for s in (-0.26, 0.26):
                k.box(s * w - 0.008, s * w + 0.008, 0, h + 0.004, -d / 2 - 0.004, d / 2 + 0.004, "RUBBER", skip="blr", tint=(3, 2.4, 1.6))


def stack(k, x0, x1, z0, z1, levels, step=0.5):
    """Haystack of small bales: a solid core at a distance."""
    if k.lod:
        for i in range(0, levels, 1 if k.lod == 1 else 3):
            g = step * i * 0.35
            hi = min(i + (1 if k.lod == 1 else 3), levels)
            k.box(x0, x1, i * 0.43, hi * 0.43, z0 + g, z1, "straw", skip="bk" if k.lod else "")
        return
    for i in range(levels):
        g = step * i * 0.35
        nx, nz = int((x1 - x0) / 1.0), int((z1 - z0 - g) / 0.5)
        for a in range(nx):
            for b in range(nz):
                front, side_, top = b == 0 or i * 0.35 * step > 0 and b < 1, a in (0, nx - 1), i == levels - 1
                if front or side_ or top:
                    if k.rng.random() < 0.985:
                        bale(k, x0 + (a + 0.5) * (x1 - x0) / nx, i * 0.43, z0 + g + (b + 0.5) * 0.5, yaw=k.rng.normal(0, 0.035))
        k.box(x0 + 0.3, x1 - 0.3, i * 0.43, i * 0.43 + 0.40, z0 + g + 0.35, z1, "straw", skip="b")


def slopes(k, x0, x1, z0, z1, e, r, over, verge, thick_=0.09, code="ROOF", board="timber", gut=False, under="planks"):
    """Ridge along z."""
    c, s = (x0 + x1) / 2, r / ((x1 - x0) / 2)
    ye, yr = e - over * s + 0.04, e + r + 0.04
    slab(k, [(x0 - over, ye, z0 - verge), (x0 - over, ye, z1 + verge), (c, yr, z1 + verge), (c, yr, z0 - verge)], thick_, code, under, board, edges=(0, 1, 3))
    slab(k, [(x1 + over, ye, z1 + verge), (x1 + over, ye, z0 - verge), (c, yr, z0 - verge), (c, yr, z1 + verge)], thick_, code, under, board, edges=(0, 1, 3))
    ridge_tiles(k, (c, yr, z0 - verge), (c, yr, z1 + verge), code, 0.13)
    if gut:
        gutter(k, (x0 - over - 0.05, ye - 0.03, z0), (x0 - over - 0.05, ye - 0.03, z1), 0.07, "galvanised")
        gutter(k, (x1 + over + 0.05, ye - 0.03, z1), (x1 + over + 0.05, ye - 0.03, z0), 0.07, "galvanised")
    return yr


def barn_a(k):
    """Great threshing barn, doors open; a shelter with hay and a loft."""
    x0, x1, z0, z1 = size("barn_a")
    e, r, t = 5.3, 4.8, 0.2
    L = x1 - x0
    gable = [(0, e), (L / 2, e + r), (L, e)]
    base = lambda a, b, holes=(): thick(k, a, b, G0, 0.7, holes, 0.35, "rubble", "rubble", "ashlar")
    base((x0, z0), (x0, z1))
    base((x1, z1), (x1, z0))
    base((x0, z1), (x1, z1))
    base((x1, z0), (x0, z0), [(L / 2 - 2.6, L / 2 + 2.6, G0, 1.0)])
    thick(k, (x1, z0), (x0, z0), 0.7, gable, [(L / 2 - 2.6, L / 2 + 2.6, 0.0, 4.7), (L / 2 - 0.6, L / 2 + 0.6, 6.6, 7.8)], t, "planks", "planks")
    thick(k, (x0, z1), (x1, z1), 0.7, gable, [(L / 2 - 0.5, L / 2 + 0.5, 6.4, 7.6)], t, "planks", "planks")
    for a, b in (((x0, z0), (x0, z1)), ((x1, z1), (x1, z0))):
        D = z1 - z0
        thick(k, a, b, 0.7, e, [(D * f - 0.12, D * f + 0.12, 2.2, 3.4) for f in (0.2, 0.4, 0.6, 0.8)], t, "planks", "planks")
    slopes(k, x0, x1, z0, z1, e, r, 0.45, 0.35, gut=True)
    k.face([(x0, 0.0, z1), (x1, 0.0, z1), (x1, 0.0, z0), (x0, 0.0, z0)], "straw", tint=(0.78, 0.68, 0.56))
    for z in np.linspace(z0 + 0.3, z1 - 0.3, 6):
        truss(k, x0 + 0.2, x1 - 0.2, e, r, z, 0.2, 0.0)
    # Doors standing open against the front.
    for s in (-1, 1):
        with k.on_wall((s * 2.7 + (2.55 if s > 0 else 0), z0 - 0.10), (s * 2.7 - (0 if s > 0 else 2.55), z0 - 0.10), 0.0) as W:
            leaf(k, 0, 0.05, W, 4.55, 0.0, "works", "planks", (0.85, 0.8, 0.75))
    # Loft at the back with bales, some loose below.
    if k.lod < 3:
        k.box(x0 + t, x1 - t, 2.7, 2.85, 3.5, z1 - t, "planks", skip="lrf" if k.lod else "lr")
        for x in (-3.0, 0.0, 3.0):
            k.beam((x, 0, 3.6), (x, 2.7, 3.6), 0.2, 0.2, "timber", up=np.array([0, 0, 1.0]), caps=False)
        with k.at(0, 2.85, 0):
            stack(k, x0 + 0.5, x1 - 0.5, 5.6, z1 - 0.3, 5)
        with k.at(0, 0, 0):
            stack(k, x0 + 0.4, x0 + 3.6, 6.0, z1 - 0.3, 4)
        if k.lod == 0:
            for x, z, a in ((2.4, 5.0, 0.4), (3.3, 4.6, 1.2), (-1.8, 5.2, -0.3), (4.6, -3.0, 0.1), (4.6, -2.5, 0.05)):
                bale(k, x, 0, z, yaw=a)
            for i in range(7):
                k.beam((-0.3 + 0.0, 0.2 + i * 0.42, 3.3 - i * 0.03), (0.3, 0.2 + i * 0.42, 3.3 - i * 0.03), 0.04, 0.04, "timber")
            for x in (-0.33, 0.33):
                k.beam((x, 0, 3.32), (x, 3.2, 3.1), 0.05, 0.08, "timber", up=np.array([1.0, 0, 0]))
    with k.on_wall((x1, z0), (x0, z0), 0.0) as W:
        lantern(k, W / 2, 5.0, 0.02, 1.2)


def barn_b(k):
    """Gambrel barn, boarded, sliding doors on the side and front."""
    x0, x1, z0, z1 = size("barn_b")
    L, D = x1 - x0, z1 - z0
    e, m, t = 3.7, 6.4, 8.2
    prof = [(0, e), (1.55, m), (L / 2, t), (L - 1.55, m), (L, e)]
    side(k, "F", x0, x1, z0, z1, prof, [("door", 0, 0.0, 3.4, 3.1, "works", dict(depth=0.05, step=False, head=None, code="planks", tint=(0.8, 0.76, 0.72))), ("door", 0, 4.3, 1.5, 1.7, "works", dict(depth=0.05, step=False, head=None, code="planks", tint=(0.8, 0.76, 0.72)))], "WALL", plinth=0.5, plinth_code="rubble")
    side(k, "B", x0, x1, z0, z1, prof, [win(0, 4.5, 1.1, 1.1, "cottage", head=None, sill="planks", room=2)], "WALL", plinth=0.5, plinth_code="rubble")
    side(k, "L", x0, x1, z0, z1, e, [("door", 0, 0.0, 3.2, 2.9, "works", dict(depth=0.05, step=False, head=None, code="planks", tint=(0.8, 0.76, 0.72)))] + [win(z, 1.4, 0.8, 0.8, "cottage", head=None, sill="planks", room=2) for z in (-6.5, -3.8, 3.8, 6.5)], "WALL", plinth=0.5, plinth_code="rubble")
    side(k, "R", x0, x1, z0, z1, e, [win(z, 1.4, 0.8, 0.8, "cottage", head=None, sill="planks", room=2) for z in (-6.8, -3.4, 0.0, 3.4, 6.8)], "WALL", plinth=0.5, plinth_code="rubble")
    o, v = 0.35, 0.35
    for s in (-1, 1):
        lo, mid, top = (s * (L / 2 + o), e - 0.45, 0), (s * (L / 2 - 1.55), m + 0.05), (0, t + 0.05)
        for (xa, ya), (xb, yb) in (((s * (L / 2 + o), e - 0.45), (s * (L / 2 - 1.5), m + 0.05)), ((s * (L / 2 - 1.5), m + 0.05), (0, t + 0.08))):
            q = [(xa, ya, z0 - v), (xa, ya, z1 + v), (xb, yb, z1 + v), (xb, yb, z0 - v)]
            slab(k, q if s < 0 else q[::-1], 0.1, "ROOF", edges=(0, 1, 3))
    ridge_tiles(k, (0, t + 0.08, z0 - v), (0, t + 0.08, z1 + v), r=0.14)
    if k.lod < 2:
        # Hoist beam over the loft door and rails of the sliding door.
        k.beam((0, 7.3, z0 + 0.5), (0, 7.3, z0 - 1.1), 0.18, 0.22, "timber")
        if k.lod == 0:
            k.tube([(0, 7.2, z0 - 0.95), (0, 6.5, z0 - 0.95)], 0.012, 4, "RUBBER")
            k.lathe([(0.0, 6.35), (0.09, 6.42), (0.09, 6.5), (0.0, 6.56)], 6, "rust", 0, z0 - 0.95)
        for f, (a, b) in (("F", ((x1, z0), (x0, z0))), ("L", ((x0, z0), (x0, z1)))):
            with k.on_wall(a, b, 0.0) as W:
                k.box(W / 2 - 3.2, W / 2 + 1.9, 3.12, 3.22, 0.02, 0.10, "rust", skip="k")
        for z in (-5, 0, 5):
            k.box(-0.35, 0.35, t - 0.05, t + 0.55, z - 0.35, z + 0.35, "galvanised", skip="b")
            k.lathe([(0.55, t + 0.5), (0.0, t + 0.95)], 8, "galvanised", 0, z)


def dutch_barn(k):
    """Steel hay barn open on all sides."""
    x0, x1, z0, z1 = size("dutch_barn")
    y, w = 6.4, x1 - x0
    n = {0: 12, 1: 6}.get(k.lod, 4)
    a = np.linspace(-1, 1, n + 1)
    pts = [(q * (w / 2 + 0.25), y + 2.1 * (1 - q * q)) for q in a]
    for (xa, ya), (xb, yb) in zip(pts[:-1], pts[1:]):
        q = [(xa, ya, z1 + 0.3), (xb, yb, z1 + 0.3), (xb, yb, z0 - 0.3), (xa, ya, z0 - 0.3)]
        k.face(q, "corrugated_rust", turn=False)
        k.face([(p[0], p[1] - 0.02, p[2]) for p in q[::-1]], "corrugated_rust", ao=0.6)
    if k.lod < 3:
        for z in (z0 + 0.2, z0 + 4.9, 0.0, z1 - 4.9, z1 - 0.2):
            for x in (x0 + 0.1, x1 - 0.1):
                k.box(x - 0.09, x + 0.09, G0, y + 0.1, z - 0.09, z + 0.09, "rust", skip="tb")
            if k.lod < 2:
                k.beam((x0 + 0.1, y, z), (x1 - 0.1, y, z), 0.06, 0.12, "rust", caps=False)
                if k.lod == 0:
                    for q in (-0.5, 0.0, 0.5):
                        k.beam((q * w * 0.98 / 2 * 1.0, y, z), (q * w / 2, y + 2.05 * (1 - q * q), z), 0.05, 0.05, "rust", up=np.array([0, 0, 1.0]), caps=False)
        for x in (x0 + 0.1, x1 - 0.1):
            k.box(x - 0.06, x + 0.06, y, y + 0.16, z0, z1, "rust", skip="kf")
        # One end sheeted.
        with k.on_wall((x0, z1), (x1, z1), 0.0) as L:
            line = [(p[0] + w / 2, p[1]) for p in pts]
            line = [(min(max(x, 0), L), q) for x, q in line]
            panel(k, L, 2.4, line, [], "corrugated_rust")
        with k.on_wall((x1, z1 - 0.02), (x0, z1 - 0.02), 0.0) as L:
            panel(k, L, 2.4, line, [], "corrugated_rust", ao=0.7)
    stack(k, -5.3, 5.3, 1.7, 9.6, 11, 0.9)
    if k.lod == 0:
        for x, z, q in ((-3.0, 0.9, 0.3), (1.8, 0.4, 1.0), (2.6, 1.1, -0.2)):
            bale(k, x, 0, z, yaw=q)


def nissen(k):
    """Half-round iron hut, open at the front."""
    x0, x1, z0, z1 = size("nissen")
    r = x1
    n = {0: 16, 1: 8}.get(k.lod, 5)
    a = np.linspace(0, np.pi, n + 1)
    p = [(-r * np.cos(q), r * np.sin(q)) for q in a]
    s = np.concatenate([[0], np.cumsum([np.hypot(b[0] - c[0], b[1] - c[1]) for b, c in zip(p[:-1], p[1:])])])
    for i, ((xa, ya), (xb, yb)) in enumerate(zip(p[:-1], p[1:])):
        na, nb = np.array([xa, ya, 0]) / r, np.array([xb, yb, 0]) / r
        q = [(xa, ya, z1), (xb, yb, z1), (xb, yb, z0), (xa, ya, z0)]
        uv = [(0, s[i]), (0, s[i + 1]), (z1 - z0, s[i + 1]), (z1 - z0, s[i])]
        k.face(q, "corrugated_rust" if i % 5 == 2 else "corrugated", nrm=[na, nb, nb, na], uv=uv)
        if k.lod < 3:
            k.face([(c[0] * 0.985, c[1] * 0.985, c[2]) for c in q[::-1]], "corrugated", nrm=[-na, -nb, -nb, -na], uv=uv[::-1], ao=0.75)
    line = [(0.0, 0.0)] + [(c[0] + r, c[1]) for c in p[1:-1]] + [(2 * r, 0.0)]
    thick(k, (x0, z1 - 0.1), (x1, z1 - 0.1), -0.02, line, [(r - 0.6, r + 0.6, 1.4, 2.6)], 0.12, "corrugated", "corrugated", open_dark=False)
    thick(k, (x1, z0 + 0.35), (x0, z0 + 0.35), -0.02, line, [(r - 1.8, r + 1.8, -0.02, 3.2)], 0.12, "planks", "planks")
    k.face([(x0, 0.01, z1), (x1, 0.01, z1), (x1, 0.01, z0), (x0, 0.01, z0)], "slabs", tint=(0.7, 0.68, 0.66))
    if k.lod < 2:
        for z in np.linspace(z0 + 1.5, z1 - 1.0, 6):
            q = [(c[0] * 0.965, c[1] * 0.965, z) for c in p]
            for u, v in zip(q[:-1], q[1:]):
                k.beam(u, v, 0.08, 0.05, "rust", up=-np.array([(u[0] + v[0]) / 2, (u[1] + v[1]) / 2, 0]), caps=False)
        for s in (-1, 1):
            with k.at(s * 1.86, 0, z0 + 0.25, s * 1.9):
                k.box(-0.0 if s > 0 else -1.75, 1.75 if s > 0 else 0.0, 0.05, 3.15, -0.05, 0.0, "planks")
        for x, z in ((-3.2, 3), (-3.3, 5), (3.2, 6.4), (3.1, 1.5)):
            k.box(x - 0.55, x + 0.55, 0, 0.9, z - 0.5, z + 0.5, "planks", skip="b")
        k.box(2.4, 3.6, 0.0, 0.85, -4.5, -1.8, "timber", skip="b")


def cowshed(k):
    x0, x1, z0, z1 = size("cowshed")
    e, r, L = 2.9, 2.35, x1 - x0
    gable = (e, e + r)
    dr = lambda c: ("door", c, 0.0, 3.0, 2.5, "works", dict(depth=0.12, step=False, head=None, code="planks", tint=(0.75, 0.72, 0.68)))
    side(k, "F", x0, x1, z0, z1, gable, [dr(0)], "WALL", plinth=0)
    side(k, "B", x0, x1, z0, z1, gable, [dr(0)], "WALL", plinth=0)
    for w in "LR":
        side(k, w, x0, x1, z0, z1, 1.45, [], "WALL", plinth=0)
        ends = FRAMES[w][0](x0, x1, z0, z1)
        with k.on_wall(*ends, 0.0) as D:
            k.rect(0, D, 1.45, e, -0.06, "SOOT", tint=(1, 1, 1))
            n = int(D / 0.2) if k.lod == 0 else (int(D / 0.8) if k.lod == 1 else 0)
            for i in range(n):
                c = (i + 0.5) * D / n
                h = 0.07 if k.lod == 0 else 0.28
                k.box(c - h, c + h, 1.42, e, -0.05, 0.0, "planks", skip="tbk")
            if k.lod >= 2:
                k.rect(0, D, 1.45, e, 0.0, "planks", tint=(0.6, 0.6, 0.6))
            else:
                for i in range(8):
                    c = D * i / 7
                    k.box(max(c - 0.12, 0), min(c + 0.12, D), 1.4, e, -0.05, 0.05, "timber", skip="tbk")
    slopes(k, x0, x1, z0, z1, e, r, 0.4, 0.25, code="corrugated" if False else "ROOF", gut=True)
    if k.lod < 2:
        for z in np.linspace(z0 + 3, z1 - 3, 5):
            k.box(-0.3, 0.3, e + r - 0.1, e + r + 0.42, z - 0.5, z + 0.5, "galvanised", skip="b")
        for i in range(9):
            z = z0 + 1.7 + i * 3.05
            for s in (-1, 1):
                k.face([(s * 1.4, e + r * (1 - 1.4 / 4.2) + 0.09, z + 0.9), (s * 3.3, e + r * (1 - 3.3 / 4.2) + 0.09, z + 0.9), (s * 3.3, e + r * (1 - 3.3 / 4.2) + 0.09, z), (s * 1.4, e + r * (1 - 1.4 / 4.2) + 0.09, z)][::1 if s > 0 else -1], "corrugated", tint=(1.25, 1.25, 1.2)) if k.lod == 0 else None


def stable(k):
    x0, x1, z0, z1 = size("stable")
    F = []
    for c in (-5.2, -2.0, 3.2, 5.9):
        F.append(("door", c, 0.0, 1.15, 2.15, "plank", dict(depth=0.08, step=False, head="planks")))
    F += [win(-3.6, 1.2, 0.8, 0.8, "cottage", head=None, room=2), win(0.6, 1.2, 1.3, 0.9, "cottage", head=None, room=2), win(4.55, 1.2, 0.7, 0.8, "cottage", head=None, room=2)]
    top = shell(k, x0, x1, z0, z1, 2.65, 1.9, F, [win(-3, 1.5, 0.9, 0.6, "cottage", room=2), win(3, 1.5, 0.9, 0.6, "cottage", room=2)], over=0.4, verge=0.2)
    if k.lod < 2:
        k.box(-0.6, 0.6, top - 0.35, top + 0.55, -0.5, 0.5, "planks", skip="b")
        k.lathe([(0.95, top + 0.5), (0.0, top + 1.35)], 4, "ROOF", 0, 0, smooth=False, arc=(0.125, 1.125))
        k.tube([(0, top + 1.3, 0), (0, top + 1.9, 0)], 0.02, 5, "RUBBER")
        k.box(-0.35, 0.3, top + 1.6, top + 1.66, -0.01, 0.01, "RUBBER")


def silo_a(k):
    n = {0: 28, 1: 16, 2: 10}.get(k.lod, 8)
    r, h = 2.6, 12.0
    k.lathe([(r, G0), (r, h)], n, "concrete")
    k.lathe([(r + 0.08, h), (r * 0.93, h + 1.05), (r * 0.7, h + 1.85), (r * 0.36, h + 2.35), (0.0, h + 2.5)], n, "galvanised")
    if k.lod < 2:
        for y in np.arange(0.6, h, 1.05 if k.lod == 0 else 2.1):
            k.lathe([(r + 0.012, y - 0.03), (r + 0.03, y), (r + 0.012, y + 0.03)], n, "rust")
        # Chute with ladder.
        with k.at(0, 0, 0, np.pi):
            k.box(-0.42, 0.42, G0, h + 1.3, r - 0.1, r + 0.65, "galvanised", skip="bk")
        if k.lod == 0:
            with k.at(0, 0, 0, np.pi / 2):
                for y in np.arange(0.4, h + 0.3, 0.32):
                    k.beam((-0.2, y, r + 0.14), (0.2, y, r + 0.14), 0.02, 0.02, "rust", caps=False)
                for x in (-0.22, 0.22):
                    k.beam((x, 0.2, r + 0.14), (x, h + 0.6, r + 0.14), 0.03, 0.03, "rust", up=np.array([0, 0, 1.0]), caps=False)


def silo_b(k):
    n = {0: 24, 1: 14, 2: 10}.get(k.lod, 8)
    r, h = 2.05, 8.6
    k.lathe([(r, G0), (r, h)], n, "corrugated")
    k.lathe([(r + 0.15, h - 0.05), (0.32, h + 1.35), (0.32, h + 1.55), (0.0, h + 1.7)], n, "galvanised")
    if k.lod < 2:
        k.lathe([(r + 0.2, G0), (r + 0.2, 0.18), (r, 0.18)], n, "concrete")
        with k.at(0, 0, 0, np.pi):
            k.box(-0.5, 0.5, 0.3, 1.9, r - 0.2, r + 0.06, "galvanised", skip="k", tint=(0.8, 0.8, 0.8))
            if k.lod == 0:
                for y in np.arange(2.2, h, 0.34):
                    k.beam((-0.2, y, r + 0.12), (0.2, y, r + 0.12), 0.02, 0.02, "galvanised", caps=False)
                for x in (-0.21, 0.21):
                    k.beam((x, 2.0, r + 0.12), (x, h + 0.4, r + 0.12), 0.03, 0.03, "galvanised", up=np.array([0, 0, 1.0]), caps=False)
        k.tube([(r + 0.1, 0.4, 0.4), (r + 0.9, 1.3, 0.4), (r + 0.9, 7.8, 0.4), (0.3, h + 1.5, 0.1)], 0.09, 7 if k.lod == 0 else 4, "galvanised")


def glasshouse(k, w, d, e, r, sill=0.45, bays=8, span=1):
    """Greenhouse: panes with greenery showing, white bars."""
    for q in range(span):
        x0 = -w / 2 + q * w / span
        x1 = x0 + w / span
        c = (x0 + x1) / 2
        z0, z1 = -d / 2, d / 2
        for a, b, top in (((x1, z0), (x0, z0), True), ((x0, z1), (x1, z1), True), ((x0, z0), (x0, z1), False), ((x1, z1), (x1, z0), False)):
            with k.on_wall(a, b, 0.0) as L:
                k.box(0, L, G0, sill, -0.1, 0.0, "WALL", skip="bk")
                pts = [(0, sill, 0), (L, sill, 0), (L, e, 0)] + ([(L / 2, e + r, 0)] if top else []) + [(0, e, 0)]
                k.face(pts, "GLASS", uv=[(p[0], e + r - p[1]) for p in pts], tint=(min(L / 6, 1), min((e + r) / 6, 1), 0.0), par=4)
                if k.lod < 2:
                    n = max(int(round(L / 0.75)), 2) if k.lod == 0 else max(int(round(L / 1.5)), 2)
                    for i in range(n + 1):
                        x = min(max(L * i / n, 0.025), L - 0.025)
                        hi = e + (r * (1 - abs(2 * x / L - 1)) if top else 0)
                        k.box(x - 0.022, x + 0.022, sill, hi, 0, 0.03, "TRIM", skip="ktb")
                    k.box(0, L, e - 0.03, e + 0.03, 0, 0.04, "TRIM", skip="klr")
                    k.box(0, L, sill - 0.02, sill + 0.04, 0, 0.05, "TRIM", skip="klr")
                    if top and a == (x1, z0):
                        k.box(L / 2 - 0.42, L / 2 + 0.42, 0.02, 2.0, 0.0, 0.045, "TRIM", skip="k")
                        glass(k, L / 2 - 0.34, L / 2 + 0.34, 0.7, 1.92, 0.05, 0.0, 4)
        s = np.hypot(w / span / 2, r)
        for g in (-1, 1):
            xe = x0 if g < 0 else x1
            p = [(xe, e, z0), (xe, e, z1), (c, e + r, z1), (c, e + r, z0)]
            uv = [(0, s), (d, s), (d, 0), (0, 0)]
            k.face(p if g < 0 else p[::-1], "GLASS", uv=uv if g < 0 else uv[::-1], tint=(min(d / 6, 1), min(s / 6, 1), 0.0), par=4)
            if k.lod < 2:
                n = int(round(d / 0.75)) if k.lod == 0 else int(round(d / 1.5))
                for i in range(n + 1):
                    z = z0 + d * i / n
                    k.beam((xe, e + 0.015, z), (c, e + r + 0.015, z), 0.04, 0.03, "TRIM", caps=False)
        if k.lod < 2:
            k.box(c - 0.05, c + 0.05, e + r, e + r + 0.06, z0, z1, "TRIM", skip="b")


def greenhouse_a(k):
    glasshouse(k, 2.6, 4.0, 1.75, 0.75)


def greenhouse_b(k):
    glasshouse(k, 8.0, 24.0, 2.6, 1.55, 0.6, span=2)


def windpump(k):
    H, b, t = 11.2, 1.75, 0.35
    legs = [(sx, sz) for sx in (-1, 1) for sz in (-1, 1)]
    at = lambda s, y: np.array([s[0] * (b + (t - b) * y / H), y, s[1] * (b + (t - b) * y / H)])
    for s in legs:
        k.beam(at(s, 0) - UP * 0.4, at(s, H), 0.09, 0.09, "galvanised", up=np.array([0, 0, 1.0]), caps=False)
    if k.lod < 3:
        lv = np.linspace(0.4, H, 6)
        for i, y in enumerate(lv):
            for p, q in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
                k.beam(at(p, y), at(q, y), 0.05, 0.05, "galvanised", caps=False)
                if i < 5 and k.lod < 2:
                    k.beam(at(p, y), at(q, lv[i + 1]), 0.03, 0.03, "galvanised", caps=False)
                    if k.lod == 0:
                        k.beam(at(q, y), at(p, lv[i + 1]), 0.03, 0.03, "galvanised", caps=False)
        k.box(-0.6, 0.6, H - 0.7, H - 0.62, -0.6, 0.6, "planks")
    k.tube([(0, 0.0, 0), (0, H + 0.4, 0)], 0.035, 5, "galvanised")
    k.box(-0.16, 0.16, H, H + 0.5, -0.5, 0.5, "galvanised")
    # Wheel and tail.
    y, z, n = H + 0.35, -0.72, 18 if k.lod < 2 else 9
    for i in range(n):
        a = i / n * 2 * np.pi
        d, s = np.array([np.sin(a), np.cos(a), 0]), np.array([np.cos(a), -np.sin(a), 0])
        w0, w1 = 0.10, 0.30 if k.lod < 2 else 0.55
        c = np.array([0, y, z])
        q = [c + d * 0.55 - s * w0 / 2 + [0, 0, 0.03], c + d * 0.55 + s * w0 / 2 - [0, 0, 0.03], c + d * 1.75 + s * w1 / 2 - [0, 0, 0.09], c + d * 1.75 - s * w1 / 2 + [0, 0, 0.09]]
        k.face(q, "galvanised")
        k.face(q[::-1], "galvanised")
        if k.lod < 2:
            e = (i + 1) / n * 2 * np.pi
            d2 = np.array([np.sin(e), np.cos(e), 0])
            k.beam(c + d * 1.45, c + d2 * 1.45, 0.02, 0.05, "galvanised", caps=False)
            if i % 3 == 0:
                k.beam(c, c + d * 1.7, 0.03, 0.03, "galvanised", caps=False, up=np.array([0, 0, 1.0]))
    k.beam((0, y, 0.5), (0, y, 2.4), 0.05, 0.05, "galvanised")
    q = [(0, y - 0.45, 2.2), (0, y - 0.6, 3.5), (0, y + 0.6, 3.5), (0, y + 0.45, 2.2)]
    k.face(q, "PAINT")
    k.face(q[::-1], "PAINT")
    if k.lod < 2:
        k.lathe([(1.3, 0.0), (1.3, 0.62), (1.22, 0.62), (1.22, 0.5)], 16, "galvanised", 2.6, 0.4)
        k.face([(2.6 + 1.22 * np.sin(q), 0.5, 0.4 + 1.22 * np.cos(q)) for q in np.arange(16) / 16 * 2 * np.pi], "WATER")


def shed_a(k):
    x0, x1, z0, z1 = size("shed_a")
    side(k, "F", x0, x1, z0, z1, (1.95, 2.5), [("door", -0.3, 0.05, 0.85, 1.75, "plank", dict(depth=0.02, step=False, head=None, code="planks", tint=DARK))], "planks", plinth=0)
    side(k, "B", x0, x1, z0, z1, (1.95, 2.5), [], "planks", plinth=0)
    side(k, "L", x0, x1, z0, z1, 1.95, [win(0, 1.0, 1.1, 0.6, "casement", head=None, sill=None, depth=0.03, room=2)], "planks", plinth=0)
    side(k, "R", x0, x1, z0, z1, 1.95, [], "planks", plinth=0)
    slopes(k, x0, x1, z0, z1, 1.95, 0.55, 0.12, 0.12, 0.04, "felt")


def shed_b(k):
    x0, x1, z0, z1 = size("shed_b")
    side(k, "F", x0, x1, z0, z1, 2.35, [("door", -0.9, 0.05, 1.3, 1.85, "plank", dict(depth=0.02, step=False, head=None, code="planks", tint=DARK, twin=True)), win(0.9, 1.0, 1.2, 0.7, "casement", head=None, sill=None, depth=0.03, room=2)], "planks", plinth=0)
    side(k, "B", x0, x1, z0, z1, 1.95, [], "planks", plinth=0)
    side(k, "L", x0, x1, z0, z1, [(0, 2.35), (z1 - z0, 1.95)], [], "planks", plinth=0)
    side(k, "R", x0, x1, z0, z1, [(0, 1.95), (z1 - z0, 2.35)], [], "planks", plinth=0)
    slab(k, [(x0 - 0.15, 1.95, z1 + 0.15), (x1 + 0.15, 1.95, z1 + 0.15), (x1 + 0.15, 2.42, z0 - 0.25), (x0 - 0.15, 2.42, z0 - 0.25)], 0.05, "felt", edge="planks")


def garage_a(k):
    x0, x1, z0, z1 = size("garage_a")
    side(k, "F", x0, x1, z0, z1, (2.4, 3.2), [("door", 0, 0.0, 2.5, 2.1, "garage", dict(depth=0.1, step=False))], "WALL", plinth=0)
    side(k, "B", x0, x1, z0, z1, (2.4, 3.2), [], "WALL", plinth=0)
    side(k, "L", x0, x1, z0, z1, 2.4, [win(1.0, 1.2, 1.0, 0.8, "casement", room=2)], "WALL", plinth=0)
    side(k, "R", x0, x1, z0, z1, 2.4, [dor(1.4, 0.8, 2.0, "plank", step=False)], "WALL", plinth=0)
    slopes(k, x0, x1, z0, z1, 2.4, 0.8, 0.18, 0.15, 0.07, "ROOF", "TRIM")


def outhouse(k):
    x0, x1, z0, z1 = size("outhouse")
    dr = lambda c: ("door", c, 0.0, 0.8, 1.9, "plank", dict(depth=0.1, step=False, head="planks"))
    shell(k, x0, x1, z0, z1, 2.25, 1.15, [dr(0.0)], [], [dr(-1.4), win(1.0, 1.3, 0.6, 0.6, "single", room=2)], [win(0.4, 1.3, 0.6, 0.6, "single", room=2)], axis="z", over=0.15, verge=0.05, plinth=0, pipes=())
    chimney(k, 0, z1 - 0.4, 3.0, 4.0, 0.45, 0.45, 1)


def workshop(k):
    """Open-fronted cart shed and garage, a shelter."""
    x0, x1, z0, z1 = size("workshop")
    h0, h1, t = 4.6, 3.3, 0.22
    D = z1 - z0
    thick(k, (x0, z1), (x1, z1), G0, h1, [(2.0, 3.4, 1.5, 2.4), (10.6, 12.0, 1.5, 2.4)], t, "WALL", "brick_buff", open_dark=False)
    thick(k, (x0, z0), (x0, z1), G0, [(0, h0), (D, h1)], [(4.0, 5.4, 1.5, 2.4)], t, "WALL", "brick_buff", open_dark=False)
    thick(k, (x1, z1), (x1, z0), G0, [(0, h1), (D, h0)], [], t, "WALL", "brick_buff")
    slab(k, [(x0 - 0.3, h1 - 0.02, z1 + 0.35), (x1 + 0.3, h1 - 0.02, z1 + 0.35), (x1 + 0.3, h0 + 0.12, z0 - 0.55), (x0 - 0.3, h0 + 0.12, z0 - 0.55)], 0.1, "corrugated", under="corrugated", edge="timber")
    k.face([(x0, 0.01, z1), (x1, 0.01, z1), (x1, 0.01, z0 - 0.3), (x0, 0.01, z0 - 0.3)], "slabs", tint=(0.72, 0.70, 0.67))
    if k.lod < 3:
        for x in (-2.35, 2.35):
            k.box(x - 0.13, x + 0.13, -0.1, h0 - 0.1, z0 + 0.1, z0 + 0.36, "timber", skip="tb")
        k.box(x0, x1, h0 - 0.32, h0 - 0.04, z0 + 0.12, z0 + 0.34, "timber", skip="lr")
        if k.lod < 2:
            for x in np.linspace(x0 + 0.7, x1 - 0.7, 9):
                k.beam((x, h0 - 0.02, z0 + 0.1), (x, h1 - 0.12, z1 - 0.2), 0.08, 0.16, "timber", caps=False)
        # Workbench, shelves, drums, tyres.
        k.box(-6.4, -0.8, 0.82, 0.9, 3.9, 4.7, "timber")
        for x in (-6.2, -3.6, -1.0):
            k.box(x - 0.05, x + 0.05, 0, 0.82, 4.0, 4.6, "timber", skip="tb")
        k.box(1.5, 5.6, 1.55, 1.6, 4.3, 4.75, "planks")
        k.box(1.5, 5.6, 2.15, 2.2, 4.3, 4.75, "planks")
        if k.lod < 2:
            for x, z in ((5.9, 3.9), (5.3, 4.2), (6.1, 3.2)):
                k.lathe([(0.29, 0), (0.29, 0.88), (0.0, 0.88)], 12 if k.lod == 0 else 7, "PAINT", x, z)
            for i in range(4):
                k.lathe([(0.2, i * 0.2), (0.33, i * 0.2 + 0.02), (0.33, i * 0.2 + 0.18), (0.2, i * 0.2 + 0.2), (0.2, i * 0.2)], 12 if k.lod == 0 else 7, "RUBBER", -6.2, 1.8)
        if k.lod == 0:
            rng = np.random.default_rng(4)
            for y in (0.9, 1.6, 2.2):
                a, b, zc = (-6.3, -0.9, 4.45) if y == 0.9 else (1.6, 5.5, 4.52)
                for x in np.arange(a, b, 0.42):
                    if rng.random() < 0.7:
                        w, h = rng.uniform(0.1, 0.32), rng.uniform(0.1, 0.36)
                        k.box(x, x + w, y, y + h, zc - 0.12, zc + 0.12, ["rust", "PAINT", "planks", "galvanised"][rng.integers(4)], skip="b")
    with k.on_wall((x1, z0 + 0.1), (x0, z0 + 0.1), 0.0) as L:
        for x in (2.4, 7.0, 11.6):
            lantern(k, x, h0 - 0.75, 0.02, 1.0)


def boathouse(k):
    x0, x1, z0, z1 = size("boathouse")
    e, r, t = 3.4, 2.4, 0.14
    L, D = x1 - x0, z1 - z0
    thick(k, (x0, z0), (x0, z1), -1.2, e, [(3.5, 4.5, 1.3, 2.3), (7.5, 8.5, 1.3, 2.3)], t, "planks", "planks", open_dark=False)
    thick(k, (x1, z1), (x1, z0), -1.2, e, [(3.5, 4.5, 1.3, 2.3), (7.5, 8.5, 1.3, 2.3)], t, "planks", "planks", open_dark=False)
    line = [(0, e), (L / 2, e + r), (L, e)]
    thick(k, (x1, z0), (x0, z0), -1.2, line, [(1.0, L - 1.0, -1.2, 3.0)], t, "planks", "planks")
    thick(k, (x0, z1), (x1, z1), -1.2, line, [(L / 2 - 0.5, L / 2 + 0.5, 0.1, 2.1)], t, "planks", "planks")
    slopes(k, x0, x1, z0, z1, e, r, 0.4, 0.4)
    for a, b in ((x0 + t, x0 + 1.35), (x1 - 1.35, x1 - t)):
        k.box(a, b, -0.9, 0.05, z0 + 0.1, z1 - t, "planks", skip="b")
    k.box(x0 + t, x1 - t, -0.9, 0.05, z1 - 2.6, z1 - t, "planks", skip="b")
    k.face([(x0, -0.7, z1 - 2.6), (x1, -0.7, z1 - 2.6), (x1, -0.7, z0), (x0, -0.7, z0)], "WATER")
    if k.lod < 2:
        rowboat(k, 0.2, -0.62, -0.6, 0.08)
        for z in np.linspace(z0 + 0.8, z1 - 0.8, 5):
            truss(k, x0 + 0.1, x1 - 0.1, e, r, z, 0.14)


def rowboat(k, x, y, z, yaw):
    """Clinker dinghy."""
    with k.at(x, y, z, yaw):
        n = 9 if k.lod == 0 else 5
        zz = np.linspace(-1.9, 1.9, n)
        half = [0.72 * (1 - abs(q / 2.0) ** 2.6) + (0.32 if q > 1.8 else 0.02) for q in zz]
        keel = [0.0 + 0.10 * (q / 1.9) ** 2 for q in zz]
        gun = [0.52 + 0.16 * (q / 1.9) ** 2 for q in zz]
        for s in (-1, 1):
            for i in range(n - 1):
                a = [(0, keel[i], zz[i]), (s * half[i] * 0.72, keel[i] + 0.12, zz[i]), (s * half[i], gun[i], zz[i])]
                b = [(0, keel[i + 1], zz[i + 1]), (s * half[i + 1] * 0.72, keel[i + 1] + 0.12, zz[i + 1]), (s * half[i + 1], gun[i + 1], zz[i + 1])]
                for j in range(2):
                    q = [a[j], b[j], b[j + 1], a[j + 1]]
                    q = q if s < 0 else q[::-1]
                    k.face(q[::-1], "ACCENT")
                    k.face(q, "planks", ao=0.8)
        if k.lod == 0:
            for q in (-0.9, 0.1, 1.1):
                k.box(-0.62, 0.62, 0.34, 0.38, q - 0.13, q + 0.13, "planks")


ALL = dict(barn_a=barn_a, barn_b=barn_b, dutch_barn=dutch_barn, nissen=nissen, cowshed=cowshed, stable=stable, silo_a=silo_a, silo_b=silo_b, greenhouse_a=greenhouse_a, greenhouse_b=greenhouse_b, windpump=windpump, shed_a=shed_a, shed_b=shed_b,
           garage_a=garage_a, outhouse=outhouse, workshop=workshop, boathouse=boathouse)
OPTIONS = dict(boathouse=dict(floor=False))
