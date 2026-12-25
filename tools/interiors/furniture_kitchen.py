"""Kitchens and bathrooms. A kitchen is a run: units side by side along a wall under one worktop."""
import numpy as np

from furniture import books, cup, front, knob, mirror, piece, plate, pull, vase

TOP, DEEP = 0.90, 0.60


def tap(k, x, y, z, reach=0.17, high=0.20, code="CHROME", pillars=False):
    k.lathe([(0.020, y), (0.020, y + 0.012), (0.012, y + 0.02), (0.011, y + high * 0.6)], 8, code, x, z)
    t = np.linspace(0, np.pi, 6)
    path = [(x, y + high * 0.6, z)] + [(x, y + high * 0.75 + np.sin(q) * high * 0.25, z + reach / 2 - np.cos(q) * reach / 2) for q in t] + [(x, y + high * 0.62, z + reach)]
    k.tube(path, 0.0085, 7, code)
    for s in (-1, 1):
        if pillars:
            k.lathe([(0.016, y), (0.012, y + 0.05), (0.022, y + 0.055), (0.024, y + 0.075), (0.012, y + 0.085), (0.0, y + 0.085)], 8, code, x + s * 0.075, z)
        else:
            k.tube([(x, y + 0.045, z), (x + s * 0.05, y + 0.050, z + 0.012)], 0.006, 5, code)


@piece
def run(k, units=(("doors", 0.6), ("sink", 1.0), ("drawers", 0.5)), code="UNIT", style="panel", handle="knob", splash=0.46, left=True, right=True):
    """units: (kind, width) from left to right, the first starts at the origin. Kinds: doors, open_doors, drawers,
    sink, cooker, washer, fridge_low, gap, corner. left, right: whether that end can be seen."""
    x = 0.0
    total = sum(u[1] for u in units)
    tops = []                                   # stretches of worktop
    start = 0.0
    z = DEEP - 0.02
    for kind, w in units:
        a, b = x, x + w
        if kind not in ("cooker", "gap", "washer", "fridge_low"):
            k.box(a, b, 0.0, 0.10, 0.02, DEEP - 0.07, code, skip="btk", ao=0.6)
            k.rbox(a + 0.001, b - 0.001, 0.10, TOP - 0.035, 0.0, z, code, 0.002, skip="kt")
        if kind == "doors":
            n = 1 if w < 0.62 else 2
            for i in range(n):
                p, q = a + w * i / n, a + w * (i + 1) / n
                front(k, p, q, TOP - 0.18, TOP - 0.045, z, code, "plain", handle, 0)
                front(k, p, q, 0.105, TOP - 0.185, z, code, style, handle, 1 if i == 0 else -1)
        elif kind == "open_doors":
            # A cupboard one can open: dark inside, a shelf with pans.
            k.rect(a + 0.02, b - 0.02, 0.12, TOP - 0.19, z + 0.0004, "BLACK", ao=0.3)
            k.box(a + 0.02, b - 0.02, 0.40, 0.415, z, z + 0.006, "WHITE", skip="k", ao=0.6)
            for i in range(3):
                c = a + w * (0.25 + 0.25 * i)
                k.rect(c - 0.05, c + 0.05, 0.415, 0.50 + 0.03 * (i % 2), z + 0.003, ("STEEL", "COPPER", "CHINA_A")[i], ao=0.6)
                k.rect(c - 0.05, c + 0.05, 0.125, 0.25 - 0.03 * (i % 2), z + 0.003, ("GREEN", "CARD", "BLUE")[i], ao=0.5)
            front(k, a, b, TOP - 0.18, TOP - 0.045, z, code, "plain", handle, 0)
            with k.part("cupboard", a + 0.002, 0.0, z + 0.007, -1.75) as m:
                front(m, 0.0, w - 0.002, 0.105, TOP - 0.185, 0.0, code, style, handle, 1)
                m.box(0.004, w - 0.006, 0.107, TOP - 0.187, -0.0006, 0.0, "WHITE", skip="lrtbf")
            k.use("cupboard", b - 0.04, TOP - 0.28, z + 0.03)
        elif kind == "drawers":
            y = [0.105, 0.36, 0.55, 0.715, TOP - 0.045]
            for i in range(4):
                front(k, a, b, y[i], y[i + 1] - 0.005, z, code, "plain", handle, 0)
        elif kind == "sink":
            k.spot("stand", a + w * 0.4, 0.0, z + 0.36, np.pi)
            for i in range(2):
                front(k, a + w * i / 2, a + w * (i + 1) / 2, 0.105, TOP - 0.185, z, code, style, handle, 1 if i == 0 else -1)
            k.rbox(a + 0.003, b - 0.003, TOP - 0.18, TOP - 0.047, z, z + 0.018, code, 0.004, skip="k")
        elif kind == "corner":
            front(k, a, b, 0.105, TOP - 0.045, z, code, style, handle, 1)
        elif kind == "washer":
            washing_machine(k, a + 0.004, b - 0.004)
        elif kind == "fridge_low":
            k.rbox(a + 0.006, b - 0.006, 0.02, TOP - 0.045, 0.01, DEEP - 0.045, "APPLIANCE", 0.008)
            fridge_inside(k, a + 0.03, b - 0.03, 0.07, TOP - 0.08, DEEP - 0.0446)
            with k.part("fridge", a + 0.008, 0.0, DEEP - 0.037, -1.7) as m:
                m.rbox(0.0, w - 0.014, 0.04, TOP - 0.05, 0.0, 0.045, "APPLIANCE", 0.010)
                m.box(w - 0.05, w - 0.03, 0.55, 0.78, 0.045, 0.060, "GREY", skip="k")
            k.use("fridge", b - 0.05, 0.66, DEEP + 0.02)
        if kind == "cooker":
            cooker(k, a + 0.004, b - 0.004)
        if kind in ("cooker", "gap"):
            if a > start:
                tops.append((start, a))
            start = b
        x = b
    if start < total:
        tops.append((start, total))
    # Worktop with holes for the sinks.
    x, sinks = 0.0, []
    for kind, w in units:
        if kind == "sink":
            sinks.append((x, x + w))
        x += w
    for a, b in tops:
        spans, p = [], a
        for s in sinks:
            if not a <= s[0] < b:
                continue
            spans.append((p, s[0] + 0.03))
            sink(k, s[0], s[1])
            p = s[1] - 0.03
            k.rbox(s[0] + 0.029, s[1] - 0.029, TOP - 0.035, TOP, 0.0, 0.055, "WORKTOP", 0.001, skip="lrkf", g="x")
            k.rbox(s[0] + 0.029, s[1] - 0.029, TOP - 0.035, TOP, DEEP - 0.055, DEEP + 0.02, "WORKTOP", 0.005, skip="lrk", g="x")
        spans.append((p, b))
        for p, q in spans:
            if q - p > 0.004:
                skip = ("" if (p <= 1e-6 and left) or p > a else "l") + ("" if (q >= total - 1e-6 and right) or q < b else "r")
                k.rbox(p, q, TOP - 0.035, TOP, 0.0, DEEP + 0.02, "WORKTOP", 0.005, skip="k" + skip, g="x")
    if splash:
        k.rbox(0.0, total, TOP - 0.02, TOP + splash, 0.0, 0.008, "TILE_KITCHEN", 0.002, skip="kb")
    k.top = TOP
    k.solid(0.0, total, 0.0, TOP, 0.0, DEEP, True)
    k.clear = 0.6


