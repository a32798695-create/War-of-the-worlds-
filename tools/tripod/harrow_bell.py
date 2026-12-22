"""The bell of the Harrow: hull, furnace slits, shutters and emitter.

Glow groups: 0..7 slits (azimuth 45 degrees apart, 2 faces the front), 8
emitter core, 9 resonator rings.
"""
import math

import numpy as np

import harrow_spec as H
from harrow_leg import chipped, clamps, loom
from meshkit import CERAMIC, COPPER, GLOW, IRON, STEEL, TAU, Rx, Ry, Rz, T, circle, fillet_path, offset, round_poly, spline

UP = Rx(-math.pi / 2)
OCT = math.pi / 8
SEC = 1 / math.cos(OCT)
_A = np.array(H.HULL)[:, 0]
_Y = np.array(H.HULL)[:, 1]
# Shutter profile from the lip to the keel: (apothem, height)
PETAL = np.array([(H.LIP_R, H.LIP_Y - 0.05), (5.78, 15.5), (4.95, 14.0), (3.3, 12.45), (H.KEEL_R, H.KEEL_Y)])


def apothem(y):
    return np.interp(y, _Y, _A)


def joints():
    out = [("gimbal", (0, H.PIVOT_Y, 0), 0.0), ("bell", (0, H.PIVOT_Y, 0), 0.0), ("rotor", (0, H.LIP_Y, 0), 0.0),
           ("mount", (0, H.LIP_Y, 0), 0.0), ("emitter", (0, H.EMITTER_Y, 0), 0.0)]
    for i in range(4):
        a = i * math.pi / 2
        out.append(("shutter_%d" % i, (H.LIP_R * math.cos(a), H.LIP_Y, -H.LIP_R * math.sin(a)), 0.0))
    return out


def face(y0, y1, out=0.0):
    """Frame of one hull face seen from azimuth 0: x across, y up the slope,
    z outward. Origin on the centre line at height y0. Also half widths."""
    a0, a1 = apothem(y0), apothem(y1)
    ln = math.hypot(a1 - a0, y1 - y0)
    sy = np.array((a1 - a0, y1 - y0, 0)) / ln
    x = np.array((0, 0, -1.0))
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2] = x, sy, np.cross(x, sy)
    m[:3, 3] = np.array((a0, y0, 0)) + m[:3, 2] * out
    return m, ln, a0 * math.tan(OCT), a1 * math.tan(OCT)


ROWS = [(27.55, 29.75), (24.95, 27.4), (22.35, 24.8), (20.0, 22.2), (17.95, 19.85)]
SLIT = (19.3, 29.0)


def hull(k):
    with k.use(bone="bell", soot=0.45):
        with k.at(UP):
            prof = [(a - 0.3, y) for a, y in H.HULL]
            k.lathe([(r * SEC, y) for r, y in prof] + [(0, 31.0)], 0.0, facets=8, start=OCT)
            # Sound bow: the heavy rim the shutters hang from.
            k.lathe([(q * SEC, y) for q, y in ((5.5, 16.65), (6.12, 16.65), (6.48, 16.92), (6.48, 17.4), (6.24, 17.6), (6.0, 17.95), (5.5, 17.95), (5.5, 16.65))], 0.05, facets=8, start=OCT)
            k.lathe([(q * SEC, y) for q, y in ((6.48, 17.05), (6.6, 17.08), (6.6, 17.22), (6.48, 17.25))], 0.0, facets=8, start=OCT)
        for i in range(8):
            with k.at(Ry(i * TAU / 8)):
                side(k, i)
            with k.at(Ry(i * TAU / 8 + OCT)):
                corner(k, i)
        top(k)
        inside(k)


