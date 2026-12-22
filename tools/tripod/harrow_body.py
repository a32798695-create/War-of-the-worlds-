"""Yoke, toothed ring, gimbal, crown and lamps of the Harrow, in rig space.

The bell itself is in harrow_bell.py. Bones: yoke, ring, pinion_0..2, gimbal,
bell, shutter_0..3, rotor, mount, emitter, lamp carriages/forks/pods, cap_0..6.
"""
import math

import numpy as np

import harrow_bell
import harrow_spec as H
from harrow_leg import chipped, clamps, loom, pin
from meshkit import (CERAMIC, COPPER, IRON, LENS, RUBBER, STEEL, TAU, Rx, Ry, Rz, T, circle, fillet_path, frame, gear,
                     offset, rect, round_poly, spline, unit)

UP = Rx(-math.pi / 2)                 # local +Z becomes rig +Y
BAY_YAW = [y + math.pi / 3 for y in H.LEG_YAW]


def polar(r, a, y=0.0):
    return np.array((r * math.cos(a), y, -r * math.sin(a)))


def pinion_at(i):
    return polar(H.RING_R + H.PINION_R, BAY_YAW[i], H.RING_Y)


def pipe_frame(i):
    """Frame of a crown stack: +X outward, +Z up along its leaning axis."""
    r, a, _, _, lean = H.PIPES[i]
    a = math.radians(a)
    return T(*polar(r, a, H.CHEST_Y)) @ Ry(a) @ Rz(-math.radians(lean)) @ UP


# Relative radius along two of the stacks: a widening trumpet and a belly.
FLARE = {1: ((0.12, 0.72, 0.9), (0.60, 0.97, 1.0)), 4: ((0.2, 0.52, 0.85), (0.80, 1.10, 1.0))}


def stack_radius(i, z):
    bore, ln = H.PIPES[i][2:4]
    return bore * float(np.interp(z / ln, *FLARE.get(i, ((0, 1), (1, 1)))))


def stack_point(i, z, x=0.0, y=0.0):
    return (pipe_frame(i) @ np.array((x, y, z, 1.0)))[:3]


def cap_hinge(i):
    bore, ln = H.PIPES[i][2:4]
    return stack_point(i, ln + 0.06, bore * 1.32)


def joints():
    out = [("yoke", (0, H.STANCE, 0), 0.0), ("ring", (0, H.RING_Y, 0), 0.0)]
    out += [("pinion_%d" % i, pinion_at(i), 0.0) for i in range(3)]
    out += harrow_bell.joints()
    for n, s in (("a", 1), ("b", -1)):
        out.append(("lamp_%s_cart" % n, (0, H.LAMP_RAIL_Y, 0), 0.0))
        out.append(("lamp_%s_fork" % n, (s * H.LAMP_R, H.LAMP_Y + 1.35, 0), 0.0))
        out.append(("lamp_%s_pod" % n, (s * H.LAMP_R, H.LAMP_Y, 0), 0.0))
    out += [("cap_%d" % i, cap_hinge(i), 0.0) for i in range(len(H.PIPES))]
    return [(n, np.asarray(o, float), y) for n, o, y in out]


# --- static carriage -----------------------------------------------------------
def carriage(k):
    y0 = H.STANCE
    with k.use(bone="yoke", soot=0.25):
        with k.at(T(0, y0, 0), UP):
            k.lathe([(5.72, -1.6), (6.5, -1.6), (6.78, -1.42), (6.78, -1.12), (6.42, -1.02), (6.42, -0.55), (6.78, -0.45), (6.78, -0.16), (5.9, -0.16), (5.72, -0.34), (5.72, -1.6)], 0.035)
            k.bolt_circle(-1.6, 6.15, 72, 0.055, up=-1)
            k.bolt_circle(-1.12, 6.6, 60, 0.045)
            if k.d < 2:
                for i in range(48 if k.d == 0 else 24):
                    a = TAU * i / (48 if k.d == 0 else 24)
                    with k.at(Rz(a), Rx(math.pi / 2)):
                        k.plate([(6.36, -1.06), (6.74, -1.1), (6.74, -0.46), (6.36, -0.5)], -0.035, 0.035, 0.0, sup=0)
            # Roller race under the turning ring.
            with k.use(mat=STEEL, soot=0.5):
                k.lathe([(6.0, -0.16), (6.62, -0.16), (6.62, -0.1), (6.0, -0.1), (6.0, -0.16)], 0.0)
                if k.d == 0:
                    for i in range(60):
                        with k.at(Rz(TAU * i / 60)):
                            k.tube([(6.05, 0, -0.06), (6.58, 0, -0.06)], 0.075, 6, caps=False)
        for yaw in H.LEG_YAW:
            with k.at(Ry(yaw)):
                hip_clevis(k, y0)
        for i, yaw in enumerate(BAY_YAW):
            with k.at(Ry(yaw)):
                bay(k, y0, i)
        lamp_rail(k)
        slack(k, y0)
        # Ring main: pipes and a hose tray around the inside of the carriage.
        for r, y, rad, mat in ((5.55, -0.62, 0.1, COPPER), (5.5, -0.95, 0.075, COPPER), (5.56, -1.28, 0.12, IRON)):
            with k.use(mat=mat):
                a = np.linspace(0, TAU, 49 if k.d == 0 else 25)
                k.tube(np.stack([r * np.cos(a), np.full(len(a), y0 + y), -r * np.sin(a)], 1), rad, 6, caps=False)
        if k.d == 0:
            for i in range(24):
                with k.at(T(0, y0, 0), Ry(TAU * (i + 0.5) / 24)):
                    k.box(0.16, 0.95, 0.09, 0.0, 5.6, -0.95, 0)


