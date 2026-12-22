"""Pieces of fences, walls, rails and railway track. A piece runs from x = 0 to its length,
stands on y = 0 and is bent over the ground by the run shader. Lengths: s8_tables.RUNS."""
from parts import *

Z_ = np.array([0, 0, 1.0])


def wire(k, L, y, z=0.0, code="WIRE", r=0.0022):
    """Thin strand; the shader keeps it at least a pixel wide. uv.y: which edge."""
    for s in (1, -1):
        p = [(0, y, z), (L, y, z), (L, y, z), (0, y, z)] if s > 0 else [(L, y, z), (0, y, z), (0, y, z), (L, y, z)]
        k.P.append(np.array([(a, b + (-1e-3 if i < 2 else 1e-3), c) for i, (a, b, c) in enumerate(p)]) @ k.M[-1][:3, :3].T + k.M[-1][:3, 3])
        k.Q.append(k.P[-1])
        n = np.array([0, 0, 1.0 * s]) @ k.M[-1][:3, :3].T
        k.N.append(np.tile(n, (4, 1)))
        k.UV.append(np.array([(0, -1), (L, -1), (L, 1), (0, 1)], float))
        k.U2.append(np.tile([CODE[code], r * 1000], (4, 1)))
        k.C.append(np.tile([0.8, 0.8, 0.8, 1.0], (4, 1)))
        k.I.append(np.array([(0, 1, 2), (0, 2, 3)]) + k.count)
        k.count += 4


def netting(k, L, y0, y1, z=0.0, code="MESH", par=0.0):
    for s in (1, -1):
        p = [(0, y0, z), (L, y0, z), (L, y1, z), (0, y1, z)]
        k.face(p if s > 0 else p[::-1], code, uv=[(a, b) for a, b, _ in (p if s > 0 else p[::-1])], par=par)


def panel_fence(k):
    """Larch-lap panel between concrete posts."""
    L = 1.83
    k.box(-0.05, 0.05, -0.4, 1.86, -0.05, 0.05, "concrete", skip="b")
    k.box(L - 0.04, L + 0.04, -0.4, 1.84, -0.04, 0.04, "concrete", skip="b") if k.lod < 2 else None
    k.box(0.05, L - 0.04, -0.12, 0.16, -0.022, 0.022, "concrete", skip="blr")
    n = {0: 11, 1: 4}.get(k.lod, 1)
    for i in range(n):
        y0, y1 = 0.16 + 1.58 * i / n, 0.16 + 1.58 * (i + 1) / n + 0.02
        t = dict(tint=(0.92 + 0.12 * np.sin(i * 2.7),) * 3)
        a, b = 0.030, 0.014
        k.face([(0.05, y0, a), (L - 0.04, y0, a), (L - 0.04, y1, b), (0.05, y1, b)], "planks", uv=[(0.05, 0.02), (L, 0.02), (L, 0.18), (0.05, 0.18)], turn=False, shift=(i * 0.37, 0), **t)
        k.face([(L - 0.04, y0, -b), (0.05, y0, -b), (0.05, y1, -a * 0.6), (L - 0.04, y1, -a * 0.6)], "planks", uv=[(0.05, 0.02), (L, 0.02), (L, 0.18), (0.05, 0.18)], shift=(i * 0.23, 0), **t)
        if k.lod == 0:
            k.face([(0.05, y0, -b), (L - 0.04, y0, -b), (L - 0.04, y0, a), (0.05, y0, a)], "timber", ao=0.4)
    k.box(0.05, L - 0.04, 1.73, 1.77, -0.035, 0.040, "timber", skip="lr")
    if k.lod == 0:
        for x in (0.09, L / 2, L - 0.09):
            for z in (0.030, -0.045):
                k.box(x - 0.022, x + 0.022, 0.16, 1.74, z, z + 0.016, "timber", skip="tb")


