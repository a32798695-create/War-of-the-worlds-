"""Hands at rest, and how their fingers close. No finger bones in the game: a vertex carries
the way it moves when the fingers close, the index finger apart from the others so that it can point."""
import json

import numpy as np

from .mocap import rotvec_to_matrix
from .rig import rotation_between
from .source import FOREARM, HAND, quads_to_tris

FINGERS = {"thumb": 1, "index": 2, "middle": 3, "ring": 4, "pinky": 5}
# Bend of the three joints in degrees: hanging loosely, and closed on top of that.
LOOSE = {"thumb": (0, 10, 16), "index": (15, 22, 12), "middle": (25, 36, 19), "ring": (30, 41, 22), "pinky": (31, 42, 22)}
CLOSED = {"thumb": (0, 30, 42), "index": (57, 64, 36), "middle": (51, 56, 35), "ring": (48, 53, 34), "pinky": (47, 52, 32)}
# Loose fingers lie closer together than on the source model, degrees towards the middle finger.
GATHER = {"index": 9, "middle": 0, "ring": -6, "pinky": -13}
# Where the thumb points: towards its own side of the hand, along the fingers, out of the palm. Loose it lies beside the
# index finger, closed across the others.
THUMB = {"loose": (0.30, 0.84, 0.42), "closed": (-0.20, 0.90, 0.45)}


def finger_weights(source):
    rig = json.load(open(source.root + "/mpfb2_cc0/rigs/standard/weights.game_engine.json"))["weights"]
    out = {}
    for name, pairs in rig.items():
        part = name.split("_")
        if part[0] in FINGERS and pairs:
            w = np.zeros(len(source.regions))
            pairs = np.array(pairs, dtype=np.float64)
            w[pairs[:, 0].astype(np.int64)] = pairs[:, 1]
            out[(part[0], int(part[1]), part[2])] = w
    return out


def _bend(source, points, weights, shape, thumb, gather=1.0):
    """Points of both hands with bent fingers. thumb: see THUMB; gather: share of GATHER."""
    out = points.copy()
    for side in "lr":
        at = lambda f, k: points[source.joint_cubes["joint-%s-finger-%d-%d" % (side, FINGERS[f], k)]].mean(0)
        across = at("index", 1) - at("pinky", 1)
        across /= np.linalg.norm(across)
        ahead = at("middle", 2) - at("middle", 1)
        ahead /= np.linalg.norm(ahead)
        palm = np.cross(across, ahead) * (1.0 if side == "l" else -1.0)
        palm /= np.linalg.norm(palm)
        # The palm looks the way the loosely bent source fingers already point.
        tip = at("middle", 4) - at("middle", 1)
        if tip @ palm < 0:
            palm = -palm
        for finger in FINGERS:
            if finger == "thumb":
                now = _unit(at("thumb", 3) - at("thumb", 1))
                turn = rotation_between(now, _unit(across * thumb[0] + ahead * thumb[1] + palm * thumb[2]))
                axis = _unit(np.cross(now, turn.T @ (palm * 0.5 - across)))
            else:
                axis = _unit(np.cross(ahead, palm))
                if np.cross(axis, ahead) @ palm < 0:
                    axis = -axis
                swing = palm if np.cross(palm, across) @ ahead > 0 else -palm
                turn = rotvec_to_matrix(swing * np.radians(GATHER[finger] * gather))
            total = {}
            joint = at(finger, 1)
            for k in (1, 2, 3):
                pivot = at(finger, k)
                if k > 1:
                    joint = joint + turn @ (pivot - at(finger, k - 1))
                turn = turn @ rotvec_to_matrix(axis * np.radians(shape[finger][k - 1]))
                total[k] = (turn.copy(), pivot, joint.copy())
            for k, (m, pivot, now) in total.items():
                w = weights.get((finger, k, side))
                if w is None:
                    continue
                s = w > 1e-4
                out[s] += w[s, None] * ((points[s] - pivot) @ m.T + now - points[s])
    return out


def _unit(v):
    return v / np.linalg.norm(v)


def posed(source, points):
    """(points with loose hands, finger closing deltas, index closing deltas)."""
    weights = finger_weights(source)
    loose = _bend(source, points, weights, LOOSE, THUMB["loose"])
    shut = {f: tuple(a + b for a, b in zip(LOOSE[f], CLOSED[f])) for f in FINGERS}
    # Folded over, a finger comes together with the others by turning the other way.
    closed = _bend(source, points, weights, shut, THUMB["closed"], -1.4)
    index = sum(weights[("index", k, s)] for k in (1, 2, 3) for s in "lr")
    share = np.clip(index * 1.6, 0, 1)[:, None]
    delta = closed - loose
    return loose, delta * (1 - share), delta * share


def faces(source, forearms=False):
    """Triangles of the hands (and lower forearms) with their uvs."""
    keep = (source.skin_part == 2) | ((source.skin_part == 3) if forearms else False)
    tris, _ = quads_to_tris(source.skin_faces[keep])
    uvs, _ = quads_to_tris(source.skin_face_uvs[keep])
    return tris, uvs