def sink(k, a, b):
    """Steel sink with a drainer, lowered into the top."""
    y, z0, z1 = TOP, 0.055, DEEP - 0.055
    lay = "STEEL"
    k.rbox(a + 0.02, b - 0.02, y - 0.002, y + 0.004, z0 - 0.012, z1 + 0.012, lay, 0.002, skip="bt")
    bx0, bx1 = a + 0.06, a + 0.06 + min(0.40, (b - a) * 0.46)
    bz0, bz1, deep = z0 + 0.04, z1 - 0.03, 0.16
    for x0, x1, p, q in ((a + 0.02, bx0, z0 - 0.012, z1 + 0.012), (bx0, bx1, z0 - 0.012, bz0), (bx0, bx1, bz1, z1 + 0.012)):
        k.face([(x0, y + 0.004, q), (x1, y + 0.004, q), (x1, y + 0.004, p), (x0, y + 0.004, p)], lay)
    # The bowl, a little narrower below.
    s = 0.025
    t = [(bx0, bz0), (bx1, bz0), (bx1, bz1), (bx0, bz1)]
    u = [(bx0 + s, bz0 + s), (bx1 - s, bz0 + s), (bx1 - s, bz1 - s), (bx0 + s, bz1 - s)]
    for i in range(4):
        j = (i + 1) % 4
        k.face([(t[i][0], y + 0.004, t[i][1]), (u[i][0], y - deep, u[i][1]), (u[j][0], y - deep, u[j][1]), (t[j][0], y + 0.004, t[j][1])], lay, ao=0.75)
    k.face([(p[0], y - deep, p[1]) for p in u[::-1]], lay, ao=0.6)
    k.cyl((bx0 + bx1) / 2, (bz0 + bz1) / 2, 0.028, y - deep, y - deep + 0.002, 12, "GREY")
    n = 9
    xs = np.linspace(bx1, b - 0.02, 4)
    zs = np.linspace(z0 - 0.012, z1 + 0.012, n * 2 + 1)
    P = np.array([[(x, y + 0.004 - (0.004 if (j % 2 and 0 < i < 3) else 0.0), z) for j, z in enumerate(zs)] for i, x in enumerate(xs)])
    k.grid(P, lay, flip=True)
    tap(k, (bx0 + bx1) / 2, y + 0.004, z0 + 0.012, 0.19, 0.22)
    k.use("tap", (bx0 + bx1) / 2, y + 0.10, z0 + 0.19)


def washing_machine(k, a, b):
    x, h, z = (a + b) / 2, TOP - 0.045, DEEP - 0.03
    k.rbox(a, b, 0.02, h, 0.02, z, "APPLIANCE", 0.008)
    k.picture(a + 0.02, b - 0.02, h - 0.115, h - 0.015, z + 0.0006, "FACES", 5, part=(0, 0.0, 1, 0.30))
    k.box(a + 0.01, b - 0.01, h - 0.125, h - 0.121, z, z + 0.002, "GREY", skip="k")
    with k.at(x, 0.40, z, 0.0, np.pi / 2):
        k.lathe([(0.20, 0.0), (0.205, 0.022), (0.175, 0.030), (0.150, 0.016)], 24, "CHROME")
        k.lathe([(0.152, 0.016), (0.11, 0.036), (0.0, 0.044)], 20, "DARKGLASS")
    k.box(x + 0.165, x + 0.20, 0.38, 0.42, z + 0.02, z + 0.034, "GREY", skip="k")


def cooker(k, a, b):
    x, h, z = (a + b) / 2, 0.90, DEEP
    w = b - a
    k.rbox(a, b, 0.10, h - 0.10, 0.02, z - 0.03, "APPLIANCE", 0.006)
    k.box(a + 0.01, b - 0.01, 0.0, 0.10, 0.05, z - 0.08, "BLACK", skip="bt")
    k.rbox(a, b, h - 0.10, h, 0.02, z, "APPLIANCE", 0.008)
    k.picture(a + 0.015, b - 0.015, h - 0.092, h - 0.012, z + 0.0006, "FACES", 0, part=(0, 0, 1, 0.20))
    for i in range(5):
        with k.at(a + 0.08 + i * (w - 0.16) / 4, h - 0.055, z, 0.0, np.pi / 2):
            k.lathe([(0.020, 0.0), (0.017, 0.022), (0.0, 0.024)], 10, "BLACK")
    # Oven door of glass, a rail with a tea towel, a drawer below.
    k.rbox(a + 0.006, b - 0.006, 0.30, h - 0.115, z - 0.03, z - 0.004, "APPLIANCE", 0.006, skip="k")
    k.rect(a + 0.07, b - 0.07, 0.38, h - 0.21, z - 0.0035, "DARKGLASS")
    k.rbox(a + 0.006, b - 0.006, 0.115, 0.29, z - 0.03, z - 0.004, "APPLIANCE", 0.006, skip="k")
    k.tube([(a + 0.05, h - 0.155, z), (a + 0.05, h - 0.155, z + 0.035), (b - 0.05, h - 0.155, z + 0.035), (b - 0.05, h - 0.155, z)], 0.008, 7, "CHROME")
    with k.at(x + 0.06, 0, 0):
        w2 = 0.13
        P = np.array([[(-w2 + 2 * w2 * i / 6, y, z + zz + 0.004 * np.sin(i * 1.7) * (y < h - 0.17)) for y, zz in ((h - 0.52, 0.050), (h - 0.35, 0.049), (h - 0.17, 0.046), (h - 0.142, 0.036), (h - 0.17, 0.023), (h - 0.40, 0.020))] for i in range(7)])
        k.grid(P, "TEATOWEL", both=True)
    # Four rings with grids.
    k.face([(a + 0.03, h + 0.001, z - 0.03), (b - 0.03, h + 0.001, z - 0.03), (b - 0.03, h + 0.001, 0.06), (a + 0.03, h + 0.001, 0.06)], "STEEL")
    for sx in (-1, 1):
        for zz, r in ((0.18, 0.045), (0.42, 0.055)):
            cx = x + sx * w * 0.22
            k.lathe([(r, h), (r * 0.9, h + 0.014), (r * 0.55, h + 0.018), (0.0, h + 0.018)], 12, "IRON", cx, zz)
            for q in range(2):
                c, s = (0.095, 0.004) if q == 0 else (0.004, 0.095)
                k.box(cx - c, cx + c, h + 0.022, h + 0.030, zz - s, zz + s, "IRON")
            for q in range(4):
                c, s = np.cos(q * np.pi / 2) * 0.092, np.sin(q * np.pi / 2) * 0.092
                k.box(cx + c - 0.004, cx + c + 0.004, h, h + 0.024, zz + s - 0.004, zz + s + 0.004, "IRON", skip="bt")
    k.rbox(a, b, h, h + 0.05, 0.0, 0.03, "APPLIANCE", 0.005)
    kettle(k, x - w * 0.22, h + 0.030, 0.42)


