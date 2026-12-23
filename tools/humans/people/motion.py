"""Cleans captured motion: cuts loops, closes them, and keeps planted feet where they stand."""
import numpy as np

from .mocap import STEP, half_way, matrix_to_rotvec, rotvec_to_matrix
from .rig import pose_matrices
from .source import BONE_INDEX as B
from .source import PARENTS

SIDES = "lr"


class Take:
    """One piece of motion: global turns (T, 22, 3, 3), pelvis places (T, 3), seconds per frame."""

    def __init__(self, turns, pelvis, step=STEP):
        self.turns, self.pelvis, self.step = turns, pelvis, step

    def __len__(self):
        return len(self.pelvis)

    def part(self, first, last):
        return Take(self.turns[first:last].copy(), self.pelvis[first:last].copy(), self.step)

    def turned(self, angle):
        m = rotvec_to_matrix(np.array([0, angle, 0]))
        return Take(np.einsum("ij,tbjk->tbik", m, self.turns), self.pelvis @ m.T, self.step)

    def mirrored(self):
        """Left and right swapped."""
        flip = np.diag([-1.0, 1, 1])
        order = np.arange(len(PARENTS))
        for name, i in B.items():
            if name.endswith("_l"):
                k = B[name[:-1] + "r"]
                order[i], order[k] = k, i
        return Take(np.einsum("ij,tbjk,kl->tbil", flip, self.turns[:, order], flip), self.pelvis * (-1, 1, 1), self.step)

    def sampled(self, times):
        """Pose at any times (seconds, clamped)."""
        x = np.clip(np.asarray(times) / self.step, 0, len(self) - 1)
        i = np.minimum(x.astype(int), len(self) - 2)
        f = x - i
        rel = matrix_to_rotvec(np.einsum("tbji,tbjk->tbik", self.turns[i], self.turns[i + 1]))
        turns = self.turns[i] @ rotvec_to_matrix(rel * f[:, None, None])
        pelvis = self.pelvis[i] * (1 - f)[:, None] + self.pelvis[i + 1] * f[:, None]
        return Take(turns, pelvis, self.step)


def smooth(values, width):
    if width < 2:
        return values
    k = np.hanning(width + 2)[1:-1]
    k /= k.sum()
    pad = width // 2
    edge = np.concatenate([np.repeat(values[:1], pad, 0), values, np.repeat(values[-1:], width - 1 - pad, 0)])
    return np.apply_along_axis(lambda c: np.convolve(c, k, "valid"), 0, edge)


def face_forward(take, by_path):
    """Turn a take so that it walks (or on average looks) along +Z and starts over the origin."""
    if by_path:
        way = take.pelvis[-1] - take.pelvis[0]
    else:
        way = take.turns[:, 0, :, 2].mean(0)
    out = take.turned(-np.arctan2(way[0], way[2]))
    out.pelvis[:, [0, 2]] -= out.pelvis[0, [0, 2]] if by_path else out.pelvis[:, [0, 2]].mean(0)
    return out


def level_heads(take, share=0.6):
    """People in the capture suit looked at the floor. Lift the head part of the way back."""
    head = take.turns[:, B["head"]]
    forward = head[..., 2]
    pitch = np.arctan2(-forward[:, 1], np.hypot(forward[:, 0], forward[:, 2]))
    middle = pitch.mean()
    side = np.stack([forward[:, 2], np.zeros(len(take)), -forward[:, 0]], 1)
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    lift = rotvec_to_matrix(side * (-middle * share))
    half = rotvec_to_matrix(side * (-middle * share * 0.5))
    take.turns[:, B["head"]] = lift @ head
    take.turns[:, B["neck_01"]] = half @ take.turns[:, B["neck_01"]]
    return take


# -- feet --------------------------------------------------------------------------------------

