"""One leg of the Harrow in leg space (+X outward, +Y up, +Z hinge axis).

Bones: coxa, femur, shin, collar (swivels on the shin), cross (universal
joint), foot, blade_a..c, and barrel/rod pairs for the hip, knee and ankle
pistons. The twin hip and knee pistons share a bone pair because both move in
the plane of the leg.
"""
import math

import numpy as np

import harrow_spec as H
from meshkit import (CERAMIC, COPPER, IRON, RUBBER, STEEL, TAU, Rx, Ry, Rz, T, circle, fillet_path, frame, gear,
                     offset, rect, round_poly, spline, unit)

MF = T(H.HIP_R, H.HIP_Y, 0) @ Rz(H.REST_FEMUR)   # x along the femur, y up
MS = T(*H.KNEE, 0) @ Rz(H.REST_SHIN)             # x along the shin (down), y outward
ANKLE = np.array((H.FOOT_R, H.ANKLE_Y, 0.0))
AZ = Ry(math.pi / 2)                             # local Z -> rig X
BLADE_YAW = [0.0, TAU / 3, 2 * TAU / 3]
BLADE_HINGE = (1.32, -1.18)                      # radius, height in foot space
ANKLE_LUG_AZ = math.radians(52)

BONES = ("coxa femur shin collar cross foot blade_a blade_b blade_c hip_barrel hip_rod knee_barrel knee_rod "
         "ankle_barrel_l ankle_rod_l ankle_barrel_r ankle_rod_r").split()


def ankle_pivots(side):
    """Barrel pivot (collar) and rod pivot (foot) of one ankle piston at rest."""
    a = side * ANKLE_LUG_AZ
    up = MS[:3, :3] @ (-1.0, 0, 0)
    r = MS[:3, :3] @ (0, math.cos(a), 0) + np.array((0, 0, math.sin(a)))
    top = ANKLE + up * 5.0 + r * 1.32
    foot = ANKLE + np.array((math.cos(a) * 1.62, -0.42, math.sin(a) * 1.62))
    return top, foot


def bone_rests():
    """Rest origin of every leg bone in leg space."""
    out = {n: ANKLE for n in ("collar", "cross", "foot")}
    out["coxa"] = np.array((H.HIP_YAW_R, H.HIP_Y, 0))
    out["femur"] = np.array((H.HIP_R, H.HIP_Y, 0))
    out["shin"] = np.array((*H.KNEE, 0))
    for n, yaw in zip("abc", BLADE_YAW):
        out["blade_" + n] = ANKLE + np.array((math.cos(yaw) * BLADE_HINGE[0], BLADE_HINGE[1], -math.sin(yaw) * BLADE_HINGE[0]))
    for n, p in (("hip", H.HIP_PISTON), ("knee", H.KNEE_PISTON)):
        out[n + "_barrel"], out[n + "_rod"] = np.array((*p["a"], 0)), np.array((*p["b"], 0))
    for n, s in (("l", 1), ("r", -1)):
        out["ankle_barrel_" + n], out["ankle_rod_" + n] = ankle_pivots(s)
    return out