def kettle(k, x, y, z, code="STEEL"):
    k.lathe([(0.0, y), (0.085, y), (0.095, y + 0.03), (0.085, y + 0.10), (0.055, y + 0.145), (0.030, y + 0.150), (0.030, y + 0.156), (0.0, y + 0.162)], 16, code, x, z)
    k.lathe([(0.0, y + 0.16), (0.012, y + 0.165), (0.014, y + 0.18), (0.0, y + 0.188)], 8, "BLACK", x, z)
    t = np.linspace(0, np.pi, 8)
    k.tube([(x - np.cos(q) * 0.070, y + 0.12 + np.sin(q) * 0.115, z) for q in t], 0.0085, 6, "BLACK")
    k.tube([(x + 0.075, y + 0.06, z), (x + 0.115, y + 0.095, z), (x + 0.135, y + 0.135, z)], [0.022, 0.015, 0.011], 8, code)


@piece
def kettle_electric(k):
    k.cyl(0, 0, 0.075, 0.0, 0.02, 14, "BLACK")
    k.lathe([(0.072, 0.02), (0.078, 0.06), (0.066, 0.20), (0.060, 0.215), (0.0, 0.225)], 16, "APPLIANCE")
    k.tube([(-0.062, 0.20, 0), (-0.105, 0.20, 0), (-0.115, 0.13, 0), (-0.095, 0.05, 0), (-0.074, 0.05, 0)], 0.011, 6, "APPLIANCE")
    k.tube([(0.060, 0.175, 0), (0.095, 0.205, 0)], [0.022, 0.012], 8, "APPLIANCE")


@piece
def wall_units(k, units=(0.5, 0.5), h=0.70, y=1.42, code="UNIT", style="panel", handle="knob"):
    x, d = 0.0, 0.30
    total = sum(units)
    k.rbox(0.0, total, y, y + h, 0.0, d, code, 0.003, skip="k")
    for i, w in enumerate(units):
        n = 1 if w < 0.62 else 2
        for j in range(n):
            front(k, x + w * j / n, x + w * (j + 1) / n, y + 0.005, y + h - 0.005, d, code, style, None)
            hx = x + w * (j + 1) / n - 0.035 if (i + j) % 2 == 0 else x + w * j / n + 0.035
            if handle == "knob":
                knob(k, hx, y + 0.07, d + 0.018)
            else:
                pull(k, hx, y + 0.10, d + 0.018, 0.10, "CHROME" if handle == "bar" else "BRASS", True)
        x += w
    k.rbox(-0.015, total + 0.015, y + h, y + h + 0.035, 0.0, d + 0.035, code, 0.010, skip="k")
    k.rbox(0.0, total, y - 0.025, y, d - 0.03, d + 0.004, code, 0.004)
    k.solid(0.0, total, y, y + h, 0.0, d)


@piece
def shelf(k, w=0.9, y=1.45, d=0.20, code="WOOD_C", things="kitchen", rows=1, seed=0):
    """Open shelf on brackets and what stands there."""
    rng = np.random.default_rng(seed + 60)
    for r in range(rows):
        yy = y + r * 0.34
        k.rbox(-w / 2, w / 2, yy, yy + 0.022, 0.0, d, code, 0.004)
        for s in (-1, 1):
            xx = s * (w / 2 - 0.10)
            k.box(xx - 0.010, xx + 0.010, yy - 0.15, yy, 0.0, 0.018, "IRON", skip="k")
            k.box(xx - 0.010, xx + 0.010, yy - 0.018, yy, 0.0, d - 0.03, "IRON", skip="k")
            k.beam((xx, yy - 0.13, 0.012), (xx, yy - 0.012, d - 0.05), 0.014, 0.010, "IRON")
        if things == "books":
            books(k, -w / 2 + 0.04, w / 2 - rng.uniform(0.05, 0.25), yy + 0.022, 0.02, 0.23, 0.16, rng)
            continue
        x, z = -w / 2 + 0.07, d * 0.5
        while x < w / 2 - 0.06:
            pick = rng.integers(6)
            if pick == 0:
                jar(k, x, yy + 0.022, z, 0.042, 0.14, ["SOIL", "BREAD", "YELLOW", "PAPERW"][int(rng.integers(4))])
                x += 0.105
            elif pick == 1:
                k.picture(x - 0.04, x + 0.04, yy + 0.022, yy + 0.142, z + 0.05, "PAPERS", int([9, 10, 8][int(rng.integers(3))]))
                k.box(x - 0.04, x + 0.04, yy + 0.022, yy + 0.142, z - 0.03, z + 0.0498, "CARD", skip="bf")
                x += 0.10
            elif pick == 2:
                tin(k, x, yy + 0.022, z, int(rng.integers(4)))
                x += 0.085
            elif pick == 3:
                with k.at(x, yy + 0.022, z, rng.uniform(-1, 1)):
                    cup(k, "CHINA_A" if rng.random() < 0.6 else "CHINA_B")
                x += 0.12
            elif pick == 4:
                vase(k, x, yy + 0.022, z, 0.16, "POT")
                x += 0.13
            else:
                x += 0.05


