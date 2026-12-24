"""What stands about in works yards and in the quarry: freight containers, trailers, a forklift,
heaps, blocks of stone, steel billets. Metres, front toward -Z.

Code FREIGHT is painted steel in faded colours chosen by the seed, with rust. par: 1 for plain
sheet, 0 for deep corrugation from the picture, plus 2 for every step to another colour."""
from industry import *
from vehicles import box_wheels

DULL = (0.55, 0.55, 0.55)


def waves(k, L, y0, y1, count, deep, hue):
    """Corrugated sheet as real folds, on a wall frame of length L."""
    p = L / count
    for i in range(count):
        a = i * p
        prof = [(a, 0.0), (a + 0.36 * p, 0.0), (a + 0.50 * p, -deep), (a + 0.86 * p, -deep), (a + p, 0.0)]
        for (u0, w0), (u1, w1) in zip(prof, prof[1:]):
            k.face([(u0, y0, w0), (u1, y0, w1), (u1, y1, w1), (u0, y1, w0)], "FREIGHT", par=1.0 + 2 * hue, ao=1.0 if w0 + w1 > -deep else 0.72)


def doors(k, L, y0, y1, hue=0):
    """Two leaves with four locking bars, on a wall frame."""
    plain = 1.0 + 2 * hue
    k.rect(0, L, y0, y1, -0.02, "FREIGHT", par=plain)
    if k.lod > 1:
        return
    k.box(L / 2 - 0.012, L / 2 + 0.012, y0, y1, -0.02, 0.0, "RUBBER", skip="tb")
    for s in (-1, 1):
        for q in (0.28, 0.80):
            x = L / 2 + s * q
            if k.lod == 1:
                k.box(x - 0.02, x + 0.02, y0 + 0.03, y1 - 0.03, -0.02, 0.04, "galvanised", skip="ktb")
                continue
            k.tube([(x, y0 + 0.03, 0.03), (x, y1 - 0.03, 0.03)], 0.019, 5, "galvanised")
            k.box(min(x, x + 0.30 * s) - 0.02, max(x, x + 0.30 * s) + 0.02, 1.02, 1.06, 0.03, 0.055, "galvanised", skip="k")
            for y in (y0 + 0.12, y1 - 0.12):
                k.box(x - 0.05, x + 0.05, y - 0.035, y + 0.035, -0.02, 0.05, "galvanised", skip="k", tint=DULL)
        if k.lod == 0:
            x = L / 2 + s * (L / 2 - 0.10)
            for y in np.linspace(y0 + 0.25, y1 - 0.25, 4):
                k.box(x - 0.07, x + 0.07, y - 0.03, y + 0.03, -0.02, 0.02, "FREIGHT", skip="k", par=plain, tint=DULL)


WIDE, HIGH = 2.44, 2.59


def container(k, hue=0, sides=(-1, 1), roof=True):
    """Steel box of six metres with doors at the front. sides: the long walls that can be seen."""
    x, z, h = WIDE / 2, 3.03, HIGH
    fold, plain = 2.0 * hue, 1.0 + 2 * hue
    if k.lod > 1:
        k.box(-x, x, 0.02, h, -z, z, "FREIGHT", skip="b" + ("" if roof else "t") + ("" if -1 in sides else "l") + ("" if 1 in sides else "r"), par=fold)
        return
    post, low, top = 0.09, 0.17, h - 0.12
    for s in sides:
        with k.on_wall((s * (x - 0.015), s * (z - post)), (s * (x - 0.015), -s * (z - post)), 0.0) as L:
            if k.lod == 0:
                waves(k, L, low, top, 14, 0.036, hue)
            else:
                k.rect(0, L, low, top, -0.012, "FREIGHT", par=fold)
        for y0, y1 in ((0.02, low), (top, h - 0.02)):
            k.box(min(s * x, s * (x - 0.06)), max(s * x, s * (x - 0.06)), y0, y1, -z + 0.1, z - 0.1, "FREIGHT", skip="kf" + ("l" if s > 0 else "r"), par=plain, tint=DULL)
    for s in (-1, 1):
        for q in (-1, 1):
            k.box(min(s * x, s * (x - 0.10)), max(s * x, s * (x - 0.10)), 0.0, h, min(q * z, q * (z - 0.12)), max(q * z, q * (z - 0.12)), "FREIGHT", skip="b", par=plain, tint=DULL)
    with k.on_wall((x - 0.1, -z), (-x + 0.1, -z)) as L:
        doors(k, L, low, top, hue)
    with k.on_wall((-x + 0.1, z), (x - 0.1, z)) as L:
        k.rect(0, L, low, top, -0.03, "FREIGHT", par=fold)
    for q in (-1, 1):
        for y0, y1 in ((0.02, low), (top, h - 0.02)):
            k.box(-x + 0.1, x - 0.1, y0, y1, min(q * z, q * (z - 0.05)), max(q * z, q * (z - 0.05)), "FREIGHT", skip="lr" + ("f" if q < 0 else "k"), par=plain, tint=DULL)
    if roof:
        k.face([(-x + 0.05, h - 0.05, z - 0.04), (x - 0.05, h - 0.05, z - 0.04), (x - 0.05, h - 0.05, -z + 0.04), (-x + 0.05, h - 0.05, -z + 0.04)], "FREIGHT", turn=True, par=fold)


