"""The animation set: which piece of the captured motion becomes which clip.

Walks and runs are one closed cycle (two steps, the left foot lands at 0) that walks on the spot; the game sets
the pace from the ground speed. Standing clips are loops of some seconds; `once` clips play through one time.
"""
import os
import pickle

import numpy as np

from . import gestures, mocap, motion
from .mocap import rotvec_to_matrix
from .rig import Rig, pose_matrices
from .source import BONE_INDEX as B
from .source import BONES, Source

CACHE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "_cache", "clips.pickle")
# Frames of a closed cycle; standing clips have STAND_RATE frames per second.
CYCLE_FRAMES, STAND_RATE = 32, 20.0
SPINE = ("spine_01", "spine_02", "spine_03")
# Direction of our upper arms in rest, filled by build().
ARMS = {}
# Half width and half depth of the widest coat round the hips with half a hand added, and how far its middle lies
# before the pelvis; between which heights over the pelvis.
COAT, COAT_AHEAD, COAT_HEIGHTS = (0.272, 0.215), 0.015, (-0.45, 0.14)
# Here the hands are meant to be close to the body.
HANDS_ON = ("arms_crossed", "pockets", "work", "sit", "cower", "help_up", "stumble", "shield")


class Clip:
    def __init__(self, name, kind, take, seconds, way=0.0, hands=0):
        self.name, self.kind, self.take, self.seconds = name, kind, take, seconds
        # Metres one round moves forward (0 for standing clips), and hand shape.
        self.way, self.hands = way, hands


# name, source, shortest and longest cycle, tweak
CYCLES = [
    ("walk", "007_01", 0.85, 1.4, None),
    ("stroll", "035_02", 0.85, 1.5, None),
    ("walk_old", "037_01", 0.9, 1.7, "stoop"),
    ("walk_brisk", "008_09", 0.75, 1.3, None),
    ("jog", "016_35", 0.55, 0.95, None),
    ("run", "009_01", 0.5, 0.9, None),
    ("run_b", "016_45", 0.5, 0.9, None),
    ("run_back", "009_01", 0.5, 0.9, "glance_back"),
]
# name, source, first second (None: search), seconds, blend, kind, tweak
STANDS = [
    ("idle", "040_11", None, 6.0, 0.8, "loop", None),
    ("idle_b", "040_10", None, 6.0, 0.8, "loop", None),
    ("look_around", "077_02", None, 8.0, 0.8, "loop", None),
    ("arms_crossed", "041_11", None, 6.0, 0.8, "loop", "arms_crossed"),
    ("pockets", "041_11", 3.0, 6.0, 0.8, "loop", "pockets"),
    ("listen", "041_10", None, 6.0, 0.8, "loop", "nod"),
    ("talk", "026_07", None, 6.0, 0.8, "loop", None),
    ("talk_b", "029_04", None, 6.0, 0.8, "loop", None),
    ("talk_c", "032_08", None, 6.0, 0.8, "loop", None),
    ("work", "041_10", None, 5.0, 0.8, "loop", "busy_hands"),
    ("sit", "077_02", None, 7.0, 0.8, "loop", "sit"),
    ("look_up", "041_11", None, 5.0, 0.8, "loop", "look_up"),
    ("shield", "041_10", None, 5.0, 0.8, "loop", "shield"),
    ("point", "077_02", None, 3.4, 0.4, "loop", "point"),
    ("wave", "077_02", None, 2.8, 0.4, "loop", "wave"),
    ("flinch", "077_02", None, 1.3, 0.3, "once", "flinch"),
    ("cower", "041_10", None, 4.0, 0.8, "loop", "cower"),
    ("stumble", "077_02", None, 2.3, 0.3, "once", "stumble"),
    ("help_up", "041_10", None, 2.0, 0.3, "once", "help_up"),
]
# Hand shapes: 0 at rest, 1 closed, 2 the index finger points, 3 flat.
HANDS = {"point": 2, "shield": 3, "cower": 3, "run": 1, "run_b": 1, "run_back": 1, "jog": 1, "flinch": 3, "wave": 3, "stumble": 3, "help_up": 3}