def jar(k, x, y, z, r, h, inside="SOIL"):
    k.lathe([(0.0, y), (r, y), (r, y + h * 0.80), (r * 0.8, y + h * 0.88)], 12, inside, x, z)
    k.cyl(x, z, r * 0.9, y + h * 0.86, y + h, 12, "CORK" if int(x * 100) % 2 else "BRASS")


def tin(k, x, y, z, label=0, r=0.037, h=0.105):
    """Round tin with a label from the sheet of papers, turned twice round."""
    n = 12
    u0 = label * 0.0625
    for i in range(n):
        d = [np.array([np.sin(t), 0, np.cos(t)]) for t in (i / n * 2 * np.pi, (i + 1) / n * 2 * np.pi)]
        a, b = u0 + 0.0625 * (i % 6) / 6, u0 + 0.0625 * (i % 6 + 1) / 6
        k.face([(x + d[0][0] * r, y, z + d[0][2] * r), (x + d[1][0] * r, y, z + d[1][2] * r), (x + d[1][0] * r, y + h, z + d[1][2] * r), (x + d[0][0] * r, y + h, z + d[0][2] * r)], "PAPERS",
               uv=[(a, 0.996), (b, 0.996), (b, 0.754), (a, 0.754)], nrm=[d[0], d[1], d[1], d[0]])
    k.cyl(x, z, r * 0.97, y + h - 0.001, y + h, n, "STEEL")


def fridge_inside(k, x0, x1, y0, y1, z):
    """What one sees behind the door: white, shelves, a few things in colours."""
    k.rect(x0, x1, y0, y1, z, "WHITE", ao=0.6)
    y = y0 + 0.02
    row = 0
    while y < y1 - 0.18:
        k.box(x0, x1, y, y + 0.008, z, z + 0.006, "GREY", skip="k")
        n = int((x1 - x0) / 0.12)
        for j in range(n):
            c = x0 + (x1 - x0) * (j + 0.5) / n
            h = 0.05 + 0.045 * ((row * 2 + j) % 3)
            k.rect(c - 0.042, c + 0.042, y + 0.008, y + 0.008 + h, z + 0.003, ["GREEN", "YELLOW", "PAPERW", "RED", "BLUE"][(row * 2 + j) % 5], ao=0.85)
        y += 0.21
        row += 1


@piece
def fridge(k, h=1.45, w=0.56, code="APPLIANCE", magnets=True):
    x, d = w / 2, 0.58
    k.rbox(-x, x, 0.03, h, 0.02, d - 0.066, code, 0.012)
    k.box(-x + 0.02, x - 0.02, 0.0, 0.03, 0.05, d - 0.08, "BLACK", skip="bt")
    split = h * 0.68 if h > 1.2 else h - 0.02
    fridge_inside(k, -x + 0.03, x - 0.03, 0.07, split - 0.03, d - 0.0655)
    with k.part("fridge", -x + 0.001, 0.0, d - 0.058, -1.85) as m:
        m.rbox(0.0, w - 0.002, 0.045, split - 0.006, 0.0, 0.058, code, 0.014)
        m.rbox(w - 0.055, w - 0.030, split - 0.34, split - 0.06, 0.058, 0.080, "GREY", 0.006, skip="k")
        if magnets:
            m.picture(0.10, 0.24, 0.62, 0.80, 0.0592, "PAPERS", 2)
            m.picture(0.27, 0.40, 0.56, 0.73, 0.0592, "PAPERS", 1)
            m.box(0.16, 0.18, 0.79, 0.81, 0.0592, 0.066, "RED", skip="k")
            m.box(0.32, 0.34, 0.72, 0.74, 0.0592, 0.066, "GREEN", skip="k")
    if h > 1.2:
        k.rbox(-x + 0.001, x - 0.001, split + 0.002, h - 0.004, d - 0.066, d, code, 0.014, skip="k")
        k.rbox(x - 0.055, x - 0.030, split + 0.05, split + 0.24, d, d + 0.022, "GREY", 0.006, skip="k")
    k.use("fridge", x - 0.045, split - 0.20, d + 0.02)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d, True)
    k.clear = 0.6


@piece
def range_cooker(k, w=1.0, code="UNIT"):
    """Cast iron, always warm, two lids on top."""
    x, h, d = w / 2, 0.88, 0.62
    k.rbox(-x, x, 0.08, h - 0.03, 0.0, d - 0.04, code, 0.012)
    k.box(-x + 0.02, x - 0.02, 0.0, 0.08, 0.02, d - 0.07, "BLACK", skip="bt")
    k.rbox(-x - 0.01, x + 0.01, h - 0.03, h, 0.0, d, "IRON", 0.010)
    for sx in (-1, 1):
        for y0, y1 in ((0.13, 0.42), (0.45, 0.74)):
            a, b = sorted((sx * 0.04, sx * (x - 0.05)))
            k.rbox(a, b, y0, y1, d - 0.04, d - 0.012, code, 0.012, skip="k")
            pull(k, (a + b) / 2 - sx * 0.12, (y0 + y1) / 2 + 0.05, d - 0.012, 0.09, "CHROME", True)
        k.lathe([(0.165, h), (0.17, h + 0.015), (0.15, h + 0.045), (0.05, h + 0.060), (0.0, h + 0.062)], 20, "CHROME", sx * w * 0.24, d * 0.52)
        k.tube([(sx * w * 0.24 - 0.05, h + 0.055, d * 0.52 + 0.10), (sx * w * 0.24, h + 0.075, d * 0.52 + 0.17), (sx * w * 0.24 + 0.05, h + 0.055, d * 0.52 + 0.10)], 0.007, 6, "BLACK")
    k.tube([(-x + 0.02, h - 0.07, d), (-x + 0.02, h - 0.07, d + 0.05), (x - 0.02, h - 0.07, d + 0.05), (x - 0.02, h - 0.07, d)], 0.012, 8, "CHROME")
    kettle(k, 0.0, h, 0.20, "COPPER")
    k.rbox(-x, x, h, h + 0.55, 0.0, 0.008, "TILE_KITCHEN", 0.002, skip="kb")
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d, True)


