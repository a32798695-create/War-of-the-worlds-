"""Movements only a single figure makes: the player seen from behind, and whoever sits at a wheel.

The crowd never crouches, jumps, swims or drives, so these clips stay out of its motion table. They go into a file of
their own (build_moves.gd). Walking and running are the crowd's clips.

Where the capture holds the movement it is used (jumps, the sprint); the rest begins with captured standing or walking, and hips,
wrists and ankles are led along smooth curves by the solvers of gestures.py. Figures look along +Z, their left is +X.
"""
import os
import pickle

import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator

from . import clips, gestures, mocap, motion
from .gestures import SIGN, SPINE, bend, bump, lead_arm, mix, unit
from .mocap import rotvec_to_matrix
from .rig import Rig, pose_matrices
from .source import BONE_INDEX as B
from .source import Source

CACHE = os.path.join(os.path.dirname(clips.CACHE), "moves.pickle")
RATE = 30.0
UPPER = ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r")
ARMS = [n + s for s in "lr" for n in ("upperarm_", "lowerarm_", "hand_")]
FEET = [n + s for s in "lr" for n in ("foot_", "ball_")]

# The driver's place, as in scripts/core/contracts/driver_seat.gd, seen from the figure's feet: the hips are
# SEAT_HEIGHT over them. Ahead is +Z here, and the driver's door is on the left, at +X.
HIPS = np.array([0.0, 0.55, 0.0])
WHEEL, RIM, LEAN = HIPS + (0.0, 0.36, 0.42), 0.185, np.radians(24.0)
HEELS = HIPS + (0.0, -0.24, 0.80)
BESIDE = HIPS + (0.95, -0.62, -0.05)
GET_IN, GET_OUT = 1.3, 1.1
# How far the hands go round the rim when the wheel is all the way over.
GRIP = np.radians(78.0)


# -- tools ---------------------------------------------------------------------------------------

def line(t, *keys):
    """A soft line through (time, value) pairs that never overshoots and rests at both ends."""
    times, values = [k[0] for k in keys], np.array([k[1] for k in keys], float)
    return PchipInterpolator(times, values, axis=0)(np.clip(t, times[0], times[-1]))


def ring(phase, *keys):
    """A closed line through (phase 0..1, value) pairs."""
    times, values = np.array([k[0] for k in keys] + [keys[0][0] + 1.0]), np.array([k[1] for k in keys] + [keys[0][1]], float)
    return CubicSpline(times, values, axis=0, bc_type="periodic")(np.asarray(phase) % 1.0)


def pitch(degrees):
    """(T, 3, 3): leaning forward by degrees."""
    a = np.radians(np.atleast_1d(np.asarray(degrees, float)))
    return rotvec_to_matrix(np.stack([a, a * 0, a * 0], -1))


def calm(rig, retarget, name, seconds=4.4):
    """Somebody who really stands still: weight and breath move, the feet do not. Over the origin, facing ahead."""
    take = clips.stand(rig, retarget, name, "015_04", 92.4, seconds, 0.7, "loop", None).take
    ankles = ankles_of(rig, take)
    fixed = np.median(ankles, axis=0)
    fixed[:, [0, 2]] -= fixed.mean(0)[[0, 2]]
    # The capture leans on its toes; here the hips stand over the arches, on knees that are not locked.
    take.pelvis -= take.pelvis.mean(0) - np.array([0.0, take.pelvis[:, 1].mean() + 0.026, 0.045])
    return motion.solve_legs(rig, take, np.broadcast_to(fixed, ankles.shape))


def still(rig, retarget, seconds):
    take = calm(rig, retarget, "still")
    n = int(round(seconds * RATE))
    out = take.sampled(np.arange(n) / RATE % 4.3)
    out.step = 1.0 / RATE
    return out


def keep(take, bones):
    return {name: take.turns[:, B[name]].copy() for name in bones}


def give_back(take, kept):
    for name, turns in kept.items():
        take.turns[:, B[name]] = turns


def ankles_of(rig, take):
    joints = pose_matrices(rig, take.turns, take.pelvis)
    return np.stack([joints[:, B["foot_l"]], joints[:, B["foot_r"]]], 1)


def stoop(rig, take, down, back, hips, spine, head, feet=None, heel=(0.0, 0.0)):
    """Lower the body on bent knees and bend it forward (degrees for the hips, the spine and back up for the head);
    the arms go on hanging down. feet: metres by which the left and the right ankle move, heel: how far they lift it."""
    ankles = ankles_of(rig, take)
    if feet is not None:
        ankles = ankles + np.asarray(feet, float)
    rest = keep(take, ARMS + FEET + ["thigh_l", "calf_l", "thigh_r", "calf_r"])
    bend(take, hips, ("pelvis",))
    bend(take, spine, SPINE)
    bend(take, -head, ("neck_01", "head"))
    give_back(take, rest)
    take.pelvis[:, 1] -= down
    take.pelvis[:, 2] -= back
    for k, side in enumerate("lr"):
        if np.any(heel[k]):
            raise_heel(rig, take, side, ankles, k, heel[k])
    return motion.solve_legs(rig, take, ankles)


