"""Hands at rest, and how their fingers close. No finger bones in the game: a vertex carries
the way it moves when the fingers close, the index finger apart from the others so that it can point."""
import json

import numpy as np

from .mocap import rotvec_to_matrix
from .source import FOREARM, HAND, quads_to_tris

FINGERS = {"thumb": 1, "index": 2, "middle": 3, "ring": 4, "pinky": 5}
# Bend of the three joints in degrees: hanging loosely, and closed on top of that.
LOOSE = {"thumb": (6, 10, 12), "index": (16, 24, 14), "middle": (22, 30, 18), "ring": (26, 34, 20), "pinky": (28, 36, 20)}
CLOSED = {"thumb": (14, 30, 34), "index": (56, 62, 34), "middle": (54, 62, 36), "ring": (52, 60, 36), "pinky": (50, 58, 34)}
# Fingers lie closer together than on the source model, degrees towards the middle finger.
GATHER = {"thumb": 16, "index": 7, "middle": 0, "ring": -6, "pinky": -13}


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


def _bend(source, points, weights, shape, gather):
    """Points of both hands with bent fingers."""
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
            hinge = across if finger != "thumb" else _unit(across * 0.35 + ahead * 0.75 + palm * 0.55)
            axis = _unit(np.cross(ahead, palm)) if finger != "thumb" else _unit(np.cross(_unit(at("thumb", 4) - at("thumb", 1)), palm + across * 0.4))
            if finger != "thumb" and np.cross(axis, ahead) @ palm < 0:
                axis = -axis
            if finger == "thumb":
                inward = -across * 0.5 + palm * 0.6
                if np.cross(axis, at("thumb", 4) - at("thumb", 2)) @ inward < 0:
                    axis = -axis
            turn, place = np.eye(3), at(finger, 1)
            spread = np.radians(gather[finger])
            swing = palm if np.cross(palm, across) @ ahead < 0 else -palm
            turn = rotvec_to_matrix(swing * spread) if finger != "thumb" else rotvec_to_matrix(-swing * spread * 0.4)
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
    loose = _bend(source, points, weights, LOOSE, GATHER)
    shut = {f: tuple(a + b for a, b in zip(LOOSE[f], CLOSED[f])) for f in FINGERS}
    closed = _bend(source, points, weights, shut, GATHER)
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