def side(k, i):
    s0, s1 = SLIT
    # Slit: two jambs in the radial plane, glow strip behind cooling fins.
    ys = np.unique(np.concatenate([np.linspace(s0, s1, 9 if k.d < 2 else 4), [y for y in _Y if s0 < y < s1]]))
    prof = np.array([(apothem(y), y) for y in ys])
    half = 0.17
    for s in (1, -1):
        p = np.concatenate([prof + (0.2, 0), (prof - (0.42, 0))[::-1]])
        k.plate(p, *sorted((s * half, s * (half + 0.085))), 0.0, sup=0)
        # Bolted flange that clamps the plates to the jamb.
        q = np.concatenate([prof + (0.13, 0), (prof + (0.04, 0))[::-1]])
        k.plate(q, *sorted((s * (half + 0.085), s * (half + 0.24))), 0.0, sup=0)
        if k.d == 0:
            n = 15
            yy = np.linspace(s0 + 0.25, s1 - 0.25, n)
            k.bolts([(apothem(y) + 0.13, y, s * (half + 0.165)) for y in yy], (1, 0.05, 0), 0.042)
    for y, sg in ((s0, -1), (s1, 1)):
        a = apothem(y)
        k.box(0.62, 0.3, 0.86, 0.03, a - 0.1, y + sg * 0.1, 0)
        k.bolts([(a + 0.21, y + sg * 0.1, z) for z in (-0.28, 0.28)], (1, 0, 0), 0.05, washer=True)
    with k.use(mat=GLOW, glow=i, soot=0.0):
        g = np.stack([np.stack([prof[:, 0] - 0.3, prof[:, 1], np.full(len(prof), z)], 1) for z in (half, -half)], 1)
        uv = np.stack([np.tile([0, 0.34], (len(prof), 1)), np.repeat(prof[:, 1:2], 2, 1)], -1)
        k.grid(g, uv, None)
    if k.d < 2:
        n = 22 if k.d == 0 else 9
        for y in np.linspace(s0 + 0.3, s1 - 0.3, n):
            a = apothem(y)
            with k.at(T(a - 0.08, y, 0), Rz(-0.5)):
                k.box(0.24, 0.045 if k.d == 0 else 0.1, half * 2, 0.0)
    # Ceramic plates in five rows, split by the slit, with open joints.
    for j, (y0, y1) in enumerate(ROWS):
        m, ln, w0, w1 = face(y0, y1, 0.0)
        with k.at(m):
            r = 0.27  # half width kept clear for the corner rib
            for s in (1, -1):
                inner0 = inner1 = half + 0.29
                if y1 <= s0 + 0.5:  # below the slit the plates close up
                    inner0 = inner1 = 0.035
                p = np.array([(s * inner0, 0), (s * (w0 - r), 0), (s * (w1 - r), ln), (s * inner1, ln)])
                p = p if s > 0 else p[::-1]
                lift = 0.045 * (j % 2)
                with k.use(mat=CERAMIC, soot=0.10 + 0.05 * (4 - j)):
                    k.plate(chipped(k, p, 0.24), -0.05 + lift, 0.15 + lift, 0.035, back=False)
                if k.d == 0:
                    c = p.mean(0)
                    k.bolts([(*(c + (q - c) * 0.72), 0.15 + lift) for q in p], (0, 0, 1), 0.054)
            # Iron ribs and stringers visible in the joints.
            if k.d < 2:
                k.box(w1 * 2 - 0.3, 0.2, 0.2, 0.0, 0, ln + 0.07, -0.16)
    # Shoulder: one curved-in plate above the slit.
    m, ln, w0, w1 = face(29.9, 30.62)
    with k.at(m), k.use(mat=CERAMIC, soot=0.35):
        k.plate(chipped(k, np.array([(-w0 + 0.27, 0), (w0 - 0.27, 0), (w1 - 0.27, ln), (-w1 + 0.27, ln)]), 0.18), -0.05, 0.13, 0.03, back=False)
    # Sound bow: bolts, drain holes and a name-plate sized hatch on four faces.
    if k.d == 0:
        w = 6.48 * math.tan(OCT)
        k.bolt_row((6.6, 17.15, -w + 0.3), (6.6, 17.15, w - 0.3), 10, (1, 0, 0), 0.07)
        if i % 2:
            m, ln, w0, w1 = face(17.95, 19.85)
            with k.at(m, T(w0 * 0.5, 0.95, 0.2)):
                k.plate(round_poly(np.array([(-0.42, -0.42), (0.42, -0.42), (0.42, 0.42), (-0.42, 0.42)]), 0.1, 3), 0, 0.05, 0.015, sup=0)
                k.bolts([(x, y, 0.05) for x in (-0.32, 0.32) for y in (-0.32, 0.32)], (0, 0, 1), 0.035)
                k.tube(fillet_path([(-0.15, 0, 0.05), (-0.15, 0, 0.14), (0.15, 0, 0.14), (0.15, 0, 0.05)], 0.04, 2), 0.02, 5)
        if i == 5:
            k.rungs((apothem(19.6) + 0.3, 19.6, 0.95), (apothem(29.2) + 0.25, 29.2, 0.72), (1, 0.1, 0), 0.44, 0.2, 0.33)