def raise_heel(rig, take, side, ankles, k, degrees):
    """The foot turns over its ball, which stays where it is; ankles (T, 2, 3) are moved along."""
    foot = B["foot_" + side]
    turn = pitch(np.broadcast_to(degrees, (len(take),)))
    to_ball = np.einsum("tij,j->ti", take.turns[:, foot], rig.offsets[B["ball_" + side]])
    ball = ankles[:, k] + to_ball
    take.turns[:, foot] = turn @ take.turns[:, foot]
    ankles[:, k] = ball - np.einsum("tij,tj->ti", turn, to_ball)


# -- low and careful ------------------------------------------------------------------------------

def crouch(rig, retarget):
    """Down behind a wall: one foot ahead, the other one on its ball, hands free."""
    take = calm(rig, retarget, "crouch")
    stoop(rig, take, 0.405, -0.03, 21.0, 24.0, 41.0, ((0.0, 0.0, 0.17), (0.0, 0.0, -0.17)), (0.0, 32.0))
    hands_low(rig, take, 0.0)
    # The head stays within what the body needs behind a wall.
    take.pelvis[:, 2] -= 0.09
    return take


def crouch_walk(rig, retarget):
    clip = clips.cycle(rig, retarget, "crouch_walk", "035_02", 0.85, 1.5, None)
    stoop(rig, clip.take, 0.255, 0.05, 27.0, 27.0, 49.0)
    return hands_low(rig, clip.take, 0.5), clip


def hands_low(rig, take, swing):
    """Elbows bent, hands before the knees. swing: how much is left of how the arms swing."""
    n = len(take)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    middle = joints[:, B["spine_03"]]
    for side, sign in SIGN.items():
        own = joints[:, B["hand_" + side]] - joints[:, B["upperarm_" + side]]
        sway = (own[:, 2] - own[:, 2].mean())[:, None] * np.array([0.0, 0.25, 1.0]) * swing
        to = middle + np.array([0.235 * sign, -0.235, 0.27 if side == "l" else 0.23]) + sway
        lead_arm(rig, take, side, to, (0.75 * sign, -0.8, -0.65), np.ones(n), ((-0.22 * sign, -0.38, 0.9), (-0.45 * sign, 0.75, 0.3)))
    return take


# -- in the air -------------------------------------------------------------------------------------

def flight(rig, take):
    """First and last frame of the longest time without ground in a take."""
    low = motion.feet(rig, take)[..., 1].min(2)
    air = (low - np.percentile(low, 8)).min(1) > 0.035
    longest = max(motion._runs(air, False), key=len)
    return longest[0], longest[-1]