def sole_points(rig):
    """Heel, ball and toe under each foot in rest, relative to the ankle and the ball joint."""
    out = {}
    for s in SIDES:
        ankle, ball = rig.heads[B["foot_" + s]], rig.heads[B["ball_" + s]]
        heel = np.array([ankle[0], 0.0, ankle[2] - 0.055])
        front = np.array([ball[0], 0.0, ball[2] + 0.005])
        toe = np.array([ball[0], 0.0, ball[2] + 0.075])
        out[s] = (heel - ankle, front - ankle, toe - ball)
    return out


def feet(rig, take):
    """World places of heel, ball and toe points: (T, 2, 3, 3)."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    points = sole_points(rig)
    out = np.zeros((len(take), 2, 3, 3))
    for k, s in enumerate(SIDES):
        foot, ball = B["foot_" + s], B["ball_" + s]
        for q in range(2):
            out[:, k, q] = joints[:, foot] + take.turns[:, foot] @ points[s][q]
        out[:, k, 2] = joints[:, ball] + take.turns[:, ball] @ points[s][2]
    return out


def solve_legs(rig, take, targets):
    """Bend the legs so that the ankles reach targets (T, 2, 3); feet keep their turn."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    for k, s in enumerate(SIDES):
        thigh, calf, foot = B["thigh_" + s], B["calf_" + s], B["foot_" + s]
        a, b = rig.offsets[calf], rig.offsets[foot]
        la, lb = np.linalg.norm(a), np.linalg.norm(b)
        hip = joints[:, thigh]
        way = targets[:, k] - hip
        reach = np.linalg.norm(way, axis=1)
        far = np.clip(reach, abs(la - lb) + 0.02, (la + lb) * 0.9985)
        way = way / np.maximum(reach, 1e-9)[:, None]
        thigh_way = take.turns[:, thigh] @ (a / la)
        calf_way = take.turns[:, calf] @ (b / lb)
        # The knee bends around its own axis; a straight leg borrows the thigh's side.
        axis = np.cross(thigh_way, calf_way)
        side = take.turns[:, thigh][:, :, 0]
        axis = np.where((axis * side).sum(1, keepdims=True) < 0, -axis, axis) + side * 0.05
        axis -= way * (axis * way).sum(1, keepdims=True)
        axis /= np.maximum(np.linalg.norm(axis, axis=1, keepdims=True), 1e-9)
        c = (la * la + far * far - lb * lb) / (2 * la * far)
        angle = np.arccos(np.clip(c, -1, 1))
        # Knee forward: the thigh leads the line hip to ankle.
        new_thigh = np.einsum("tij,tj->ti", rotvec_to_matrix(-axis * angle[:, None]), way)
        knee = hip + new_thigh * la
        new_calf = targets_on(hip, way, far) - knee
        new_calf /= np.linalg.norm(new_calf, axis=1, keepdims=True)
        for bone, old, new in ((thigh, thigh_way, new_thigh), (calf, calf_way, new_calf)):
            take.turns[:, bone] = between(old, new) @ take.turns[:, bone]
    return take


def targets_on(hip, way, far):
    return hip + way * far[:, None]


def between(a, b):
    """Smallest turns from unit vectors a to b, (T, 3, 3)."""
    v = np.cross(a, b)
    s, c = np.linalg.norm(v, axis=1), (a * b).sum(1)
    axis = v / np.maximum(s, 1e-9)[:, None]
    return rotvec_to_matrix(axis * np.arctan2(s, c)[:, None])


def contacts(points, step, height=0.05, speed=0.55, ground=None):
    """How firmly each foot stands, (T, 2) in 0..1, from the height and pace of its sole."""
    low = points[..., 1].min(2)
    if ground is None:
        ground = np.percentile(low, 8, axis=0)
    i = np.arange(len(points))
    pace = np.zeros(low.shape)
    moves = np.linalg.norm(np.gradient(points[..., [0, 2]], step, axis=0), axis=-1)
    for k in range(2):
        pace[:, k] = moves[i, k, points[:, k, :, 1].argmin(1)]
    pace = smooth(pace, 3)
    near = np.clip((height - (low - ground)) / (height * 0.5), 0, 1)
    slow = np.clip((speed * 1.7 - pace) / (speed * 0.7), 0, 1)
    return smooth(near * slow, 3)