# --- shared parts ------------------------------------------------------------
def piston(k, a, b, r, barrel_len, bones, zs, rod_len, port=True):
    """Hydraulic cylinder from pivot a (barrel eye) to pivot b (rod eye)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    total = np.linalg.norm(b - a)
    m = frame(a, b - a, (0, 0, 1))  # local z along the stroke, x along the hinge
    rr = r * 0.6
    for z in zs:
        with k.at(T(0, 0, z), m):
            with k.use(bone=bones[0], soot=0.25):
                with k.at(Ry(math.pi / 2), T(0, 0, -r * 0.62)):
                    k.lathe([(0, 0), (r * 1.02, 0), (r * 1.02, r * 1.24), (0, r * 1.24)], 0.03)
                k.lathe([(0, r * 0.5), (r * 0.8, r * 0.5), (r * 1.16, r * 1.1), (r * 1.16, r * 1.8), (r, r * 1.86), (r, barrel_len - r * 1.5),
                         (r * 1.18, barrel_len - r * 1.44), (r * 1.18, barrel_len - r * 0.5), (r * 0.94, barrel_len - r * 0.4), (r * 0.94, barrel_len), (rr * 1.02, barrel_len)], 0.03)
                if k.d <= 1:
                    for i in range(4):
                        t = TAU * (i + 0.5) / 4
                        p = np.array((math.cos(t), math.sin(t))) * r * 1.11
                        k.tube([(*p, r * 1.5), (*p, barrel_len - r * 0.9)], r * 0.09, 6, caps=False)
                    k.bolt_circle(barrel_len - r * 0.5, r * 1.06, 12, r * 0.09)
                for f in (0.36, 0.68):
                    zc = barrel_len * f
                    k.lathe([(r, zc - 0.12), (r * 1.09, zc - 0.12), (r * 1.09, zc + 0.12), (r, zc + 0.12)], 0.02)
                if port and k.d <= 1:
                    with k.use(mat=COPPER):
                        s = 1 if z >= 0 else -1
                        y = r * 1.32
                        k.tube(fillet_path([(s * r * 0.3, r * 0.8, r * 2.3), (s * r * 0.3, y, r * 2.3), (s * r * 0.3, y, barrel_len - r * 2.2), (s * r * 0.3, r * 0.8, barrel_len - r * 2.2)], 0.14, 4), r * 0.12, 8)
            with k.use(bone=bones[1], mat=STEEL, soot=0.12):
                k.cyl((0, 0, total - rod_len), (0, 0, total - r * 0.7), rr, 0.02)
                with k.use(mat=IRON, soot=0.2):
                    k.lathe([(rr, total - r * 1.9), (rr * 1.3, total - r * 1.8), (rr * 1.3, total - r * 0.9), (rr, total - r * 0.7)], 0.02)
                    with k.at(T(0, 0, total), Ry(math.pi / 2), T(0, 0, -r * 0.55)):
                        k.lathe([(0, 0), (r * 0.95, 0), (r * 0.95, r * 1.1), (0, r * 1.1)], 0.03)


def pin(k, x, y, z0, z1, r, cap=0.09, bolts=8):
    """Hinge pin along Z with capped, bolted ends."""
    k.cyl((x, y, z0), (x, y, z1), r)
    for z, s in ((z0, -1), (z1, 1)):
        with k.at(T(x, y, z), Rx(0 if s > 0 else math.pi)):
            k.lathe([(0, 0), (r * 1.5, 0), (r * 1.5, cap), (r * 1.1, cap), (r * 0.95, cap * 2.0), (0, cap * 2.0)], 0.02)
            k.bolt_circle(cap, r * 1.3, bolts, r * 0.11)


def truss_holes(xs, lo, hi, web, r=0.16):
    """Alternating triangles between a lower and an upper edge function."""
    out = []
    for i in range(len(xs) - 2):
        a, b, c = xs[i], xs[i + 1], xs[i + 2]
        tri = [(a, lo(a)), (c, lo(c)), (b, hi(b))] if i % 2 == 0 else [(a, hi(a)), (b, lo(b)), (c, hi(c))]
        p = offset(np.array(tri), web)
        out.append(round_poly(p, r, 2))
    return out


def clamps(k, path, dists, r, out, span=0.0):
    """Pipe clamps: a saddle block and two bolts at distances along a path."""
    path = np.asarray(path, float)
    ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    for s in dists:
        p = np.array([np.interp(s, ln, path[:, i]) for i in range(3)])
        q = np.array([np.interp(s + 0.05, ln, path[:, i]) for i in range(3)])
        with k.at(frame(p, out, q - p)):
            k.box(0.12, 2.3 * r + span, 2.4 * r, 0.012)
            k.bolts([(0, 1.45 * r + span / 2, -r * 0.4), (0, -1.45 * r - span / 2, -r * 0.4)], (0, 0, 1), 0.032)


def loom(k, path, n, r, spread, sag=0.0, weights=None, seed=0):
    """Bundle of rubber hoses that wander around a common path."""
    rng = np.random.default_rng(seed + 11)
    p = np.asarray(path, float)
    d = np.gradient(p, axis=0)
    if k.d >= 2:
        n, r = 1, r * 1.9
    elif k.d >= 1:
        n, r = max(1, (n + 1) // 2), r * 1.25
    for i in range(n):
        a = TAU * i / n + rng.random()
        rad = spread * (0.0 if n == 1 else 0.6 + 0.4 * rng.random())
        f = np.linspace(0, 1, len(p))
        wob = a + 1.1 * np.sin(f * math.pi * (1 + rng.random()) + a)
        off = []
        x = frame(p[0], d[0])[:3, 0]
        for q, t, w in zip(p, d, wob):
            t = unit(t)
            x = unit(x - t * x.dot(t))
            off.append(q + rad * (math.cos(w) * x + math.sin(w) * np.cross(t, x)))
        with k.use(mat=RUBBER, weights=weights):
            k.tube(np.array(off), r * (0.85 + 0.35 * rng.random()), 5 if r > 0.055 else 4, caps=False, tile=0.5)


def hatch(k, w, h):
    """Access door in the plane z = 0: frame, hinges, hand wheel. LOD0 only."""
    if k.d:
        return
    p = round_poly(rect(w, h), 0.1, 3)
    k.plate(p, -0.05, 0.045, 0.012, sup=0, back=False)
    k.plate(offset(p, -0.075), -0.05, 0.02, 0.01, [offset(p, -0.012)], sup=0, back=False)
    for s in (1, -1):
        k.cyl((-w / 2 - 0.02, s * h * 0.3 - 0.07, 0.05), (-w / 2 - 0.02, s * h * 0.3 + 0.07, 0.05), 0.028, 0.0, 6)
        k.box(0.2, 0.05, 0.02, 0.0, -w / 2 + 0.08, s * h * 0.3, 0.055)
    a = np.linspace(0, TAU, 11)
    k.tube(np.stack([0.11 * np.cos(a), 0.11 * np.sin(a), 0 * a + 0.16], 1), 0.013, 4, caps=False)
    k.cyl((0, 0, 0.04), (0, 0, 0.17), 0.018, 0.0, 5)
    for i in range(3):
        k.tube([(0, 0, 0.16), (0.11 * math.cos(TAU * i / 3), 0.11 * math.sin(TAU * i / 3), 0.16)], 0.009, 4, caps=False)


def cage(k, x0, x1, half=0.4, depth=0.86):
    """Safety hoops around the shin ladder, which runs down the -Z flank."""
    if k.d:
        return
    t = np.linspace(-0.12, 1.12, 7) * math.pi
    y, z = -half * np.cos(t), -0.78 - depth * np.maximum(np.sin(t), 0)
    for x in np.linspace(x0, x1, max(2, int((x1 - x0) / 1.05))):
        k.tube(np.stack([0 * t + x, y, z], 1), 0.02, 4, caps=False)
    for i in (2, 3, 4):
        k.tube([(x0, y[i], z[i]), (x1, y[i], z[i])], 0.014, 4, caps=False)


def landing(k, x):
    """Grated platform beside the ladder, level when the machine stands."""
    if k.d >= 2.5:
        return
    with k.at(T(x, 0.0, -1.0), Rz(-H.REST_SHIN)):
        x0, x1, z0, z1 = -0.6, 0.6, -1.25, 0.25
        if k.d >= 1:  # what a phone draws: a solid deck and one stout rail
            with k.detail(0.5):
                k.box(x1 - x0, 0.1, z1 - z0, 0.0, 0, 0, (z0 + z1) / 2)
                k.tube([(x0, 1.0, z1), (x0, 1.0, z0), (x1, 1.0, z0), (x1, 1.0, z1)], 0.045, 3, caps=False)
                for xx in (x0, x1):
                    k.tube([(xx, 0, z0), (xx, 1.0, z0)], 0.045, 3, caps=False)
            return
        for z in (z0, z1):
            k.box(x1 - x0, 0.1, 0.06, 0.0, 0, 0, z)
        for xx in (x0, x1):
            k.box(0.06, 0.1, z1 - z0, 0.0, xx, 0, (z0 + z1) / 2)
        for xx in np.linspace(x0 + 0.1, x1 - 0.1, 9):
            k.box(0.018, 0.04, z1 - z0, 0.0, xx, 0.02, (z0 + z1) / 2)
        k.handrail([(x0, 0.05, z1), (x0, 0.05, z0), (x1, 0.05, z0), (x1, 0.05, z1)], posts=0.75)
        for xx in (x0 + 0.1, x1 - 0.1):
            k.tube([(xx, 0, z0 + 0.15), (xx * 0.5, -1.0, z1 + 0.1)], 0.03, 5, caps=False)


# --- segments ------------------------------------------------------------------
def coxa(k):
    y = H.HIP_Y
    with k.use(bone="coxa", soot=0.35):
        with k.at(T(H.HIP_YAW_R, y, 0), Rx(-math.pi / 2)):
            k.lathe([(0, -2.55), (0.78, -2.55), (0.78, -2.15), (1.08, -2.05), (1.08, -1.75), (0.92, -1.65), (0.92, 1.6), (1.08, 1.7), (1.08, 2.0), (0.8, 2.1), (0.8, 2.55), (0, 2.55)], 0.04)
            for z in (-0.9, 0.0, 0.9):
                k.lathe([(0.92, z - 0.11), (1.0, z - 0.11), (1.0, z + 0.11), (0.92, z + 0.11)], 0.025)
            # Vane actuator that turns the knuckle.
            k.lathe([(0.66, 2.4), (0.66, 2.95), (1.2, 2.95), (1.2, 3.55), (1.02, 3.65), (0.62, 3.72), (0.62, 3.95), (0, 3.95)], 0.04)
            k.bolt_circle(3.55, 1.1, 14, 0.05)
            with k.use(mat=COPPER):
                k.lathe([(0.3, 3.9), (0.3, 4.25), (0.2, 4.32), (0, 4.32)], 0.02)
        # Knuckle block between the pin and the femur hinge.
        for s in (1, -1):
            p = round_poly([(H.HIP_YAW_R + 0.3, y - 1.5), (H.HIP_R + 0.4, y - 1.1), (H.HIP_R + 1.08, y - 0.2), (H.HIP_R + 1.0, y + 0.7), (H.HIP_R, y + 1.1), (H.HIP_YAW_R + 0.3, y + 1.45)], 0.45, 4)
            k.plate(p, s * 0.42 - 0.14, s * 0.42 + 0.14, 0.03)
        with k.at(T(H.HIP_R, y, -0.8)):
            k.lathe([(0, 0), (0.98, 0), (0.98, 0.22), (0.86, 0.26), (0.86, 1.34), (0.98, 1.38), (0.98, 1.6), (0, 1.6)], 0.03)
        k.box(1.7, 1.5, 0.6, 0.05, H.HIP_YAW_R + 0.95, y, 0)
        # Lower arm that carries the hip pistons.
        ax, ay = H.HIP_PISTON["a"]
        arm = round_poly([(H.HIP_YAW_R + 0.45, y - 2.1), (ax - 0.1, ay - 0.62), (ax + 0.55, ay - 0.35), (ax + 0.5, ay + 0.4), (ax - 0.25, ay + 0.75), (H.HIP_YAW_R + 0.6, y - 0.75)], 0.3, 3)
        hole = round_poly(offset(np.array([(H.HIP_YAW_R + 0.75, y - 2.05), (ax - 0.55, ay - 0.1), (H.HIP_YAW_R + 0.85, y - 1.15)]), 0.12), 0.1, 2)
        for z in (-1.24, -0.2, 0.2, 1.24) if k.d < 2 else (-1.24, 1.24):
            k.plate(arm, z - 0.1, z + 0.1, 0.025, [hole])
        pin(k, ax, ay, -1.36, 1.36, 0.2)
        k.box(0.5, 1.1, 2.6, 0.05, H.HIP_YAW_R + 0.72, y - 1.72, 0)
        # Hoses from the knuckle over the hinge into the femur.
        hx, hy = H.HIP_R, H.HIP_Y

        def w(p):
            along = (p - (hx, hy, 0)) @ (MF[:3, 0])
            t = np.clip((along + 0.7) / 2.9, 0, 1)
            return "femur", t * t * (3 - 2 * t)
        for s in (1, -1):
            end = (MF @ (3.4, 1.35, s * 0.55, 1))[:3]
            path = spline([(H.HIP_YAW_R + 0.35, y + 2.5, s * 0.55), (H.HIP_YAW_R + 0.75, y + 3.15, s * 0.6), (hx + 0.5, y + 3.05, s * 0.62), end + (-0.35, 0.5, 0), end], 18)
            loom(k, path, 5, 0.062, 0.16, weights=w, seed=3 + s)


def femur(k):
    with k.use(bone="femur", soot=0.2), k.at(MF):
        L = H.FEMUR
        top = np.array([(-0.4, 1.12), (1.5, 1.34), (5, 1.62), (9.6, 1.72), (14, 1.5), (19.4, 1.28)])
        bot = np.array([(-0.4, -1.12), (1.5, -1.2), (7.4, -1.62), (10, -1.55), (14, -1.3), (19.4, -1.15)])
        end = [(L + 1.72 * math.cos(a), 1.72 * math.sin(a)) for a in np.linspace(-1.95, 1.95, 13 if k.d < 2 else 7)]
        hip = [(1.26 * math.cos(a), 1.26 * math.sin(a)) for a in np.linspace(math.pi * 0.62, math.pi * 1.38, 7 if k.d < 2 else 4)]
        side = np.array(list(map(tuple, bot[1:])) + end + list(map(tuple, top[:0:-1])) + hip)
        lo = lambda x: np.interp(x, bot[:, 0], bot[:, 1]) + 0.2
        hi = lambda x: np.interp(x, top[:, 0], top[:, 1]) - 0.2
        holes = truss_holes([1.7, 3.5, 5.5, 7.5, 9.6, 11.6, 13.6, 15.5, 17.4, 19.2], lo, hi, 0.2)
        for s in (1, -1):
            zz = sorted((s * 0.9, s * 1.1))
            k.plate(side, *zz, 0.025, holes)
            zz = sorted((s * 0.72, s * 1.3))
            k.plate(side, *zz, 0.03, [offset(side, 0.17)], sup=0.0)
            if k.d == 0:
                for h in holes:
                    k.plate(offset(h, -0.09), *sorted((s * 1.09, s * 1.17)), 0.02, [h], sup=0, back=False)
                # Bolts along both flanges.
                for e in (top, bot):
                    for a, b in zip(e[1:], e[2:]):
                        n = int((b[0] - a[0]) / 1.05)
                        sg = 1 if e is top else -1
                        for zf in (s * 0.8, s * 1.21):
                            k.bolt_row((a[0], a[1], zf), (b[0] - 0.3, np.interp(b[0] - 0.3, e[:, 0], e[:, 1]), zf), n, (0, sg, 0), 0.05)
        # Cross tubes at the truss nodes.
        if k.d < 3:
            for i, x in enumerate((1.7, 3.5, 5.5, 7.5, 9.6, 11.6, 13.6, 15.5, 17.4, 19.2)):
                yy = (lo(x) + 0.12) if i % 2 == 0 else (hi(x) - 0.12)
                k.cyl((x, yy, -1.34), (x, yy, 1.34), 0.17)
                for s in (1, -1):
                    with k.at(T(x, yy, s * 1.1), Rx(0 if s > 0 else math.pi)):
                        k.lathe([(0.17, 0), (0.32, 0), (0.32, 0.07), (0.17, 0.07)], 0.0)
                        k.bolt_circle(0.07, 0.26, 5, 0.035)
        # Accumulator and lines inside the box.
        with k.use(mat=COPPER, soot=0.35), k.at(T(3.2, 0.05, 0), AZ):
            k.lathe([(0, 0), (0.3, 0.05), (0.46, 0.25), (0.5, 0.55), (0.5, 9.2), (0.46, 9.5), (0.3, 9.7), (0, 9.75)], 0.0)
            with k.use(mat=IRON):
                for z in (1.2, 3.4, 5.6, 7.8):
                    k.lathe([(0.5, z - 0.08), (0.56, z - 0.08), (0.56, z + 0.08), (0.5, z + 0.08)], 0.015)
        with k.use(mat=COPPER):
            for z, yy in ((0.55, -0.72), (0.28, -0.86)):
                path = fillet_path([(1.0, yy * 0.6, z), (2.2, yy, z), (13.8, yy, z), (14.6, yy * 0.3, z), (20.0, yy * 0.3, z)], 0.3)
                k.tube(path, 0.085, 9)
        # Armour saddle: overlapping ceramic tiles, thick and chipped.
        with k.use(mat=CERAMIC, soot=0.15, keep=True):
            def saddle(x0, x1, lift, drop=0.62, half=1.46):
                def f(u, v):
                    x = x0 + (x1 - x0) * u
                    base = np.interp(x, top[:, 0], top[:, 1])
                    t = (v - 0.5) * 2
                    a = np.abs(t)
                    y = base + 0.26 + lift * (1 - u) - np.where(a > 0.6, (np.maximum(a - 0.6, 0) / 0.4) ** 1.5 * (drop + 0.3), 0.06 * (a / 0.6) ** 2)
                    z = -np.sign(t) * half * np.where(a < 0.6, a / 0.6 * 0.86, 0.86 + 0.14 * np.sin((a - 0.6) / 0.4 * math.pi / 2))
                    return np.stack([x, y, z], -1)
                k.shell(f, x1 - x0, 3.9, 0.17, 3, 13, chips=0.24)
            for i, (a, b) in enumerate(((1.15, 3.12), (3.0, 5.02), (4.9, 6.92), (6.8, 8.8))):
                saddle(a, b, 0.2)
        # Cheek plates over some of the bays.
        with k.use(mat=CERAMIC, soot=0.12, keep=True):
            for s in (1, -1):
                for (x0, x1) in ((10.35, 12.75), (12.85, 15.3), (15.4, 17.9)):
                    q = [(x0, np.interp(x0, bot[:, 0], bot[:, 1]) + 0.32), (x1, np.interp(x1, bot[:, 0], bot[:, 1]) + 0.32),
                         (x1 - 0.12, np.interp(x1, top[:, 0], top[:, 1]) - 0.35), (x0 - 0.12, np.interp(x0, top[:, 0], top[:, 1]) - 0.35)]
                    q = chipped(k, np.array(q), 0.26)
                    k.plate(q, *sorted((s * 1.2, s * 1.36)), 0.03)
        if k.d == 0:
            for s in (1, -1):
                for x0, x1 in ((10.35, 12.75), (12.85, 15.3), (15.4, 17.9)):
                    pts = [(x, y, s * 1.36) for x in (x0 + 0.22, x1 - 0.32) for y in (-0.72, 0.72)]
                    k.bolts(pts, (0, 0, s), 0.07)
        # Trunnion block for the knee pistons on the top flange.
        ax, ay = 9.6, 1.45
        for z in (-1.02, -0.18, 0.18, 1.02) if k.d < 1 else (-1.02, 1.02):
            p = round_poly([(ax - 1.5, 1.45), (ax + 1.35, 1.4), (ax + 0.5, 2.2), (ax + 0.05, 2.55), (ax - 0.5, 2.2)], 0.22, 3)
            k.plate(p, z - 0.085, z + 0.085, 0.02)
        pin(k, ax, ay + 0.45, -1.2, 1.2, 0.2)
        # Lugs for the hip pistons underneath.
        for z in (-1.16, -0.28, 0.28, 1.16) if k.d < 1 else (-1.16, 1.16):
            p = round_poly([(6.4, -1.35), (7.1, -2.15), (7.75, -2.15), (8.5, -1.35)], 0.25, 3)
            k.plate(p, z - 0.085, z + 0.085, 0.02)
        pin(k, 7.4, -1.8, -1.32, 1.32, 0.19)
        # Knee housings outside the fork.
        for s in (1, -1):
            with k.at(T(L, 0, s * 1.1), Rx(0 if s > 0 else math.pi)):
                k.lathe([(0, 0), (1.62, 0), (1.62, 0.16), (1.42, 0.2), (1.34, 0.52), (1.08, 0.6), (1.02, 0.86), (0.62, 0.98), (0.56, 1.12), (0, 1.12)], 0.035)
                k.bolt_circle(0.16, 1.52, 20, 0.07)
                k.bolt_circle(0.6, 1.21, 12, 0.055)
                k.bolt_circle(0.98, 0.44, 6, 0.045)
                if k.d < 2:
                    for i in range(8):
                        with k.at(Rz(TAU * i / 8), T(0, 0.05, 0), Rx(math.pi / 2)):
                            k.plate([(1.0, 0.12), (1.58, 0.12), (1.44, 0.3), (1.12, 0.66), (1.0, 0.7)], -0.02, 0.09, 0.012, sup=0)
        # Hip bearing caps.
        for s in (1, -1):
            with k.at(T(0, 0, s * 1.1), Rx(0 if s > 0 else math.pi)):
                k.lathe([(0, 0), (1.12, 0), (1.12, 0.13), (0.92, 0.17), (0.86, 0.42), (0.5, 0.5), (0.45, 0.62), (0, 0.62)], 0.03)
                k.bolt_circle(0.13, 1.02, 16, 0.05)
        # Bottom flange pipes, rungs and a loom that runs to the knee.
        with k.use(mat=COPPER, soot=0.2):
            for s in (0.32, -0.32):
                path = fillet_path([(0.8, -1.2, s), (1.6, -1.5, s), (5.9, -1.88, s), (6.3, -2.5, s), (8.6, -2.5, s), (9.0, -1.84, s), (13.8, -1.6, s), (19.0, -1.42, s), (19.6, -1.0, s)], 0.4)
                k.tube(path, 0.12, 8)
                if k.d == 0:
                    with k.use(mat=IRON):
                        clamps(k, path, (2.4, 4.4, 9.6, 12.0, 14.6, 17.0, 19.4), 0.12, (0, -1, 0))
        path = spline([(1.6, -0.9, 1.45), (5, -1.25, 1.5), (9, -1.28, 1.5), (14, -1.02, 1.5), (18.5, -0.95, 1.46), (19.6, -1.3, 1.1)], 26)
        loom(k, path, 6, 0.05, 0.12, seed=21)
        if k.d == 0:
            clamps(k, path, np.arange(1.2, 18, 1.55), 0.13, (0, 0, 1), 0.06)
            k.rungs((11.0, 1.62, -1.12), (19.2, 1.42, -1.12), (0, 1, 0), 0.44, 0.22, 0.34, across=(0, 0, 1))
            k.rungs((1.5, -0.95, -1.32), (10.0, -1.2, -1.32), (0, 0, -1), 0.4, 0.2, 0.34, across=(0, 1, 0))


def chipped(k, p, size):
    """Bite irregular chips out of the corners and edges of a plate outline."""
    if k.d >= 1:
        return p
    out = []
    n = len(p)
    r = k.rng
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        u, v = a - b, c - b
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        u, v = u / lu, v / lv
        s = size * (0.25 + 1.1 * r.random() ** 2)
        s1, s2 = min(s * (0.6 + r.random()), 0.3 * lu), min(s * (0.6 + r.random()), 0.3 * lv)
        out.append(b + u * s1)
        if s > size * 0.5:
            out.append(b + u * s1 * 0.55 + v * s2 * (0.42 + 0.2 * r.random()))
        out.append(b + v * s2)
        # An occasional bite along the edge to the next corner.
        if lv > 1.2 and r.random() < 0.45:
            f = 0.3 + 0.4 * r.random()
            w, d = size * (0.5 + 0.8 * r.random()), size * (0.25 + 0.45 * r.random())
            m = b + v * lv * f
            nrm = np.array((-v[1], v[0]))
            out += [m - v * w * 0.5, m - v * w * 0.1 + nrm * d, m + v * w * 0.25 + nrm * d * 0.7, m + v * w * 0.5]
    return np.array(out)


def shin(k):
    with k.use(bone="shin", soot=0.15), k.at(MS):
        L = H.SHIN
        inner = np.array([(-4.1, -0.98), (-2.0, -1.36), (0, -1.52), (3, -1.32), (9, -1.06), (15, -0.86)])
        outer = np.array([(-4.1, -0.1), (-2.0, 1.12), (0, 1.58), (3, 1.42), (9, 1.08), (15, 0.86)])
        side = np.concatenate([inner, outer[::-1]])
        side = round_poly(side, [0.35, 0.8, 1, 1, 1, 0.2, 0.2, 1, 1, 1, 0.8, 0.35], 2 if k.d < 2 else 1)
        yi = lambda x: np.interp(x, inner[:, 0], inner[:, 1])
        yo = lambda x: np.interp(x, outer[:, 0], outer[:, 1])
        holes = [round_poly([(a, yi(a) + 0.36), (b, yi(b) + 0.36), (b, yo(b) - 0.36), (a, yo(a) - 0.36)], 0.42, 3) for a, b in ((2.1, 4.5), (5.0, 7.3), (7.8, 10.0), (10.5, 12.5), (13.0, 14.4))]
        holes += [round_poly([(-3.0, -0.92), (-1.75, -1.0), (-1.75, 0.55), (-3.0, -0.12)], 0.2, 3)]
        for s in (1, -1):
            k.plate(side, *sorted((s * 0.52, s * 0.68)), 0.025, holes)
            k.plate(side, *sorted((s * 0.4, s * 0.8)), 0.03, [offset(side, 0.15)], sup=0.0)
            if k.d == 0:
                for h in holes:
                    k.plate(offset(h, -0.08), *sorted((s * 0.67, s * 0.74)), 0.018, [h], sup=0, back=False)
                    # Cross braces inside the long windows.
                for a, b in ((2.1, 4.5), (5.0, 7.3), (7.8, 10.0), (10.5, 12.5)):
                    for y0, y1 in ((yi(a) + 0.3, yo(b) - 0.3), (yo(a) - 0.3, yi(b) + 0.3)):
                        k.tube([(a, y0, s * 0.6), (b, y1, s * 0.6)], 0.05, 6)
        # Knee barrel.
        with k.at(T(0, 0, -0.88)), k.use(keep=True):
            k.lathe([(0, 0), (1.44, 0), (1.44, 0.2), (1.3, 0.25), (1.3, 0.7), (1.4, 0.74), (1.4, 1.02), (1.3, 1.06), (1.3, 1.51), (1.44, 1.56), (1.44, 1.76), (0, 1.76)], 0.03)
        # Horn: pin for the knee pistons, tie plates between the cheeks.
        bx, by = -3.7, -0.55
        pin(k, bx, by, -1.12, 1.12, 0.2)
        for z in (-1.0, 1.0):
            k.plate(round_poly([(bx - 0.45, by - 0.45), (bx + 1.6, by - 0.5), (bx + 1.6, by + 0.55), (bx - 0.45, by + 0.42)], 0.35, 3), z - 0.07, z + 0.07, 0.02)
        k.box(0.5, 1.5, 1.0, 0.05, -1.4, 0.05, 0)
        # Thorn: the ceramic crest that finishes the knee.
        with k.use(mat=CERAMIC, soot=0.25, keep=True):
            p = np.array([(1.5, 1.62), (0.2, 2.2), (-1.6, 2.02), (-3.6, 1.3), (-5.2, 0.25), (-6.3, -0.75), (-5.0, -0.35), (-3.9, 0.12), (-2.0, 1.25), (0, 1.72)])
            k.plate(p[::-1], -0.3, 0.3, 0.06, sup=0.1)
            for s in (1, -1):
                q = np.array([(1.2, 1.72), (0.1, 2.06), (-1.5, 1.88), (-3.3, 1.16), (-4.4, 0.45), (-3.6, 0.28), (-2.0, 1.28), (0, 1.74)])
                k.plate(q[::-1], *sorted((s * 0.36, s * 0.52)), 0.03)
        k.bolts([(-3.4, 0.72, z) for z in (0.53, -0.53)][:1] + [(-1.0, 1.72, 0.53), (0.6, 1.78, 0.53)], (0, 0, 1), 0.07, washer=True)
        # Ceramic guards down the outer face of the girder.
        with k.use(mat=CERAMIC, soot=0.1, keep=True):
            def guard(x0, x1, y0, y1, half0, half1, bulge, thick=0.14, lift=0.12, nv=9):
                def f(u, v):
                    x = x0 + (x1 - x0) * u
                    t = (v - 0.5) * 2
                    hw = half0 + (half1 - half0) * u
                    y = y0 + (y1 - y0) * u + bulge * (1 - np.abs(t) ** 2.4) + lift * (1 - u)
                    return np.stack([x, y, -t * hw], -1)
                k.shell(f, x1 - x0, half0 * 2.2 + bulge, thick, 3, nv, chips=0.22, back=False)
            for a, b in ((2.0, 5.1), (5.0, 8.3), (8.2, 11.4), (11.3, 14.6)):
                guard(a, b, yo(a) - 0.12, yo(b) - 0.12, 1.02 - a * 0.012, 1.02 - b * 0.012, 0.42)
            # Side panels, only the lower half of the bays.
            for s in (1, -1):
                for a, b in ((2.3, 4.6), (7.6, 9.9), (12.6, 14.7)):
                    q = chipped(k, np.array([(a, yi(a) + 0.22), (b, yi(b) + 0.22), (b - 0.25, yo(b) - 0.62), (a + 0.1, yo(a) - 0.62)]), 0.2)
                    k.plate(q, *sorted((s * 0.83, s * 0.96)), 0.028)
                    k.bolts([(a + 0.3, yi(a) + 0.5, s * 0.96), (b - 0.3, yi(b) + 0.45, s * 0.96), (b - 0.45, yo(b) - 0.95, s * 0.96), (a + 0.35, yo(a) - 0.95, s * 0.96)], (0, 0, s), 0.065)
        # Accumulator between the cheeks.
        with k.use(mat=COPPER, soot=0.3), k.at(T(2.4, 0.1, 0), AZ):
            k.lathe([(0, 0), (0.26, 0.05), (0.34, 0.25), (0.34, 10.4), (0.26, 10.6), (0, 10.65)], 0.0)
        # Transition casting and flanges.
        with k.at(T(14.2, 0, 0), AZ), k.use(keep=True):
            k.lathe([(0.4, 0), (0.78, 0.1), (1.12, 0.75), (1.12, 1.05), (1.26, 1.05), (1.26, 1.25), (1.26, 1.45), (1.0, 1.5), (0.86, 2.3), (0.8, 2.6)], 0.035, facets=None if k.d < 2 else 8)
            k.bolt_circle(1.45, 1.13, 18, 0.055)
        # Column: round core with four tapering fins.
        with k.at(AZ):
            col = [(0.8, 16.6), (0.76, 22.0), (0.7, 29.0), (0.66, 35.2)]
            if k.d < 2:
                z = np.arange(16.6, 35.3, 0.93 if k.d == 0 else 4.6)
                k.lathe([(np.interp(q, [c[1] for c in col], [c[0] for c in col]), q) for q in z], 0.0)
            else:
                k.lathe([(1.0, 16.6), (0.85, 35.2)], 0.0, facets=6 if k.d < 3 else 4)
            for q in (18.6, 21.8, 25.0, 28.2, 31.4, 34.6):
                r = np.interp(q, [16.6, 35.2], [0.8, 0.66])
                if k.d < 2:
                    k.lathe([(r, q - 0.26), (r + 0.2, q - 0.2), (r + 0.2, q + 0.2), (r, q + 0.26)], 0.03)
                    for i in range(4):
                        a = TAU * (i + 0.5) / 4
                        with k.at(Rz(a), T(r + 0.2, 0, q)):
                            k.box(0.16, 0.34, 0.3, 0.02)
                        k.bolts([(math.cos(a + s * 0.13) * (r + 0.28), math.sin(a + s * 0.13) * (r + 0.28), q) for s in (-0.6, 0.6)], (math.cos(a), math.sin(a), 0), 0.05)
        if k.d < 3:
            for i in range(4):
                a = TAU * (i + 0.5) / 4
                for q0, q1 in ((16.8, 18.35), (18.85, 21.55), (22.05, 24.75), (25.25, 27.95), (28.45, 31.15), (31.65, 34.35)):
                    r0, r1 = np.interp((q0, q1), [16.6, 35.2], [0.76, 0.62])
                    h = np.interp(q0, [16.6, 35.2], [0.58, 0.32])
                    fin = [(q0, r0), (q1, r1), (q1 - 0.05, r1 + h * 0.55), (q1 - 0.5, r1 + h), (q0 + 0.5, r0 + h), (q0 + 0.05, r0 + h * 0.55)]
                    with k.at(Rx(a)):
                        k.plate(fin, -0.06, 0.06, 0.02, [round_poly([(q0 + 0.6, r0 + h * 0.25), (q1 - 0.6, r1 + h * 0.25), (q1 - 0.75, r1 + h * 0.72), (q0 + 0.75, r0 + h * 0.72)], 0.08, 2)] if (k.d == 0 and i % 2 and q1 - q0 > 2) else (), sup=0.0)
        # Long half shells over the outer side of the column.
        with k.use(mat=CERAMIC, soot=0.06, keep=True):
            for x0, x1 in ((16.4, 22.6), (22.4, 28.8), (28.6, 34.9)):
                r0, r1 = np.interp((x0, x1), [16.4, 34.9], [1.46, 1.1])

                def f(u, v, x0=x0, x1=x1, r0=r0, r1=r1):
                    x = x0 + (x1 - x0) * u
                    r = r0 + (r1 - r0) * u + 0.14 * (1 - u)
                    a = (v - 0.5) * math.radians(150)
                    return np.stack([x, r * np.cos(a), -r * np.sin(a)], -1)
                k.shell(f, x1 - x0, 2.6 * r0, 0.12, 4, 9, chips=0.26)
        if k.d == 0:
            for x in (17.2, 21.9, 23.2, 28.1, 29.4, 34.2):
                r = np.interp(x, [16.4, 34.9], [1.46, 1.1]) + 0.18
                for a in (-0.95, 0.0, 0.95):
                    k.bolts([(x, r * math.cos(a), r * math.sin(a))], (0, math.cos(a), math.sin(a)), 0.065, washer=True)
        # Pipes and hoses on the inner side.
        with k.use(mat=COPPER, soot=0.12):
            for z, y0, r in ((0.3, -1.3, 0.105), (-0.02, -1.36, 0.075), (-0.36, -1.3, 0.12)):
                path = fillet_path([(2.6, -1.2, z), (3.4, y0 - 0.42, z), (9, y0 - 0.12, z), (13.6, y0 + 0.02, z), (16.0, -1.46, z), (17.2, -1.18, z), (35.6, -1.0, z), (36.3, -0.72, z)], 0.35)
                k.tube(path, r, 7)
        if k.d == 0:
            path = np.array([(3.4, -1.7, -0.03), (9, -1.42, -0.03), (13.6, -1.28, -0.03), (17.2, -1.18, -0.03), (35.6, -1.0, -0.03)])
            clamps(k, path, (1.0, 3.4, 5.8, 8.2, 10.4, 15.6, 18.9, 22.1, 25.3, 28.5, 31.2), 0.12, (0, -1, 0), 0.72)
        path = spline([(3.2, -1.25, 0.95), (6, -1.05, 1.02), (12, -0.82, 0.98), (15.4, -0.9, 1.05), (18, -0.72, 0.9), (26, -0.66, 0.84), (35.4, -0.6, 0.8), (36.4, -0.5, 0.7)], 22)
        loom(k, path, 4, 0.045, 0.1, seed=31)
        # Climbing irons all the way down one flank.
        if k.d == 0:
            k.rungs((2.4, 0.1, -0.98), (14.4, 0.05, -0.82), (0, 0, -1), 0.42, 0.2, 0.34, across=(0, 1, 0))
            k.rungs((17.0, -0.1, -0.86), (35.0, -0.1, -0.74), (0, -0.2, -1), 0.42, 0.24, 0.34, across=(0, 1, -0.2))
            cage(k, 2.6, 13.4)
            cage(k, 17.2, 25.2)
            cage(k, 26.6, 33.8)
            with k.at(T(9.0, 0.0, 0.97), Rz(math.pi / 2)):
                hatch(k, 0.55, 0.8)
            # Slack leads down the opposite flank, tied at every second band.
            for x0, x1, sag in ((3.0, 9.5, 0.5), (9.5, 15.6, 0.42), (18.6, 25.0, 0.45), (25.0, 31.4, 0.5)):
                f = np.linspace(0, 1, 9)
                with k.use(mat=RUBBER):
                    k.tube(np.stack([x0 + (x1 - x0) * f, -0.25 - sag * 4 * f * (1 - f), 0 * f + (1.12 if x1 < 16 else 0.95)], 1), 0.034, 5, caps=False)
        for x in (15.6, 26.0, 34.7):
            landing(k, x)
        # Shock strut: polished tube between the column flange and the collar.
        with k.at(AZ), k.use(keep=True):
            k.lathe([(0.66, 35.0), (0.98, 35.1), (0.98, 35.5), (0.82, 35.6), (0.82, 36.3), (0.92, 36.36), (0.92, 36.7), (0.62, 36.75)], 0.03)
            k.bolt_circle(35.5, 0.9, 14, 0.045)
            with k.use(mat=RUBBER, soot=0.2):
                if k.d < 2:
                    z = 36.75
                    prof = [(0.62, z)]
                    for i in range(5):
                        prof += [(0.8, z + 0.07), (0.8, z + 0.14), (0.66, z + 0.21)]
                        z += 0.21
                    k.lathe(prof + [(0.55, z)], 0.0)
            with k.use(mat=STEEL):
                k.lathe([(0.56, 36.8), (0.56, 40.5)], 0.0)
    # Hose loop from the femur across the back of the knee.
    def w(p):
        q = (p - (*H.KNEE, 0)) @ MS[:3, 0]
        f = (p - (*H.KNEE, 0)) @ MF[:3, 0]
        t = np.clip(0.5 + (q + f) / 4.6, 0, 1)
        return "shin", t * t * (3 - 2 * t)
    with k.use(bone="femur", soot=0.2):
        for s in (1, -1):
            a = (MF @ (19.4, -1.25, s * 0.62, 1))[:3]
            a2 = (MF @ (20.2, -2.0, s * 0.62, 1))[:3]
            b = (MS @ (3.1, -1.3, s * 0.55, 1))[:3]
            b2 = (MS @ (2.0, -2.2, s * 0.6, 1))[:3]
            loom(k, spline([a, a2, (a2 + b2) / 2 + (-0.25, -0.1, 0), b2, b], 20), 5, 0.06, 0.15, weights=w, seed=41 + s)


def ankle(k):
    with k.use(bone="collar", soot=0.12), k.at(MS):
        with k.at(AZ), k.use(keep=True):
            k.lathe([(0.6, 37.95), (0.86, 38.0), (0.86, 38.35), (1.08, 38.4), (1.08, 38.75), (0.94, 38.85), (0.94, 40.6), (1.1, 40.7), (1.1, 41.1), (0.98, 41.2), (0.9, 41.9), (0.55, 42.15), (0, 42.15)], 0.035)
            k.bolt_circle(38.75, 1.0, 16, 0.045)
            k.bolt_circle(41.1, 1.03, 16, 0.045)
            with k.use(mat=COPPER):
                k.lathe([(0.94, 39.5), (1.0, 39.52), (1.0, 39.98), (0.94, 40.0)], 0.02)
        for s in (1, -1):
            a = s * ANKLE_LUG_AZ
            with k.at(Rx(a)):  # lug radiates along local +Y of this frame
                for off in (-0.33, 0.33):
                    p = round_poly([(37.7, 0.6), (39.2, 0.8), (39.0, 1.2), (38.5, 1.62), (38.1, 1.62), (37.85, 1.2)], 0.2, 3)
                    k.plate(p, off - 0.07, off + 0.07, 0.018, sup=0)
        # Fork ears along the first joint axis.
        for s in (1, -1):
            p = [(41.3, -0.62), (H.SHIN, -0.56)] + [(H.SHIN + 0.56 * math.sin(t), -0.56 * math.cos(t)) for t in np.linspace(0.3, math.pi - 0.3, 7)] + [(H.SHIN, 0.56), (41.3, 0.62)]
            k.plate(np.array(p), *sorted((s * 0.62, s * 0.92)), 0.035)
            with k.at(T(H.SHIN, 0, s * 0.92), Rx(0 if s > 0 else math.pi)):
                k.lathe([(0, 0), (0.46, 0), (0.46, 0.08), (0.3, 0.1), (0.26, 0.17), (0, 0.17)], 0.02)
                k.bolt_circle(0.08, 0.38, 8, 0.032)
    with k.use(bone="cross", soot=0.5, mat=STEEL), k.at(T(*ANKLE)):
        k.box(0.86, 0.86, 0.86, 0.12)
        for m in (np.eye(4), Ry(math.pi / 2)):
            with k.at(m, T(0, 0, -0.9)):
                k.lathe([(0, 0), (0.27, 0), (0.27, 0.32), (0.36, 0.4), (0.36, 1.4), (0.27, 1.48), (0.27, 1.8), (0, 1.8)], 0.02)
    with k.use(bone="foot", soot=0.15), k.at(T(*ANKLE)):
        for s in (1, -1):
            p = [(-0.68, -0.95), (0.68, -0.95), (0.56, 0)] + [(0.56 * math.cos(t), 0.56 * math.sin(t)) for t in np.linspace(0.3, math.pi - 0.3, 7)] + [(-0.56, 0)]
            with k.at(Ry(math.pi / 2)):
                k.plate(np.array(p), *sorted((s * 0.62, s * 0.92)), 0.035)
            with k.at(Ry(s * math.pi / 2), T(0, 0, 0.92)):
                k.lathe([(0, 0), (0.46, 0), (0.46, 0.08), (0.3, 0.1), (0.26, 0.17), (0, 0.17)], 0.02)
                k.bolt_circle(0.08, 0.38, 8, 0.032)
        with k.at(Rx(-math.pi / 2)), k.use(keep=True):  # local z = up
            k.lathe([(0, -2.05), (0.42, -2.05), (0.72, -1.82), (0.86, -1.5), (0.95, -1.42), (0.95, -1.2), (1.22, -1.08), (1.22, -0.86), (1.05, -0.78), (0.8, -0.72), (0, -0.72)], 0.035)
            k.bolt_circle(-0.86, 1.12, 24, 0.045)
        for s in (1, -1):
            a = s * ANKLE_LUG_AZ
            with k.at(Ry(-a)):
                for off in (-0.32, 0.32):
                    with k.at(T(0, 0, off)):
                        k.plate(round_poly([(0.8, -1.05), (1.3, -1.0), (1.9, -0.5), (1.86, -0.18), (1.45, -0.12), (0.9, -0.7)], 0.16, 3), -0.075, 0.075, 0.018, sup=0)
        for yaw in BLADE_YAW:
            with k.at(Ry(yaw)), k.use(keep=True):
                hx, hy = BLADE_HINGE
                for off in (-0.62, 0.62):
                    with k.at(T(0, 0, off)):
                        k.plate(round_poly([(0.35, hy - 0.45), (hx + 0.1, hy - 0.42), (hx + 0.42, hy), (hx + 0.2, hy + 0.4), (0.5, hy + 0.32)], 0.2, 3), -0.11, 0.11, 0.022)
                pin(k, hx, hy, -0.8, 0.8, 0.17, 0.06, 6)
                # Worm housing that drives the blade sector.
                with k.at(T(hx - 0.32, hy + 0.62, 0)):
                    k.cyl((0, 0, -0.42), (0, 0, 0.42), 0.21)
                    k.box(0.5, 0.3, 0.3, 0.03, -0.12, -0.06, 0)


# Ploughshare centre line (x outward, y up from the hinge), half width, ridge
# height and skew, all at the planted pose.
BLADE = [(0.0, 0.0, 0.46, 0.34, 0.0), (0.6, 0.26, 0.68, 0.36, 0.0), (1.3, 0.32, 0.95, 0.40, 0.02), (2.05, 0.10, 1.12, 0.42, 0.06), (2.75, -0.45, 1.12, 0.40, 0.13),
         (3.3, -1.2, 0.95, 0.34, 0.21), (3.66, -2.02, 0.66, 0.26, 0.30), (3.86, -2.78, 0.32, 0.17, 0.38), (3.95, -3.3, 0.05, 0.05, 0.42)]


def blade(k, name, yaw):
    with k.use(bone="blade_" + name, soot=0.05), k.at(T(*ANKLE), Ry(yaw), T(BLADE_HINGE[0], BLADE_HINGE[1], 0)):
        c = np.array(BLADE)
        n = int(round(k.lv((24, 11, 7, 4, 3))))
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c[:, :2], axis=0), axis=1))])
        s = np.linspace(0, ln[-1], n)
        q = np.stack([smooth_interp(s, ln, c[:, i]) for i in range(5)], 1)

        def section(row, tan, grow=0.0):
            x, y, hw, rh, skew = row
            nrm = np.array((-tan[1], tan[0]))  # outer (upper) side of the blade
            hw, rh = hw + grow, rh + grow
            pts, w = [], []
            # (across, height, wear) from the left edge over the ridge and back
            prof = [(-1, 0.0, 1), (-0.93, 0.16, 1), (-0.8, 0.2, 0), (-0.5, 0.34, 0), (-0.24, 0.62, 0), (-0.13, 0.94, 1), (0.13, 0.94, 1), (0.24, 0.62, 0), (0.5, 0.34, 0), (0.8, 0.2, 0), (0.93, 0.16, 1), (1, 0.0, 1),
                    (0.8, -0.2, 0), (0.35, -0.42, 0), (-0.35, -0.42, 0), (-0.8, -0.2, 0)]
            if k.d >= 2:
                prof = [prof[i] for i in (0, 5, 6, 11, 13, 14)]
            for a, h, ww in prof:
                roll = skew * 0.55
                z = a * hw * math.cos(roll) - h * rh * math.sin(roll)
                hh = h * rh * math.cos(roll) + a * hw * math.sin(roll)
                pts.append((x + nrm[0] * hh, y + nrm[1] * hh, z + skew))
                w.append(ww)
            return pts, w
        tan = np.gradient(q[:, :2], axis=0)
        tan /= np.linalg.norm(tan, axis=1, keepdims=True)
        rings, wear = zip(*(section(r, t) for r, t in zip(q, tan)))
        # Rings run counter-clockwise seen from the tip, so reverse the order.
        k.loft(np.array(rings)[:, ::-1], np.array(wear, float)[:, ::-1], angle=42)
        # Bolted wear shoe over the working end.
        m = int(n * 0.52)
        with k.use(mat=STEEL):
            grow = np.full(n - m, 0.035)
            rings, wear = zip(*(section(r, t, g) for r, t, g in zip(q[m:], tan[m:], grow)))
            wear = np.array(wear, float)
            wear[0] = 1.0
            k.loft(np.array(rings)[:, ::-1], wear[:, ::-1], angle=42)
        if k.d == 0:
            for i in (m + 1, m + 4):
                x, y, hw, rh, sk = q[i]
                nr = np.array((-tan[i][1], tan[i][0], 0))
                for a in (-0.62, 0.62):
                    k.bolts([np.array((x, y, sk + a * hw)) + nr * (0.27 * rh + 0.03 + a * hw * math.sin(sk * 0.55))], nr, 0.075, washer=False)
        # Shank: a cast rib with lightening holes over the back of the blade.
        i1 = int(n * 0.66)
        up = np.array([(-t[1], t[0]) for t in tan])
        lowc = q[:i1, :2] + up[:i1] * 0.12
        hgt = np.interp(np.linspace(0, 1, i1), [0, 0.15, 0.45, 0.8, 1], [0.5, 0.72, 0.78, 0.6, 0.16])
        topc = q[:i1, :2] + up[:i1] * (q[:i1, 3:4] + hgt[:, None])
        outline = np.concatenate([lowc, topc[::-1]])
        holes = []
        if k.d == 0:
            for f0, f1 in ((0.2, 0.42), (0.5, 0.74)):
                a, b = int(i1 * f0), int(i1 * f1)
                l2, t2 = q[a:b + 1, :2] + up[a:b + 1] * (q[a:b + 1, 3:4] + 0.1), q[a:b + 1, :2] + up[a:b + 1] * (q[a:b + 1, 3:4] + hgt[a:b + 1, None] - 0.18)
                holes.append(round_poly(np.concatenate([l2, t2[::-1]]), 0.12, 2))
        if i1 >= 3:
            with k.at(T(0, 0, 0.03)):
                k.plate(outline, -0.13, 0.13, 0.03, holes, sup=0)
        # Edge flange on the shank.
        if k.d < 2:
            fr = [np.block([[np.column_stack([(0, 0, 1), (*u, 0), (*t, 0)]), np.array((*p, 0.03))[:, None]], [np.zeros((1, 3)), 1]]) for p, u, t in zip(topc, up, tan)]
            k.beam([(0, 0.5, 0.1)] * i1, 0.02, 0.06, frames=fr)
        # Toothed sector at the hinge.
        g = gear(20, 0.5, 0.62)
        a = np.arctan2(g[:, 1], g[:, 0]) % TAU
        with k.use(mat=STEEL, soot=0.5):
            if k.d == 0:
                k.plate(g, -0.3, 0.3, 0.02, sup=0)
        k.cyl((0, 0, -0.5), (0, 0, 0.5), 0.36)


def smooth_interp(s, x, y):
    """Monotone-friendly cubic through the blade stations."""
    m = np.gradient(y, x)
    i = np.clip(np.searchsorted(x, s, side="right") - 1, 0, len(x) - 2)
    h = x[i + 1] - x[i]
    t = (s - x[i]) / h
    return ((2 * t ** 3 - 3 * t ** 2 + 1) * y[i] + (t ** 3 - 2 * t ** 2 + t) * h * m[i] + (-2 * t ** 3 + 3 * t ** 2) * y[i + 1] + (t ** 3 - t ** 2) * h * m[i + 1])


def build(k):
    if k.d >= 3:
        with k.use(keep=True):
            distant(k, k.d < 4)
        return
    coxa(k)
    femur(k)
    shin(k)
    # People stand beside the foot, so the near level keeps more of it.
    near = 2 <= k.d < 2.5
    with k.detail(1.25 if near else k.d):
        ankle(k)
    with k.detail(1.0 if near else k.d):
        for n, yaw in zip("abc", BLADE_YAW):
            blade(k, n, yaw)
    piston(k, (*H.HIP_PISTON["a"], 0), (*H.HIP_PISTON["b"], 0), 0.4, 5.9, ("hip_barrel", "hip_rod"), (-0.72, 0.72), 6.3)
    piston(k, (*H.KNEE_PISTON["a"], 0), (*H.KNEE_PISTON["b"], 0), 0.36, 8.6, ("knee_barrel", "knee_rod"), (-0.6, 0.6), 8.6)
    for n, s in (("l", 1), ("r", -1)):
        ankle_piston(k, *ankle_pivots(s), s, n)


def distant(k, fine):
    """A leg beyond 250 m (fine) or 700 m: the outline and the two tones of the
    armour, nowhere thinner than a pixel of a phone."""
    turn = Ry(math.pi / 2)  # beam axis along the limb: width across, height in plane

    def limb(stations, caps=(True, True)):
        """(x along the limb, width, height, offset in the plane) per ring."""
        k.beam([(0, w, h) for _, w, h, _ in stations], 0.0, 0.0, frames=[T(x, y, 0) @ turn for x, _, _, y in stations], caps=caps)
    with k.use(bone="coxa", soot=0.4):
        k.box(3.0, 3.6, 2.4, 0.0, H.HIP_R - 0.4, H.HIP_Y, 0)
    with k.use(bone="femur", soot=0.35), k.at(MF):
        limb([(-1.0, 2.4, 2.5, 0), (9.6, 2.7, 3.3, 0.1), (19.4, 2.5, 2.6, 0.1), (23.2, 2.9, 3.2, 0)] if fine else [(-1.0, 2.4, 2.5, 0), (9.6, 2.9, 3.5, 0.2), (23.4, 2.9, 3.6, 0)])
        with k.use(mat=CERAMIC, soot=0.15):
            if fine:
                for x in (1.2, 3.1, 5.0, 6.9):
                    limb([(x, 3.0, 0.5, 1.52 + x * 0.04), (x + 1.95, 3.0, 0.5, 1.36 + x * 0.04)])
                for s in (1, -1):
                    k.plate([(10.35, -1.2), (17.9, -0.95), (17.8, 0.95), (10.25, 1.3)], *sorted((s * 1.2, s * 1.4)), 0.0, sup=0, back=False)
                with k.at(T(22, 0, -1.75)):
                    k.lathe([(0, 0), (1.7, 0), (1.7, 3.5), (0, 3.5)], 0.0, facets=8)
            else:
                limb([(1.2, 3.1, 0.6, 1.5), (8.8, 3.1, 0.7, 1.95)])
    with k.use(bone="shin", soot=0.25), k.at(MS):
        limb([(-5.8, 0.7, 0.8, -0.4), (0, 2.4, 3.1, 0), (15, 1.8, 2.0, 0), (36, 1.6, 1.7, 0)])
        with k.use(mat=CERAMIC, soot=0.1):
            for a, b, w0, w1, y0, y1 in ((2.0, 8.2, 2.1, 1.9, 1.6, 1.3), (8.2, 14.6, 1.95, 1.8, 1.45, 1.1), (16.4, 22.6, 2.5, 2.3, 0.95, 0.85), (22.4, 28.8, 2.35, 2.1, 0.92, 0.8), (28.6, 34.9, 2.2, 1.9, 0.86, 0.72)) if fine else ((2.0, 34.0, 2.2, 1.9, 1.5, 0.95),):
                limb([(a, w0, 0.7, y0), (b, w1, 0.6, y1)])
    with k.use(bone="collar", mat=STEEL, soot=0.35), k.at(MS):
        limb([(35.5, 1.5, 1.5, 0), (38.2, 1.6, 1.6, 0), (38.4, 2.2, 2.2, 0), (H.SHIN, 1.7, 1.7, 0)] if fine else [(35.5, 1.6, 1.6, 0), (H.SHIN, 1.9, 1.9, 0)], (False, False))
    if fine:  # the cylinders show that it is hydraulics that lift the leg
        for a, b, r, part in ((H.HIP_PISTON["a"], H.HIP_PISTON["b"], 0.95, "hip"), (H.KNEE_PISTON["a"], H.KNEE_PISTON["b"], 0.85, "knee")):
            a, b = np.array((*a, 0.0)), np.array((*b, 0.0))
            m = a + (b - a) * 0.72
            for bone, p0, p1, w in ((part + "_barrel", a, m, r), (part + "_rod", m, b, r * 0.62)):
                with k.use(bone=bone, mat=STEEL if bone.endswith("rod") else IRON), k.at(frame(p0, p1 - p0)):
                    k.beam([(0, 1.9, w), (np.linalg.norm(p1 - p0), 1.9, w)], 0.0, 0.0, caps=(False, False))
    with k.use(bone="foot", soot=0.1), k.at(T(*ANKLE)):
        with k.at(Rx(-math.pi / 2)):
            k.lathe([(0, -2.1), (1.0, -1.7), (1.35, -0.9), (1.1, 0.7), (0, 0.8)], 0.0, facets=6 if fine else 4)
    for n, yaw in zip("abc", BLADE_YAW):
        with k.use(bone="blade_" + n), k.at(T(*ANKLE), Ry(yaw), T(BLADE_HINGE[0], BLADE_HINGE[1], 0)):
            st = [(-0.3, 0.2, 0.0, 1.2, 0.9), (1.4, 0.55, -0.12, 2.0, 1.1), (2.7, -0.35, -0.75, 2.2, 0.9), (3.6, -1.9, -1.2, 1.4, 0.6), (3.95, -3.3, -1.5, 0.3, 0.25)] if fine else [(-0.3, 0.2, 0.0, 1.2, 0.9), (2.4, 0.1, -0.6, 2.2, 0.9), (3.9, -3.2, -1.3, 0.4, 0.3)]
            k.beam([(0, w, h) for *_, w, h in st], 0.0, 0.0, frames=[T(x, y, 0.1 * x) @ Rz(a) @ turn for x, y, a, _, _ in st])


def ankle_piston(k, a, b, s, n):
    """Slim cylinder whose eyes turn about the tangential lug pins."""
    az = s * ANKLE_LUG_AZ
    tang = np.array((-math.sin(az), 0, math.cos(az)))
    total = np.linalg.norm(b - a)
    r, rr = 0.2, 0.125
    m = frame(a, b - a, tang)
    with k.at(m):
        with k.use(bone="ankle_barrel_" + n, soot=0.2):
            with k.at(Ry(math.pi / 2), T(0, 0, -0.22)):
                k.lathe([(0, 0), (0.24, 0), (0.24, 0.44), (0, 0.44)], 0.02)
            bl = 3.0
            k.lathe([(0, 0.1), (0.17, 0.12), (0.24, 0.3), (0.24, 0.5), (r, 0.55), (r, bl - 0.4), (0.255, bl - 0.36), (0.255, bl - 0.1), (0.2, bl - 0.05), (0.2, bl), (rr, bl)], 0.02)
            k.bolt_circle(bl - 0.1, 0.225, 8, 0.022)
        with k.use(bone="ankle_rod_" + n, mat=STEEL):
            k.cyl((0, 0, total - 3.3), (0, 0, total - 0.2), rr)
            with k.at(T(0, 0, total), Ry(math.pi / 2), T(0, 0, -0.21)):
                k.lathe([(0, 0), (0.23, 0), (0.23, 0.42), (0, 0.42)], 0.02)
    # Pins through the lugs.
    with k.use(bone="collar"):
        k.cyl(a - tang * 0.48, a + tang * 0.48, 0.1)
    with k.use(bone="foot"):
        k.cyl(b - tang * 0.48, b + tang * 0.48, 0.1)