def hip_clevis(k, y0):
    """Cheeks and jaws that hold one hip pin outside the toothed ring."""
    r, y = H.HIP_YAW_R, H.HIP_Y
    for s in (1, -1):
        p = round_poly([(5.95, y0 - 2.1), (7.6, y - 2.62), (9.1, y - 2.62), (9.35, y - 1.9), (9.05, y - 0.9), (8.55, y + 0.4), (8.75, y + 1.7), (9.2, y + 2.15), (9.05, y + 2.6), (7.75, y + 2.6), (7.5, y + 2.0), (7.52, y - 0.95), (6.6, y0 - 0.9), (5.95, y0 - 0.9)],
                       [0.2, 0.3, 0.4, 0.4, 0.6, 0.6, 0.3, 0.2, 0.2, 0.3, 0.3, 0.4, 0.1, 0.1], 2 if k.d < 2 else 1)
        h1 = round_poly([(7.85, y - 0.35), (8.32, y - 0.35), (8.3, y + 0.5), (8.45, y + 1.65), (7.85, y + 1.75)], 0.18, 2)
        h2 = round_poly([(7.0, y0 - 1.75), (8.6, y - 2.2), (8.72, y - 1.3), (7.7, y - 1.05)], 0.22, 2)
        k.plate(p, *sorted((s * 1.24, s * 1.46)), 0.03, [h1, h2], sup=0)
        k.plate(p, *sorted((s * 1.17, s * 1.53)), 0.03, [offset(p, 0.12)], sup=0)
        k.bolts([(6.3, y0 - 1.75, s * 1.46), (6.3, y0 - 1.2, s * 1.46), (6.75, y0 - 1.2, s * 1.46), (8.95, y - 2.1, s * 1.46), (8.9, y + 2.35, s * 1.46), (8.0, y + 2.3, s * 1.46)], (0, 0, s), 0.075, washer=True)
    with k.at(T(r, y, 0), UP):
        for z0, z1 in ((2.14, 2.52), (-2.52, -2.14)):
            eye = round_poly([(-1.15, -1.4), (0.35, -1.4), (1.05, -0.75), (1.05, 0.75), (0.35, 1.4), (-1.15, 1.4)], [0.1, 0.5, 0.5, 0.5, 0.5, 0.1], 3)
            k.plate(eye, z0, z1, 0.035, [circle(0.8, 14 if k.d < 2 else 8)], sup=0)
            k.lathe([(0.8, z0 - 0.09), (1.02, z0 - 0.09), (1.02, z1 + 0.09), (0.8, z1 + 0.09)], 0.02)
            k.bolt_circle(z1 + 0.09, 0.91, 12, 0.045)
    k.box(0.5, 0.42, 2.5, 0.05, 7.55, y - 2.32, 0)
    # Swivel unions feeding the leg.
    with k.use(mat=COPPER, soot=0.35):
        for s in (0.5, -0.5):
            k.tube(fillet_path([(5.6, y0 - 0.95, s), (5.6, y0 - 2.1, s), (7.3, y0 - 2.35, s), (8.0, y - 2.75, s * 0.6), (8.7, y - 2.95, s * 0.35), (8.7, y - 2.6, s * 0.35)], 0.35, 3), 0.11, 7)