@piece
def hood(k, w=0.6, y=1.50):
    x = w / 2
    k.rbox(-x, x, y, y + 0.05, 0.0, 0.48, "APPLIANCE", 0.006)
    f, b = [(-x, 0.0), (x, 0.0), (x, 0.48), (-x, 0.48)], [(-0.13, 0.0), (0.13, 0.0), (0.13, 0.26), (-0.13, 0.26)]
    for i in range(1, 4):
        j = (i + 1) % 4
        k.face([(f[j][0], y + 0.05, f[j][1]), (f[i][0], y + 0.05, f[i][1]), (b[i][0], y + 0.28, b[i][1]), (b[j][0], y + 0.28, b[j][1])], "APPLIANCE")
    k.box(-0.13, 0.13, y + 0.28, 2.38, 0.0, 0.26, "APPLIANCE", skip="ktb")
    k.solid(-x, x, y, y + 0.28, 0.0, 0.45)


@piece
def boiler(k):
    k.rbox(-0.21, 0.21, 1.30, 2.02, 0.0, 0.30, "WHITE", 0.010)
    k.picture(-0.19, 0.19, 1.335, 1.43, 0.3006, "FACES", 11, part=(0, 0.0, 1, 0.26))
    for i, c in enumerate(("COPPER", "COPPER", "WHITE", "COPPER")):
        k.tube([(-0.14 + i * 0.09, 1.30, 0.10), (-0.14 + i * 0.09, 0.95 if i < 3 else 1.02, 0.10), (-0.14 + i * 0.09, 0.93 if i < 3 else 1.0, 0.0)], 0.0085, 6, c)
    k.solid(-0.21, 0.21, 1.30, 2.02, 0.0, 0.30)


@piece
def draining_rack(k):
    for z in (-0.09, 0.0, 0.09):
        k.tube([(-0.19, 0.035, z), (0.19, 0.035, z)], 0.003, 4, "WHITE", smooth=False)
    for i in range(9):
        x = -0.17 + i * 0.042
        k.tube([(x, 0.10, -0.10), (x, 0.030, -0.09), (x, 0.030, 0.09), (x, 0.10, 0.10)], 0.0026, 4, "WHITE", smooth=False)
    for i, r in enumerate((0.115, 0.115, 0.095, 0.095)):
        with k.at(-0.14 + i * 0.042, 0.032, 0.0, np.pi / 2, -0.12):
            plate(k, r, "CHINA_A" if i % 2 else "CHINA_B")
    with k.at(0.11, 0.035, 0.03, 0.6, np.pi):
        cup(k, "CHINA_A", hang=True)
    with k.at(0.13, 0.035, -0.06, -0.6, np.pi):
        cup(k, "CHINA_B", hang=True)


@piece
def toaster(k):
    k.cushion(-0.14, 0.14, 0.01, 0.185, -0.075, 0.075, "STEEL", 0.035, 0.004, 5, 0.6)
    for z in (-0.028, 0.028):
        k.box(-0.095, 0.095, 0.186, 0.1885, z - 0.012, z + 0.012, "BLACK", skip="b")
    k.box(0.14, 0.158, 0.10, 0.118, -0.018, 0.018, "BLACK")
    k.box(-0.13, 0.13, 0.0, 0.015, -0.065, 0.065, "BLACK", skip="bt")


@piece
def bread_bin(k, code="CREAM"):
    t = np.linspace(0, np.pi / 2, 9)
    P = np.array([[(x, 0.02 + 0.17 * np.sin(q), -0.02 + 0.13 * np.cos(q)) for q in t] for x in (-0.19, 0.19)])
    k.grid(P, code)
    k.box(-0.19, 0.19, 0.0, 0.19, -0.12, -0.02, code, skip="fb")
    k.box(-0.19, 0.19, 0.0, 0.02, -0.02, 0.11, code, skip="kb")
    for s in (-1, 1):
        pts = [(s * 0.19, 0.02, -0.02)] + [(s * 0.19, 0.02 + 0.17 * np.sin(q), -0.02 + 0.13 * np.cos(q)) for q in t]
        k.face(pts[::-1] if s > 0 else pts, code)
    k.rbox(-0.05, 0.05, 0.055, 0.070, 0.105, 0.122, "WOOD_C", 0.004)


@piece
def fruit(k, code="CHINA_A"):
    k.lathe([(0.0, 0.004), (0.055, 0.0), (0.06, 0.012), (0.12, 0.045), (0.145, 0.085), (0.137, 0.085), (0.11, 0.050), (0.0, 0.022)], 16, code)
    t = np.linspace(-np.pi / 2, np.pi / 2, 6)
    for x, z, y, r, c in ((-0.05, 0.03, 0.075, 0.038, "APPLE"), (0.045, 0.045, 0.075, 0.037, "RED"), (0.0, -0.055, 0.075, 0.039, "ORANGE"), (0.07, -0.02, 0.080, 0.037, "ORANGE"), (0.0, 0.01, 0.115, 0.037, "APPLE"), (-0.07, -0.035, 0.080, 0.036, "RED")):
        k.lathe([(np.cos(q) * r, y + np.sin(q) * r * 0.93) for q in t], 10, c, x, z)
        k.tube([(x, y + r * 0.85, z), (x + 0.004, y + r * 1.15, z)], 0.0018, 3, "WOOD_A")


@piece
def loaf(k, code="WOOD_C"):
    k.rbox(-0.17, 0.17, 0.0, 0.018, -0.11, 0.11, code, 0.005)
    k.cushion(-0.12, 0.05, 0.018, 0.10, -0.05, 0.05, "BREAD", 0.045, 0.010, 5, 0.6)
    for i in range(2):
        with k.at(0.105 + i * 0.03, 0.022 + i * 0.004, 0.0, 0.0, 0.0, -1.35):
            k.rbox(-0.004, 0.004, -0.045, 0.045, -0.045, 0.045, "BREAD", 0.003)
    k.box(-0.02, 0.10, 0.018, 0.021, 0.075, 0.095, "STEEL")
    k.rbox(0.10, 0.17, 0.018, 0.032, 0.072, 0.096, "BLACK", 0.004)