def stacked(k, columns):
    """Containers side by side; columns: the colours from the ground up."""
    for i, hues in enumerate(columns):
        x = (i - (len(columns) - 1) / 2) * (WIDE + 0.09)
        for j, hue in enumerate(hues):
            seen = [s for s in (-1, 1) if not 0 <= i + s < len(columns) or len(columns[i + s]) <= j]
            with k.at(x, j * HIGH, (0.04, -0.05, 0.02)[(i + j) % 3], np.pi if (i * 2 + j) % 3 == 1 else 0.0):
                # Turned round, left and right change places.
                container(k, hue, [-s for s in seen] if (i * 2 + j) % 3 == 1 else seen, j == len(hues) - 1)


def container_stack(k):
    stacked(k, [(0, 3), (5, 1, 6), (2,)])


def container_pair(k):
    stacked(k, [(4, 0), (7, 2)])


def chassis(k, z0, z1, axles):
    """Frame, wheels and legs of a trailer that waits without its lorry."""
    for s in (-0.48, 0.48):
        k.box(s - 0.06, s + 0.06, 0.78, 1.16, z0 + 0.2, z1 - 0.1, "RUBBER", tint=(1.8, 1.8, 1.8))
    if k.lod < 3:
        box_wheels(k, axles, 1.0, 0.47, 0.30)
        for s in (-1, 1):
            k.box(s * 0.72 - 0.06, s * 0.72 + 0.06, 0.04, 1.10, z0 + 2.25, z0 + 2.37, "galvanised", skip="t", tint=DULL)
            k.box(s * 0.72 - 0.16, s * 0.72 + 0.16, 0.0, 0.05, z0 + 2.15, z0 + 2.47, "galvanised", skip="b", tint=DULL)
    if k.lod < 2:
        k.box(-0.72, 0.72, 0.52, 0.60, z0 + 2.29, z0 + 2.33, "galvanised", tint=DULL)
        k.box(-1.15, 1.15, 0.52, 0.66, z1 - 0.10, z1 - 0.02, "FREIGHT", par=1.0)
        for s in (-1, 1):
            k.box(s * 0.92 - 0.16, s * 0.92 + 0.16, 0.86, 0.98, z1 - 0.04, z1 + 0.02, "REDLAMP", skip="k")
            k.box(s * 1.08 - 0.02, s * 1.08 + 0.02, 0.62, 1.12, axles[0] - 0.62, axles[-1] + 0.62, "RUBBER", skip="tb", tint=(1.5, 1.5, 1.5))
        for z in np.arange(z0 + 0.6, z1 - 0.4, 1.25):
            k.box(-1.18, 1.18, 1.05, 1.14, z - 0.04, z + 0.04, "RUBBER", skip="t", tint=(1.8, 1.8, 1.8))


def semi_flat(k):
    """Flat trailer of ten metres with a headboard."""
    z0, z1 = -5.0, 5.0
    chassis(k, z0, z1, (2.5, 3.75))
    k.box(-1.22, 1.22, 1.14, 1.28, z0, z1, "FREIGHT", skip="t", par=1.0)
    k.face([(-1.22, 1.285, z1), (1.22, 1.285, z1), (1.22, 1.285, z0), (-1.22, 1.285, z0)], "planks", turn=True)
    k.box(-1.22, 1.22, 1.28, 2.25, z0, z0 + 0.06, "FREIGHT", skip="b", par=1.0)
    if k.lod < 2:
        for s in (-1.2, -0.4, 0.4, 1.2):
            k.box(s - 0.035, s + 0.035, 1.28, 2.28, z0 + 0.06, z0 + 0.12, "FREIGHT", par=1.0, tint=DULL)