def true_pace(rig, take):
    """The captured path does not quite fit the steps (one body size stood in for all actors).
    Stretch it so that on average the standing feet stay where they are. Returns the stretch."""
    points = feet(rig, take)
    firm = contacts(points, take.step, speed=1.2)
    moved, own = 0.0, 0.0
    for k in range(2):
        p = points[:, k]
        which = p[:-1, :, 1].argmin(1)
        i = np.arange(len(p) - 1)
        stands = (firm[1:, k] > 0.6) & (firm[:-1, k] > 0.6)
        moved += (p[i + 1, which] - p[i, which])[stands, 2].sum()
        own += np.diff(take.pelvis[:, 2])[stands].sum()
    stretch = float(np.clip((own - moved) / max(own, 1e-6), 0.75, 1.3))
    take.pelvis[:, 2] = take.pelvis[0, 2] + (take.pelvis[:, 2] - take.pelvis[0, 2]) * stretch
    return stretch


def plant(rig, take, loop, speed=0.55):
    """Remove what is left of sliding: while a foot stands, the point it stands on does not move.

    loop: the take is closed, its last frame is followed by its first.
    """
    n = len(take)
    points = feet(rig, take)
    firm = contacts(points, take.step, speed=speed)
    joints = pose_matrices(rig, take.turns, take.pelvis)
    targets = np.stack([joints[:, B["foot_l"]], joints[:, B["foot_r"]]], 1)
    for k in range(2):
        p = points[:, k]
        # The standing point wanders from heel to ball to toe as the weight rolls over.
        low = p[..., 1]
        share = np.exp(-(low - low.min(1, keepdims=True)) / 0.012)
        share /= share.sum(1, keepdims=True)
        move = np.zeros((n, 3))
        step_move = p[1:] - p[:-1]
        both = 0.5 * (share[1:] + share[:-1])
        move[1:] = (step_move * both[..., None]).sum(1)
        move[:, 1] = 0.0
        stands = firm[:, k] > 0.35
        fix = np.zeros((n, 3))
        runs = _runs(stands, loop)
        for run in runs:
            path = np.cumsum(np.where(np.arange(len(run))[:, None] > 0, move[run], 0.0), axis=0)
            fix[run] = path.mean(0) - path
        fix = _fill(fix, stands, loop)
        fix[:, 1] = _ground_fix(low.min(1), firm[:, k])
        targets[:, k] += fix
    return solve_legs(rig, take, targets), firm


def _ground_fix(low, firm, clear=0.016):
    """Standing feet on the ground, flying feet a little over it."""
    want = clear * (1.0 - firm) - low
    return np.where(want > 0, want, want * firm)


def _runs(flags, loop):
    n = len(flags)
    if flags.all():
        return [np.arange(n)]
    runs = []
    order = np.arange(n)
    if loop:
        first = int(np.argmin(flags))
        order = np.roll(order, -first)
    now = []
    for i in order:
        if flags[i]:
            now.append(i)
        elif now:
            runs.append(np.array(now))
            now = []
    if now:
        runs.append(np.array(now))
    return runs


def _fill(fix, stands, loop):
    """Between two stands the correction moves smoothly from one to the other."""
    n = len(fix)
    if stands.all() or not stands.any():
        return fix
    known = np.where(stands)[0].astype(float)
    x = np.arange(n, dtype=float)
    if loop:
        known = np.concatenate([known - n, known, known + n])
        source = np.concatenate([fix[stands]] * 3)
    else:
        source = fix[stands]
        known = np.concatenate([[-12.0], known, [n + 11.0]])
        source = np.concatenate([[np.zeros(3)], source, [np.zeros(3)]])
    out = fix.copy()
    for axis in range(3):
        out[:, axis] = np.interp(x, known, source[:, axis])
    away = ~stands
    ease = smooth(np.concatenate([out, out, out]) if loop else out, 5)
    ease = ease[n:2 * n] if loop else ease
    out[away] = ease[away]
    return out


