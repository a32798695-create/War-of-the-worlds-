"""One skeleton for everybody.

Every figure is scaled to the same height and its joints are moved onto the same
places, so one animation set, one skin and one bone picture serve all people.
Height and width come back as a scale per person in the game.

Rest pose: all bones have identity rotation; a pose is the rotation away from rest
in the axes of the figure (+Y up, faces +Z, left hand at +X). Metres.
"""
import numpy as np

from .source import BONE_INDEX, BONES, PARENTS

HEIGHT = 1.72
NEUTRAL = dict(sex=0.5, age=35.0, race={"caucasian": 1.0}, weight=0.5, muscle=0.5, height=0.5)


def joints_of(source, points):
    """Heads and tails of all bones plus a few helpers, in decimetres."""
    at = lambda name: points[source.joint_cubes[name]].mean(0)
    heads = np.array([at(b[2]) for b in BONES])
    tails = np.array([at(b[3]) for b in BONES])
    extra = {n: at("joint-" + n) for n in ("ground", "head-2", "l-eye", "r-eye", "jaw", "l-finger-2-1", "l-finger-5-1", "r-finger-2-1", "r-finger-5-1")}
    return heads, tails, extra


def stature(source, points):
    """Ground to the top of the skull."""
    crown = points[source.regions == 0, 1].max()
    return crown - points[source.joint_cubes["joint-ground"]].mean(0)[1]


class Rig:
    """The shared skeleton, in metres, standing on y = 0."""

    def __init__(self, source):
        points = source.shaped_points(NEUTRAL, {})
        heads, tails, extra = joints_of(source, points)
        self.unit = HEIGHT / stature(source, points)
        shift = np.array([0.0, extra["ground"][1], 0.0])
        place = lambda p: (p - shift) * self.unit
        self.heads, self.tails = place(heads), place(tails)
        # Perfectly symmetric, so that a mirrored clip fits as well.
        for name, i in BONE_INDEX.items():
            if name.endswith("_l"):
                k = BONE_INDEX[name[:-1] + "r"]
                for part in (self.heads, self.tails):
                    mean = 0.5 * (part[i] + part[k] * (-1, 1, 1))
                    part[i], part[k] = mean, mean * (-1, 1, 1)
            elif not name.endswith("_r"):
                self.heads[i, 0] = self.tails[i, 0] = 0.0
        self.extra = {}
        for name, p in extra.items():
            self.extra[name] = place(p)
        for a in ("eye", "finger-2-1", "finger-5-1"):
            mean = 0.5 * (self.extra["l-" + a] + self.extra["r-" + a] * (-1, 1, 1))
            self.extra["l-" + a], self.extra["r-" + a] = mean, mean * (-1, 1, 1)
        self.offsets = self.heads - np.where(PARENTS[:, None] >= 0, self.heads[PARENTS], 0.0)

    def conform(self, source, points):
        """Function that moves things attached to `points` onto this skeleton: f(verts dm, weights) -> metres."""
        heads, tails, extra = joints_of(source, points)
        unit = HEIGHT / stature(source, points)
        shift = np.array([0.0, extra["ground"][1], 0.0])
        heads, tails = (heads - shift) * unit, (tails - shift) * unit
        matrices = np.zeros((len(BONES), 3, 3))
        for i, bone in enumerate(BONES):
            a, b = tails[i] - heads[i], self.tails[i] - self.heads[i]
            if bone[0] in ("head", "neck_01", "pelvis", "spine_01", "spine_02", "spine_03") or bone[0].startswith(("hand", "foot", "ball", "clavicle")):
                # These keep their shape; only the place changes.
                matrices[i] = np.eye(3)
                continue
            turn = rotation_between(a, b)
            along = b / np.linalg.norm(b)
            stretch = np.linalg.norm(b) / np.linalg.norm(a)
            matrices[i] = (np.eye(3) + (stretch - 1.0) * np.outer(along, along)) @ turn

        def move(verts, weights):
            v = (np.asarray(verts) - shift) * unit
            out = np.zeros_like(v)
            for i in range(len(BONES)):
                w = weights[:, i]
                if w.any():
                    out += w[:, None] * ((v - heads[i]) @ matrices[i].T + self.heads[i])
            return out

        move.unit = unit
        return move


def rotation_between(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), float(a @ b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1.0 + c)


def pose_matrices(rig, rotations, pelvis):
    """Global rotations (T, B, 3, 3) and pelvis places (T, 3) to joint places (T, B, 3)."""
    places = np.zeros(rotations.shape[:2] + (3,))
    places[:, 0] = pelvis
    for i in range(1, len(BONES)):
        p = PARENTS[i]
        places[:, i] = places[:, p] + np.einsum("tij,j->ti", rotations[:, p], rig.offsets[i])
    return places


def skin(rig, verts, weights, rotation, places):
    """Linear blend skinning of one frame. rotation (B,3,3) global, places (B,3)."""
    out = np.zeros_like(verts)
    for i in range(len(BONES)):
        w = weights[:, i]
        if w.any():
            out += w[:, None] * ((verts - rig.heads[i]) @ rotation[i].T + places[i])
    return out