def semi_box(k):
    """Closed trailer with canvas sides and doors at the back."""
    z0, z1, top = -5.0, 5.0, 3.72
    chassis(k, z0, z1, (2.5, 3.75))
    k.box(-1.22, 1.22, 1.14, 1.28, z0, z1, "galvanised", tint=DULL)
    k.box(-1.22, 1.22, 1.28, top, z0, z1, "FREIGHT", skip="bf", par=1.0)
    with k.on_wall((-1.22, z1), (1.22, z1)) as L:
        doors(k, L, 1.30, top)
    if k.lod < 2:
        for s in (-1, 1):
            for z in np.arange(z0 + 0.5, z1, 0.625 if k.lod == 0 else 1.25):
                k.box(min(s * 1.22, s * 1.235), max(s * 1.22, s * 1.235), 1.22, top - 0.12, z - 0.02, z + 0.02, "RUBBER", skip="tb", tint=(2.5, 2.5, 2.5))
            for y0, y1 in ((top - 0.10, top + 0.02), (1.24, 1.34)):
                k.box(min(s * 1.19, s * 1.25), max(s * 1.19, s * 1.25), y0, y1, z0, z1, "galvanised")
            for q in (z0, z1):
                k.box(s * 1.21 - 0.05, s * 1.21 + 0.05, 1.28, top + 0.02, q - 0.05, q + 0.05, "galvanised")


def forklift(k):
    """Small yellow forklift with lowered forks."""
    coat = dict(tint=(1.02, 0.56, 0.05))
    dark = dict(tint=(3.0, 3.0, 3.0))
    k.box(-0.52, 0.52, 0.28, 0.86, -0.55, 1.05, "paint_metal", **coat)
    k.box(-0.52, 0.52, 0.35, 1.18, 0.62, 1.22, "paint_metal", tint=(0.35, 0.33, 0.30))
    if k.lod < 3:
        for s in (-1, 1):
            k.box(s * 0.30 - 0.05, s * 0.30 + 0.05, 0.10, 2.25, -0.86, -0.74, "RUBBER", **dark)
            k.box(s * 0.26 - 0.06, s * 0.26 + 0.06, 0.05, 0.10, -1.98, -0.90, "galvanised", tint=DULL)
            for z in (-0.45, 0.95):
                k.box(s * 0.46 - 0.03, s * 0.46 + 0.03, 0.86, 2.12, z - 0.03, z + 0.03, "paint_metal", skip="tb", **coat)
        k.box(-0.52, 0.52, 2.10, 2.16, -0.52, 1.0, "paint_metal", **coat)
        k.box(-0.40, 0.40, 0.45, 0.55, -0.92, -0.86, "RUBBER", **dark)
        box_wheels(k, (-0.52, 0.78), 0.52, 0.27, 0.2)
    if k.lod < 2:
        k.box(-0.24, 0.24, 0.86, 1.02, 0.05, 0.55, "RUBBER")
        k.box(-0.24, 0.24, 1.02, 1.42, 0.45, 0.58, "RUBBER")
        k.tube([(0, 0.86, -0.42), (0, 1.22, -0.18)], 0.025, 5, "RUBBER")