def lean(take, degrees, bones=SPINE, axis=(1, 0, 0)):
    """Bend the back a little more: turn each bone and all above it around the figure's own side axis."""
    each = np.asarray(axis, float) * np.radians(degrees) / len(bones)
    children = {name: _above(name) for name in bones}
    yaw = np.arctan2(take.turns[:, 0, 0, 2], take.turns[:, 0, 2, 2])
    for name in bones:
        turn = rotvec_to_matrix(np.array([0, 1.0, 0]) * yaw[:, None]) @ rotvec_to_matrix(each) @ rotvec_to_matrix(np.array([0, -1.0, 0]) * yaw[:, None])
        for k in children[name]:
            take.turns[:, k] = turn @ take.turns[:, k]
    return take


def _above(name):
    """The bone and everything it carries."""
    out = [B[name]]
    for i, bone in enumerate(BONES):
        if bone[1] is not None and B[bone[1]] in out:
            out.append(i)
    return out


def settle_arms(take, elbow=1.0, out=7.0):
    """The capture suit held the arms, the right one most of all, far from the body: bring them back to where arms hang
    by a constant turn at the shoulder. elbow < 1 opens elbows that stay bent for no reason."""
    chest = take.turns[:, B["spine_03"]]
    for side, sign in (("l", 1.0), ("r", -1.0)):
        upper, fore, hand = (B[n + side] for n in ("upperarm_", "lowerarm_", "hand_"))
        if elbow < 1.0:
            rel = np.einsum("tji,tjk->tik", take.turns[:, upper], take.turns[:, fore])
            wrist = np.einsum("tji,tjk->tik", take.turns[:, fore], take.turns[:, hand])
            take.turns[:, fore] = take.turns[:, upper] @ rotvec_to_matrix(mocap.matrix_to_rotvec(rel) * elbow)
            take.turns[:, hand] = take.turns[:, fore] @ wrist
        along = ARMS[side]
        way = np.einsum("tji,tjk,k->ti", chest, take.turns[:, upper], along)
        spread = np.degrees(np.median(np.arctan2(way[:, 0] * sign, np.maximum(-way[:, 1], 0.2))))
        turn = rotvec_to_matrix(np.array([0, 0, 1.0]) * np.radians(np.clip(out - spread, -34.0, 6.0)) * sign)
        for k in (upper, fore, hand):
            take.turns[:, k] = chest @ turn @ np.einsum("tji,tjk->tik", chest, take.turns[:, k])
    return take


def settle_wrists(rig, take, lively=0.7):
    """In every recording both hands stay bent outwards at the wrist by 25 to 40 degrees, like a penguin's. Take out what
    is constant, so that hands hang on from the forearm, and keep how they move."""
    for side in "lr":
        fore, hand = B["lowerarm_" + side], B["hand_" + side]
        along = rig.tails[hand] - rig.heads[hand]
        along /= np.linalg.norm(along)
        rel = np.einsum("tji,tjk->tik", take.turns[:, fore], take.turns[:, hand])
        way = rel @ along
        axis = np.cross(along, way)
        size = np.linalg.norm(axis, axis=1, keepdims=True)
        bend = axis / np.maximum(size, 1e-9) * np.arctan2(size, (way @ along)[:, None])
        twist = rotvec_to_matrix(-bend) @ rel
        calm = (bend - np.median(bend, axis=0)) * lively
        far = np.linalg.norm(calm, axis=1, keepdims=True)
        calm *= np.minimum(1.0, np.radians(35.0) / np.maximum(far, 1e-9))
        take.turns[:, hand] = take.turns[:, fore] @ rotvec_to_matrix(calm) @ twist
    return take