@piece
def place_setting(k, food=False):
    """Plate, knife and fork, a mug: somebody was in the middle of breakfast. Lies on a table, sitter at +z."""
    with k.at(0, 0, 0, 0.0, -np.pi / 2):
        with k.at(0, -0.12, 0):
            plate(k, 0.12, "CHINA_A")
    for s, w in ((-1, 0.010), (1, 0.008)):
        k.box(s * 0.155 - w, s * 0.155 + w, 0.0, 0.003, -0.09, 0.10, "STEEL", skip="b")
    with k.at(0.17, 0.0, -0.14, 0.7):
        full_cup(k, "CHINA_B")
    if food:
        with k.at(-0.02, 0.018, 0.01, 0.4):
            k.rbox(-0.05, 0.05, 0.0, 0.014, -0.045, 0.045, "BREAD", 0.004)


def full_cup(k, code):
    cup(k, code)
    k.face([(0.034 * np.sin(q), 0.070, 0.034 * np.cos(q)) for q in np.arange(10) / 10 * 2 * np.pi], "SOIL")


@piece
def teapot(k, code="CHINA_B"):
    k.lathe([(0.0, 0.0), (0.045, 0.0), (0.085, 0.035), (0.090, 0.07), (0.065, 0.115), (0.040, 0.125), (0.0, 0.135)], 16, code)
    k.lathe([(0.0, 0.132), (0.012, 0.138), (0.013, 0.150), (0.0, 0.158)], 8, code)
    k.tube([(0.080, 0.05, 0), (0.120, 0.075, 0), (0.145, 0.118, 0)], [0.020, 0.013, 0.010], 8, code)
    t = np.linspace(-1.3, 1.3, 7)
    k.tube([(-0.080 - 0.042 * np.cos(q), 0.068 + 0.040 * np.sin(q), 0) for q in t], 0.008, 6, code)


@piece
def pans(k, n=3):
    """Hanging from a rail."""
    k.tube([(-0.32, 1.75, 0.045), (0.32, 1.75, 0.045)], 0.008, 6, "IRON")
    for s in (-1, 1):
        k.box(s * 0.30 - 0.012, s * 0.30 + 0.012, 1.735, 1.765, 0.0, 0.05, "IRON", skip="k")
    for i in range(n):
        x, r = -0.22 + i * 0.22, 0.095 - i * 0.012
        with k.at(x, 1.72, 0.05):
            k.tube([(0, 0.035, 0.0), (0, 0.0, 0.0), (0, -0.16, 0.005)], 0.007, 5, "BLACK")
            with k.at(0, -0.16 - r, 0.005, 0.0, np.pi / 2):
                k.lathe([(0.0, -0.002), (r, 0.0), (r, 0.055), (r * 0.95, 0.055), (r * 0.94, 0.008), (0.0, 0.006)], 16, "COPPER" if i != 1 else "STEEL")


@piece
def bin_(k, code="STEEL"):
    k.lathe([(0.0, 0.0), (0.12, 0.0), (0.135, 0.05), (0.14, 0.42)], 16, code)
    k.lathe([(0.145, 0.42), (0.145, 0.45), (0.10, 0.50), (0.0, 0.515)], 16, "BLACK")
    k.box(-0.04, 0.04, 0.015, 0.03, 0.12, 0.17, "BLACK")
    k.solid(-0.14, 0.14, 0.0, 0.5, -0.14, 0.14)


# --- Bathroom ----------------------------------------------------------------------------------------------------------

def oval(n, rx, rz, y, zc, sq):
    """Ring between a circle and a box."""
    a = np.arange(n + 1) / n * 2 * np.pi
    c, s = np.cos(a), np.sin(a)
    r = (np.abs(c) ** sq + np.abs(s) ** sq) ** (-1 / sq)
    return np.column_stack([c * r * rx, np.full(n + 1, y), zc + s * r * rz])


def skin(k, rings, code, end=True):
    """Hull through rings from the outside in."""
    k.grid(np.array(rings).transpose(1, 0, 2)[::-1], code)
    if end:
        k.face([tuple(p) for p in rings[-1][:-1]][::-1], code, ao=0.8)


def shower_head(k, x, top=1.95):
    k.tube([(x, 1.02, 0.03), (x, top, 0.03)], 0.010, 6, "CHROME")
    k.tube([(x, top - 0.07, 0.04), (x + 0.11, top - 0.05, 0.10)], [0.012, 0.014], 7, "WHITE")
    k.lathe([(0.0, top - 0.10), (0.03, top - 0.095), (0.045, top - 0.085), (0.030, top - 0.05), (0.0, top - 0.045)], 12, "WHITE", x + 0.14, 0.115)


@piece
def bath(k, l=1.68, w=0.72, shower=True, curtain=True, code="SUITE", side="WALL_BATH", tiled=True):
    """Long side at the wall, taps at the left end."""
    x, h, c, rim, n = l / 2, 0.54, w / 2, 0.055, 40
    skin(k, [oval(n, x - 0.004, c - 0.004, h - 0.035, c, 40), oval(n, x, c, h - 0.010, c, 40), oval(n, x - 0.012, c - 0.012, h, c, 40), oval(n, x - rim, c - rim, h, c, 6), oval(n, x - rim - 0.02, c - rim - 0.02, h - 0.015, c, 5),
             oval(n, x - rim - 0.07, c - rim - 0.05, 0.28, c, 4), oval(n, x - 0.20, c - 0.13, 0.135, c, 3.4)], code)
    k.rect(-x + 0.01, x - 0.01, 0.0, h - 0.03, w - 0.02, side)
    for s in (-1, 1):
        q = [(s * (x - 0.01), 0, w - 0.02), (s * (x - 0.01), 0, 0), (s * (x - 0.01), h - 0.03, 0), (s * (x - 0.01), h - 0.03, w - 0.02)]
        k.face(q if s > 0 else q[::-1], side)
    tx = -x + 0.11
    with k.at(tx, h, c, np.pi / 2):
        tap(k, 0.0, 0.0, -0.055, 0.13, 0.12, pillars=True)
    k.cyl(-x + 0.33, c, 0.025, 0.136, 0.139, 12, "CHROME")
    if tiled:
        k.rbox(-x, x, h - 0.01, 2.05 if shower else 1.2, 0.0, 0.008, "TILE_BATH", 0.002, skip="kb")
    if shower:
        shower_head(k, -x + 0.05)
        k.tube([(-x + 0.13, h + 0.05, 0.10), (-x + 0.20, h + 0.16, 0.06), (-x + 0.13, 1.1, 0.045), (-x + 0.10, 1.6, 0.05), (-x + 0.12, 1.88, 0.07)], 0.006, 5, "CHROME")
    if curtain:
        k.tube([(-x, 2.02, w - 0.01), (x, 2.02, w - 0.01)], 0.011, 6, "CHROME")
        k.curtain(-x + 0.02, -x + 0.52, 0.36, 2.0, w - 0.015, "CURTAIN_C", 7, 0.045, 5, 5)
    for px, pz, r, hh, cc in ((x - 0.10, 0.09, 0.028, 0.17, "GREEN"), (x - 0.18, 0.06, 0.025, 0.14, "BLUE"), (x - 0.09, 0.17, 0.022, 0.11, "YELLOW")):
        k.cyl(px, pz, r, h, h + hh, 10, cc)
        k.cyl(px, pz, r * 0.5, h + hh, h + hh + 0.025, 8, "WHITE")
    k.rbox(-0.12, -0.04, h, h + 0.024, 0.012, 0.05, "SOAP", 0.008)
    k.solid(-x, x, 0.0, h, 0.0, w)
    k.use("bath", tx + 0.05, h + 0.12, c)
    k.spot("hide", 0.0, 0.14, c, np.pi / 2)
    k.top = h