def bay(k, y0, index):
    """Machinery between two hips: drive for the ring, pumps, tank, catwalk."""
    # Slewing motor and pinion bearing.
    px = H.RING_R + H.PINION_R
    with k.at(T(px, y0, 0), UP):
        k.lathe([(0, -2.75), (0.4, -2.75), (0.52, -2.6), (0.52, -1.35), (0.66, -1.28), (0.66, -1.05), (0.5, -0.98), (0.5, -0.35), (0.62, -0.28), (0.62, -0.12), (0.3, -0.1), (0, -0.1)], 0.025)
        k.bolt_circle(-1.05, 0.59, 12, 0.035)
        if k.d < 2:
            for i in range(14):
                with k.at(Rz(TAU * i / 14), Rx(math.pi / 2)):
                    k.plate([(0.5, -2.45), (0.62, -2.38), (0.62, -1.5), (0.5, -1.43)], -0.018, 0.018, 0.0, sup=0)
        with k.at(T(0, 0, 0.92)):
            k.lathe([(0, -0.08), (0.62, -0.08), (0.62, 0.1), (0.4, 0.16), (0.36, 0.34), (0, 0.34)], 0.025)
            k.bolt_circle(0.1, 0.52, 10, 0.035)
    # Bracket: lower arm to the carriage, upper arm to the top bearing.
    for s in (1, -1):
        p = round_poly([(6.4, y0 - 1.55), (7.35, y0 - 1.62), (8.45, y0 - 1.32), (8.62, y0 - 0.9), (8.6, y0 + 0.9), (8.45, y0 + 1.12), (7.7, y0 + 1.12), (7.62, y0 + 0.92), (8.2, y0 + 0.78), (8.22, y0 - 0.55), (7.6, y0 - 0.85), (6.4, y0 - 0.6)], 0.14, 2)
        k.plate(p, *sorted((s * 0.62, s * 0.74)), 0.02, sup=0)
    k.box(0.3, 1.9, 1.3, 0.03, 8.45, y0 + 0.02, 0)
    # Verdigris receiver tanks either side of the drive.
    for s in (1, -1):
        with k.use(mat=COPPER, soot=0.3), k.at(Ry(s * 0.262), T(7.45, y0 - 0.98, 0)):
            with k.at(Ry(0.0), T(0, 0, -0.72)):
                k.lathe([(0, 0), (0.3, 0.05), (0.42, 0.2), (0.42, 1.24), (0.3, 1.39), (0, 1.44)], 0.0)
            with k.use(mat=IRON):
                for z in (-0.4, 0.4):
                    with k.at(T(0, 0, z)):
                        k.lathe([(0.42, -0.05), (0.47, -0.05), (0.47, 0.05), (0.42, 0.05)], 0.0)
                    k.box(0.85, 0.1, 0.12, 0.012, -0.42, -0.36, z)
        with k.use(mat=COPPER):
            a = s * 0.262
            c = polar(7.45, a, y0 - 0.55)
            k.tube(fillet_path([c, c + (0, 0.25, 0), polar(6.95, a * 0.8, y0 - 0.28), polar(6.7, a * 0.6, y0 - 0.3)], 0.15), 0.07, 8)
    # Relief valve: a bell-mouthed vent that puffs steam.
    with k.use(mat=COPPER, soot=0.45):
        v = polar(8.0, -0.42, y0 - 1.55)
        k.tube(fillet_path([polar(6.7, -0.42, y0 - 1.3), polar(7.5, -0.42, y0 - 1.3), v, v + (0, -0.5, 0)], 0.25), 0.11, 9)
        with k.at(T(*(v + (0, -0.5, 0))), Rx(math.pi / 2)):
            k.lathe([(0.11, -0.02), (0.13, 0.12), (0.26, 0.42), (0.22, 0.42), (0.1, 0.12)], 0.0)
    # Catwalk with grating bars and rails hung under the machinery.
    if k.d < 2:
        y = y0 - 2.0
        a0, a1 = -0.40, 0.40
        n = 9
        aa = np.linspace(a0, a1, n)
        for r in (6.95, 7.75):
            k.tube(np.array([polar(r, a, y) for a in aa]), 0.05, 5)
        if k.d == 0:
            for a in np.linspace(a0, a1, 40):
                with k.at(Ry(a), T(7.35, y + 0.02, 0)):
                    k.box(0.82, 0.05, 0.02, 0.0)
            k.handrail([polar(7.8, a, y) for a in aa])
            for a in (a0, 0.0, a1):
                k.tube([polar(6.95, a, y), polar(6.85, a, y0 - 1.3)], 0.035, 5)
                k.tube([polar(7.75, a, y), polar(6.9, a, y0 - 1.1)], 0.03, 5)
            p = polar(7.35, a1 - 0.03, y)
            k.rungs(p + (0, -2.6, 0), p, unit(polar(1, a1)), 0.44, 0.0001, 0.32)
            for s in (0.22, -0.22):
                q = np.cross((0, 1, 0), unit(polar(1, a1))) * s
                k.tube([p + q, p + q + (0, -2.7, 0)], 0.03, 5)


def slack(k, y0):
    """Drooping cables from hip to machinery bay, and idle tackle under it."""
    if k.d > 1:
        return
    rng = np.random.default_rng(17)
    f = np.linspace(0, 1, 13)[:, None]
    for yaw in H.LEG_YAW:
        for s in (1, -1):
            a, b = polar(8.3, yaw + s * 0.2, y0 - 2.0), polar(8.62, yaw + s * (math.pi / 3 - 0.09), y0 - 1.25)
            with k.use(mat=RUBBER):
                for sag, r in ((1.7, 0.055), (2.25, 0.036), (1.25, 0.036), (1.45, 0.028)):
                    sag *= 0.85 + 0.3 * rng.random()
                    p = a * (1 - f) + b * f - sag * 4 * f * (1 - f) * (0, 1, 0)
                    k.tube(p + rng.normal(0, 0.06, 3) * np.sin(f * math.pi), r, 5, caps=False)
    for yaw in BAY_YAW:
        for da, r, ln in ((-0.33, 7.85, 3.6 + rng.random()), (0.12, 7.9, 1.7 + rng.random())):
            p = polar(r, yaw + da, y0 - 2.0)
            k.tube([p, p - (0, ln, 0)], 0.032, 4, caps=False)
            with k.at(T(*(p - (0, ln, 0)))):
                k.box(0.2, 0.36, 0.14, 0.0)
                t = np.linspace(-0.6, 3.6, 8)
                k.tube(np.stack([0.11 * np.sin(t), -0.3 + 0.11 * np.cos(t), 0 * t], 1), 0.024, 4, caps=False)


def lamp_rail(k):
    y = H.LAMP_RAIL_Y
    with k.at(T(0, y, 0), UP):
        k.lathe([(5.98, -0.17), (6.32, -0.17), (6.32, -0.11), (6.18, -0.09), (6.18, 0.09), (6.32, 0.11), (6.32, 0.17), (5.98, 0.17), (5.98, 0.11), (6.12, 0.09), (6.12, -0.09), (5.98, -0.11), (5.98, -0.17)], 0.0)
    if k.d < 2:
        for i in range(18):
            with k.at(T(0, y, 0), Ry(TAU * (i + 0.5) / 18)):
                k.box(0.34, 0.5, 0.12, 0.015, H.LAMP_R, 0.42, 0)
                k.box(0.5, 0.08, 0.28, 0.01, H.LAMP_R, 0.2, 0)
    # Busbars that feed the lamps.
    with k.use(mat=COPPER, soot=0.1):
        a = np.linspace(0, TAU, 49 if k.d == 0 else 25)
        for r, dy in ((5.86, 0.05), (5.86, -0.07)):
            k.tube(np.stack([r * np.cos(a), np.full(len(a), y + dy), -r * np.sin(a)], 1), 0.028, 4, caps=False)