def skip(k):
    """Open waste container with sloping ends, half full."""
    x, y = 0.88, 1.35
    side = [(-1.15, 0.12), (1.15, 0.12), (1.85, y), (-1.85, y)]
    for s in (-1, 1):
        q = [(s * x, b, a) for a, b in side]
        k.face(q if s < 0 else q[::-1], "FREIGHT", par=1.0)
        q = [(s * (x - 0.03), b, a) for a, b in side]
        k.face(q[::-1] if s < 0 else q, "rust", ao=0.6)
        (z0, y0), (z1, y1) = (s * 1.15, 0.12), (s * 1.85, y)
        q = [(-x, y0, z0), (x, y0, z0), (x, y1, z1), (-x, y1, z1)]
        k.face(q if s > 0 else q[::-1], "FREIGHT", par=1.0)
        k.face(q[::-1] if s > 0 else q, "rust", ao=0.6)
        if k.lod < 2:
            k.box(s * x - 0.05, s * x + 0.05, y - 0.05, y + 0.03, -1.88, 1.88, "FREIGHT", par=1.0, tint=DULL)
            k.box(-x, x, y - 0.05, y + 0.03, s * 1.85 - 0.05, s * 1.85 + 0.05, "FREIGHT", par=1.0, tint=DULL)
            for z in (-0.6, 0.6):
                k.box(min(s * x, s * (x + 0.06)), max(s * x, s * (x + 0.06)), 0.14, y - 0.05, z - 0.05, z + 0.05, "FREIGHT", par=1.0, tint=DULL)
    k.face([(-x + 0.04, 0.85, 1.55), (x - 0.04, 0.95, 1.55), (x - 0.04, 0.80, -1.55), (-x + 0.04, 0.92, -1.55)], "gravel", tint=(0.8, 0.72, 0.62), ao=0.7)
    if k.lod < 2:
        for i in range(9 if k.lod == 0 else 4):
            with k.at(k.rng.uniform(-0.6, 0.6), 0.95, k.rng.uniform(-1.3, 1.3), k.rng.uniform(0, 6.28), k.rng.uniform(-0.5, 0.5), k.rng.uniform(-0.4, 0.4)):
                k.box(-0.5, 0.5, -0.04, 0.05, -0.08, 0.08, ("timber", "planks", "concrete", "rust")[i % 4])


# --- Heaps and stone --------------------------------------------------------------------------------------

def heap(k, r, h, code, seed, sx=1.0, sz=1.0, rough=0.12, tint=(1.0, 1.0, 1.0)):
    """Irregular pile with an angle-of-repose profile."""
    rng = np.random.default_rng(seed)
    n, m = {0: (40, 11), 1: (20, 6)}.get(k.lod, (9, 3))
    ph = rng.uniform(0, 6.28, 4)
    def at(i, j):
        a, f = i / n * 2 * np.pi, j / m
        w = 1 + 0.16 * np.sin(2 * a + ph[0]) + 0.09 * np.sin(5 * a + ph[1]) * (1 - f) + 0.05 * np.sin(9 * a + ph[2])
        rr = r * (1 - f) * w
        y = h * (1 - (1 - f) ** 1.25) - 0.12 * (j == 0) + h * rough * np.sin(3 * a + f * 7 + ph[3]) * f * (1 - f) * 2
        return np.array([rr * np.cos(a) * sx, y, rr * np.sin(a) * sz])
    def up(i, j):
        if j >= m:
            return np.array([0.0, 1.0, 0.0])
        v = np.cross(at(i, min(j + 0.4, m - 0.05)) - at(i, max(j - 0.4, 0.0)), at(i + 0.4, j) - at(i - 0.4, j))
        return v / np.linalg.norm(v) * np.sign(v[1])
    # Loose stuff has no edges: one smooth surface, its texture laid on from above. Triangles,
    # because points inside a bent square lie under it and would come out black.
    for j in range(m):
        for i in range(n):
            a, b, c, d = (i + 1, j), (i, j), (i, j + 1), (i + 1, j + 1)
            for t in ((a, b, c), (a, c, d)) if j < m - 1 else ((a, b, (0, m)),):
                p = np.array([at(*q) for q in t])
                k.face(p, code, uv=p[:, [0, 2]] * 1.15, nrm=[up(*q) for q in t], tint=tint)
    return rng


def muck_heap(k):
    heap(k, 2.2, 1.35, "straw", 5, tint=(0.42, 0.34, 0.27))


def coal_heap(k):
    heap(k, 5.0, 3.3, "coal", 6)


def gravel_heap(k):
    heap(k, 5.0, 3.1, "gravel", 7)