@piece
def basin(k, code="SUITE", cabinet=False, cup_=True):
    n, y = 28, 0.84
    rings = [oval(n, 0.10, 0.09, y - 0.20, 0.13, 2.6), oval(n, 0.20, 0.17, y - 0.12, 0.19, 2.6), oval(n, 0.275, 0.225, y - 0.03, 0.225, 3.4), oval(n, 0.28, 0.23, y, 0.225, 3.4), oval(n, 0.27, 0.22, y + 0.008, 0.225, 3.4),
             oval(n, 0.205, 0.145, y + 0.004, 0.255, 2.6), oval(n, 0.185, 0.128, y - 0.03, 0.255, 2.6), oval(n, 0.10, 0.07, y - 0.115, 0.25, 2.6)]
    for r in rings:
        r[:, 2] = np.maximum(r[:, 2], 0.0)
    skin(k, rings, code)
    if cabinet:
        k.rbox(-0.27, 0.27, 0.08, y - 0.06, 0.0, 0.34, "WHITE", 0.005, skip="kt")
        for i in range(2):
            front(k, -0.27 + 0.27 * i, 0.27 * i, 0.09, y - 0.07, 0.34, "WHITE", "panel", "knob", 1 if i == 0 else -1)
        k.box(-0.24, 0.24, 0.0, 0.08, 0.02, 0.28, "WHITE", skip="bt")
    else:
        k.lathe([(0.115, 0.0), (0.105, 0.04), (0.075, 0.18), (0.075, 0.50), (0.10, y - 0.17)], 14, code, 0.0, 0.13)
    tap(k, 0.0, y + 0.006, 0.055, 0.10, 0.11, pillars=True)
    k.rbox(0.17, 0.235, y + 0.008, y + 0.026, 0.05, 0.095, "SOAP", 0.008)
    if cup_:
        k.lathe([(0.0, y + 0.012), (0.028, y + 0.008), (0.032, y + 0.10), (0.029, y + 0.10), (0.026, y + 0.014)], 10, "CHINA_A", -0.20, 0.07)
        for i, c in enumerate(("RED", "BLUE")):
            k.tube([(-0.20 + 0.008 * i, y + 0.03, 0.07), (-0.215 + 0.035 * i, y + 0.19, 0.065 + 0.01 * i)], 0.004, 4, c)
    k.rbox(-0.30, 0.30, y + 0.012, y + 0.32, 0.0, 0.008, "TILE_BATH", 0.002, skip="kb")
    k.solid(-0.28, 0.28, 0.55, y + 0.05, 0.0, 0.45)
    k.solid(-0.13, 0.13, 0.0, 0.55, 0.0, 0.26)
    k.use("tap", 0.0, y + 0.09, 0.12)
    k.top = y
    k.clear = 0.5


@piece
def toilet(k, code="SUITE", low=True, paper=True):
    n = 26
    skin(k, [oval(n, 0.115, 0.20, 0.0, 0.38, 2.3), oval(n, 0.105, 0.19, 0.06, 0.38, 2.3), oval(n, 0.105, 0.17, 0.18, 0.38, 2.3), oval(n, 0.165, 0.225, 0.33, 0.43, 2.3), oval(n, 0.18, 0.235, 0.385, 0.44, 2.3), oval(n, 0.178, 0.233, 0.395, 0.44, 2.3)], code, False)
    seat = "WHITE" if low else "WOOD_A"
    skin(k, [oval(n, 0.185, 0.24, 0.395, 0.445, 2.3), oval(n, 0.190, 0.245, 0.405, 0.445, 2.3), oval(n, 0.188, 0.243, 0.432, 0.445, 2.3), oval(n, 0.172, 0.225, 0.440, 0.445, 2.3)], seat)
    k.rbox(-0.10, 0.10, 0.20, 0.40, 0.17, 0.26, code, 0.02)
    y0 = 0.40 if low else 1.75
    k.rbox(-0.20, 0.20, y0, y0 + 0.34, 0.0, 0.185, code, 0.018, skip="k")
    k.rbox(-0.21, 0.21, y0 + 0.34, y0 + 0.37, 0.0, 0.20, code, 0.010, skip="k")
    if low:
        k.tube([(-0.15, y0 + 0.30, 0.185), (-0.15, y0 + 0.30, 0.205), (-0.08, y0 + 0.295, 0.21)], 0.007, 6, "CHROME")
    else:
        k.tube([(0, y0, 0.09), (0, 0.42, 0.06), (0, 0.36, 0.18)], 0.018, 8, "COPPER")
        k.tube([(0.17, y0 + 0.05, 0.14), (0.17, y0 - 0.45, 0.14)], 0.002, 4, "BRASS")
        k.lathe([(0.0, y0 - 0.55), (0.018, y0 - 0.53), (0.012, y0 - 0.45), (0.0, y0 - 0.44)], 8, "WHITE", 0.17, 0.14)
    if paper:
        with k.at(0.36, 0.68, 0.0):
            k.box(-0.075, 0.075, 0.03, 0.045, 0.0, 0.03, "CHROME", skip="k")
            with k.at(-0.055, 0.0, 0.06, 0.0, 0.0, -np.pi / 2):
                k.cyl(0, 0, 0.052, 0.0, 0.11, 14, "PAPERW", bottom=True)
            k.rect(-0.053, 0.053, -0.12, 0.0, 0.1115, "PAPERW")
        k.lathe([(0.0, 0.0), (0.055, 0.0), (0.05, 0.12), (0.035, 0.13), (0.008, 0.14), (0.008, 0.38), (0.0, 0.39)], 10, "WHITE", -0.32, 0.12)
    k.solid(-0.19, 0.19, 0.0, 0.45, 0.0, 0.68)
    k.solid(-0.21, 0.21, y0, y0 + 0.37, 0.0, 0.20)
    if low:
        k.use("toilet", -0.10, y0 + 0.30, 0.22)
    else:
        k.use("toilet", 0.17, y0 - 0.50, 0.14)
    k.spot("sit", 0.0, 0.0, 0.84)
    k.clear = 0.5