# --- turning ring, hub and crown --------------------------------------------------
def ring(k):
    y = H.RING_Y
    with k.use(bone="ring", soot=0.3):
        with k.at(T(0, y, 0), UP):
            teeth = gear(H.RING_TEETH, 6.78, 7.3) if k.d < 3 else circle(7.1, 20)
            with k.use(mat=STEEL if k.d == 0 else IRON, soot=0.6):
                k.plate(teeth, -0.4, 0.4, 0.02, [circle(6.35, 48 if k.d < 2 else 16)], sup=0)
            k.lathe([(5.78, -0.34), (6.42, -0.34), (6.42, 0.48), (6.62, 0.5), (6.62, 0.74), (6.36, 0.8), (6.3, 1.02), (5.95, 1.02), (5.78, 0.86), (5.78, -0.34)], 0.03)
            k.bolt_circle(0.74, 6.5, 48, 0.05)
            with k.use(mat=CERAMIC, soot=0.15):
                for i in range(16):
                    a0, a1 = TAU * (i + 0.03) / 16, TAU * (i + 0.97) / 16

                    def f(u, v, a0=a0, a1=a1):
                        a = a0 + (a1 - a0) * u
                        return np.stack([(5.98 + 0.32 * (1 - v)) * np.cos(a), (5.98 + 0.32 * (1 - v)) * np.sin(a), 1.06 + v * 0.34 + 0 * u], -1)
                    k.shell(f, 2.3, 0.5, 0.12, 4, 2, chips=0.12, back=False)
        # Four arched arms rise from the ring to the hub.
        for i in range(4):
            with k.at(Ry(TAU * (i + 0.5) / 4)):
                arm(k)
        hub(k)


ARM_IN = [(5.86, 32.2), (5.66, 33.1), (5.0, 34.05), (3.9, 34.75), (2.7, 35.05), (1.3, 35.1)]
ARM_OUT = [(1.3, 36.3), (2.8, 36.2), (4.3, 35.85), (5.6, 35.0), (6.35, 33.6), (6.5, 32.2)]


def arm(k):
    n = 13 if k.d == 0 else 7
    a, b = spline(ARM_IN, n), spline(ARM_OUT, n)
    p = np.concatenate([a, b])[::-1]
    inner = lambda f: np.array([np.interp(f, np.linspace(0, 1, n), a[:, i]) for i in (0, 1)])
    outer = lambda f: np.array([np.interp(1 - f, np.linspace(0, 1, n), b[:, i]) for i in (0, 1)])
    holes = []
    if True:
        for f0, f1 in ((0.1, 0.27), (0.33, 0.5), (0.56, 0.72)):
            q = [inner(f0), inner((f0 + f1) / 2), inner(f1), outer(f1), outer((f0 + f1) / 2), outer(f0)]
            c = np.mean(q, axis=0)
            holes.append(round_poly(np.array([c + (v - c) * 0.62 for v in q]), 0.14, 2))
    for s in (1, -1):
        k.plate(p, *sorted((s * 0.24, s * 0.36)), 0.0, holes, sup=0)
    k.plate(p, -0.44, 0.44, 0.025, [offset(p, 0.11)], sup=0)
    if k.d == 0:
        for h in holes:
            k.plate(offset(h, -0.07), 0.35, 0.41, 0.012, [h], sup=0, back=False)
        t = np.gradient(b, axis=0)
        nr = np.stack([t[:, 1], -t[:, 0]], 1)
        nr /= np.linalg.norm(nr, axis=1, keepdims=True)
        for q, m in zip(b[1:-1], nr[1:-1]):
            k.bolts([(*q, 0.36), (*q, -0.36)], (*m, 0), 0.05)
    k.box(1.0, 0.24, 1.15, 0.03, 6.15, 32.26, 0)
    k.bolts([(x, 32.38, z) for x in (5.8, 6.5) for z in (-0.47, 0.47)], (0, 1, 0), 0.07, washer=True)
    # Wind trunk that feeds the crown, riding on the arm.
    with k.use(mat=COPPER, soot=0.4):
        path = np.array([(q[0] + 0.12, q[1] + 0.32, 0.0) for q in b[::-1]])
        k.tube(np.vstack([[(6.62, 31.9, 0)], path[1:], [(1.4, 36.75, 0)]]), 0.21, 9)
        if k.d < 2:
            for f in (0.18, 0.42, 0.66, 0.88):
                i = int(f * (n - 1))
                q, q2 = path[i], path[min(i + 1, n - 1)]
                with k.at(frame(q, q2 - q)):
                    k.lathe([(0.21, -0.06), (0.29, -0.06), (0.29, 0.06), (0.21, 0.06)], 0.012)
    if k.d == 0:
        path = spline([(6.3, 32.5, 0.5), (6.2, 33.6, 0.5), (5.4, 34.95, 0.5), (3.9, 35.85, 0.5), (1.6, 36.2, 0.5)], 14)
        loom(k, path, 4, 0.045, 0.09, seed=71)