def scrap_heap(k):
    rng = heap(k, 3.3, 1.7, "rust", 8, rough=0.35, tint=(0.80, 0.76, 0.74))
    if k.lod < 2:
        for i in range(46 if k.lod == 0 else 16):
            a, d = rng.uniform(0, 6.28), rng.uniform(0, 2.7)
            y = 1.7 * (1 - d / 3.3) * 1.05
            with k.at(d * np.cos(a), y, d * np.sin(a), rng.uniform(0, 6.28), rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.9)):
                kind = rng.integers(4)
                c = ["rust", "corrugated_rust", "PAINT", "galvanised"][rng.integers(4)]
                if kind == 0:
                    k.box(-0.9, 0.9, -0.05, 0.05, -0.05, 0.05, "rust")
                elif kind == 1:
                    k.box(-0.6, 0.6, -0.012, 0.012, -0.4, 0.4, c)
                elif kind == 2:
                    k.lathe([(0.26, -0.3), (0.28, 0.3), (0.0, 0.3)], 9, c)
                else:
                    k.tube([(-1.1, 0, 0), (0.2, 0.1, 0.1), (1.0, 0.45, 0)], 0.05, 5, "rust")


def rock(k, r, rng, tint):
    """Broken block of stone at the origin of the frame."""
    g = (1 + 5 ** 0.5) / 2
    if k.lod == 0:
        v = np.array([(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)]) / 1.9
        f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    else:
        v = np.array([(0, 1, 0), (1, 0, 0), (0, 0, 1), (-1, 0, 0), (0, 0, -1)], float)
        f = [(0, 2, 1), (0, 3, 2), (0, 4, 3), (0, 1, 4)]
    v = v * rng.uniform(0.72, 1.15, (len(v), 1)) * r * rng.uniform((0.8, 0.55, 0.8), (1.25, 0.85, 1.1))
    for a in f:
        k.face([v[i] for i in a], "concrete", tint=np.array(tint) * rng.uniform(0.85, 1.1))


STONE = (0.86, 0.78, 0.66)


def spoil_heap(k):
    """Broken stone out of the quarry, with blocks that rolled to its foot."""
    rng = heap(k, 7.6, 4.0, "gravel", 11, sx=1.15, sz=0.92, rough=0.22, tint=(0.88, 0.76, 0.62))
    if k.lod < 3:
        for i in range((30, 14, 6)[k.lod]):
            a = rng.uniform(0, 6.28)
            f = rng.uniform(0.0, 0.55) if i % 3 else 0.0
            d = 7.4 * (1 - f) * rng.uniform(0.92, 1.12)
            y = 4.0 * (1 - (1 - f) ** 1.25)
            with k.at(d * np.cos(a) * 1.15, y - 0.05, d * np.sin(a) * 0.92, rng.uniform(0, 6.28)), k.shadeless():
                rock(k, rng.uniform(0.28, 0.85), rng, STONE)


def stone_blocks(k):
    """Sawn blocks on timbers, two high."""
    rng = np.random.default_rng(14)
    for row, (y, spots) in enumerate(((0.16, (-1.75, 0.0, 1.8)), (1.12, (-0.95, 0.95)))):
        for x in spots:
            w, h, d = rng.uniform(0.72, 0.84), rng.uniform(0.84, 0.92), rng.uniform(0.60, 0.95)
            with k.at(x, y, rng.uniform(-0.1, 0.1), rng.normal(0, 0.03)):
                k.box(-w, w, 0, h, -d, d, "concrete", tint=np.array(STONE) * rng.uniform(0.9, 1.1))
                if k.lod == 0:
                    # Drill marks along the split face.
                    for q in np.linspace(-w + 0.1, w - 0.1, 7):
                        k.box(q - 0.02, q + 0.02, 0.25, h, -d - 0.004, -d, "SOOT", skip="f", tint=(8, 7, 6))
        if k.lod < 2 and row == 0:
            for z in (-0.45, 0.45):
                k.box(-2.6, 2.7, 0.0, 0.16, z - 0.08, z + 0.08, "timber", skip="b")


# Rolled steel is dark: rust with the red taken out of it.
SCALE = (0.52, 0.66, 0.80)