@piece
def shower(k, w=0.80):
    """Tray in a corner: wall behind and at the left; glass in front and at the right."""
    k.rbox(0.0, w, 0.0, 0.12, 0.0, w, "SUITE", 0.015, skip="b")
    k.rbox(0.0, w, 0.12, 2.05, 0.0, 0.008, "TILE_BATH", 0.002, skip="kb")
    k.face([(0.004, 0.12, w), (0.004, 0.12, 0.0), (0.004, 2.05, 0.0), (0.004, 2.05, w)], "TILE_BATH")
    for a, b in (((0.0, w - 0.01), (w - 0.01, w - 0.01)), ((w - 0.01, w - 0.01), (w - 0.01, 0.0))):
        for y in (0.13, 1.92):
            k.beam((a[0], y, a[1]), (b[0], y, b[1]), 0.02, 0.025, "CHROME")
        k.beam((b[0], 0.13, b[1]), (b[0], 1.92, b[1]), 0.022, 0.022, "CHROME", up=np.array([1.0, 0, 0]))
        p0, p1 = np.array([a[0], 0.14, a[1]]), np.array([b[0], 0.14, b[1]])
        k.screens.append(("glass", [list(k._place(*p)) for p in (p0, p1, p1 + (0, 1.77, 0), p0 + (0, 1.77, 0))]))
    k.rbox(w / 2 - 0.09, w / 2 + 0.09, 1.08, 1.32, 0.0, 0.08, "WHITE", 0.010, skip="k")
    shower_head(k, w / 2 + 0.16)
    k.tube([(w / 2 + 0.03, 1.09, 0.05), (w / 2 + 0.06, 0.85, 0.06), (w / 2 + 0.14, 1.2, 0.05), (w / 2 + 0.16, 1.88, 0.09)], 0.006, 5, "CHROME")
    k.solid(0.0, w, 0.0, 2.0, 0.0, w)


@piece
def bath_cabinet(k, w=0.46, h=0.55, y=1.28):
    k.rbox(-w / 2, w / 2, y, y + h, 0.0, 0.13, "WHITE", 0.006, skip="k")
    mirror(k, -w / 2 + 0.015, w / 2 - 0.015, y + 0.015, y + h - 0.015, 0.134)
    k.solid(-w / 2, w / 2, y, y + h, 0.0, 0.13)


@piece
def towel_rail(k, w=0.60, y=1.05, codes=("TOWEL_A", "TOWEL_B")):
    for s in (-1, 1):
        k.box(s * w / 2 - 0.012, s * w / 2 + 0.012, y - 0.012, y + 0.012, 0.0, 0.08, "CHROME", skip="k")
    k.tube([(-w / 2, y, 0.07), (w / 2, y, 0.07)], 0.009, 7, "CHROME")
    for i, c in enumerate(codes):
        a = -w / 2 + 0.05 + i * (w * 0.5)
        long = 0.52 - 0.14 * i
        P = np.array([[(x, yy, zz + 0.006 * np.sin(j * 1.9 + i)) for yy, zz in ((y - long, 0.085), (y - long / 2, 0.086), (y - 0.01, 0.084), (y + 0.012, 0.070), (y - 0.01, 0.056), (y - long * 0.8, 0.052))] for j, x in enumerate(np.linspace(a, a + w * 0.40, 7))])
        k.grid(P, c, both=True)
    k.solid(-w / 2, w / 2, y - 0.5, y + 0.02, 0.0, 0.10)


@piece
def laundry(k):
    k.lathe([(0.0, 0.0), (0.19, 0.0), (0.21, 0.10), (0.225, 0.50)], 14, "WICKER")
    k.lathe([(0.235, 0.50), (0.235, 0.53), (0.10, 0.56), (0.0, 0.565)], 14, "WICKER")
    k.cushion(-0.20, 0.10, 0.50, 0.56, 0.05, 0.24, "TOWEL_B", 0.03, 0.02, 4, 0.5, 0.01)
    k.solid(-0.23, 0.23, 0.0, 0.56, -0.23, 0.23)


@piece
def bathmat(k, w=0.75, d=0.48, code="TOWEL_A"):
    P = np.array([[(x, 0.012 + 0.003 * np.sin(x * 20 + z * 9), z) for z in np.linspace(d / 2, -d / 2, 5)] for x in np.linspace(-w / 2, w / 2, 7)])
    k.grid(P, code)
    k.box(-w / 2, w / 2, 0.0, 0.011, -d / 2, d / 2, code, skip="bt")


@piece
def airing_cupboard(k, w=0.75, h=2.05):
    k.rbox(-w / 2, w / 2, 0.0, h, 0.0, 0.03, "JOINERY", 0.004, skip="kb")
    for i in range(2):
        a, b = -w / 2 + 0.04 + (w - 0.08) * i / 2, -w / 2 + 0.04 + (w - 0.08) * (i + 1) / 2
        front(k, a, b, 0.06, h - 0.06, 0.03, "JOINERY", "panel", "knob", 1 if i == 0 else -1)
    k.solid(-w / 2, w / 2, 0.0, h, 0.0, 0.05)