def hub(k):
    with k.at(T(0, 0, 0), UP):
        k.lathe([(0, 34.55), (1.25, 34.55), (1.5, 34.75), (1.5, 35.0), (1.36, 35.08), (1.36, 35.95), (1.62, 36.05), (1.62, 36.3), (1.2, 36.36), (0, 36.36)], 0.035)
        k.bolt_circle(36.3, 1.5, 20, 0.055)
        k.bolt_circle(34.55, 1.12, 16, 0.05, up=-1)
        # Wind chest: a bolted eight-sided pressure box, as wide as a room.
        k.lathe([(0, 36.36), (1.7, 36.4), (3.6, 36.6), (4.02, 36.6), (4.02, 36.74), (3.84, 36.8), (3.84, 37.2), (4.02, 37.26), (4.2, 37.28), (4.2, 37.5), (0, 37.5)], 0.03, facets=8, start=TAU / 16)
        k.lathe([(1.3, 36.4), (3.5, 36.52), (3.5, 36.6), (1.3, 36.6)], 0.0, facets=8, start=TAU / 16)
    if k.d == 0:
        side = 3.84 * math.cos(TAU / 16)
        for i in range(8):
            with k.at(Ry(TAU * i / 8), T(side, 37.0, 0), Ry(math.pi / 2)):
                k.plate(rect(2.35, 0.34), 0.0, 0.045, 0.015, sup=0)
                k.bolts([(x, yy, 0.045) for x in (-1.05, -0.35, 0.35, 1.05) for yy in (-0.12, 0.12)], (0, 0, 1), 0.035)
            c0, c1 = (polar(4.1, TAU * (i + q) / 8 + TAU / 16, 37.5) for q in (0, 1))
            k.handrail([c0, c1], posts=1.5)
            k.bolt_row(c0 * (1.0, 0, 1.0) + (0, 37.27, 0), c1 * (1.0, 0, 1.0) + (0, 37.27, 0), 9, (0, -1, 0), 0.05)
        # Valve gear on the lid between the stacks.
        for az, r in ((46, 1.75), (101, 2.1), (158, 2.2), (217, 1.85), (276, 2.2), (338, 3.0)):
            with k.at(T(*polar(r, math.radians(az), 37.5)), Ry(math.radians(az)), UP):
                k.lathe([(0, 0), (0.24, 0), (0.24, 0.06), (0.13, 0.1), (0.13, 0.5), (0.2, 0.56), (0.2, 0.62), (0, 0.62)], 0.0, seg=8)
                a = np.linspace(0, TAU, 11)
                k.tube(np.stack([0.24 * np.cos(a), 0.24 * np.sin(a), 0 * a + 0.8], 1), 0.018, 4, caps=False)
                k.cyl((0, 0, 0.6), (0, 0, 0.82), 0.022, 0.0, 5)
    # Hangers for the gimbal.
    for s in (1, -1):
        p = round_poly([(-0.75, 34.75), (-0.5, 33.05), (-0.25, 32.86), (0.25, 32.86), (0.5, 33.05), (0.75, 34.75)], 0.18, 3)
        with k.at(Ry(math.pi / 2)):
            k.plate(p, *sorted((s * 1.72, s * 1.98)), 0.03)
        k.box(0.85, 0.3, 1.5, 0.04, s * 1.62, 34.72, 0)
        with k.at(T(s * 1.98, H.PIVOT_Y, 0), Ry(s * math.pi / 2)):
            k.lathe([(0, 0), (0.42, 0), (0.42, 0.1), (0.28, 0.13), (0.24, 0.24), (0, 0.24)], 0.02)
            k.bolt_circle(0.1, 0.35, 8, 0.035)


def gimbal(k):
    y = H.PIVOT_Y
    with k.use(bone="gimbal", mat=STEEL, soot=0.55):
        sq = round_poly(rect(3.1, 3.1), 0.7, 4)
        with k.at(T(0, y, 0), UP):
            k.plate(sq, -0.24, 0.24, 0.035, [offset(sq, 0.34)])
        for m in (np.eye(4), Ry(math.pi / 2)):
            with k.at(T(0, y, 0), m):
                for s in (1, -1):
                    if m is not None and abs(m[0, 0]) > 0.5:
                        k.cyl((s * 1.4, 0, 0), (s * 2.0, 0, 0), 0.2)
                    else:
                        k.cyl((s * 0.92, 0, 0), (s * 1.6, 0, 0), 0.2)


