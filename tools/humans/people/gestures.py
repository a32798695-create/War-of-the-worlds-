"""Poses led by hand on top of captured standing: pointing, shielding the eyes, cowering, sitting, flinching.

The capture gives breath and shifting weight; here wrists and ankles are led to places by two-bone solvers and come and
go with soft curves. Figures look along +Z, their left is +X, metres.
"""
import numpy as np

from . import motion
from .mocap import matrix_to_rotvec, rotvec_to_matrix
from .rig import pose_matrices
from .source import BONE_INDEX as B

SPINE = ("spine_01", "spine_02", "spine_03")
LEFT, UP, AHEAD = np.eye(3)
SIGN = {"l": 1.0, "r": -1.0}


def bump(take, start, rise, hold, fall):
    """0 .. 1 .. 0 over the seconds of a take."""
    t = np.arange(len(take)) * take.step - start
    up = np.clip(t / rise, 0, 1)
    down = np.clip((t - rise - hold) / fall, 0, 1)
    soft = lambda x: x * x * (3 - 2 * x)
    return soft(up) * (1 - soft(down))


def shiver(take, seconds, seed, size):
    """Small smooth noise that closes over the length of the take, (T,)."""
    n = len(take)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / n
    out = np.zeros(n)
    top = max(int(n * take.step / seconds), 2)
    for k in range(max(top // 2, 1), top + 2):
        out += np.sin(2 * np.pi * (k * t + rng.random())) / np.sqrt(top)
    return out * size


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def frames(along, across):
    """(T, 3, 3) with columns along, across made square to it, and their product."""
    along, across = np.broadcast_arrays(np.asarray(along, float), np.asarray(across, float))
    along = unit(along)
    across = unit(across - along * (along * across).sum(-1, keepdims=True))
    return np.stack([along, across, np.cross(along, across)], -1)


def mix(a, b, weight):
    rel = matrix_to_rotvec(np.einsum("tji,tjk->tik", a, b))
    return a @ rotvec_to_matrix(rel * weight[:, None])


def bend(take, degrees, bones, axis=(1.0, 0, 0)):
    """Turn bones, and all they carry, around an axis of the figure; degrees is a number or a curve (T,)."""
    from .clips import _above
    each = np.broadcast_to(np.asarray(degrees, float), (len(take),)) * np.pi / 180.0 / len(bones)
    turn = rotvec_to_matrix(np.asarray(axis, float)[None] * each[:, None])
    for name in bones:
        for k in _above(name):
            take.turns[:, k] = turn @ take.turns[:, k]
    return take


def lead_arm(rig, take, side, wrist, pole, weight, hand=None):
    """Lead a wrist to places (T, 3) or (3,). pole: where the elbow points. hand: (along the fingers, thumb side)."""
    n = len(take)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    upper, fore, palm = (B[name + side] for name in ("upperarm_", "lowerarm_", "hand_"))
    a, b = rig.offsets[fore], rig.offsets[palm]
    la, lb = np.linalg.norm(a), np.linalg.norm(b)
    shoulder = joints[:, upper]
    way = np.broadcast_to(wrist, (n, 3)) - shoulder
    reach = np.linalg.norm(way, axis=1)
    far = np.clip(reach, abs(la - lb) + 0.05, (la + lb) * 0.992)
    way = unit(way)
    pole = np.broadcast_to(np.asarray(pole, float), (n, 3))
    out = unit(pole - way * (pole * way).sum(1, keepdims=True))
    c = np.clip((la * la + far * far - lb * lb) / (2 * la * far), -1, 1)
    first = way * c[:, None] + out * np.sqrt(1 - c * c)[:, None]
    second = unit(way * far[:, None] - first * la)
    hinge = np.cross(first, second)
    hinge = np.where(np.linalg.norm(hinge, axis=1, keepdims=True) > 0.05, hinge, np.cross(-out, way))
    rest_hinge = np.cross(a, b)
    new_upper = frames(first, hinge) @ frames(a[None], rest_hinge[None])[0].T
    new_fore = frames(second, hinge) @ frames(b[None], rest_hinge[None])[0].T
    if hand is None:
        new_hand = new_fore
    else:
        e = rig.extra
        rest_hand = rig.tails[palm] - rig.heads[palm]
        rest_thumb = e[side + "-finger-2-1"] - e[side + "-finger-5-1"]
        along, thumb = (np.broadcast_to(np.asarray(v, float), (n, 3)) for v in hand)
        new_hand = frames(along, thumb) @ frames(rest_hand[None], rest_thumb[None])[0].T
        # The forearm shares the twist of the wrist, or the sleeve would wring.
        axis = b / lb
        rel = np.einsum("tji,tjk->tik", new_fore, new_hand)
        turn = (matrix_to_rotvec(rel) * axis).sum(1)
        new_fore = new_fore @ rotvec_to_matrix(axis[None] * (turn * 0.5)[:, None])
    for k, new in ((upper, new_upper), (fore, new_fore), (palm, new_hand)):
        take.turns[:, k] = mix(take.turns[:, k], new, weight)
    return take


def sink(rig, take, down, back=0.0):
    """Lower the pelvis by metres (number or curve) while the feet stay where they are."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    ankles = np.stack([joints[:, B["foot_l"]], joints[:, B["foot_r"]]], 1)
    take.pelvis[:, 1] -= down
    take.pelvis[:, 2] -= back
    return motion.solve_legs(rig, take, ankles)


def in_head(rig, take, offset):
    """World places of a point fixed to the head."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    return joints[:, B["head"]] + take.turns[:, B["head"]] @ np.asarray(offset, float)


def by_head(take, way):
    return take.turns[:, B["head"]] @ np.asarray(way, float)


# -- the gestures ------------------------------------------------------------------------------

def look_up(rig, take):
    bend(take, -9.0, SPINE)
    return bend(take, -33.0 + shiver(take, 1.6, 3, 2.0), ("neck_01", "head"))


def point(rig, take):
    w = bump(take, 0.15, 0.5, 1.9, 0.75)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    t = np.arange(len(take)) * take.step
    jab = 0.05 * np.sin(2 * np.pi * t / 0.8) * bump(take, 0.7, 0.2, 0.7, 0.3)
    way = unit(np.stack([np.full(len(take), -0.12), 0.30 + jab, np.full(len(take), 1.0)], 1))
    bend(take, -14.0 * w, ("neck_01", "head"))
    bend(take, 10.0 * w, ("spine_02", "spine_03"), UP)
    return lead_arm(rig, take, "r", joints[:, B["upperarm_r"]] + way * 0.56, (-0.7, -0.8, 0.0), w, (way, (0.25, 1.0, -0.2)))


def shield(rig, take):
    """The flat hand over the brow, looking up."""
    bend(take, -12.0, ("neck_01", "head"))
    return lead_arm(rig, take, "r", in_head(rig, take, (-0.115, 0.095, 0.135)), (-1.0, -0.45, 0.35), np.ones(len(take)),
                    (by_head(take, (0.93, 0.12, 0.34)), by_head(take, (0.2, 0.35, -0.9))))


def wave(rig, take):
    w = bump(take, 0.1, 0.45, 1.6, 0.6)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    t = np.arange(len(take)) * take.step
    swing = np.sin(2 * np.pi * t / 0.62)
    to = joints[:, B["upperarm_r"]] + np.stack([-0.20 - 0.13 * swing, np.full(len(take), 0.44), np.full(len(take), 0.12)], 1)
    along = np.stack([-0.35 * swing, np.ones(len(take)), np.full(len(take), 0.1)], 1)
    return lead_arm(rig, take, "r", to, (-1.0, -0.6, -0.2), w, (along, (1.0, 0.0, 0.1)))


def flinch(rig, take):
    w = bump(take, 0.0, 0.14, 0.28, 0.75)
    sink(rig, take, 0.15 * w, 0.03 * w)
    bend(take, 26.0 * w, SPINE)
    bend(take, 14.0 * w, ("neck_01", "head"))
    for side, sign in SIGN.items():
        lead_arm(rig, take, side, in_head(rig, take, (0.13 * sign, 0.09, 0.10)), (sign, -0.4, 0.5), w * 0.9,
                 (by_head(take, (-0.35 * sign, 0.85, 0.2)), by_head(take, (0.0, 0.3, -0.9))))
    return take


def cower(rig, take):
    """Down on the heels, arms over the head."""
    sink(rig, take, 0.40 + shiver(take, 0.45, 5, 0.004), 0.12)
    bend(take, 47.0 + shiver(take, 0.35, 6, 0.6), SPINE)
    bend(take, 12.0, ("neck_01", "head"))
    for side, sign in SIGN.items():
        lead_arm(rig, take, side, in_head(rig, take, (0.115 * sign, 0.125, 0.0)), (sign, -0.5, 0.6), np.ones(len(take)),
                 (by_head(take, (-0.72 * sign, 0.42, -0.5)), by_head(take, (0.15 * sign, -0.5, -0.8))))
    return take


def stumble(rig, take):
    """Tripped: down on both hands, a moment for breath, and up again."""
    w = bump(take, 0.0, 0.30, 1.0, 0.85)
    sink(rig, take, 0.43 * w, 0.24 * w)
    bend(take, 66.0 * w, SPINE)
    bend(take, -34.0 * w, ("neck_01", "head"))
    for side, sign in SIGN.items():
        lead_arm(rig, take, side, (0.23 * sign, 0.075, 0.47), (0.9 * sign, 0.35, -0.3), w, ((0.12 * sign, -0.12, 1.0), (-1.0 * sign, 0.0, 0.1)))
    return take


def help_up(rig, take):
    """Bent down to somebody, one hand under their arm, the other one ready."""
    w = bump(take, 0.0, 0.35, 0.9, 0.6)
    sink(rig, take, 0.10 * w, 0.05 * w)
    bend(take, 34.0 * w, SPINE)
    bend(take, 8.0 * w, ("neck_01", "head"))
    lift = 0.16 * bump(take, 0.7, 0.8, 0.3, 0.4)
    for side, sign in SIGN.items():
        place = np.stack([np.full(len(take), 0.13 * sign), (0.62 if side == "r" else 0.74) + lift, np.full(len(take), 0.52 if side == "r" else 0.42)], 1)
        lead_arm(rig, take, side, place, (sign, -0.5, -0.4), w, ((0.0, -0.35, 1.0), (-0.4 * sign, 1.0, 0.2)))
    return take


def arms_crossed(rig, take):
    joints = pose_matrices(rig, take.turns, take.pelvis)
    chest = joints[:, B["spine_03"]]
    turn = take.turns[:, B["spine_03"]]
    at = lambda v: chest + turn @ np.asarray(v, float)
    by = lambda v: turn @ np.asarray(v, float)
    one = np.ones(len(take))
    lead_arm(rig, take, "l", at((-0.115, 0.055, 0.185)), by((1.0, -0.9, -0.1)), one, (by((-0.95, 0.25, -0.15)), by((0.1, 0.9, 0.35))))
    lead_arm(rig, take, "r", at((0.10, 0.095, 0.225)), by((-1.0, -0.9, -0.1)), one, (by((0.95, 0.12, -0.25)), by((0.1, 0.95, 0.2))))
    return take


def pockets(rig, take):
    joints = pose_matrices(rig, take.turns, take.pelvis)
    turn = take.turns[:, 0]
    one = np.ones(len(take))
    for side, sign in SIGN.items():
        to = joints[:, 0] + turn @ np.array([0.225 * sign, 0.02, 0.05])
        lead_arm(rig, take, side, to, turn @ np.array([0.8 * sign, -0.1, -1.0]), one, (turn @ np.array([-0.18 * sign, -0.88, 0.42]), turn @ np.array([-0.4 * sign, 0.4, 0.8])))
    return take


def busy_hands(rig, take):
    """Both hands at something in front of the belly, eyes on it."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    turn = take.turns[:, 0]
    bend(take, 14.0, SPINE)
    bend(take, 17.0, ("neck_01", "head"))
    one = np.ones(len(take))
    for side, sign in SIGN.items():
        move = np.stack([0.05 * sign * shiver(take, 0.8, 11 + int(sign), 1.0), 0.045 * shiver(take, 0.7, 15 + int(sign), 1.0), 0.05 * shiver(take, 0.9, 21 + int(sign), 1.0)], 1)
        to = joints[:, 0] + np.einsum("tij,tj->ti", turn, np.array([0.11 * sign, 0.14, 0.37]) + move)
        lead_arm(rig, take, side, to, turn @ np.array([sign, -0.8, -0.4]), one, (turn @ np.array([-0.45 * sign, -0.1, 0.85]), turn @ np.array([-0.2 * sign, 0.9, 0.2])))
    return take


def sit(rig, take):
    """On a bench 45 cm high: the origin is the place on the seat."""
    n = len(take)
    middle = take.pelvis.mean(0)
    take.pelvis = (take.pelvis - middle) * (0.12, 0.2, 0.12) + (0.0, 0.545, 0.0)
    one = np.ones(n)
    # Half of the captured sway is enough for somebody at rest.
    for name in ("pelvis",):
        k = B[name]
        take.turns[:, k] = mix(take.turns[:, k], np.broadcast_to(np.eye(3), (n, 3, 3)), one * 0.8)
    bend(take, -6.0, ("pelvis",))
    bend(take, 9.0, SPINE)
    ankles = np.zeros((n, 2, 3))
    for k, sign in enumerate((1.0, -1.0)):
        ankles[:, k] = (0.115 * sign, rig.heads[B["foot_l"], 1], 0.40 - 0.05 * k)
        side = "lr"[k]
        thigh, calf = B["thigh_" + side], B["calf_" + side]
        # Begin with the knees up, the solver only fine-tunes.
        take.turns[:, thigh] = rotvec_to_matrix(np.array([[-np.pi / 2, 0, 0]]))[0]
        take.turns[:, calf] = np.eye(3)
        take.turns[:, B["foot_" + side]] = np.eye(3)
        take.turns[:, B["ball_" + side]] = np.eye(3)
    motion.solve_legs(rig, take, ankles)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    for side, sign in SIGN.items():
        knee = joints[:, B["calf_" + side]]
        lead_arm(rig, take, side, knee + np.array([-0.02 * sign, 0.075, -0.13]), (sign, -0.2, -0.5), one, ((-0.28 * sign, -0.12, 0.95), (-0.9 * sign, 0.35, 0.1)))
    return take


def nod(rig, take):
    t = np.arange(len(take)) / len(take)
    now_and_then = np.clip(np.sin(2 * np.pi * t * 2 + 0.6), 0, 1) ** 2
    bend(take, 7.0 * now_and_then * np.sin(2 * np.pi * t * len(take) * take.step / 0.62), ("neck_01", "head"))
    return bend(take, 5.0, ("head",), AHEAD)


def glance_back(rig, take):
    """Running and looking over the left shoulder."""
    bend(take, 26.0, SPINE, UP)
    return bend(take, 48.0, ("neck_01", "head"), UP)


ALL = dict(look_up=look_up, point=point, shield=shield, wave=wave, flinch=flinch, cower=cower, arms_crossed=arms_crossed, pockets=pockets,
           busy_hands=busy_hands, sit=sit, nod=nod, glance_back=glance_back, stumble=stumble, help_up=help_up)