def picket(k):
    L = 2.0
    k.box(-0.05, 0.05, -0.35, 1.02, -0.05, 0.05, "TRIM", skip="b")
    for y in (0.24, 0.72):
        k.box(0.0, L, y, y + 0.07, -0.02, 0.02, "TRIM", skip="lr")
    n = {0: 12, 1: 12}.get(k.lod, 0)
    if n:
        w = 0.038
        for i in range(n):
            x = 0.12 + (L - 0.2) * i / (n - 1) * 0.98
            f = [(x - w, 0.07, 0.034), (x + w, 0.07, 0.034), (x + w, 0.90, 0.034), (x, 0.97, 0.034), (x - w, 0.90, 0.034)]
            k.face(f, "TRIM")
            g = [(a, b, 0.018) for a, b, _ in f[::-1]]
            k.face(g, "TRIM")
            if k.lod == 0:
                for a, b in ((1, 2), (2, 3), (3, 4), (4, 0)):
                    k.face([(f[a][0], f[a][1], 0.034), (f[a][0], f[a][1], 0.018), (f[b][0], f[b][1], 0.018), (f[b][0], f[b][1], 0.034)], "TRIM", ao=0.8)
    else:
        for s in (1, -1):
            p = [(0, 0.1, 0.02 * s), (L, 0.1, 0.02 * s), (L, 0.92, 0.02 * s), (0, 0.92, 0.02 * s)]
            k.face(p if s > 0 else p[::-1], "MESH", uv=[(a, b) for a, b, _ in (p if s > 0 else p[::-1])], par=1.0)


def stones(k, L, h, t0, t1, code, seed, coping=True, rows=0.0):
    """Dry-stone or mortared wall: battered faces, upright coping stones."""
    rng = np.random.default_rng(seed)
    n = {0: 6, 1: 3}.get(k.lod, 1)
    for i in range(n):
        x0, x1 = L * i / n, L * (i + 1) / n
        for s in (1, -1):
            p = [(x0, -0.5, s * t0 * 1.12), (x1, -0.5, s * t0 * 1.12), (x1, h, s * t1), (x0, h, s * t1)]
            k.face(p if s > 0 else p[::-1], code)
    if coping and k.lod < 2:
        m = 11 if k.lod == 0 else 5
        x = np.linspace(0, L, m + 1)
        x[1:-1] += rng.uniform(-0.07, 0.07, m - 1)
        for a, b in zip(x[:-1], x[1:]):
            top = h + rng.uniform(0.13, 0.24)
            e = t1 + rng.uniform(-0.02, 0.05)
            lean = rng.uniform(-0.03, 0.03)
            q = dict(shift=(rng.uniform(0, 2), rng.uniform(0, 2)))
            k.face([(a + 0.01, h - 0.03, e), (b - 0.01, h - 0.03, e), (b - 0.01 + lean, top, e * 0.72), (a + 0.01 + lean, top, e * 0.72)], code, **q)
            k.face([(b - 0.01, h - 0.03, -e), (a + 0.01, h - 0.03, -e), (a + 0.01 + lean, top, -e * 0.72), (b - 0.01 + lean, top, -e * 0.72)], code, **q)
            k.face([(a + 0.01 + lean, top, e * 0.72), (b - 0.01 + lean, top, e * 0.72), (b - 0.01 + lean, top, -e * 0.72), (a + 0.01 + lean, top, -e * 0.72)], code, **q)
            if k.lod == 0:
                k.face([(b - 0.01, h - 0.03, e), (b - 0.01, h - 0.03, -e), (b - 0.01 + lean, top, -e * 0.72), (b - 0.01 + lean, top, e * 0.72)], code, ao=0.6, **q)
                k.face([(a + 0.01, h - 0.03, -e), (a + 0.01, h - 0.03, e), (a + 0.01 + lean, top, e * 0.72), (a + 0.01 + lean, top, -e * 0.72)], code, ao=0.6, **q)
        k.face([(0, h, t1), (L, h, t1), (L, h, -t1), (0, h, -t1)], code, ao=0.35)
    else:
        top = h + (0.16 if coping else 0.0)
        for s in (1, -1):
            p = [(0, h, s * t1), (L, h, s * t1), (L, top, s * t1 * 0.8), (0, top, s * t1 * 0.8)]
            if coping:
                k.face(p if s > 0 else p[::-1], code)
        k.face([(0, top, t1 * 0.8), (L, top, t1 * 0.8), (L, top, -t1 * 0.8), (0, top, -t1 * 0.8)], code)


