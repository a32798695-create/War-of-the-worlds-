"""Street furniture, farm and works clutter, masts."""
from design_places import FINGER_SIGNS, STREET_SIGNS
from industry import *
from leisure import LEISURE

Z_ = np.array([0, 0, 1.0])


def pole(k, x, z, y0, y1, r, code="TRIM", r1=None, sides=None):
    n = sides or {0: 10, 1: 6}.get(k.lod, 4)
    k.lathe([(r, y0), (r if r1 is None else r1, y1)], n, code, x, z)


def board(k, w, h, y, z, slot, back=True, code="galvanised"):
    """Free-standing lettered board facing -Z (and +Z), centred on x = 0."""
    k.box(-w / 2, w / 2, y, y + h, z - 0.012, z + 0.012, code, skip="")
    for s in (-1, 1) if back else (-1,):
        q = [(w / 2, y, z - 0.016), (-w / 2, y, z - 0.016), (-w / 2, y + h, z - 0.016), (w / 2, y + h, z - 0.016)] if s < 0 else [(-w / 2, y, z + 0.016), (w / 2, y, z + 0.016), (w / 2, y + h, z + 0.016), (-w / 2, y + h, z + 0.016)]
        k.face(q, "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)


def bin_wheeled(k):
    c = "paint_metal"
    t = dict(tint=(0.10, 0.12, 0.10))
    b, u = [(0.23, -0.24), (-0.23, -0.24), (-0.23, 0.24), (0.23, 0.24)], [(0.29, -0.34), (-0.29, -0.34), (-0.29, 0.30), (0.29, 0.30)]
    for i in range(4):
        j = (i + 1) % 4
        k.face([(b[i][0], 0.06, b[i][1]), (b[j][0], 0.06, b[j][1]), (u[j][0], 0.98, u[j][1]), (u[i][0], 0.98, u[i][1])], c, **t)
    k.box(-0.30, 0.30, 0.98, 1.03, -0.37, 0.32, c, tint=(0.13, 0.16, 0.13))
    if k.lod < 2:
        k.box(-0.27, 0.27, 1.03, 1.07, -0.30, 0.28, c, skip="b", tint=(0.13, 0.16, 0.13))
        k.tube([(-0.24, 0.94, 0.38), (0.24, 0.94, 0.38)], 0.018, 5, "RUBBER")
        for s in (-1, 1):
            with k.at(s * 0.24, 0.10, 0.24, 0, 0, -np.pi / 2 * s):
                k.lathe([(0.10, -0.03), (0.10, 0.03), (0.0, 0.03)], 10 if k.lod == 0 else 6, "RUBBER")


def gate_small(k):
    """Iron garden gate between two posts, left open."""
    for x in (-0.79, 0.79):
        k.box(x - 0.06, x + 0.06, -0.2, 1.15, -0.06, 0.06, "timber", skip="b")
        if k.lod == 0:
            k.box(x - 0.08, x + 0.08, 1.15, 1.2, -0.08, 0.08, "timber")
    with k.at(-0.72, 0, 0, 1.25):
        for y in (0.12, 0.88):
            k.box(0.01, 1.41, y, y + 0.04, -0.012, 0.012, "TRIM")
        n = {0: 12, 1: 6}.get(k.lod, 3)
        for i in range(n):
            x = -0.68 + 1.36 * i / (n - 1)
            k.box(x + 0.70, x + 0.72, 0.1, 1.0 - 0.10 * abs(x) ** 0.5, -0.01, 0.01, "TRIM", skip="b")


def lamp_street(k):
    """Steel column with a swept arm over the road (-Z)."""
    n = {0: 9, 1: 6}.get(k.lod, 4)
    k.lathe([(0.10, -0.3), (0.10, 1.1), (0.065, 1.2), (0.045, 5.6)], n, "galvanised")
    k.tube([(0, 5.6, 0), (0, 6.0, -0.06), (0, 6.25, -0.35), (0, 6.32, -0.85)], 0.032, 6 if k.lod < 2 else 3, "galvanised")
    k.box(-0.11, 0.11, 6.26, 6.38, -1.45, -0.80, "galvanised", skip="b")
    k.box(-0.085, 0.085, 6.22, 6.27, -1.40, -0.90, "LAMP", skip="t", par=1.0)
    if k.lod == 0:
        k.box(-0.06, 0.06, 0.45, 0.95, -0.108, -0.09, "galvanised", tint=(0.8, 0.8, 0.8))


def lamp_old(k):
    """Cast-iron lantern of the old town."""
    n = {0: 10, 1: 6}.get(k.lod, 4)
    k.lathe([(0.17, -0.3), (0.17, 0.25), (0.12, 0.35), (0.10, 0.9), (0.075, 1.0), (0.05, 1.1), (0.042, 3.0), (0.07, 3.05), (0.03, 3.12)], n, "TRIM", tint=(0.25, 0.3, 0.27) if False else (0.16, 0.2, 0.18))
    if k.lod < 2:
        k.box(-0.32, 0.32, 2.72, 2.75, -0.015, 0.015, "RUBBER")
    b, t = 0.10, 0.19
    for i in range(4):
        with k.at(0, 0, 0, i * np.pi / 2):
            k.face([(-b, 3.16, b), (b, 3.16, b), (t, 3.58, t), (-t, 3.58, t)], "LAMP", par=0.9)
            if k.lod == 0:
                k.beam((b, 3.14, b), (t, 3.6, t), 0.02, 0.02, "RUBBER", caps=False)
    k.box(-0.12, 0.12, 3.10, 3.16, -0.12, 0.12, "RUBBER")
    k.lathe([(0.31, 3.57), (0.12, 3.76), (0.05, 3.80), (0.04, 3.90), (0.0, 3.95)], 4, "RUBBER", smooth=False, arc=(0.125, 1.125))


def washing_line(k):
    """Two posts with a line of washing along x."""
    rng = np.random.default_rng(12)
    for x in (-3.0, 3.0):
        pole(k, x, 0, -0.3, 2.1, 0.035, "galvanised")
        k.box(x - 0.02, x + 0.02, 2.0, 2.05, -0.5, 0.5, "galvanised")
    if k.lod < 3:
        for z in (-0.45, 0.45):
            k.tube([(-3.0, 2.03, z), (0, 1.9, z), (3.0, 2.03, z)], 0.006, 3, "TRIM")
    x = -2.6
    while x < 2.3:
        w, h = rng.uniform(0.35, 1.0), rng.uniform(0.45, 1.15)
        z = -0.45
        c = [(1.7, 1.7, 1.65), (0.5, 0.7, 1.1), (1.5, 0.5, 0.45), (1.2, 1.1, 0.7), (0.4, 0.45, 0.5), (1.1, 1.5, 1.4)][rng.integers(6)]
        y = 1.94
        n = 4 if k.lod == 0 else 1
        for i in range(n):
            a, b = x + w * i / n, x + w * (i + 1) / n
            za, zb = z + 0.05 * np.sin(i * 2.1), z + 0.05 * np.sin((i + 1) * 2.1)
            q = [(a, y - h, za + 0.05), (b, y - h, zb + 0.05), (b, y, z), (a, y, z)]
            k.face(q, "canvas", tint=c)
            k.face(q[::-1], "canvas", tint=c)
        x += w + rng.uniform(0.06, 0.35)


def bale_round(k):
    n = {0: 22, 1: 12}.get(k.lod, 8)
    with k.at(-0.6, 0.72, 0, 0, 0, -np.pi / 2):
        k.lathe([(0.0, 0.0), (0.66, 0.0), (0.74, 0.06), (0.75, 0.6), (0.74, 1.14), (0.66, 1.2), (0.0, 1.2)], n, "straw")


def bale_square(k):
    k.box(-1.2, 1.2, -0.05, 0.85, -0.45, 0.45, "straw", skip="b")
    k.box(-1.15, 1.2, 0.85, 1.74, -0.42, 0.46, "straw", skip="b")
    if k.lod < 2:
        for x in (-0.8, -0.27, 0.27, 0.8):
            k.box(x - 0.012, x + 0.012, 0, 1.747, -0.456, 0.466, "RUBBER", skip="b", tint=(3, 2.5, 1.6))


def litter_bin(k):
    n = {0: 16, 1: 9}.get(k.lod, 6)
    k.lathe([(0.20, 0.0), (0.24, 0.1), (0.24, 0.82), (0.27, 0.84), (0.27, 0.90), (0.20, 0.90), (0.20, 0.5)], n, ["TRIM"] * 4 + ["TRIM", "SOOT"], tint=(0.4, 0.5, 0.42))
    if k.lod == 0:
        for i in range(16):
            a = i / 16 * 2 * np.pi
            k.beam((0.245 * np.sin(a), 0.12, 0.245 * np.cos(a)), (0.245 * np.sin(a), 0.80, 0.245 * np.cos(a)), 0.03, 0.012, "timber", up=np.array([np.sin(a), 0, np.cos(a)]), caps=False)
    k.face([(0.2 * np.sin(q), 0.72, 0.2 * np.cos(q)) for q in np.arange(8) / 8 * 2 * np.pi], "leaves")


def gravestone(k):
    n = 7 if k.lod == 0 else 4
    h, w, t = 0.95, 0.34, 0.07
    a = np.linspace(0, np.pi, n)
    top = [(w * np.cos(q), h - 0.22 + 0.22 * np.sin(q)) for q in a]
    pts = [(w, -0.25)] + top + [(-w, -0.25)]
    c = dict(tint=(0.72, 0.74, 0.70))
    with k.at(0, 0, 0, 0, 0.05, 0.03):
        k.face([(x, y, t) for x, y in pts][::1], "concrete", **c)
        k.face([(x, y, -t) for x, y in pts][::-1], "concrete", **c)
        for p, q in zip(pts[:-1], pts[1:]):
            k.face([(p[0], p[1], t), (p[0], p[1], -t), (q[0], q[1], -t), (q[0], q[1], t)], "concrete", **c)
        if k.lod == 0:
            for y in (0.60, 0.50, 0.42, 0.34):
                w2 = 0.22 if y > 0.55 else 0.17
                k.box(-w2, w2, y, y + 0.03, -t - 0.002, -t, "concrete", skip="flrtb", tint=(0.30, 0.32, 0.30))


def sign_road(k):
    """Post at a junction; its fingers are objects of their own (sign_arm)."""
    pole(k, 0, 0, -0.3, 2.7, 0.045, "TRIM")
    k.lathe([(0.08, 2.7), (0.08, 2.78), (0.0, 2.84)], 8 if k.lod < 2 else 4, "TRIM")


def sign_arm(k, place, level):
    """One finger along +X, at one of three heights. The foot of the post is the origin."""
    with k.at(0, 2.38 - level * 0.30, 0):
        tip = [(0.02, 0.0), (1.10, 0.0), (1.24, 0.13), (1.10, 0.26), (0.02, 0.26)]
        for z in (-0.014, 0.014):
            k.face([(x, y, z) for x, y in (tip if z > 0 else tip[::-1])], "TRIM")
        for a, b in zip(tip, tip[1:] + tip[:1]):
            k.face([(a[0], a[1], -0.014), (b[0], b[1], -0.014), (b[0], b[1], 0.014), (a[0], a[1], 0.014)], "TRIM")
        for s in (-1, 1):
            q = [(1.08, 0.015, -0.018), (0.05, 0.015, -0.018), (0.05, 0.245, -0.018), (1.08, 0.245, -0.018)] if s < 0 else [(0.05, 0.015, 0.018), (1.08, 0.015, 0.018), (1.08, 0.245, 0.018), (0.05, 0.245, 0.018)]
            k.face(q, "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=128 + len(STREET_SIGNS) + place)


def sign_street(k, name=0):
    for x in (-0.52, 0.52):
        k.box(x - 0.03, x + 0.03, -0.3, 0.72, -0.03, 0.03, "TRIM", skip="b")
    board(k, 1.12, 0.28, 0.42, -0.04, 128 + name)


def sign_bus(k):
    pole(k, 0, 0, -0.3, 2.6, 0.035, "galvanised")
    with k.at(0.36, 0, 0):
        board(k, 0.66, 0.17, 2.36, 0, 47, code="TRIM")
        k.box(-0.33, 0.33, 1.9, 2.34, -0.012, 0.012, "TRIM")


def sign_board(k):
    """Parish notice board."""
    for x in (-0.9, 0.9):
        k.box(x - 0.05, x + 0.05, -0.3, 2.0, -0.05, 0.05, "timber", skip="b")
    k.box(-0.85, 0.85, 0.85, 1.85, -0.04, 0.04, "timber")
    k.rect(-0.78, 0.78, 0.92, 1.78, 0.045, "planks")
    with k.at(0, 0, 0, np.pi):
        k.rect(-0.78, 0.78, 0.92, 1.78, 0.045, "planks")
        if k.lod < 2:
            rng = np.random.default_rng(3)
            for i in range(9):
                x, y = -0.62 + (i % 5) * 0.31, 1.05 if i > 4 else 1.45
                w, h = rng.uniform(0.09, 0.13), rng.uniform(0.12, 0.17)
                k.rect(x - w, x + w, y - h * 0.6, y + h, 0.05, "SIGN" if i == 2 else "plaster", tint=(1.1, 1.08, 1.0), uv=[(0, 1), (1, 1), (1, 0), (0, 0)] if i == 2 else None, par=62 if i == 2 else 0)
    gable_roof(k, -1.05, 1.05, -0.12, 0.12, 1.95, 0.12, 0.08, 0.02, "ROOF", "timber", False, ())


def barrels(k):
    n = {0: 16, 1: 9}.get(k.lod, 6)
    for x, z, c, t in ((-0.35, 0.1, "PAINT", (1, 1, 1)), (0.32, -0.12, "rust", (1, 1, 1)), (0.05, 0.62, "PAINT", (0.6, 0.6, 0.6)), (-0.55, -0.55, "rust", (0.8, 0.8, 0.8))):
        k.lathe([(0.285, 0), (0.29, 0.28), (0.305, 0.30), (0.29, 0.32), (0.29, 0.58), (0.305, 0.60), (0.29, 0.62), (0.285, 0.88), (0.265, 0.88), (0.265, 0.86), (0.0, 0.86)] if k.lod == 0 else [(0.29, 0), (0.29, 0.88), (0.0, 0.88)], n, c, x, z, tint=t)


def pallet(k, y=0.0):
    if k.lod == 0:
        for i in range(7):
            x = -0.55 + i * 1.0 / 6 * 1.0 + 0.0
            k.box(-0.6 + i * 0.183, -0.6 + i * 0.183 + 0.10, y + 0.12, y + 0.142, -0.5, 0.5, "planks")
        for z in (-0.45, 0.0, 0.45):
            k.box(-0.6, 0.6, y + 0.10, y + 0.12, z - 0.05, z + 0.05, "planks")
            for x in (-0.53, 0.0, 0.53):
                k.box(x - 0.07, x + 0.07, y + 0.02, y + 0.10, z - 0.05, z + 0.05, "planks", skip="t")
            k.box(-0.6, 0.6, y, y + 0.02, z - 0.05, z + 0.05, "planks")
    else:
        k.box(-0.6, 0.6, y, y + 0.142, -0.5, 0.5, "planks", tint=(0.75, 0.75, 0.75))


def pallet_stack(k):
    for i in range(6 if k.lod == 0 else 1):
        with k.at(0.02 * np.sin(i * 2.0), i * 0.145, 0.02 * np.cos(i * 3.0), 0.03 * np.sin(i * 1.7)):
            pallet(k) if k.lod == 0 else k.box(-0.6, 0.6, 0, 0.87, -0.5, 0.5, "planks", skip="b", tint=(0.75, 0.75, 0.75))


def crate(k, s, h):
    k.box(-s, s, 0, h, -s, s, "planks", skip="b", tint=(1.1, 1.05, 0.95))
    if k.lod == 0:
        e = 0.05
        for a, b in ((-s, -s + 2 * e), (s - 2 * e, s)):
            for f in (-1, 1):
                k.box(a, b, 0, h, min(f * s, f * (s + 0.02)), max(f * s, f * (s + 0.02)), "timber", skip="b")
                k.box(min(f * s, f * (s + 0.02)), max(f * s, f * (s + 0.02)), 0, h, a, b, "timber", skip="b")
        for y in (0.0, h - 2 * e):
            for f in (-1, 1):
                k.box(-s, s, y, y + 2 * e, min(f * s, f * (s + 0.018)), max(f * s, f * (s + 0.018)), "timber", skip="b")
                k.box(min(f * s, f * (s + 0.018)), max(f * s, f * (s + 0.018)), y, y + 2 * e, -s, s, "timber", skip="b")


def crates(k):
    with k.at(-0.35, 0, 0.1, 0.1):
        crate(k, 0.45, 0.8)
    with k.at(0.62, 0, -0.1, -0.25):
        crate(k, 0.38, 0.62)
    with k.at(-0.25, 0.8, 0.05, 0.6):
        crate(k, 0.32, 0.5)


def bollard(k):
    n = {0: 12, 1: 7}.get(k.lod, 5)
    k.lathe([(0.09, -0.2), (0.085, 0.75), (0.105, 0.78), (0.105, 0.86), (0.06, 0.95), (0.0, 0.97)], n, "RUBBER", tint=(1.5, 1.6, 1.5))
    k.lathe([(0.087, 0.60), (0.087, 0.68)], n, "TRIM", tint=(1.0, 1.0, 1.0)) if k.lod < 2 else None


def bench(k):
    """Slatted bench facing -Z."""
    for x in (-0.68, 0.68):
        k.beam((x, 0.0, -0.22), (x, 0.44, -0.20), 0.06, 0.05, "RUBBER", up=Z_)
        k.beam((x, 0.0, 0.24), (x, 0.92, 0.32), 0.06, 0.05, "RUBBER", up=Z_)
        k.beam((x, 0.42, -0.24), (x, 0.42, 0.24), 0.06, 0.05, "RUBBER")
        if k.lod == 0:
            k.tube([(x, 0.42, -0.22), (x, 0.64, -0.24), (x, 0.66, -0.02), (x, 0.62, 0.27)], 0.02, 5, "RUBBER")
    n = 5 if k.lod == 0 else 1
    for i in range(n):
        z0 = -0.24 + 0.46 * i / n
        k.box(-0.85, 0.85, 0.445, 0.475, z0, z0 + 0.46 / n - (0.015 if n > 1 else 0), "timber")
    for i in range(3 if k.lod == 0 else 1):
        y0 = 0.56 + i * 0.125
        h = 0.10 if k.lod == 0 else 0.36
        with k.at(0, y0, 0.262 + 0.02 * i):
            k.box(-0.85, 0.85, 0, h, 0, 0.03, "timber")


def container(k):
    x, z, h = 1.22, 3.03, 2.6
    k.box(-x, x, 0.08, h, -z, z, "PAINT", skip="b")
    if k.lod < 2:
        # Corrugations as thin ribs, corner posts, doors at the front.
        n = 20 if k.lod == 0 else 9
        for i in range(n):
            q = -z + 0.25 + (2 * z - 0.5) * i / (n - 1)
            for s in (-1, 1):
                k.box(min(s * x, s * (x + 0.03)), max(s * x, s * (x + 0.03)), 0.22, h - 0.16, q - 0.06, q + 0.06, "PAINT", skip="tb")
        for sx in (-1, 1):
            for sz in (-1, 1):
                k.box(sx * x - 0.05, sx * x + 0.05, 0, h + 0.02, sz * z - 0.05, sz * z + 0.05, "PAINT", tint=(0.8, 0.8, 0.8))
            for y in (0.1, h - 0.04):
                k.box(sx * x - 0.045, sx * x + 0.045, y - 0.08, y + 0.06, -z, z, "PAINT", tint=(0.8, 0.8, 0.8))
        if k.lod == 0:
            for q in (-0.85, -0.35, 0.35, 0.85):
                k.tube([(q, 0.15, -z - 0.06), (q, h - 0.1, -z - 0.06)], 0.02, 5, "galvanised")
                k.box(q - 0.03, q + 0.16, 1.05, 1.1, -z - 0.09, -z - 0.05, "galvanised")
            k.box(-0.01, 0.01, 0.12, h - 0.06, -z - 0.01, -z, "RUBBER")


def steel_coils(k):
    n = {0: 22, 1: 12}.get(k.lod, 8)
    for x, y in ((-1.2, 0.62), (0.05, 0.62), (1.3, 0.62), (-0.57, 1.70)):
        with k.at(x, y, -0.6, 0, np.pi / 2, 0):
            k.lathe([(0.26, 0.0), (0.62, 0.0), (0.62, 1.2), (0.26, 1.2), (0.26, 0.0)], n, "galvanised" if x != 0.05 else "rust", smooth=True)
    for x in (-1.85, -0.58, 0.68, 1.95):
        k.box(x - 0.1, x + 0.1, 0, 0.14, -0.7, 0.7, "timber")


def junction_box(k):
    k.box(-0.38, 0.38, 0, 1.15, -0.18, 0.18, "TRIM", skip="b", tint=(0.42, 0.5, 0.44))
    k.box(-0.41, 0.41, 1.15, 1.20, -0.21, 0.21, "TRIM", tint=(0.42, 0.5, 0.44))
    if k.lod < 2:
        k.box(-0.006, 0.006, 0.08, 1.1, -0.186, -0.18, "RUBBER", skip="f")
        k.box(0.05, 0.08, 0.55, 0.68, -0.2, -0.18, "CHROME", skip="f")
        k.box(-0.42, 0.42, -0.1, 0.06, -0.22, 0.22, "concrete", skip="b")


def water_trough(k):
    a, b, h = 1.1, 0.36, 0.55
    k.box(-a, a, 0, h, -b, b, "galvanised", skip="bt")
    k.box(-a - 0.03, a + 0.03, h - 0.03, h + 0.02, -b - 0.03, -b + 0.03, "galvanised")
    k.box(-a - 0.03, a + 0.03, h - 0.03, h + 0.02, b - 0.03, b + 0.03, "galvanised")
    k.face([(-a, h - 0.09, b), (a, h - 0.09, b), (a, h - 0.09, -b), (-a, h - 0.09, -b)], "WATER")
    if k.lod < 2:
        for x in (-0.8, 0.8):
            k.box(x - 0.06, x + 0.06, -0.1, 0.05, -b - 0.05, b + 0.05, "timber")
        k.tube([(a - 0.1, 0.0, b + 0.12), (a - 0.1, 0.72, b + 0.12), (a - 0.1, 0.72, b - 0.12), (a - 0.1, 0.62, b - 0.12)], 0.02, 5, "rust")


def gate_field(k):
    """Five-bar field gate, 3.4 m, left open."""
    w = 1.75
    for x in (-w, w):
        k.box(x - 0.09, x + 0.09, -0.4, 1.35, -0.09, 0.09, "timber", skip="b")
    with k.at(-w, 0, 0, 1.12):
        for i in range(5):
            y = 0.18 + i * 0.235
            k.box(0.12, 2 * w - 0.12, y - 0.04, y + 0.04, -0.015, 0.015, "timber")
        for x in (0.15, w, 2 * w - 0.15):
            k.box(x - 0.04, x + 0.04, 0.14, 1.18, 0.015, 0.045, "timber")
        if k.lod < 2:
            k.beam((0.15, 0.18, 0.03), (w + 0.6, 1.12, 0.03), 0.07, 0.025, "timber", up=Z_)


def heap(k, r, h, code, seed, sx=1.0, sz=1.0, lumps=(), rough=0.12):
    """Irregular pile with an angle-of-repose profile."""
    rng = np.random.default_rng(seed)
    n, m = {0: (22, 6), 1: (12, 4)}.get(k.lod, (8, 3))
    ph = rng.uniform(0, 6.28, 4)
    def at(i, j):
        a, f = i / n * 2 * np.pi, j / m
        w = 1 + 0.16 * np.sin(2 * a + ph[0]) + 0.09 * np.sin(5 * a + ph[1]) * (1 - f) + 0.05 * np.sin(9 * a + ph[2])
        rr = r * (1 - f) * w
        y = h * (1 - (1 - f) ** 1.25) - 0.12 * (j == 0) + h * rough * np.sin(3 * a + f * 7 + ph[3]) * f * (1 - f) * 2
        return np.array([rr * np.cos(a) * sx, y, rr * np.sin(a) * sz])
    for j in range(m):
        for i in range(n):
            k.face([at(i + 1, j), at(i, j), at(i, j + 1), at(i + 1, j + 1)] if j < m - 1 else [at(i + 1, j), at(i, j), at(0, m)], code)
    return rng


def muck_heap(k):
    rng = heap(k, 2.2, 1.35, "straw", 5)
    for f in k.C:
        f[:, :3] *= np.array([0.42, 0.34, 0.27])


def coal_heap(k):
    heap(k, 5.0, 3.3, "coal", 6)


def gravel_heap(k):
    heap(k, 5.0, 3.1, "gravel", 7)


def scrap_heap(k):
    rng = heap(k, 3.3, 1.7, "rust", 8, rough=0.35)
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


def beam_stack(k):
    """Rolled steel joists along z on timbers."""
    for z in (-2.6, 0, 2.6):
        k.box(-1.05, 1.05, 0, 0.12, z - 0.08, z + 0.08, "timber")
    for j in range(3):
        for i in range(5 - j):
            x = -0.84 + i * 0.42 + j * 0.21
            y = 0.12 + j * 0.34
            L = 3.8 - 0.1 * ((i * 7 + j * 3) % 4)
            if k.lod < 2:
                k.box(x - 0.17, x + 0.17, y, y + 0.03, -L, L, "rust")
                k.box(x - 0.17, x + 0.17, y + 0.30, y + 0.33, -L, L, "rust")
                k.box(x - 0.015, x + 0.015, y + 0.03, y + 0.30, -L, L, "rust", skip="tb")
            else:
                k.box(x - 0.17, x + 0.17, y, y + 0.33, -L, L, "rust", skip="b")


def pipe_stack(k):
    n = {0: 14, 1: 8}.get(k.lod, 6)
    r = 0.26
    for j in range(3):
        for i in range(4 - j):
            x, y = -0.78 + i * 0.52 + j * 0.26, r + 0.1 + j * 0.45
            with k.at(x, y, -3.0, 0, np.pi / 2, 0):
                k.lathe([(r * 0.82, 0.0), (r, 0.0), (r, 6.0), (r * 0.82, 6.0), (r * 0.82, 0.0)] if k.lod < 2 else [(0.0, 0.0), (r, 0.0), (r, 6.0), (0.0, 6.0)], n, "concrete" if False else ("rust" if (i + j) % 3 else "galvanised"))
    for z in (-2.2, 2.2):
        k.box(-1.15, 1.15, 0, 0.1, z - 0.07, z + 0.07, "timber")
        for x in (-1.12, 1.12):
            k.box(x - 0.05, x + 0.05, 0, 0.75, z - 0.05, z + 0.05, "timber")


def cable_drums(k):
    n = {0: 22, 1: 12}.get(k.lod, 8)
    for x, z, r, w, a in ((-0.7, 0.0, 0.85, 0.75, 0.2), (0.95, 0.5, 0.6, 0.55, 1.1)):
        with k.at(x, r, z, a):
            with k.at(0, 0, -w / 2, 0, np.pi / 2, 0):
                k.lathe([(0.0, 0.0), (r, 0.0), (r, 0.06), (r * 0.62, 0.06), (r * 0.62, w - 0.06), (r, w - 0.06), (r, w), (0.0, w)], n, ["planks", "timber", "planks", "RUBBER", "planks", "timber", "planks"], smooth=False)


def log_pile(k):
    n = {0: 9, 1: 6}.get(k.lod, 5)
    rng = np.random.default_rng(4)
    for j in range(4):
        for i in range(7 - j):
            r = rng.uniform(0.11, 0.17)
            x, y = -1.0 + i * 0.32 + j * 0.16, 0.15 + j * 0.27
            with k.at(x, y, -1.0 + rng.uniform(-0.08, 0.08), rng.normal(0, 0.03), np.pi / 2, 0):
                k.lathe([(0.0, 0.0), (r * 0.98, 0.0), (r, 2.0), (0.0, 2.0)], n, ["planks", "timber", "planks"], smooth=True, tint=(0.75, 0.7, 0.66))


def post_box(k):
    n = {0: 18, 1: 10}.get(k.lod, 6)
    red = dict(tint=(0.42, 0.028, 0.022))
    k.lathe([(0.25, 0.0), (0.25, 0.16), (0.22, 0.18), (0.22, 1.28), (0.27, 1.30), (0.27, 1.36), (0.20, 1.44), (0.0, 1.48)], n, ["RUBBER"] + ["paint_metal"] * 6, **red)
    if k.lod < 2:
        k.box(-0.11, 0.11, 1.10, 1.15, -0.226, -0.2, "SOOT", skip="f")
        k.box(-0.13, 0.13, 1.15, 1.17, -0.245, -0.2, "paint_metal", skip="f", **red)
        k.box(-0.09, 0.09, 0.80, 0.98, -0.225, -0.2, "plaster", skip="f", tint=(1.1, 1.1, 1.0))


def hay_feeder(k):
    """Ring feeder with loose hay."""
    n = {0: 18, 1: 10}.get(k.lod, 7)
    a = np.arange(n + 1) / n * 2 * np.pi
    for y in (0.08, 0.5, 1.1):
        k.tube([(1.0 * np.sin(q), y, 1.0 * np.cos(q)) for q in a], 0.022, 5 if k.lod == 0 else 3, "galvanised")
    for q in a[:-1]:
        k.beam((np.sin(q), 0.05, np.cos(q)), (np.sin(q), 1.1, np.cos(q)), 0.03, 0.03, "galvanised", up=np.array([np.sin(q), 0, np.cos(q)]), caps=False)
    heap(k, 0.95, 0.85, "straw", 9)


def plough_tool(k):
    """Trailed plough left in the yard."""
    k.beam((-0.7, 0.62, 1.2), (0.7, 0.62, -1.2), 0.09, 0.09, "PAINT")
    k.beam((0.7, 0.62, -1.2), (0.55, 0.5, -1.9), 0.07, 0.07, "PAINT")
    for i in range(4):
        f = i / 3
        x, z = -0.62 + 1.2 * f, 1.05 - 2.1 * f
        k.beam((x, 0.62, z), (x + 0.03, 0.12, z + 0.16), 0.05, 0.08, "PAINT")
        q = [(x - 0.02, 0.0, z - 0.18), (x + 0.10, 0.0, z + 0.30), (x + 0.34, 0.34, z + 0.40), (x + 0.10, 0.38, z - 0.02)]
        k.face(q, "galvanised", tint=(0.8, 0.8, 0.8))
        k.face(q[::-1], "galvanised", tint=(0.7, 0.7, 0.7))
    for x, z, r in ((-0.95, 0.4, 0.32), (0.95, -0.7, 0.26)):
        with k.at(x, r, z, 0, 0, -np.pi / 2):
            k.lathe([(r * 0.86, -0.04), (r, -0.04), (r, 0.04), (r * 0.86, 0.04), (r * 0.86, -0.04)], 14 if k.lod == 0 else 8, "rust")
            for i in range(6 if k.lod == 0 else 3):
                a = i / 6 * 2 * np.pi
                k.beam((0, 0, 0), (r * 0.9 * np.sin(a), 0, r * 0.9 * np.cos(a)), 0.03, 0.02, "rust", caps=False)


def platform(k):
    """12 m of railway platform; the edge faces -Z."""
    k.box(-6.0, 6.0, -0.6, 0.78, -1.9, 1.7, "brick_dark", skip="bt")
    k.box(-6.0, 6.0, 0.78, 0.90, -2.0, -1.45, "ashlar", skip="lrb")
    k.face([(-6, 0.895, 1.7), (6, 0.895, 1.7), (6, 0.895, -1.45), (-6, 0.895, -1.45)], "slabs")
    k.box(-6.0, 6.0, 0.898, 0.902, -1.40, -1.28, "TRIM", skip="blrkf", tint=(1.0, 1.0, 1.0))
    for s in (-1, 1):
        k.face([(s * 6, 0.9, 1.7), (s * 6, 0.9, -2.0), (s * 6, -0.6, -2.0), (s * 6, -0.6, 1.7)][::1 if s < 0 else -1], "brick_dark")


def lychgate(k):
    """Roofed churchyard gate, passage along z."""
    for x in (-1.35, 1.35):
        k.box(x - 0.2, x + 0.2, -0.3, 0.8, -1.1, 1.1, "rubble", skip="b")
        for z in (-0.95, 0.95):
            k.box(x - 0.09, x + 0.09, 0.8, 2.3, z - 0.09, z + 0.09, "timber", skip="tb")
            k.beam((x, 1.7, z), (x * 0.55, 2.3, z), 0.08, 0.12, "timber", up=Z_, caps=False)
        k.beam((x, 2.35, -1.3), (x, 2.35, 1.3), 0.16, 0.16, "timber")
    for z in (-0.95, 0.95):
        k.beam((-1.5, 2.34, z), (1.5, 2.34, z), 0.14, 0.16, "timber")
    slopes(k, -1.45, 1.45, -1.35, 1.35, 2.45, 1.35, 0.4, 0.15, 0.09)
    for z in (-1.3, 1.3):
        with k.at(0, 0, z, np.pi if z < 0 else 0):
            k.face([(-1.4, 2.45, 0), (1.4, 2.45, 0), (0, 3.7, 0)], "planks")
    if k.lod < 2:
        for s in (-1, 1):
            for i in range(5):
                x = s * (0.15 + i * 0.23)
                k.box(x - 0.045, x + 0.045, 0.12, 1.15, -0.02, 0.02, "timber")
            for y in (0.3, 0.9):
                k.box(min(s * 0.05, s * 1.15), max(s * 0.05, s * 1.15), y, y + 0.09, 0.02, 0.05, "timber")


def pole_wood(k):
    """Wooden pole; the line runs along z, crossarm along x at 7.72 m."""
    n = {0: 9, 1: 6}.get(k.lod, 4)
    k.lathe([(0.14, -0.6), (0.095, 8.2), (0.0, 8.28)], n, "timber", tint=(0.8, 0.75, 0.7))
    k.box(-0.9, 0.9, 7.50, 7.62, 0.08, 0.18, "timber")
    if k.lod < 3:
        for x in (-0.75, 0.75, -0.42, 0.42):
            if k.lod < 2:
                k.lathe([(0.012, 7.6), (0.02, 7.66), (0.045, 7.68), (0.03, 7.72), (0.045, 7.75), (0.0, 7.79)], 7 if k.lod == 0 else 4, "plaster", x, 0.13, tint=(1.3, 1.35, 1.35))
            else:
                k.box(x - 0.03, x + 0.03, 7.62, 7.78, 0.10, 0.16, "plaster")
        for s in (-1, 1):
            k.beam((s * 0.62, 7.52, 0.13), (0, 7.05, 0.1), 0.025, 0.04, "galvanised", caps=False, up=Z_)
    if k.lod == 0:
        k.box(-0.10, 0.10, 1.75, 2.0, -0.15, -0.13, "SIGN", skip="lrtbf") if False else None


def pylon(k):
    """Lattice tower; the line runs along z, arms along x."""
    H = 36.2
    half = lambda y: 3.1 + (0.62 - 3.1) * min(y / 18.0, 1.0) ** 0.92 if y < 18 else 0.62 - 0.25 * (y - 18) / (H - 18)
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    at = lambda i, y: np.array([legs[i][0] * half(y), y, legs[i][1] * half(y)])
    lv = [0, 4.6, 8.4, 11.6, 14.2, 16.3, 18.0, 19.8, 21.6, 23.2, 24.8, 26.4, 28.0, 29.6, 31.2, 33.0, 34.6]
    if k.lod >= 2:
        lv = [0, 8.4, 14.2, 18.0, 21.6, 26.4, 31.2, 34.6]
    t = 0.17
    for i in range(4):
        for a, b in zip(lv[:-1], lv[1:]):
            s = t * (1.0 if a < 18 else 0.72)
            k.beam(at(i, a), at(i, b), s, s, "galvanised", up=Z_, caps=False)
        k.beam(at(i, 34.6), (0, H, 0), 0.09, 0.09, "galvanised", up=Z_, caps=False)
        if k.lod < 2:
            p = at(i, 0)
            k.box(p[0] - 0.45, p[0] + 0.45, -0.8, 0.25, p[2] - 0.45, p[2] + 0.45, "concrete", skip="b")
    for a, b in zip(lv[:-1], lv[1:]):
        for i in range(4):
            j = (i + 1) % 4
            k.beam(at(i, a), at(j, b), 0.075, 0.075, "galvanised", caps=False)
            if k.lod < 2:
                k.beam(at(j, a), at(i, b), 0.075, 0.075, "galvanised", caps=False)
                k.beam(at(i, b), at(j, b), 0.075, 0.075, "galvanised", caps=False)
    for y, r in ((21.6, 4.4), (26.4, 6.0), (31.2, 4.0)):
        for s in (-1, 1):
            tip = np.array([s * r, y + 1.35, 0])
            w0, w1 = half(y + 1.2), half(y + 2.6)
            for z in (-1, 1):
                lo, up = np.array([s * w0, y + 1.2, z * w0]), np.array([s * w1, y + 2.6, z * w1])
                k.beam(lo, tip, 0.10, 0.10, "galvanised", caps=False)
                k.beam(up, tip, 0.085, 0.085, "galvanised", caps=False)
                if k.lod < 2:
                    for f in (0.3, 0.6):
                        k.beam(lo + (tip - lo) * f, up + (tip - up) * f, 0.05, 0.05, "galvanised", caps=False, up=Z_)
                        k.beam(lo + (tip - lo) * (f - 0.3), up + (tip - up) * f, 0.05, 0.05, "galvanised", caps=False, up=Z_)
            insulator(k, s * r, y, 0, 1.35, 0.14)
    if k.lod < 2:
        with k.at(0, 0, 0):
            for i, s in ((0, -1), (2, 1)):
                pass
        with k.at(0, 2.2, -half(2.2) - 0.05):
            board(k, 0.9, 0.225, 0, 0, 43)


ALL = dict(bin_wheeled=bin_wheeled, gate_small=gate_small, lamp_street=lamp_street, lamp_old=lamp_old, washing_line=washing_line, bale_round=bale_round, bale_square=bale_square, litter_bin=litter_bin, gravestone=gravestone, sign_road=sign_road,
           sign_bus=sign_bus, sign_board=sign_board, barrels=barrels, pallet_stack=pallet_stack, crates=crates, bollard=bollard, bench=bench, container=container, steel_coils=steel_coils, junction_box=junction_box,
           water_trough=water_trough, gate_field=gate_field, muck_heap=muck_heap, coal_heap=coal_heap, gravel_heap=gravel_heap, scrap_heap=scrap_heap, beam_stack=beam_stack, pipe_stack=pipe_stack, cable_drums=cable_drums, log_pile=log_pile,
           post_box=post_box, hay_feeder=hay_feeder, plough_tool=plough_tool, platform=platform, lychgate=lychgate, pole_wood=pole_wood, pylon=pylon)
ALL.update(LEISURE)
OPTIONS = dict(bandstand=dict(errors=(0.035, 0.12)), allotment_a=dict(errors=(0.03, 0.10)), allotment_b=dict(errors=(0.03, 0.10)), allotment_c=dict(errors=(0.03, 0.10)), pylon=dict(errors=(0.07, 0.25)), container=dict(errors=(0.035, 0.12)), platform=dict(errors=(0.03, 0.1)), lychgate=dict(errors=(0.035, 0.11)), coal_heap=dict(errors=(0.05, 0.15)), gravel_heap=dict(errors=(0.05, 0.15)))
ALL.update({f"sign_street_{i}": lambda k, i=i: sign_street(k, i) for i in range(len(STREET_SIGNS))})
ALL.update({f"sign_arm_{p * 3 + l}": lambda k, p=p, l=l: sign_arm(k, p, l) for p in range(len(FINGER_SIGNS)) for l in range(3)})