# -- loops ---------------------------------------------------------------------------------------

def pose_distance(rig, take, i, j):
    """How different two frames are (joint places relative to the pelvis, and their pace)."""
    joints = pose_matrices(rig, take.turns, np.zeros((len(take), 3)))
    pace = np.gradient(joints, axis=0) * 6.0
    a = np.concatenate([joints[i], pace[i]], -1)
    b = np.concatenate([joints[j], pace[j]], -1)
    return np.sqrt(((a - b) ** 2).sum(-1).mean(-1))


def find_cycle(rig, take, shortest, longest, steady=0.15):
    """First and last frame of the best closed cycle, and how badly it closes."""
    pace = np.gradient(smooth(take.pelvis[:, [2]], 9)[:, 0], take.step)
    tops = range(1, len(take) - 1)
    best = None
    for a in tops:
        for b in tops:
            seconds = (b - a) * take.step
            if not shortest <= seconds <= longest:
                continue
            cost = pose_distance(rig, take, np.array([a]), np.array([b]))[0]
            cost += steady * abs(pace[a] - pace[b]) + 0.05 * abs(np.median(pace) - pace[a:b].mean())
            if best is None or cost < best[0]:
                best = (cost, a, b)
    if best is None:
        raise RuntimeError("no cycle found")
    return best[1], best[2], best[0]


def close(take, count):
    """Turn frames first..last (last being the first of the next round) into `count` frames of a closed loop.
    What does not fit is spread over the whole loop. Returns the take and the way per loop."""
    n = len(take)
    t = np.arange(count) / count
    out = take.sampled(t * (n - 1) * take.step)
    way = take.pelvis[-1] - take.pelvis[0]
    rel = matrix_to_rotvec(np.einsum("bji,bjk->bik", take.turns[-1], take.turns[0]))
    share = (t - 0.5)
    out.turns = out.turns @ rotvec_to_matrix(rel[None] * share[:, None, None])
    height = take.pelvis[0, 1] - take.pelvis[-1, 1]
    out.pelvis[:, 1] += height * share
    way[1] = 0.0
    out.step = (n - 1) * take.step / count
    return out, way


def start_at_left_step(rig, take):
    """Roll a closed cycle that walks on the spot so that it begins when the left foot lands."""
    joints = pose_matrices(rig, take.turns, take.pelvis)
    ahead = joints[:, B["foot_l"], 2] - joints[:, 0, 2]
    first = int(smooth(np.concatenate([ahead] * 3)[:, None], 5)[len(take):2 * len(take), 0].argmax())
    take.turns, take.pelvis = np.roll(take.turns, -first, 0), np.roll(take.pelvis, -first, 0)


def crossfade(take, blend):
    """A loop out of a standing take: its end melts into its beginning over `blend` frames."""
    n = len(take) - blend
    out = take.part(0, n)
    f = 0.5 - 0.5 * np.cos(np.pi * (np.arange(blend) + 0.5) / blend)
    tail_turns, tail_place = take.turns[n:], take.pelvis[n:]
    for b in range(out.turns.shape[1]):
        out.turns[:blend, b] = np.stack([half_way(tail_turns[i, b], out.turns[i, b], f[i]) for i in range(blend)])
    out.pelvis[:blend] = tail_place * (1 - f)[:, None] + out.pelvis[:blend] * f[:, None]
    return out


def best_window(rig, take, seconds, blend):
    """Start frame of the calmest window of a standing take that closes well."""
    n = int(round(seconds / take.step)) + blend
    if len(take) <= n + 2:
        return 0
    starts = np.arange(0, len(take) - n, 5)
    cost = pose_distance(rig, take, starts, starts + n - blend)
    return int(starts[cost.argmin()])
