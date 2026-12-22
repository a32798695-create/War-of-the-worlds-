"""Dimensions of the Harrow, in metres. One source for the model generator, the
rig rest pose and the kinematic checks (python tools/tripod/harrow_spec.py).

Rig space: +Y up, -Z forward, ground at y = 0. Every leg is modelled in its own
leg space (+X radially outward, +Y up, +Z along the hinge axis) and turned
around +Y by LEG_YAW[i].
"""
import math

LEG_YAW = [math.radians(a) for a in (90.0, 210.0, 330.0)]  # leg 0 points to -Z

STANCE = 31.0             # height of the yoke centre over the ground at rest
HIP_YAW_R = 7.75          # radius of the vertical hip pin
HIP_R, HIP_Y = 9.35, 31.4 # hinge between hip knuckle and femur
FEMUR = 22.0              # hip hinge to knee hinge
SHIN = 43.5               # knee hinge to ankle centre
ANKLE_Y = 2.75            # ankle centre over the ground when planted
FOOT_R = 26.5             # radius of the planted foot at rest

# Bell suspension
PIVOT_Y = 32.6            # gimbal centre
BELL_TOP, BELL_LIP, BELL_KEEL = 29.9, 16.6, 11.9
RING_TEETH, PINION_TEETH = 96, 11
RING_R, PINION_R = 7.05, 0.808
LAMP_RAIL_R, LAMP_RAIL_Y = 6.15, 28.75


def solve(h, dy, femur=FEMUR, shin=SHIN):
    """Two-bone IK with the knee above. h, dy: ankle relative to hip hinge.
    Returns femur elevation and shin direction angle (radians, from +X)."""
    d = math.hypot(h, dy)
    d = min(max(d, abs(shin - femur) + 1e-6), shin + femur - 1e-6)
    a = math.acos((femur**2 + d * d - shin**2) / (2 * femur * d))
    e = math.atan2(dy, h) + a
    kx, ky = femur * math.cos(e), femur * math.sin(e)
    return e, math.atan2(dy - ky, h - kx)


REST_FEMUR, REST_SHIN = solve(FOOT_R - HIP_R, ANKLE_Y - HIP_Y)
KNEE = (HIP_R + FEMUR * math.cos(REST_FEMUR), HIP_Y + FEMUR * math.sin(REST_FEMUR))


def rot(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c)


def on_femur(along, off):
    """Point in leg space given along the femur and perpendicular (up) offset."""
    x, y = rot((along, off), REST_FEMUR)
    return (HIP_R + x, HIP_Y + y)


def on_shin(along, off):
    """Point given along the shin from the knee; off > 0 is the outer side."""
    x, y = rot((along, off), REST_SHIN)
    return (KNEE[0] + x, KNEE[1] + y)


# Piston pivots in leg space at rest (x, y). A is the barrel end.
HIP_PISTON = {"a": (HIP_R + 0.75, HIP_Y - 3.3), "b": on_femur(7.4, -1.8)}
KNEE_PISTON = {"a": on_femur(9.6, 1.9), "b": on_shin(-3.7, -0.55)}


def pose_points(h, dy):
    e, s = solve(h, dy)
    knee = (HIP_R + FEMUR * math.cos(e), HIP_Y + FEMUR * math.sin(e))
    def with_femur(p):
        q = rot((p[0] - HIP_R, p[1] - HIP_Y), e - REST_FEMUR)
        return (HIP_R + q[0], HIP_Y + q[1])
    def with_shin(p):
        q = rot((p[0] - KNEE[0], p[1] - KNEE[1]), s - REST_SHIN)
        return (knee[0] + q[0], knee[1] + q[1])
    hip = math.dist(HIP_PISTON["a"], with_femur(HIP_PISTON["b"]))
    kn = math.dist(with_femur(KNEE_PISTON["a"]), with_shin(KNEE_PISTON["b"]))
    return dict(e=math.degrees(e), s=math.degrees(s), knee=knee, hip=hip, kn=kn)


if __name__ == "__main__":
    print("rest femur %.1f deg, shin %.1f deg, knee r %.2f y %.2f" % (
        math.degrees(REST_FEMUR), math.degrees(REST_SHIN), *KNEE))
    print("   h  lift | femur  shin   bend  knee_y | hip piston  knee piston")
    lo, hi = [9e9, 9e9], [0, 0]
    for lift in (-3, 0, 3, 6, 9, 12):
        for h in (4, 8, 12, 17, 22, 27, 32):
            dy = ANKLE_Y - HIP_Y + lift
            if math.hypot(h, dy) < SHIN - FEMUR + 0.3:
                continue
            p = pose_points(h, dy)
            bend = p["e"] - p["s"]
            ok = p["e"] < 86
            if ok:
                for i, k in enumerate(("hip", "kn")):
                    lo[i], hi[i] = min(lo[i], p[k]), max(hi[i], p[k])
            print("%5.0f %5.0f | %5.1f %6.1f %6.1f %6.1f | %5.2f %5.2f %s" % (
                h, lift, p["e"], p["s"], bend, p["knee"][1], p["hip"], p["kn"], "" if ok else "LIMIT"))
    print("hip piston %.2f..%.2f ratio %.2f" % (lo[0], hi[0], hi[0] / lo[0]))
    print("knee piston %.2f..%.2f ratio %.2f" % (lo[1], hi[1], hi[1] / lo[1]))
