"""Motion capture onto our skeleton.

The CMU clips come as world places and turns of 31 bodies of one humanoid. A body
and our bone are matched by what they are, not by numbers: along the bone, across it
(the knee and elbow axis, the thumb side of a hand, the sole of a foot). Both legs have
the same proportion of thigh to shin, so scaling the path by the leg length puts the
feet where they were; what is left of sliding is removed by locking planted feet.
"""
import h5py
import numpy as np

from .rig import pose_matrices
from .source import BONE_INDEX, BONES, PARENTS, ROOT

STEP = 0.03
B = BONE_INDEX
# Body numbers in the capture file.
PELVIS, L_THIGH, L_SHIN, L_FOOT, L_TOE = 0, 1, 2, 3, 4
R_THIGH, R_SHIN, R_FOOT, R_TOE = 6, 7, 8, 9
SPINE = (10, 11, 12)
NECK_LOW, NECK_UP, HEAD = 13, 14, 15
L_CLAV, L_ARM, L_FORE, L_WRIST, L_HAND = 17, 18, 19, 20, 21
R_CLAV, R_ARM, R_FORE, R_WRIST, R_HAND = 24, 25, 26, 27, 28
# z up, faces -y there; y up, faces +z here.
AXES = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])

_file = None


def quat_to_matrix(q):
    w, x, y, z = np.moveaxis(np.asarray(q, np.float64), -1, 0)
    return np.stack([
        np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1),
        np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
        np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)


def matrix_to_quat(m):
    """(..., 3, 3) to (..., 4) as x, y, z, w."""
    m = np.asarray(m)
    t = np.trace(m, axis1=-2, axis2=-1)
    q = np.stack([
        np.sqrt(np.maximum(0, 1 + m[..., 0, 0] - m[..., 1, 1] - m[..., 2, 2])),
        np.sqrt(np.maximum(0, 1 - m[..., 0, 0] + m[..., 1, 1] - m[..., 2, 2])),
        np.sqrt(np.maximum(0, 1 - m[..., 0, 0] - m[..., 1, 1] + m[..., 2, 2])),
        np.sqrt(np.maximum(0, 1 + t))], -1) * 0.5
    big = np.argmax(q, -1)
    out = np.empty_like(q)
    a, b, c = m[..., 2, 1] - m[..., 1, 2], m[..., 0, 2] - m[..., 2, 0], m[..., 1, 0] - m[..., 0, 1]
    d, e, f = m[..., 0, 1] + m[..., 1, 0], m[..., 0, 2] + m[..., 2, 0], m[..., 1, 2] + m[..., 2, 1]
    for k in range(4):
        s = big == k
        if not s.any():
            continue
        g = 4.0 * q[s][:, k]
        if k == 3:
            parts = (a[s] / g, b[s] / g, c[s] / g, q[s][:, 3])
        elif k == 0:
            parts = (q[s][:, 0], d[s] / g, e[s] / g, a[s] / g)
        elif k == 1:
            parts = (d[s] / g, q[s][:, 1], f[s] / g, b[s] / g)
        else:
            parts = (e[s] / g, f[s] / g, q[s][:, 2], c[s] / g)
        out[s] = np.stack(parts, -1)
    return out / np.linalg.norm(out, axis=-1, keepdims=True)


def rotvec_to_matrix(v):
    v = np.asarray(v, np.float64)
    angle = np.linalg.norm(v, axis=-1)
    axis = v / np.maximum(angle, 1e-12)[..., None]
    x, y, z = np.moveaxis(axis, -1, 0)
    c, s = np.cos(angle), np.sin(angle)
    o = 1 - c
    return np.stack([
        np.stack([c + x * x * o, x * y * o - z * s, x * z * o + y * s], -1),
        np.stack([y * x * o + z * s, c + y * y * o, y * z * o - x * s], -1),
        np.stack([z * x * o - y * s, z * y * o + x * s, c + z * z * o], -1)], -2)


def matrix_to_rotvec(m):
    q = matrix_to_quat(m)
    q = np.where(q[..., 3:] < 0, -q, q)
    n = np.linalg.norm(q[..., :3], axis=-1)
    angle = 2 * np.arctan2(n, q[..., 3])
    return q[..., :3] * np.where(n > 1e-9, angle / np.maximum(n, 1e-9), 2.0)[..., None]


def half_way(a, b, share=0.5):
    """Turn a part of the way from a to b."""
    rel = matrix_to_rotvec(np.einsum("...ji,...jk->...ik", a, b))
    return a @ rotvec_to_matrix(rel * share)


def frame(along, across):
    """Matrix with columns: along, across (made square to it), and their product."""
    along = along / np.linalg.norm(along)
    across = across - along * (along @ across)
    across /= np.linalg.norm(across)
    return np.stack([along, across, np.cross(along, across)], 1)


def clip_names():
    return list(_open().keys())