def wall_stone(k):
    stones(k, 3.0, 0.98, 0.24, 0.18, "rubble", 1)


def wall_field(k):
    stones(k, 3.0, 1.04, 0.32, 0.21, "rubble", 2)


def brickwork(k, L, h, t, code, cope, pier=0.0, course=0.10):
    k.box(0, L, -0.5, h, -t, t, code, skip="lrbt")
    k.box(0, L, h, h + course, -t - 0.045, t + 0.045, cope, skip="lr")
    if pier:
        k.box(-pier, pier, -0.5, h + 0.06, -t - 0.09, t + 0.09, code, skip="b")
        k.box(-pier - 0.05, pier + 0.05, h + 0.06, h + 0.16, -t - 0.14, t + 0.14, cope)


def wall_low(k):
    brickwork(k, 3.0, 0.56, 0.11, "brick_red", "ashlar", 0.17)


def wall_brick(k):
    brickwork(k, 3.0, 1.72, 0.12, "brick_red", "ashlar", 0.21)


def railing(k):
    """Cast-iron railings on a stone kerb."""
    L = 2.0
    k.box(0, L, -0.4, 0.22, -0.14, 0.14, "ashlar", skip="lrb")
    iron = dict(tint=(1.6, 1.7, 1.7))
    k.box(-0.035, 0.035, 0.22, 1.32, -0.035, 0.035, "RUBBER", skip="b", **iron)
    for y in (0.34, 1.08):
        k.box(0, L, y, y + 0.035, -0.014, 0.014, "RUBBER", skip="lr", **iron)
    n = {0: 13, 1: 13}.get(k.lod, 0)
    for i in range(n):
        x = L * (i + 0.5) / n
        k.box(x - 0.009, x + 0.009, 0.22, 1.18, -0.009, 0.009, "RUBBER", skip="tb" if k.lod == 0 else "tblr", **iron)
        if k.lod == 0:
            k.lathe([(0.018, 1.17), (0.022, 1.20), (0.0, 1.28)], 4, "RUBBER", x, 0, smooth=False, **iron)
    if not n:
        for s in (1, -1):
            p = [(0, 0.22, 0), (L, 0.22, 0), (L, 1.18, 0), (0, 1.18, 0)]
            k.face(p if s > 0 else p[::-1], "MESH", uv=[(a, b) for a, b, _ in (p if s > 0 else p[::-1])], par=2.0)


def post_rail(k):
    """Two posts and three split rails."""
    L = 3.0
    for x in ((0.0, 1.5) if k.lod < 2 else (0.0,)):
        k.box(x - 0.065, x + 0.065, -0.4, 1.22, -0.05, 0.05, "timber", skip="b")
    for i, y in enumerate((0.36, 0.72, 1.06)):
        w = 0.012 * np.sin(i * 2.3)
        k.box(0.0, L, y - 0.055 + w, y + 0.055 + w, 0.05, 0.085, "timber", skip="lr" if k.lod else "")


def wire_fence(k):
    """Round posts, four strands."""
    L = 3.0
    n = {0: 8, 1: 5}.get(k.lod, 3)
    k.lathe([(0.062, -0.4), (0.055, 1.18), (0.0, 1.20)], n, "timber")
    for y in (0.30, 0.56, 0.84, 1.10):
        wire(k, L, y, 0.058)


def chain(k):
    """Chain-link on cranked concrete posts with barbed wire."""
    L = 3.0
    k.box(-0.055, 0.055, -0.4, 2.22, -0.055, 0.055, "concrete", skip="b")
    k.beam((0, 2.2, 0), (0, 2.62, 0.30), 0.09, 0.09, "concrete", up=Z_)
    netting(k, L, 0.02, 2.2, 0.06)
    for y in (0.06, 1.1, 2.18):
        wire(k, L, y, 0.064, r=0.0025)
    for t in (0.25, 0.6, 0.95):
        wire(k, L, 2.2 + 0.42 * t, 0.30 * t + 0.05)