def billet_stack(k):
    """Steel billets of four metres, every second layer crosswise."""
    rng = np.random.default_rng(15)
    n, t = (9, 5, 1, 1)[k.lod], 0.17
    for j in range(5):
        y = 0.12 + j * (t + 0.01)
        for i in range(n):
            q = -1.5 + 3.0 * (i + 0.5) / n
            w = 0.085 if k.lod == 0 else 1.45 / n
            off = rng.normal(0, 0.05)
            e = dict(tint=SCALE if (i + j) % 3 else (0.40, 0.55, 0.75))
            if j % 2:
                k.box(-2.0 + off, 2.0 + off, y, y + t, q - w, q + w, "rust", **e)
            else:
                k.box(q * 1.2 - w, q * 1.2 + w, y, y + t, -1.55 + off, 1.55 + off, "rust", **e)
    if k.lod < 2:
        for x in (-1.4, 0.0, 1.4):
            k.box(x - 0.08, x + 0.08, 0, 0.12, -1.6, 1.6, "timber", skip="b")


def beam_row(k):
    """Four stacks of joists along z, as they lie in a stock yard."""
    from props import beam_stack
    for i, (y, yaw) in enumerate(((0.0, 0.01), (0.15, -0.02), (-0.2, 0.015), (0.1, 0.0))):
        with k.at((i - 1.5) * 2.75, 0, y, yaw):
            if k.lod < 2:
                beam_stack(k)
            else:
                k.box(-1.02, 1.02, 0.1, 0.45, -3.7, 3.7, "rust", skip="b", tint=(0.58, 0.66, 0.74))
                k.box(-0.62, 0.62, 0.45, 1.13, -3.7, 3.7, "rust", skip="b", tint=(0.58, 0.66, 0.74))


def pipe_row(k):
    """Three stacks of pipes along z."""
    from props import pipe_stack
    for i, yaw in enumerate((0.0, 0.02, -0.015)):
        with k.at((i - 1) * 3.0, 0, (0.1, -0.15, 0.05)[i], yaw):
            if k.lod < 2:
                pipe_stack(k)
            else:
                k.face([(-1.05, 0.1, 3.0), (1.05, 0.1, 3.0), (0.3, 1.5, 3.0), (-0.3, 1.5, 3.0)], "SOOT")
                k.face([(1.05, 0.1, -3.0), (-1.05, 0.1, -3.0), (-0.3, 1.5, -3.0), (0.3, 1.5, -3.0)], "SOOT")
                for s in (-1, 1):
                    q = [(s * 1.05, 0.1, -3.0), (s * 1.05, 0.1, 3.0), (s * 0.3, 1.5, 3.0), (s * 0.3, 1.5, -3.0)]
                    k.face(q if s < 0 else q[::-1], "rust" if i != 1 else "galvanised")
                k.face([(-0.3, 1.5, 3.0), (0.3, 1.5, 3.0), (0.3, 1.5, -3.0), (-0.3, 1.5, -3.0)], "rust" if i != 1 else "galvanised")


def coil_row(k):
    """Coils of sheet steel, two high, axes along z."""
    n = {0: 20, 1: 14}.get(k.lod, 7)
    for row in (0, 1):
        for i in range(7 - row):
            if row and i in (0, 5):
                continue
            x, y = (i - 3) * 1.28 + row * 0.64, 0.64 + row * 1.10
            with k.at(x, y, -0.6 + 0.08 * ((i * 5 + row) % 3), 0, np.pi / 2, 0):
                profile = [(0.26, 0.0), (0.62, 0.0), (0.62, 1.2), (0.26, 1.2), (0.26, 0.0)] if k.lod < 2 else [(0.0, 0.0), (0.62, 0.0), (0.62, 1.2), (0.0, 1.2)]
                k.lathe(profile, n, "rust" if (i * 3 + row) % 4 == 1 else "galvanised", smooth=True)
    if k.lod < 2:
        for z in (-0.4, 0.4):
            k.box(-4.5, 4.5, 0, 0.1, z - 0.08, z + 0.08, "timber", skip="b")


def billet_row(k):
    for i in range(3):
        with k.at((i - 1) * 4.9, 0, (0.0, 0.2, -0.1)[i], (0.0, 0.03, -0.02)[i]):
            billet_stack(k)


YARD = dict(container=container, container_stack=container_stack, container_pair=container_pair, semi_flat=semi_flat, semi_box=semi_box, forklift=forklift, skip=skip, muck_heap=muck_heap, coal_heap=coal_heap,
            gravel_heap=gravel_heap, scrap_heap=scrap_heap, spoil_heap=spoil_heap, stone_blocks=stone_blocks, billet_row=billet_row, beam_row=beam_row, pipe_row=pipe_row, coil_row=coil_row)