def leap(rig, retarget, source, count):
    """The flight of a captured jump, held over its own path: what is left are arms and legs. The game plays it by how
    fast the body rises or falls, whatever the height of the jump."""
    take = motion.face_forward(motion.Take(*retarget(*mocap.load(source))), True)
    motion.level_heads(take)
    clips.settle_wrists(rig, take)
    a, b = flight(rig, take)
    a, b = a - 1, b + 1
    part = take.part(a, b + 1)
    way = part.pelvis[-1] - part.pelvis[0]
    part = part.turned(-np.arctan2(way[0], way[2]))
    seconds = (b - a) * part.step
    out = part.sampled(np.arange(count) / (count - 1) * seconds)
    out.step = seconds / count
    out.pelvis[:, [0, 2]] = 0.0
    # The lowest sole hangs on the path of the body: legs drawn in lift the feet, they do not lower the hips.
    low = motion.feet(rig, out)[..., 1].min((1, 2))
    share = np.arange(count) / (count - 1)
    ends = low[0] * (1 - share) + low[-1] * share
    out.pelvis[:, 1] -= ends
    path = 4.0 * share * (1 - share)
    out.pelvis[:, 1] -= path * (out.pelvis[count // 2, 1] - 0.5 * (out.pelvis[0, 1] + out.pelvis[-1, 1])) * 0.85
    print("%-12s from %s: %.2f s in the air, soles up to %.2f m" % ("leap", source, seconds, (motion.feet(rig, out)[..., 1].min((1, 2))).max()))
    return out, a, b, take


def fall(rig, retarget, last):
    """Falling for longer: arms out for balance, legs ready."""
    n = 36
    take = still(rig, retarget, n / RATE)
    pose = last.turns[-3]
    one = np.ones(n)
    for b in range(take.turns.shape[1]):
        take.turns[:, b] = mix(take.turns[:, b], np.broadcast_to(pose[b], (n, 3, 3)), one * 0.75)
    take.pelvis[:] = last.pelvis[-3]
    joints = pose_matrices(rig, take.turns, take.pelvis)
    t = np.arange(n) / n
    bend(take, 8.0, SPINE)
    for side, sign in SIGN.items():
        turn = 2 * np.pi * (t + (0.0 if side == "l" else 0.42))
        to = joints[:, B["upperarm_" + side]] + np.stack([(0.30 + 0.03 * np.cos(turn)) * sign, -0.13 + 0.07 * np.sin(turn), 0.22 + 0.07 * np.cos(turn)], 1)
        lead_arm(rig, take, side, to, (0.8 * sign, -0.6, -0.7), one * 0.9, ((0.45 * sign, 0.15, 0.9), (-0.5 * sign, 0.8, 0.3)))
    ankles = ankles_of(rig, take)
    for k, sign in enumerate((1.0, -1.0)):
        turn = 2 * np.pi * (t + 0.5 * k)
        ankles[:, k] += np.stack([np.full(n, 0.03 * sign), 0.05 + 0.03 * np.sin(turn), 0.05 * np.cos(turn) + 0.05 * sign], 1)
    motion.solve_legs(rig, take, ankles)
    return motion.crossfade(_twice(take), 6).part(0, n)


def _twice(take):
    """A loop with its own beginning behind it, so that a cross-fade has something to fade into."""
    return motion.Take(np.concatenate([take.turns, take.turns[:6]]), np.concatenate([take.pelvis, take.pelvis[:6]]), take.step)


def land(rig, take, b, seconds=0.62):
    """What follows the flight of the same jump: knees give, the body comes up again."""
    n = int(round(seconds / take.step))
    out = take.part(b, b + n)
    way = take.pelvis[b] - take.pelvis[max(b - 8, 0)]
    out = out.turned(-np.arctan2(way[0], way[2]))
    feet = motion.feet(rig, out)
    ground = np.percentile(feet[..., 1].min(2), 8)
    out.pelvis[:, 1] -= ground
    # The game carries the body: the feet stay, and the hips come to rest over them.
    ankles = ankles_of(rig, out)
    middle = ankles[-1].mean(0)
    for k in range(2):
        ankles[:, k, [0, 2]] = ankles[:, k, [0, 2]] * 0.15 + ankles[-1, k, [0, 2]] * 0.85
    out.pelvis[:, [0, 2]] -= middle[[0, 2]]
    ankles[..., [0, 2]] -= middle[[0, 2]]
    motion.solve_legs(rig, out, ankles)
    # Both soles on the ground from the first moment on.
    ankles[..., 1] -= motion.feet(rig, out)[..., 1].min(2)
    motion.solve_legs(rig, out, ankles)
    return out.sampled(np.arange(int(seconds * RATE)) / RATE * (n - 1) / n)


# -- in the water -------------------------------------------------------------------------------------

# The surface stands this high over the point the figure hangs on (PlayerBody._swim).
FLOAT = 1.34


def swim(rig, retarget):
    """Breaststroke with the head up, one stroke. The body lies flatter while it glides."""
    n = 40
    take = still(rig, retarget, n / RATE)
    f = np.arange(n) / n
    lie = ring(f, (0.0, 66.0), (0.30, 68.0), (0.58, 60.0), (0.76, 50.0), (0.90, 60.0))
    _lay(rig, take, lie, ring(f, (0.0, 0.0), (0.35, -0.02), (0.72, 0.045), (0.9, 0.02)), 0.30)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    chest = joints[:, B["spine_03"]]
    for side, sign in SIGN.items():
        # Glide, sweep out, pull in under the chin, shoot ahead.
        x = ring(f, (0.0, 0.10), (0.22, 0.10), (0.42, 0.40), (0.56, 0.42), (0.70, 0.16), (0.84, 0.085))
        y = ring(f, (0.0, 0.08), (0.22, 0.07), (0.42, 0.02), (0.56, -0.12), (0.70, -0.12), (0.84, 0.03))
        z = ring(f, (0.0, 0.66), (0.22, 0.67), (0.42, 0.55), (0.56, 0.33), (0.70, 0.27), (0.84, 0.48))
        to = chest + np.stack([x * sign, y, z], 1)
        flat = ring(f, (0.0, 0.0), (0.25, 0.1), (0.45, 0.8), (0.65, 1.0), (0.85, 0.2))[:, None]
        along = np.stack([-0.1 * sign + 0.0 * f, -0.1 - 0.35 * flat[:, 0], np.ones(n)], 1)
        thumb = np.array([-1.0 * sign, 0.1, 0.0]) * (1 - flat) + np.array([-0.45 * sign, 0.85, 0.2]) * flat
        lead_arm(rig, take, side, to, (0.9 * sign, 0.15, -0.6), np.ones(n), (along, thumb))
    # Heels to the seat, kick out and together, glide.
    hips = pose_matrices(rig, take.turns, take.pelvis)[:, B["pelvis"]]
    back = np.stack([np.zeros(n), -np.cos(np.radians(lie + 12.0)), -np.sin(np.radians(lie + 12.0))], 1)
    drop = np.stack([np.zeros(n), -np.sin(np.radians(lie)), np.cos(np.radians(lie))], 1)
    far = ring(f, (0.0, 0.80), (0.45, 0.80), (0.62, 0.60), (0.76, 0.40), (0.88, 0.66))
    wide = ring(f, (0.0, 0.09), (0.45, 0.09), (0.62, 0.13), (0.76, 0.20), (0.86, 0.33), (0.94, 0.17))
    under = ring(f, (0.0, 0.02), (0.45, 0.02), (0.62, 0.05), (0.76, 0.04), (0.88, 0.0))
    ankles = np.zeros((n, 2, 3))
    for k, sign in enumerate((1.0, -1.0)):
        ankles[:, k] = hips + back * far[:, None] + drop * under[:, None] + np.stack([wide * sign, 0 * f, 0 * f], 1)
    point = ring(f, (0.0, 62.0), (0.45, 60.0), (0.70, 10.0), (0.80, 0.0), (0.92, 45.0))
    _legs_behind(take, lie, point)
    return motion.solve_legs(rig, take, ankles)


def swim_idle(rig, retarget):
    """Treading water: hands stir, legs walk slowly."""
    n = 60
    take = still(rig, retarget, n / RATE)
    f = np.arange(n) / n
    lie = np.full(n, 7.0)
    _lay(rig, take, lie, 0.018 * np.sin(2 * np.pi * f), 0.36)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    chest = joints[:, B["spine_03"]]
    for side, sign in SIGN.items():
        turn = 2 * np.pi * f
        to = chest + np.stack([(0.36 + 0.13 * np.cos(turn)) * sign, 0.02 + 0.035 * np.sin(2 * turn), 0.31 + 0.10 * np.sin(turn)], 1)
        lead_arm(rig, take, side, to, (0.9 * sign, -0.5, -0.5), np.ones(n), ((-0.25 * sign, -0.05, 1.0), (-0.75 * sign, 0.6, 0.15)))
    hips = pose_matrices(rig, take.turns, take.pelvis)[:, B["pelvis"]]
    ankles = np.zeros((n, 2, 3))
    for k, sign in enumerate((1.0, -1.0)):
        turn = 2 * np.pi * (f + 0.5 * k)
        ankles[:, k] = hips + np.stack([np.full(n, 0.13 * sign), -0.66 + 0.09 * np.sin(turn), -0.05 + 0.20 * np.cos(turn)], 1)
    _legs_behind(take, lie * 0.0, np.full(n, 42.0))
    return motion.solve_legs(rig, take, ankles)


def _lay(rig, take, lie, bob, up):
    """Lean the whole trunk forward by lie degrees, the head stays up; the mouth is just clear of the water."""
    legs = keep(take, [n + s for s in "lr" for n in ("thigh_", "calf_", "foot_", "ball_")])
    bend(take, lie, ("pelvis",))
    bend(take, -lie * 0.22, SPINE)
    bend(take, -lie * 0.74, ("neck_01", "head"))
    give_back(take, legs)
    take.pelvis[:] = 0.0
    joints = pose_matrices(rig, take.turns, take.pelvis)
    head = joints[:, B["head"]]
    # The head stays over the point the game moves.
    take.pelvis[:, 1] = FLOAT - 0.03 + bob - head[:, 1] + 0.10 * (up - 0.30)
    take.pelvis[:, 2] = 0.16 * np.sin(np.radians(lie)) - head[:, 2] + 0.05


def _legs_behind(take, lie, point):
    for side in "lr":
        for name in ("thigh_", "calf_"):
            take.turns[:, B[name + side]] = pitch(lie)
        for name in ("foot_", "ball_"):
            take.turns[:, B[name + side]] = pitch(lie + point)


# -- at the wheel -----------------------------------------------------------------------------------------

def at_wheel(steer):
    """Where the hands hold the rim: places, ways of the fingers and thumbs for the left and the right hand."""
    across, up = np.array([1.0, 0, 0]), np.array([0.0, np.cos(LEAN), np.sin(LEAN)])
    face = np.cross(across, up)
    out = {}
    for side, sign in SIGN.items():
        # A quarter to three, and round the rim with the wheel: to the right is clockwise for whoever sits here.
        angle = (np.pi / 2 - 0.10) * sign - GRIP * np.asarray(steer, float)
        spoke = np.sin(angle)[:, None] * across + np.cos(angle)[:, None] * up
        along_rim = np.cos(angle)[:, None] * across - np.sin(angle)[:, None] * up
        thumb = -along_rim * sign
        # The palm lies on the rim from outside, the wrist a little behind it and lower.
        fingers = unit(face * 0.80 - spoke * 0.42 + np.array([0.0, 0.18, 0.0]))
        out[side] = (WHEEL + spoke * (RIM + 0.012) - fingers * 0.088 - face * 0.012, fingers, thumb)
    return out


def seated(rig, take, steer=None):
    """At the wheel, leaning back, the right foot over the pedals."""
    n = len(take)
    sway = take.pelvis - take.pelvis.mean(0)
    for name in ("pelvis",):
        take.turns[:, B[name]] = mix(take.turns[:, B[name]], np.broadcast_to(np.eye(3), (n, 3, 3)), np.ones(n) * 0.9)
    bend(take, -21.0, ("pelvis",))
    bend(take, 6.0, SPINE)
    bend(take, 13.0, ("neck_01", "head"))
    hips = 0.5 * (rig.offsets[B["thigh_l"]] + rig.offsets[B["thigh_r"]])
    take.pelvis = HIPS - np.einsum("tij,j->ti", take.turns[:, 0], hips) + sway * 0.05
    ankles = np.zeros((n, 2, 3))
    up = {"l": -24.0, "r": -36.0}
    for k, (side, sign) in enumerate(SIGN.items()):
        turn = pitch(np.full(n, up[side])) @ rotvec_to_matrix(np.array([0.0, 0.10 * sign, 0.0]))
        ankle = rig.heads[B["foot_" + side]]
        heel = np.array([0.0, -ankle[1], -0.055])
        ankles[:, k] = HEELS + np.array([0.155 if side == "l" else -0.075, 0.012, -0.02]) - turn @ heel
        take.turns[:, B["thigh_" + side]] = pitch(np.full(n, -78.0)) @ rotvec_to_matrix(np.array([0.0, 0.0, 0.10 * sign]))
        take.turns[:, B["calf_" + side]] = pitch(np.full(n, -30.0))
        take.turns[:, B["foot_" + side]] = take.turns[:, B["ball_" + side]] = turn
    motion.solve_legs(rig, take, ankles)
    if steer is not None:
        hold_wheel(rig, take, steer, np.ones(n))
    return take


def hold_wheel(rig, take, steer, weight, sides="lr"):
    grips = at_wheel(np.broadcast_to(steer, (len(take),)))
    for side in sides:
        to, fingers, thumb = grips[side]
        lead_arm(rig, take, side, to, (0.55 * SIGN[side], -0.95, -0.25), np.broadcast_to(weight, (len(take),)), (fingers, thumb))
    return take


def drive(rig, retarget):
    """From the wheel all the way to the left to all the way to the right. The shoulders go along a little."""
    n = 25
    take = still(rig, retarget, n / RATE)
    first = take.part(0, 1)
    take = motion.Take(np.repeat(first.turns, n, 0), np.repeat(first.pelvis, n, 0), 1.0 / n)
    steer = np.linspace(-1.0, 1.0, n)
    seated(rig, take)
    bend(take, -5.0 * steer, ("spine_02", "spine_03"), (0.0, 1.0, 0.0))
    bend(take, 2.5 * steer, ("spine_02", "spine_03"), (0.0, 0.0, 1.0))
    bend(take, -7.0 * steer, ("neck_01", "head"), (0.0, 1.0, 0.0))
    return hold_wheel(rig, take, steer, np.ones(n))


def get_in(rig, retarget, seconds):
    """From standing beside the open door: right foot in, hips down on the seat with the head tucked under the roof,
    left foot after them, hands to the wheel."""
    n = int(round(seconds * RATE))
    t = np.arange(n) / (n - 1)
    stands = still(rig, retarget, n / RATE)
    stands = motion.Take(np.repeat(stands.turns[:1], n, 0), np.repeat(stands.pelvis[:1], n, 0), 1.0 / RATE)
    stands.pelvis = stands.pelvis + BESIDE
    from_ankles = ankles_of(rig, stands)
    sits = motion.Take(stands.turns.copy(), stands.pelvis.copy(), stands.step)
    seated(rig, sits, 0.0)
    to_ankles = ankles_of(rig, sits)
    take = motion.Take(stands.turns.copy(), stands.pelvis.copy(), stands.step)
    # The trunk goes over into the seat, turned a little inwards and bent on the way.
    over = line(t, (0.0, 0.0), (0.16, 0.04), (0.62, 0.92), (0.80, 1.0), (1.0, 1.0))
    for name in UPPER:
        take.turns[:, B[name]] = mix(stands.turns[:, B[name]], sits.turns[:, B[name]], over)
    middle = lambda peak, width: np.exp(-((t - peak) / width) ** 2) * np.clip(t / 0.12, 0, 1) * np.clip((1 - t) / 0.12, 0, 1)
    bend(take, 17.0 * middle(0.42, 0.24), ("pelvis",))
    bend(take, 34.0 * middle(0.46, 0.20), SPINE)
    bend(take, -14.0 * middle(0.42, 0.18), ("neck_01", "head"))
    # Turning to the seat: right about the upright axis is negative.
    bend(take, -30.0 * middle(0.30, 0.22) + 16.0 * middle(0.74, 0.13), ("pelvis", "spine_02"), (0.0, 1.0, 0.0))
    bend(take, 15.0 * middle(0.44, 0.17), SPINE, (0.0, 0.0, 1.0))
    start, end = stands.pelvis[0], sits.pelvis[0]
    take.pelvis[:, 0] = line(t, (0.0, start[0]), (0.08, start[0] - 0.02), (0.24, 0.66), (0.46, 0.33), (0.64, 0.08), (0.78, 0.0), (1.0, end[0]))
    take.pelvis[:, 1] = line(t, (0.0, start[1]), (0.18, start[1] - 0.025), (0.46, 0.70), (0.62, end[1] + 0.02), (0.72, end[1] - 0.012), (1.0, end[1]))
    take.pelvis[:, 2] = line(t, (0.0, start[2]), (0.30, start[2] - 0.03), (0.55, end[2] - 0.05), (0.80, end[2]), (1.0, end[2]))
    # Right foot first, over the sill; the left one follows when the hips are down.
    ankles = np.zeros((n, 2, 3))
    a, b = from_ankles[0, 1], to_ankles[0, 1]
    ankles[:, 1, 0] = line(t, (0.0, a[0]), (0.13, a[0]), (0.28, 0.44), (0.40, 0.04), (0.48, b[0]), (1.0, b[0]))
    ankles[:, 1, 1] = line(t, (0.0, a[1]), (0.12, a[1] + 0.01), (0.27, 0.48), (0.38, 0.47), (0.48, b[1]), (1.0, b[1]))
    ankles[:, 1, 2] = line(t, (0.0, a[2]), (0.13, a[2]), (0.28, 0.32), (0.42, 0.58), (0.52, b[2]), (1.0, b[2]))
    a, b = from_ankles[0, 0], to_ankles[0, 0]
    ankles[:, 0, 0] = line(t, (0.0, a[0]), (0.03, a[0]), (0.15, 0.60), (0.54, 0.60), (0.66, 0.57), (0.78, 0.36), (0.88, 0.18), (0.94, b[0]), (1.0, b[0]))
    ankles[:, 0, 1] = line(t, (0.0, a[1]), (0.09, a[1] + 0.06), (0.16, a[1]), (0.53, a[1]), (0.66, 0.28), (0.76, 0.50), (0.86, 0.47), (0.95, b[1]), (1.0, b[1]))
    ankles[:, 0, 2] = line(t, (0.0, a[2]), (0.03, a[2]), (0.15, 0.12), (0.54, 0.12), (0.66, 0.26), (0.78, 0.48), (0.92, b[2] - 0.02), (1.0, b[2]))
    for k, side in enumerate("lr"):
        goes = line(t, (0.0, 0.0), (0.10, 0.0), (0.42, 1.0), (1.0, 1.0)) if side == "r" else line(t, (0.0, 0.0), (0.52, 0.0), (0.90, 1.0), (1.0, 1.0))
        for name in ("thigh_", "calf_", "foot_", "ball_"):
            take.turns[:, B[name + side]] = mix(stands.turns[:, B[name + side]], sits.turns[:, B[name + side]], goes)
        # The left heel comes off the ground while the weight leaves it.
        if side == "l":
            off = 30.0 * np.exp(-((t - 0.60) / 0.08) ** 2)
            for name in ("foot_", "ball_"):
                take.turns[:, B[name + side]] = pitch(off) @ take.turns[:, B[name + side]]
            ankles[:, 0, 1] += 0.03 * np.exp(-((t - 0.55) / 0.05) ** 2)
    motion.solve_legs(rig, take, ankles)
    # The arms hang, then the right hand finds the wheel for support and the left one the door.
    joints = pose_matrices(rig, take.turns, take.pelvis)
    one = np.ones(n)
    hang = {}
    for side, sign in SIGN.items():
        hang[side] = joints[:, B["upperarm_" + side]] + np.array([0.10 * sign, -0.44, 0.10])
    grips = at_wheel(np.zeros(n))
    door = np.broadcast_to(np.array([0.66, 1.00, 0.40]), (n, 3))
    wheel_r = line(t, (0.0, 0.0), (0.26, 0.0), (0.58, 1.0), (1.0, 1.0))[:, None]
    lead_arm(rig, take, "r", hang["r"] * (1 - wheel_r) + grips["r"][0] * wheel_r, (-0.6, -0.9, -0.3), one,
             (np.array([0.0, -1.0, 0.35]) * (1 - wheel_r) + grips["r"][1] * wheel_r, np.array([0.2, 0.3, 1.0]) * (1 - wheel_r) + grips["r"][2] * wheel_r))
    to_door = line(t, (0.0, 0.0), (0.06, 0.0), (0.24, 1.0), (0.50, 1.0), (0.72, 0.0), (1.0, 0.0))[:, None]
    wheel_l = line(t, (0.0, 0.0), (0.56, 0.0), (0.90, 1.0), (1.0, 1.0))[:, None]
    rest = 1.0 - to_door - wheel_l
    lead_arm(rig, take, "l", hang["l"] * rest + door * to_door + grips["l"][0] * wheel_l, (0.8, -0.8, -0.4), one,
             (np.array([0.0, -1.0, 0.35]) * rest + np.array([0.15, 0.25, 1.0]) * to_door + grips["l"][1] * wheel_l,
              np.array([-0.2, 0.3, 1.0]) * rest + np.array([-0.9, 0.4, 0.0]) * to_door + grips["l"][2] * wheel_l))
    return take


def get_out(rig, retarget, seconds):
    """The same way back, a little quicker."""
    take = get_in(rig, retarget, GET_IN)
    back = motion.Take(take.turns[::-1].copy(), take.pelvis[::-1].copy(), take.step)
    n = int(round(seconds * RATE))
    out = back.sampled(np.arange(n) / (n - 1) * (len(back) - 1) * back.step)
    out.step = 1.0 / RATE
    return out


# -- with the hands ------------------------------------------------------------------------------------------

def reach(rig, retarget):
    """The right hand goes to a handle before the body and comes back."""
    n = int(0.9 * RATE)
    take = still(rig, retarget, 0.9)
    w = bump(take, 0.0, 0.26, 0.16, 0.42)
    bend(take, 8.0 * w, SPINE)
    bend(take, 11.0 * w, ("spine_02", "spine_03"), (0.0, 1.0, 0.0))
    bend(take, 9.0 * w, ("neck_01", "head"))
    joints = pose_matrices(rig, take.turns, take.pelvis)
    to = np.broadcast_to(np.array([-0.10, 1.06, 0.50]), (n, 3))
    lead_arm(rig, take, "r", to, (-0.7, -0.9, -0.3), w, ((0.10, 0.05, 1.0), (0.85, 0.5, 0.0)))
    del joints
    return take


def throw(rig, retarget):
    """The right arm flings something ahead. It begins with the arm behind the head: what is thrown is on its way."""
    n = int(0.8 * RATE)
    take = still(rig, retarget, 0.8)
    t = np.arange(n) / RATE
    w = 1.0 - line(t, (0.30, 0.0), (0.78, 1.0))
    # -1 the arm drawn back .. 1 swung through.
    swing = line(t, (0.0, -1.0), (0.05, -0.75), (0.17, 0.85), (0.28, 1.0), (0.8, 1.0))
    bend(take, w * (4.0 + 11.0 * swing), SPINE)
    bend(take, w * (4.0 + 26.0 * swing), ("spine_01", "spine_02", "spine_03"), (0.0, 1.0, 0.0))
    bend(take, -w * (2.0 + 20.0 * swing), ("neck_01", "head"), (0.0, 1.0, 0.0))
    joints = pose_matrices(rig, take.turns, take.pelvis)
    shoulder = joints[:, B["upperarm_r"]]
    to = shoulder + np.stack([line(swing, (-1.0, -0.24), (0.0, -0.13), (1.0, 0.12)), line(swing, (-1.0, 0.24), (0.0, 0.40), (1.0, -0.17)),
                              line(swing, (-1.0, -0.22), (0.0, 0.17), (1.0, 0.40))], 1)
    fingers = np.stack([0.0 * t, line(swing, (-1.0, 0.8), (0.0, 0.9), (1.0, -0.5)), line(swing, (-1.0, -0.6), (0.0, 0.5), (1.0, 0.85))], 1)
    lead_arm(rig, take, "r", to, (-1.0, -0.25, -0.35), w, (fingers, (0.6, 0.35, 0.2)))
    lead_arm(rig, take, "l", joints[:, B["upperarm_l"]] + np.array([0.20, -0.20, 0.30]), (0.8, -0.7, -0.4), w * 0.8, ((-0.1, 0.1, 1.0), (-0.5, 0.8, 0.0)))
    return take


def call(rig, retarget):
    """Both hands round the mouth, to be heard farther away."""
    take = still(rig, retarget, 1.5)
    n = len(take)
    w = bump(take, 0.0, 0.20, 0.75, 0.5)
    push = np.sin(2 * np.pi * np.arange(n) / RATE / 0.5) * bump(take, 0.2, 0.1, 0.5, 0.2)
    bend(take, w * (3.0 + 4.0 * push), SPINE)
    bend(take, -w * 9.0, ("neck_01", "head"))
    for side, sign in SIGN.items():
        lead_arm(rig, take, side, gestures.in_head(rig, take, (0.088 * sign, -0.080, 0.080)), (0.9 * sign, -0.75, 0.1), w,
                 (gestures.by_head(take, (-0.26 * sign, 0.10, 1.0)), gestures.by_head(take, (-0.1 * sign, 1.0, 0.1))))
    return take


def drink(rig, retarget):
    """A bottle to the mouth, the head back, and down again."""
    take = still(rig, retarget, 2.0)
    w = bump(take, 0.0, 0.35, 0.95, 0.55)
    tip = bump(take, 0.35, 0.3, 0.55, 0.35)
    bend(take, -4.0 * tip, SPINE)
    bend(take, 4.0 * w - 26.0 * tip, ("neck_01", "head"))
    lead_arm(rig, take, "r", gestures.in_head(rig, take, (-0.075, -0.045, 0.215)), (-0.9, -0.5, 0.0), w,
             (gestures.by_head(take, (0.55, 0.1, -0.55)), gestures.by_head(take, (0.1, 0.85, 0.35))))
    return take


def build():
    source = Source()
    rig = Rig(source)
    retarget = mocap.Retarget(rig)
    for side in "lr":
        along = rig.heads[B["lowerarm_" + side]] - rig.heads[B["upperarm_" + side]]
        clips.ARMS[side] = along / np.linalg.norm(along)
    out = []

    def add(name, kind, take, seconds, way=0.0, hands=0):
        out.append((name, kind, take.turns, take.pelvis, seconds, way, hands))
        print("%-12s %s, %d frames, %.2f s, %.2f m" % (name, kind, len(take), seconds, way))

    add("stand", "loop", calm(rig, retarget, "stand"), 4.4)
    add("crouch", "loop", crouch(rig, retarget), 4.4)
    walk, clip = crouch_walk(rig, retarget)
    add("crouch_walk", "cycle", walk, clip.seconds, clip.way)
    # Running for one's life, faster than anybody in the crowd.
    fast = clips.cycle(rig, retarget, "sprint", "127_08", 0.45, 0.85, None)
    add("sprint", "cycle", fast.take, fast.seconds, fast.way, hands=1)
    # From a run, over something; and straight up from standing.
    far, _, _, _ = leap(rig, retarget, "127_26", 16)
    add("leap", "once", far, 0.7)
    up, _, end, whole = leap(rig, retarget, "016_07", 16)
    add("jump", "once", up, 0.7)
    add("fall", "loop", fall(rig, retarget, up), 36 / RATE, hands=3)
    down = land(rig, whole, end)
    add("land", "once", down, len(down) / RATE)
    add("swim", "loop", swim(rig, retarget), 40 / RATE, hands=3)
    add("swim_idle", "loop", swim_idle(rig, retarget), 2.4, hands=3)
    add("drive", "once", drive(rig, retarget), 1.0, hands=1)
    add("get_in", "once", get_in(rig, retarget, GET_IN), GET_IN)
    add("get_out", "once", get_out(rig, retarget, GET_OUT), GET_OUT)
    add("reach", "once", reach(rig, retarget), 0.9)
    add("throw", "once", throw(rig, retarget), 0.8, hands=1)
    add("call", "once", call(rig, retarget), 1.5)
    add("drink", "once", drink(rig, retarget), 2.0, hands=1)
    with open(CACHE, "wb") as handle:
        pickle.dump(out, handle, protocol=5)
    return out