def clear_coats(rig, take, loop, seconds):
    """Hands swing past a coat, not through it: where one would come too close, its arm turns out at the shoulder."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    chest, pelvis = take.turns[:, B["spine_03"]], joints[:, B["pelvis"]]
    yaw = np.arctan2(take.turns[:, 0, 0, 2], take.turns[:, 0, 2, 2])
    level = rotvec_to_matrix(np.array([0, -1.0, 0]) * yaw[:, None])
    tries = np.radians(np.arange(0.0, 27.0, 1.0))
    for side, sign in (("l", 1.0), ("r", -1.0)):
        bones = [B[n + side] for n in ("upperarm_", "lowerarm_", "hand_")]
        shoulder, wrist = joints[:, bones[0]], joints[:, bones[2]]
        along = take.turns[:, bones[2]] @ (rig.tails[bones[2]] - rig.heads[bones[2]])
        along /= np.linalg.norm(along, axis=1, keepdims=True)
        points = np.stack([wrist + along * far for far in (0.0, 0.06, 0.12, 0.17)], 1)
        need = np.full(len(points), tries[-1])
        for a in tries[::-1]:
            turn = chest @ rotvec_to_matrix(np.array([0, 0, 1.0]) * a * sign) @ chest.transpose(0, 2, 1)
            p = np.einsum("tij,tpj->tpi", turn, points - shoulder[:, None]) + (shoulder - pelvis)[:, None]
            p = np.einsum("tij,tpj->tpi", level, p)
            inside = (p[..., 0] / COAT[0]) ** 2 + ((p[..., 2] - COAT_AHEAD) / COAT[1]) ** 2 < 1.0
            inside &= (p[..., 1] > COAT_HEIGHTS[0]) & (p[..., 1] < COAT_HEIGHTS[1])
            need[~inside.any(1)] = a
        need = _eased(need, loop, 0.12 / seconds * len(need))
        turn = chest @ rotvec_to_matrix(np.array([0, 0, 1.0]) * (need * sign)[:, None]) @ chest.transpose(0, 2, 1)
        for k in bones:
            take.turns[:, k] = turn @ take.turns[:, k]
    return take


def _eased(values, loop, reach):
    """Never less than needed, and without a jerk: the largest value nearby, then smoothed. reach: in frames."""
    n, r = len(values), max(1, int(round(reach)))
    around = np.arange(n)[:, None] + np.arange(-r, r + 1)
    around = around % n if loop else np.clip(around, 0, n - 1)
    values = values[around].max(1)
    for _ in range(3):
        values = values[around].mean(1)
    return values


def level_gaze(take, down=4.0):
    """Over the whole clip people look a little down on average, not at their shoes."""
    pitch = np.degrees(np.mean(np.arcsin(np.clip(take.turns[:, B["head"], 1, 2], -1, 1))))
    return lean(take, np.clip(pitch + down, -30.0, 30.0), ("neck_01", "head"))


def tweak(rig, take, how):
    if how == "stoop":
        lean(take, 12.0)
        # Eyes stay on the way, not on the ground.
        lean(take, -9.0, ("neck_01", "head"))
    elif how == "glance_back":
        gestures.glance_back(rig, take)
    return take


def cycle(rig, retarget, name, source, shortest, longest, how):
    take = motion.face_forward(motion.Take(*retarget(*mocap.load(source))), True)
    motion.level_heads(take)
    settle_arms(take)
    settle_wrists(rig, take)
    tweak(rig, take, how)
    stretch = motion.true_pace(rig, take)
    a, b, cost = motion.find_cycle(rig, take, shortest, longest)
    loop, way = motion.close(take.part(a, b + 1), CYCLE_FRAMES)
    loop = loop.turned(-np.arctan2(way[0], way[2]))
    length = float(np.hypot(way[0], way[2]))
    loop.pelvis[:, 0] -= loop.pelvis[:, 0].mean()
    # Feet are planted while the figure still travels, afterwards the way is taken out.
    seconds = (b - a) * mocap.STEP
    plant_loop(rig, loop, length)
    motion.start_at_left_step(rig, loop)
    clear_coats(rig, loop, True, seconds)
    clip = Clip(name, "cycle", loop, seconds, length)
    print("%-12s from %s: %.2f s, %.2f m, %.2f m/s, path x%.2f, closes to %.3f, slides %.0f mm/s" % (
        name, source, seconds, length, length / seconds, stretch, cost, slide(rig, clip) * 1000))
    return clip


def backwards(clip):
    """Stepping back from something in front: a stroll in reverse, a little shorter in time."""
    take = motion.Take(np.roll(clip.take.turns[::-1], 1, 0).copy(), np.roll(clip.take.pelvis[::-1], 1, 0).copy(), clip.take.step)
    return Clip("step_back", "cycle", take, clip.seconds, -clip.way)


def plant_loop(rig, loop, length):
    """Lock the feet of a cycle on three rounds in a row, keep the middle one."""
    n = len(loop)
    turns = np.concatenate([loop.turns] * 3)
    pelvis = np.concatenate([loop.pelvis + (0, 0, length * k) for k in range(3)])
    long = motion.Take(turns, pelvis, loop.step)
    pace = length / (n * loop.step)
    long, _ = motion.plant(rig, long, False, speed=0.45 + 0.3 * pace)
    loop.turns, loop.pelvis = long.turns[n:2 * n], long.pelvis[n:2 * n] - (0, 0, length)
    t = np.arange(n) / n
    loop.pelvis[:, 2] -= t * length
    loop.pelvis[:, 2] -= loop.pelvis[:, 2].mean()


def stand(rig, retarget, name, source, first, seconds, blend, kind, how):
    take = motion.Take(*retarget(*mocap.load(source)))
    motion.level_heads(take)
    count = int(round(blend / take.step)) if kind == "loop" else 0
    start = motion.best_window(rig, take, seconds, count) if first is None else int(first / take.step)
    take = take.part(start, start + int(round(seconds / take.step)) + count)
    if kind == "loop":
        take = motion.crossfade(take, count)
    take = motion.face_forward(take, False)
    settle_arms(take, 0.6 if name.startswith("idle") else 1.0)
    settle_wrists(rig, take)
    level_gaze(take)
    take, _ = motion.plant(rig, take, kind == "loop", speed=0.25)
    frames = int(round(seconds * STAND_RATE))
    take = take.sampled(np.arange(frames) * seconds / frames)
    take.step = 1.0 / STAND_RATE
    stand_tall(rig, take)
    if how in gestures.ALL:
        gestures.ALL[how](rig, take)
    if name not in HANDS_ON:
        clear_coats(rig, take, kind == "loop", seconds)
    clip = Clip(name, kind, take, seconds)
    print("%-12s from %s at %.1f s: %.1f s, slides %.0f mm/s" % (name, source, start * mocap.STEP, seconds, slide(rig, clip) * 1000))
    return clip


def stand_tall(rig, take):
    """The capture stands with knees a little bent once it wears our legs: lift the body until one leg is straight."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    ankles = np.stack([joints[:, B["foot_" + s]] for s in "lr"], 1)
    hips = np.stack([joints[:, B["thigh_" + s]] for s in "lr"], 1)
    longest = np.linalg.norm(rig.offsets[B["calf_l"]]) + np.linalg.norm(rig.offsets[B["foot_l"]])
    lift = 0.994 * longest - np.linalg.norm(hips - ankles, axis=2).max(1).mean()
    take.pelvis[:, 1] += np.clip(lift, 0.0, 0.06)
    return motion.solve_legs(rig, take, ankles)