def stack(k, i):
    """One chimney of the crown, in its own frame."""
    r, _, bore, ln, _ = H.PIPES[i]
    rad = lambda z: stack_radius(i, z)
    foot = 0.55 + 0.7 * bore
    neck = ln - 0.5 - 0.6 * bore
    rf, rn = rad(foot), rad(neck)
    if k.d >= 1:
        # One closed skin per stack that survives every level: it is the outline.
        n = int(round(k.lv((16, 12, 7, 5, 5)) + (2 if bore > 0.7 and k.d < 3 else 0)))
        body = [(rad(z), z) for z in np.linspace(foot, neck, (5 if k.d < 3 else 3) if i in FLARE else 2)]
        lip = [(bore * 1.1, neck + 0.04), (bore * 1.1, ln - 0.42), (bore, ln - 0.38), (bore * 1.16, ln)] if k.d < 2.5 else [(bore * 1.1, ln)]
        with k.use(keep=True), k.detail(min(k.d, 2.0)):
            k.lathe([(rf * 0.5, 0)] + body + lip + [(0, ln - 0.02)], 0.0, facets=n)
    else:
        k.lathe([(0.0, 0), (rf * 0.5, 0), (rf * 0.5, 0.1), (rf * 0.44, 0.18), (rf, foot)], 0.0)
        k.lathe([(rad(z), z) for z in np.linspace(foot, neck, 9 if i in FLARE else 5)], 0.0)
        k.lathe([(rn, neck), (bore * 1.1, neck + 0.04), (bore * 1.1, ln - 0.42), (bore, ln - 0.38)], 0.0)
        k.lathe([(bore, ln - 0.38), (bore, ln - 0.1), (bore * 1.16, ln), (bore * 1.1, ln + 0.02), (bore * 0.92, ln - 0.08), (bore * 0.9, ln - 1.4), (0, ln - 1.45)], 0.0)
    with k.use(mat=IRON, soot=0.4):
        k.lathe([(0, 0), (rf * 0.98 + 0.1, 0), (rf * 0.98 + 0.1, 0.12), (rf * 0.55, 0.17)], 0.0)
        k.bolt_circle(0.12, rf * 0.84 + 0.04, max(6, int(rf * 14)), 0.045)
        n = max(2, int(ln / 2.1))
        for j in range(n):  # bands, each with a bolted clamp ear
            z = foot + (neck - foot) * j / (n - 1)
            q = rad(z)
            k.lathe([(q, z - 0.09), (q + 0.07, z - 0.09), (q + 0.07, z + 0.09), (q, z + 0.09)], 0.0)
            if k.d == 0:
                with k.at(Rz(2.2 + 1.3 * j)):
                    k.box(0.2, 0.16, 0.2, 0.0, q + 0.13, 0, z)
                    k.bolts([(q + 0.15, 0.08, z)], (0, 1, 0), 0.045)
        if i in (0, 3):  # finned section where the hot gas cools
            for z in np.arange(ln * 0.6, ln * 0.6 + 1.7, 0.21):
                k.lathe([(bore, z - 0.03), (bore * 1.24, z - 0.02), (bore * 1.24, z + 0.02), (bore, z + 0.03)], 0.0)
        if k.d == 0 and i in (0, 1, 3, 5):  # climbing irons on the lee side
            z0, z1 = foot + 0.2, neck - 0.1
            k.rungs((-rad(z0) if r else 0.0, 0 if r else rad(z0), z0), (-rad(z1) if r else 0.0, 0 if r else rad(z1), z1), (-1, 0, 0) if r else (0, 1, 0), 0.36, 0.17, 0.36, across=(0, 1, 0) if r else (1, 0, 0))
    # Mouth: flat upper lip, dark slot and ears, facing outward.
    zm = foot + 0.36
    with k.at(np.eye(4) if r > 0 else Rz(1.9), T(rad(zm), 0, 0)):
        w, s = rad(zm) * 1.15, 0.5 + 0.5 * bore
        with k.use(mat=IRON, soot=1.0):
            k.box(0.09, w, 0.42 * s, 0.0, -0.01, 0, zm)
        lip = np.array([(-0.05, -w / 2), (0.03, -w / 2), (0.03, w / 2), (-0.05, w / 2)])
        with k.at(T(0.05, 0, zm + 0.22 * s), Ry(-0.2)):
            k.plate(lip, 0.0, 0.95 * s, 0.008, sup=0)
        with k.at(T(0.04, 0, zm - 0.22 * s), Ry(0.25)):
            k.plate(lip, -0.55 * s, 0.0, 0.008, sup=0)
        for q in (1, -1):
            k.box(0.3 * s, 0.04, 0.72 * s, 0.0, 0.08, q * w * 0.54, zm + 0.02)


def crown(k):
    with k.use(bone="ring", mat=COPPER, soot=0.5):
        for i, (r, a, bore, ln, lean) in enumerate(H.PIPES):
            with k.at(pipe_frame(i)):
                stack(k, i)
            # Damper cap on a hinge, shut at rest.
            with k.use(bone="cap_%d" % i, mat=IRON, soot=0.7), k.at(T(*cap_hinge(i)), Ry(math.radians(a)), Rz(-math.radians(lean)), UP):
                with k.at(T(-bore * 1.32, 0, 0)):
                    k.lathe([(0, 0.0), (bore * 1.14, 0.0), (bore * 1.14, 0.05), (bore * 0.5, 0.13), (0, 0.15)], 0.0)
                    k.box(bore * 1.5, 0.08, 0.09, 0.0, bore * 0.6, 0, 0.12)
                k.box(0.34, 0.16, 0.16, 0.02, 0.2, 0, 0.05)
                with k.at(Rx(math.pi / 2)):
                    k.lathe([(0, -0.16), (0.055, -0.16), (0.055, 0.16), (0, 0.16)], 0.0)
        # Tie bars between neighbours and to the tall middle stack, plus guys.
        with k.use(mat=IRON, soot=0.55):
            for y, ids in ((40.7, (1, 2, 3, 4, 5, 6)), (42.4, (1, 3, 4, 5)), (45.2, (3, 5))):
                at = {}
                for i in ids:
                    z = (y - H.CHEST_Y) / math.cos(math.radians(H.PIPES[i][4]))
                    if z > H.PIPES[i][3] - 0.2:
                        continue
                    at[i] = stack_point(i, z)
                    k.cyl(at[i], (0, y + 0.35, 0), 0.05, 0.0, 6)
                ring_ids = list(at)
                if len(ring_ids) > 2 and k.d < 3:
                    for i, j in zip(ring_ids, ring_ids[1:] + ring_ids[:1]):
                        k.cyl(at[i], at[j], 0.045, 0.0, 5)
            if k.d < 2:
                for az in (46, 158, 276):
                    k.tube([(0, 48.6, 0), polar(4.05, math.radians(az), 37.6)], 0.022, 4, caps=False)