def corner(k, i):
    ys = np.array([17.7, 18.7, 19.9, 21.4, 23.0, 25.0, 27.0, 28.4, 29.6, 30.4, 30.95])
    prof = np.array([(apothem(y) * SEC, y) for y in ys])
    p = np.concatenate([prof + (0.2, 0), (prof - (0.42, 0))[::-1]])
    k.plate(p, -0.13, 0.13, 0.0, sup=0)
    cap = np.concatenate([prof + (0.29, 0), (prof + (0.2, 0))[::-1]])
    k.plate(cap, -0.24, 0.24, 0.02, sup=0)
    if k.d == 0:
        yy = np.linspace(18.1, 30.2, 17)
        k.bolts([(np.interp(y, ys, prof[:, 0]) + 0.29, y, z) for y in yy for z in (-0.165, 0.165)], (1, 0, 0), 0.045)
    # Verdigris downcomers beside every second rib.
    if i % 2 == 0 and k.d < 2:
        with k.use(mat=COPPER, soot=0.3):
            path = np.array([(r + 0.16, y, 0.36) for r, y in prof[1:-1]])
            path = np.vstack([[(prof[-1][0] - 0.55, 31.35, 0.36)], path[::-1], [(prof[0][0] + 0.32, 17.75, 0.36)]])
            k.tube(path, 0.085, 8)
        if k.d == 0:
            clamps(k, path, (1.6, 3.6, 5.6, 7.6, 9.6, 11.6), 0.085, (1, 0, 0))


def top(k):
    # Canons: the loops a bell hangs by, gathered under the headstock.
    for i in range(6):
        with k.at(Ry(TAU * i / 6 + 0.26)):
            k.tube(spline([(1.55, 31.05, 0), (1.62, 31.7, 0), (1.25, 32.15, 0), (0.7, 32.3, 0), (0.35, 32.1, 0), (0.3, 31.2, 0)], 10), 0.15, 7, caps=False)
    with k.at(UP):
        k.lathe([(0, 32.0), (0.55, 32.0), (0.62, 32.1), (0.62, 32.42), (0.4, 32.5), (0, 32.5)], 0.03)
    for s in (1, -1):
        p = round_poly([(-1.25, 30.4), (1.25, 30.4), (0.95, 31.5), (0.5, 33.2), (0.42, 33.75), (-0.42, 33.75), (-0.5, 33.2), (-0.95, 31.5)], 0.2, 3)
        k.plate(p, *sorted((s * 1.68, s * 1.92)), 0.03, [round_poly([(-0.72, 30.9), (0.72, 30.9), (0.34, 32.6), (-0.34, 32.6)], 0.2, 3)])
        with k.at(T(0, H.PIVOT_Y, s * 1.92), Rx(0 if s > 0 else math.pi)):
            k.lathe([(0, 0), (0.44, 0), (0.44, 0.1), (0.29, 0.13), (0.25, 0.25), (0, 0.25)], 0.02)
            k.bolt_circle(0.1, 0.36, 8, 0.035)
    # Slack hoses between the turning hub and the swinging bell.
    def w(p):
        t = np.clip((34.7 - p[:, 1]) / 3.3, 0, 1)
        return "bell", t * t * (3 - 2 * t)
    with k.use(bone="ring", soot=0.4):
        for i in range(6):
            with k.at(Ry(TAU * i / 6 + 0.52)):
                path = spline([(1.2, 34.6, 0.0), (1.75, 34.1, 0.1), (2.65, 33.0, 0.22), (2.95, 31.8, 0.2), (2.75, 31.0, 0.1), (2.35, 30.75, 0)], 16)
                loom(k, path, 3, 0.07, 0.12, weights=w, seed=80 + i)