def mesh_fence(k):
    """Welded mesh panels in green on steel posts."""
    L = 3.0
    g = dict(tint=(0.05, 0.13, 0.08))
    k.box(-0.03, 0.03, -0.4, 2.45, -0.03, 0.03, "paint_metal", skip="b", **g)
    netting(k, L, 0.05, 2.40, 0.035, par=3.0)


def guardrail(k):
    """Two-wave steel barrier; traffic on the +z side."""
    L = 4.0
    prof = [(0.44, 0.0), (0.47, 0.045), (0.53, 0.05), (0.565, 0.0), (0.60, 0.0), (0.635, 0.05), (0.695, 0.045), (0.725, 0.0)] if k.lod < 2 else [(0.44, 0.02), (0.725, 0.02)]
    for (y0, z0), (y1, z1) in zip(prof[:-1], prof[1:]):
        p = [(0, y0, 0.10 + z0), (L, y0, 0.10 + z0), (L, y1, 0.10 + z1), (0, y1, 0.10 + z1)]
        k.face(p, "galvanised")
        k.face([(x, y, z - 0.004) for x, y, z in p[::-1]], "galvanised", ao=0.8)
    for x in ((0.0, 2.0) if k.lod < 2 else (0.0,)):
        k.box(x - 0.045, x + 0.045, -0.4, 0.74, -0.05, 0.02, "galvanised", skip="b")
        if k.lod == 0:
            k.box(x - 0.06, x + 0.06, 0.48, 0.68, 0.02, 0.11, "galvanised")
            k.box(x - 0.03, x + 0.03, 0.55, 0.61, 0.149, 0.156, "REDLAMP" if False else "galvanised", tint=(1.6, 1.0, 0.3))


def track(k):
    """Five metres of railway: ballast, sleepers, rails."""
    L = 5.0
    prof = [(-2.45, -0.25), (-1.62, 0.34), (1.62, 0.34), (2.45, -0.25)]
    for (z0, y0), (z1, y1) in zip(prof[:-1], prof[1:]):
        n = 2 if k.lod < 2 else 1
        for i in range(n):
            a, b = L * i / n, L * (i + 1) / n
            k.face([(a, y0, z0), (a, y1, z1), (b, y1, z1), (b, y0, z0)], "ballast")
    m = 8
    if k.lod < 2:
        for i in range(m):
            x = L * (i + 0.5) / m
            k.box(x - 0.13, x + 0.13, 0.26, 0.42, -1.30, 1.30, "timber", skip="b", tint=(0.62 + 0.08 * np.sin(i * 1.9),) * 3)
    else:
        k.face([(0, 0.40, -1.3), (0, 0.40, 1.3), (L, 0.40, 1.3), (L, 0.40, -1.3)], "timber", tint=(0.55, 0.52, 0.5))
    for s in (-1, 1):
        z = s * 0.75
        k.box(0, L, 0.53, 0.57, z - 0.035, z + 0.035, "CHROME", skip="lrb")
        if k.lod < 2:
            k.box(0, L, 0.44, 0.53, z - 0.012, z + 0.012, "rust", skip="lrtb")
            k.box(0, L, 0.42, 0.44, z - 0.07, z + 0.07, "rust", skip="lrb")
        else:
            k.box(0, L, 0.42, 0.53, z - 0.03, z + 0.03, "rust", skip="lrtb")


ALL = {"panel": panel_fence, "picket": picket, "wall_stone": wall_stone, "wall_low": wall_low, "wall_brick": wall_brick, "railing": railing, "post_rail": post_rail, "chain": chain, "wire": wire_fence, "wall_field": wall_field,
       "guardrail": guardrail, "track": track, "mesh_fence": mesh_fence}
# Errors chosen so that a whole 128 m chunk switches at about 70 m and 190 m.
OPTIONS = {n: dict(errors=(0.05, 0.17), reach=1.6) for n in ALL}