def pinions(k):
    for i in range(3):
        p = pinion_at(i)
        with k.use(bone="pinion_%d" % i, mat=STEEL, soot=0.6), k.at(T(*p), UP):
            g = gear(H.PINION_TEETH, 0.56, 1.05, 0.5) if k.d < 3 else circle(0.8, 6)
            with k.at(Rz(BAY_YAW[i] + math.pi + TAU / H.PINION_TEETH * 0.5)):
                k.plate(g, -0.42, 0.42, 0.02, sup=0)
            k.cyl((0, 0, -0.95), (0, 0, 1.0), 0.24)


# --- lamps ---------------------------------------------------------------------
def lamp(k, n, side):
    ry, y = H.LAMP_RAIL_Y, H.LAMP_Y
    with k.at(np.eye(4) if side > 0 else Ry(math.pi)):
        with k.use(bone="lamp_%s_cart" % n, soot=0.35):
            for s in (1, -1):
                with k.at(Ry(s * 0.075)):
                    for dx in (-0.25, 0.25):
                        with k.at(T(H.LAMP_R + dx * 1.0, ry, 0), Ry(math.copysign(math.pi / 2, dx))):
                            k.lathe([(0, -0.1), (0.13, -0.1), (0.13, 0.02), (0.17, 0.03), (0.17, 0.08), (0, 0.08)], 0.0)
            for dx in (-0.4, 0.4):
                with k.at(T(H.LAMP_R + dx, ry, 0), Ry(math.pi / 2)):
                    k.plate(round_poly([(-0.72, -0.62), (0.72, -0.62), (0.6, 0.22), (-0.6, 0.22)], 0.16, 3), -0.04, 0.04, 0.014, sup=0)
            k.box(0.95, 0.22, 1.5, 0.035, H.LAMP_R, ry - 0.62, 0)
            with k.at(T(H.LAMP_R - 0.62, ry - 0.5, 0.35), UP):
                k.lathe([(0, -0.28), (0.2, -0.28), (0.2, 0.42), (0, 0.46)], 0.015)
        with k.use(bone="lamp_%s_fork" % n, soot=0.3), k.at(T(H.LAMP_R, y, 0)):
            with k.at(UP):
                k.lathe([(0, 1.0), (0.5, 1.0), (0.56, 1.08), (0.56, 1.22), (0.4, 1.28), (0.4, 1.36), (0, 1.36)], 0.02)
                k.bolt_circle(1.0, 0.42, 10, 0.03, up=-1)
            # Fork: a beam that carries two side plates.
            k.box(2.34, 0.2, 0.62, 0.03, 0, 1.04, 0)
            for s in (1, -1):
                p = round_poly([(-0.32, 1.1), (-0.26, 0.2), (-0.22, -0.2), (0.0, -0.3), (0.22, -0.2), (0.26, 0.2), (0.32, 1.1)], 0.12, 3)
                with k.at(Ry(math.pi / 2)):
                    k.plate(p, *sorted((s * 1.06, s * 1.17)), 0.018, sup=0)
                with k.at(T(s * 1.17, 0, 0), Ry(s * math.pi / 2)):
                    k.lathe([(0, 0), (0.24, 0), (0.24, 0.07), (0.13, 0.1), (0.13, 0.2), (0, 0.2)], 0.012)
                    k.bolt_circle(0.07, 0.19, 6, 0.022)
        with k.use(bone="lamp_%s_pod" % n, soot=0.25), k.at(T(H.LAMP_R, y, 0)), k.at(np.eye(4) if side > 0 else Ry(math.pi)):
            # The pod points along rig -Z at rest, whichever side it hangs on.
            with k.at(Ry(math.pi)):
                k.lathe([(0, -0.92), (0.36, -0.9), (0.62, -0.74), (0.72, -0.5), (0.72, 0.42), (0.88, 0.5), (0.88, 0.86), (0.8, 0.9), (0.76, 0.88), (0.74, 0.6)], 0.025)
                k.bolt_circle(0.9, 0.84, 16, 0.024)
                with k.use(mat=LENS, glow=10 if n == "a" else 11, soot=0.0):
                    k.lathe([(0.75, 0.62), (0.6, 0.72), (0.34, 0.79), (0, 0.82)], 0.0)
                if k.d < 2:
                    for z in np.linspace(-0.62, 0.02, 7):
                        k.lathe([(0.7, z - 0.02), (0.86, z - 0.02), (0.86, z + 0.02), (0.7, z + 0.02)], 0.0)
                    # Venetian slats and a cross bar in front of the glass.
                    for yy in (-0.5, -0.25, 0.0, 0.25, 0.5):
                        w = 2 * math.sqrt(max(0.77 ** 2 - yy * yy, 0.01))
                        k.box(w, 0.018, 0.12, 0.0, 0, yy, 0.92)
                    k.tube(fillet_path([(-0.4, 0.78, -0.4), (-0.4, 1.0, -0.4), (0.4, 1.0, -0.4), (0.4, 0.78, -0.4)], 0.1, 3), 0.03, 6)
                for s in (1, -1):
                    k.cyl((s * 0.7, 0, 0), (s * 1.08, 0, 0), 0.13)
                with k.use(mat=CERAMIC, soot=0.12):
                    def f(u, v):
                        a = math.radians(38) + u * math.radians(104)
                        rr = 0.94
                        return np.stack([rr * np.cos(a), rr * np.sin(a), -0.55 + v * 1.62], -1)
                    k.shell(f, 1.7, 1.6, 0.07, 7, 3, chips=0.12)