def inside(k):
    """Resonance chamber seen from below once the shutters open."""
    with k.at(UP):
        k.lathe([(0, 18.7), (1.1, 18.7), (1.1, 18.35), (5.4, 17.4), (5.55, 17.1), (5.55, 16.65), (5.8, 16.65)][::-1], 0.0, facets=16)
        for r, z in ((4.8, 17.4), (3.7, 17.65), (2.6, 17.9)):
            with k.use(mat=COPPER, soot=0.5):
                k.lathe([(r - 0.16, z - 0.12), (r + 0.16, z - 0.12), (r + 0.2, z + 0.1), (r - 0.2, z + 0.1), (r - 0.16, z - 0.12)], 0.02)
            with k.use(mat=GLOW, glow=9, soot=0.0):
                k.lathe([(r - 0.72, z + 0.02), (r - 0.24, z - 0.02)], 0.0)
    if k.d < 2:
        for i in range(16):
            with k.at(Ry(TAU * i / 16)):
                k.plate([(1.25, 18.3), (1.25, 17.75), (5.3, 16.8), (5.3, 17.35)][::-1], -0.04, 0.04, 0.0, sup=0)


def petal_point(psi, s, out=0.0):
    """Outer surface of a shutter centred on azimuth 0. psi within +-45 deg."""
    a = np.interp(s, np.linspace(0, 1, len(PETAL)), PETAL[:, 0])
    y = np.interp(s, np.linspace(0, 1, len(PETAL)), PETAL[:, 1])
    ap = np.abs(psi)
    r = a / np.where(ap <= OCT, np.cos(psi), np.cos(2 * OCT - ap))
    d = np.interp(s, [0, 0.3, 0.6, 1], [0.05, -0.35, -0.75, -0.8])  # lean of the outward normal
    c = np.where(ap <= OCT, 0.0, np.sign(psi) * 2 * OCT)
    n = np.stack([np.cos(c) * np.cos(d), np.sin(d) * np.ones_like(psi), -np.sin(c) * np.cos(d)], -1)
    return np.stack([r * np.cos(psi), y, -r * np.sin(psi)], -1) + n * out


def shutter(k, i):
    with k.use(bone="shutter_%d" % i, soot=0.35), k.at(Ry(i * TAU / 4)):
        strips = ((-2 * OCT, -OCT), (-OCT, OCT), (OCT, 2 * OCT))
        for a, b in strips:
            pad = 0.012
            k.shell(lambda u, v, a=a, b=b: petal_point(a + pad * (a < -OCT - 0.01) + (b - a - pad) * v, u, -0.1), 6.2, 3.0, 0.1, 5, 2, c=0.02, sup=0)
        for s0, s1 in ((0.05, 0.36), (0.375, 0.68), (0.695, 0.93)):
            for a, b in strips:
                wide = b - a > OCT * 1.5
                m = (0.17 if wide else 0.12) * (1 + 1.6 * s0)
                aa, bb = (a + m * 0.35, b - m * 0.35) if wide else ((a + 0.04, b - m * 0.3) if a < 0 else (a + m * 0.3, b - 0.04))
                with k.use(mat=CERAMIC, soot=0.12 + 0.25 * s0):
                    k.shell(lambda u, v, aa=aa, bb=bb, s0=s0, s1=s1: petal_point(aa + (bb - aa) * v, s0 + (s1 - s0) * u, 0.05), 2.0, 3.4 * (1 - s0 * 0.7) * (1 if wide else 0.5), 0.13, 3, 3, chips=0.2, back=False)
        # Ribs: outside along the folds, inside along the middle.
        ss = np.linspace(0.0, 0.985, 9 if k.d < 2 else 5)
        for psi in (-OCT, OCT):
            path = petal_point(np.full(len(ss), psi), ss, 0.12)
            k.tube(path, np.interp(ss, [0, 1], [0.17, 0.08]), 7)
        if k.d < 3:
            for psi in (-OCT * 1.93, -OCT, 0.0, OCT, OCT * 1.93):
                o = petal_point(np.full(len(ss), psi), ss, -0.1)
                h = np.interp(ss, [0, 0.5, 1], [0.34, 0.4, 0.12])[:, None]
                q = petal_point(np.full(len(ss), psi), ss, -0.1 - h)
                c, sn = math.cos(psi), math.sin(psi)
                flat = lambda p: np.stack([p[:, 0] * c - p[:, 2] * sn, p[:, 1]], 1)
                with k.at(Ry(psi)):
                    k.plate(np.concatenate([flat(o), flat(q)[::-1]]), -0.05, 0.05, 0.0, sup=0)
        # Hinge knuckles on the lip.
        for z in (-1.7, 0.0, 1.7):
            k.cyl((H.LIP_R, H.LIP_Y, z - 0.3), (H.LIP_R, H.LIP_Y, z + 0.3), 0.19, 0.02)
            k.box(0.34, 0.55, 0.4, 0.03, H.LIP_R + 0.06, H.LIP_Y - 0.33, z)
            k.bolts([(H.LIP_R + 0.23, H.LIP_Y - 0.45, z + q) for q in (-0.11, 0.11)], (1, 0, 0), 0.05)
    with k.use(bone="bell", soot=0.4), k.at(Ry(i * TAU / 4)):
        for z in (-1.3, -0.4, 0.4, 1.3):
            k.box(0.4, 0.42, 0.16, 0.02, H.LIP_R, H.LIP_Y - 0.02, z)
        k.cyl((H.LIP_R, H.LIP_Y, -2.1), (H.LIP_R, H.LIP_Y, 2.1), 0.09, 0.0, 8)