def _open():
    global _file
    if _file is None:
        _file = h5py.File(ROOT + "/cmu_mocap_2020.h5", "r")
    return _file


def load(name):
    """World places (T, 31, 3) and turns (T, 31, 3, 3), y up, metres."""
    g = _open()["CMU_" + name]["walkers/walker_0"]
    places = g["body_positions"][()].T.reshape(-1, 31, 3).astype(np.float64)
    turns = quat_to_matrix(g["body_quaternions"][()].T.reshape(-1, 31, 4))
    return places @ AXES.T, np.einsum("ij,tbjk->tbik", AXES, turns)


class Retarget:
    def __init__(self, rig):
        self.rig = rig
        h, t, e = rig.heads, rig.tails, rig.extra
        left, up, forward = np.eye(3)
        self.legs = np.linalg.norm(h[B["calf_l"]] - h[B["thigh_l"]]) + np.linalg.norm(h[B["foot_l"]] - h[B["calf_l"]])
        self.scale = self.legs / (0.486 + 0.499)
        # (our bone, body, their along, their across, our along, our across)
        down, side, fwd = np.array([0, -1.0, 0]), left, np.array([0, 0, 1.0])
        self.links = []

        def link(bone, body, s_along, s_across, t_along, t_across):
            self.links.append((B[bone], body, frame(np.asarray(s_along, float), np.asarray(s_across, float)) @ frame(t_along, t_across).T))

        link("pelvis", PELVIS, up, side, up, left)
        for name, body in zip(("spine_01", "spine_02", "spine_03"), SPINE):
            link(name, body, up, side, up, left)
        link("head", HEAD, up, side, up, left)
        for s, sign, thigh, shin, foot, toe, clav, arm, fore, hand in (
                ("l", 1.0, L_THIGH, L_SHIN, L_FOOT, L_TOE, L_CLAV, L_ARM, L_FORE, L_HAND),
                ("r", -1.0, R_THIGH, R_SHIN, R_FOOT, R_TOE, R_CLAV, R_ARM, R_FORE, R_HAND)):
            j = lambda n: h[B[n + "_" + s]]
            link("thigh_" + s, thigh, down, side, j("calf") - j("thigh"), left)
            link("calf_" + s, shin, down, side, j("foot") - j("calf"), left)
            # A flat sole there is a flat sole here (their foot points along -y and has z up, measured on standing feet).
            toward = (j("ball") - j("foot")) * (1, 0, 1)
            link("foot_" + s, foot, down, side, toward, left)
            link("ball_" + s, toe, down, side, toward, left)
            link("clavicle_" + s, clav, up, side, up, left)
            u, f = j("lowerarm") - j("upperarm"), j("hand") - j("lowerarm")
            hinge = np.cross(u, f)
            link("upperarm_" + s, arm, down, side, u, hinge)
            link("lowerarm_" + s, fore, down, side, f, hinge)
            thumb = e[s + "-finger-2-1"] - e[s + "-finger-5-1"]
            link("hand_" + s, hand, down, side * -sign, t[B["hand_" + s]] - j("hand"), thumb)

    def __call__(self, places, turns):
        """Global turns (T, 22, 3, 3) and pelvis places (T, 3) on our skeleton."""
        out = np.zeros((len(places), len(BONES), 3, 3))
        for bone, body, change in self.links:
            out[:, bone] = turns[:, body] @ change
        # The captured neck bodies bend back and forth; ours lies half way between chest and head.
        out[:, B["neck_01"]] = half_way(out[:, B["spine_03"]], out[:, B["head"]])
        for s in "lr":
            self._share_twist(out, B["lowerarm_" + s], B["hand_" + s], self.rig.heads[B["hand_" + s]] - self.rig.heads[B["lowerarm_" + s]])
        hips = 0.5 * (self.rig.heads[B["thigh_l"]] + self.rig.heads[B["thigh_r"]]) - self.rig.heads[0]
        middle = 0.5 * (places[:, L_THIGH] + places[:, R_THIGH]) * self.scale
        # Their ankles stand lower over the floor than ours do.
        middle = middle + np.array([0, self.rig.heads[B["foot_l"], 1] - 0.018 * self.scale, 0])
        return out, middle - np.einsum("tij,j->ti", out[:, 0], hips)

    @staticmethod
    def _share_twist(turns, fore, hand, along, share=0.55):
        """The forearm takes part of the hand's twist, or the sleeve would wring at the wrist."""
        axis = along / np.linalg.norm(along)
        rel = np.einsum("tji,tjk->tik", turns[:, fore], turns[:, hand])
        q = matrix_to_quat(rel)
        angle = 2 * np.arctan2(q[:, :3] @ axis, q[:, 3])
        angle = np.unwrap((angle + np.pi) % (2 * np.pi) - np.pi)
        turns[:, fore] = turns[:, fore] @ rotvec_to_matrix(axis * (angle * share)[:, None])