def slide(rig, clip):
    """Mean pace over the ground of the lowest point of the standing feet, m/s."""
    n = len(clip.take)
    joints_turns, pelvis = np.concatenate([clip.take.turns] * 2), np.concatenate([clip.take.pelvis] * 2)
    step = clip.seconds / n
    if clip.kind != "cycle":
        joints_turns, pelvis = clip.take.turns, clip.take.pelvis
    travel = np.arange(len(pelvis))[:, None] * np.array([0, 0, clip.way / n])
    points = motion.feet(rig, motion.Take(joints_turns, pelvis + travel, step))
    low = points[..., 1].min(2)
    total, count = 0.0, 0
    for k in range(2):
        stands = low[:, k] < 0.006
        both = stands[1:] & stands[:-1]
        p = points[:, k]
        which = p[:-1, :, 1].argmin(1)
        i = np.arange(len(p) - 1)
        pace = np.linalg.norm((p[i + 1, which] - p[i, which])[:, [0, 2]], axis=1) / step
        total += pace[both].sum()
        count += both.sum()
    return total / max(count, 1)


def build():
    source = Source()
    rig = Rig(source)
    retarget = mocap.Retarget(rig)
    for side in "lr":
        along = rig.heads[B["lowerarm_" + side]] - rig.heads[B["upperarm_" + side]]
        ARMS[side] = along / np.linalg.norm(along)
    clips = [cycle(rig, retarget, *c) for c in CYCLES] + [stand(rig, retarget, *s) for s in STANDS]
    clips.append(backwards(clips[1]))
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "wb") as handle:
        pickle.dump([(c.name, c.kind, c.take.turns, c.take.pelvis, c.seconds, c.way, HANDS.get(c.name, 0)) for c in clips], handle, protocol=5)
    return clips