def emitter(k):
    with k.use(bone="mount", mat=STEEL, soot=0.45):
        with k.at(UP):
            k.lathe([(0, 14.95), (0.5, 14.95), (0.64, 15.1), (0.64, 16.7), (0.8, 16.8), (0.8, 17.1), (0.62, 17.2), (0.62, 20.6), (0, 20.6)], 0.03)
            with k.use(mat=COPPER):
                for z in (15.35, 15.7, 16.05, 16.4):
                    k.lathe([(0.64, z - 0.09), (0.84, z - 0.09), (0.84, z + 0.09), (0.64, z + 0.09)], 0.015)
        for s in (1, -1):
            p = round_poly([(-0.42, H.EMITTER_Y + 0.75), (0.42, H.EMITTER_Y + 0.75), (0.3, H.EMITTER_Y - 0.18), (-0.3, H.EMITTER_Y - 0.18)], 0.14, 3)
            k.plate(p, *sorted((s * 0.62, s * 0.78)), 0.02)
            with k.at(T(0, H.EMITTER_Y, s * 0.78), Rx(0 if s > 0 else math.pi)):
                k.lathe([(0, 0), (0.24, 0), (0.24, 0.08), (0, 0.1)], 0.015)
    with k.use(bone="rotor", soot=0.4):
        with k.at(UP):
            with k.use(mat=COPPER):
                k.lathe([(0.84, 16.75), (2.0, 16.6), (2.1, 16.72), (2.1, 16.95), (0.84, 17.05), (0.84, 16.75)], 0.025)
        if k.d < 2:
            for i in range(12):
                with k.at(Ry(TAU * i / 12), T(1.68, 16.55, 0)):
                    k.box(0.62, 0.22, 0.26, 0.02)
                    with k.use(mat=GLOW, glow=9, soot=0.0):
                        k.box(0.4, 0.04, 0.12, 0.0, 0, -0.12, 0)
    with k.use(bone="emitter", soot=0.35), k.at(T(0, H.EMITTER_Y, 0)):
        with k.at(Rx(math.pi / 2)):  # local z points down, along the beam at rest
            with k.use(mat=STEEL):
                a = np.linspace(-1.2, 0.75, 9)
                k.lathe([(0, -0.6)] + [(0.6 * math.cos(t), 0.6 * math.sin(t)) for t in a] + [(0.4, 0.42), (0.4, 0.6)], 0.0)
            with k.use(mat=COPPER):
                for r, z in ((1.02, 0.62), (0.88, 1.12), (0.72, 1.58), (0.55, 1.98)):
                    k.lathe([(r - 0.15, z - 0.09), (r, z - 0.11), (r + 0.05, z), (r, z + 0.11), (r - 0.15, z + 0.09), (r - 0.15, z - 0.09)], 0.015)
            with k.use(mat=GLOW, glow=8, soot=0.0):
                k.lathe([(0, 0.4), (0.2, 0.5), (0.27, 0.9), (0.24, 1.5), (0.3, 1.86), (0.19, 2.12), (0, 2.2)], 0.0)
            for i in range(4):
                with k.at(Rz(TAU * (i + 0.5) / 4)):
                    p = [(0.5, 0.35), (1.06, 0.42), (1.2, 0.62), (1.06, 1.12), (0.84, 1.75), (0.62, 2.5), (0.4, 2.95), (0.36, 2.86), (0.5, 2.3), (0.66, 1.6), (0.82, 1.0), (0.74, 0.62)]
                    with k.at(Rx(math.pi / 2)):
                        k.plate(np.array(p), -0.09, 0.09, 0.025, sup=0)


def build(k):
    hull(k)
    for i in range(4):
        shutter(k, i)
    emitter(k)