def distant(k, fine):
    """Everything but the bell beyond 250 m (fine) or 700 m: the outline, and no
    part thinner than a pixel of a phone at that distance."""
    y0 = H.STANCE
    n = 24 if fine else 12
    with k.use(bone="yoke", soot=0.45):
        with k.at(UP):
            k.lathe([(5.6, y0 - 1.6), (6.8, y0 - 1.55), (6.5, y0 - 0.9), (6.8, y0 - 0.2), (5.7, y0 - 0.1), (5.6, y0 - 1.6)] if fine else
                    [(5.6, y0 - 1.7), (6.9, y0 - 1.6), (7.3, y0), (7.3, y0 + 0.9), (5.8, y0 + 1.5), (5.6, y0 - 1.7)], 0.0, facets=n)
        for yaw in H.LEG_YAW:
            with k.at(Ry(yaw)):
                if not fine:
                    k.box(3.6, 5.4, 3.0, 0.0, 7.7, H.HIP_Y, 0)
                    continue
                y = H.HIP_Y
                for s in (1, -1):
                    k.plate([(5.95, y0 - 2.1), (9.1, y - 2.62), (9.35, y - 1.6), (8.6, y + 0.4), (9.2, y + 2.6), (7.6, y + 2.6), (7.4, y - 0.9), (5.95, y0 - 0.9)], *sorted((s * 1.1, s * 1.55)), 0.0, sup=0)
                for dy in (-2.33, 2.33):
                    k.box(2.2, 0.5, 2.7, 0.0, 8.7, y + dy, 0)
        for yaw in BAY_YAW:
            with k.at(Ry(yaw)):
                k.box(2.2, 3.4, 2.6, 0.0, 7.8, y0 - 0.7, 0) if not fine else k.box(1.5, 3.7, 1.5, 0.0, 8.0, y0 - 0.9, 0)
                if fine:
                    with k.use(mat=COPPER):
                        for s in (1, -1):
                            k.box(0.9, 0.9, 1.5, 0.0, 7.4, y0 - 0.95, s * 1.9)
    with k.use(bone="ring", soot=0.45):
        if fine:
            with k.at(UP):
                k.lathe([(5.9, H.RING_Y - 0.4), (7.15, H.RING_Y - 0.4), (7.15, H.RING_Y + 0.4), (6.4, H.RING_Y + 0.6)], 0.0, facets=n)
                with k.use(mat=CERAMIC):
                    k.lathe([(6.4, H.RING_Y + 0.6), (6.3, H.RING_Y + 1.1), (5.9, H.RING_Y + 1.5)], 0.0, facets=n)
        for i in range(4):
            with k.at(Ry(TAU * (i + 0.5) / 4)):
                path = ((6.1, 32.2, 0.1), (5.75, 34.0, 0.45), (4.6, 35.2, 0.9), (1.2, 35.7, 1.45)) if fine else ((6.1, 32.2, 0.0), (5.2, 34.8, 0.7), (1.2, 35.7, 1.4))
                k.beam([(0, 1.0 if fine else 1.3, 1.2)] * len(path), 0.0, 0.0, frames=[T(x, y, 0) @ Rz(a) @ UP for x, y, a in path], caps=(False, False))
        with k.at(UP):
            k.lathe([(0, 34.5), (1.6, 34.6), (1.6, 36.2), (4.2, 36.6), (4.2, 37.5), (0, 37.5)] if fine else [(0, 34.5), (1.6, 34.6), (4.2, 36.5), (4.2, 37.5), (0, 37.5)], 0.0, facets=8, start=TAU / 16)
        with k.use(mat=COPPER):
            for i, (_, _, bore, ln, _) in enumerate(H.PIPES):
                q = max(bore, 0.42 if fine else 0.6) / bore
                with k.at(pipe_frame(i)):
                    if fine:
                        k.lathe([(stack_radius(i, z) * q, z) for z in (0.0, ln * 0.5, ln * 0.88)] + [(bore * q * 1.14, ln * 0.9), (bore * q * 1.14, ln), (0, ln)], 0.0, facets=7)
                    else:
                        k.lathe([(bore * q * 0.8, 0), (bore * q * 1.1, ln), (0, ln)], 0.0, facets=5)
    for n, side in (("a", 1), ("b", -1)):
        with k.use(bone="lamp_%s_cart" % n, soot=0.4):
            if fine:
                k.box(1.0, 1.1, 1.5, 0.0, side * H.LAMP_R, H.LAMP_RAIL_Y - 0.3, 0)
        with k.use(bone="lamp_%s_pod" % n, soot=0.4), k.at(T(side * H.LAMP_R, H.LAMP_Y, 0)):
            k.box(1.6, 1.6, 1.7, 0.0)
            with k.use(mat=LENS, glow=10 if n == "a" else 11, soot=0.0):
                g = np.array([[(x, y, -0.88) for x in (0.7, -0.7)] for y in (-0.7, 0.7)])
                k.grid(g, np.array([[(0, 0), (1, 0)], [(0, 1), (1, 1)]], float), None)
    harrow_bell.distant(k, fine)


def build(k):
    if k.d >= 3:
        with k.use(keep=True):
            distant(k, k.d < 4)
        return
    carriage(k)
    ring(k)
    pinions(k)
    gimbal(k)
    crown(k)
    lamp(k, "a", 1)
    lamp(k, "b", -1)
    harrow_bell.build(k)
