"""Quick pictures of finished, dressed people without a renderer slot."""
import pickle

import numpy as np

from . import build, cast
from .raster import Surface, srgb_to_linear
from .rig import pose_matrices, skin

TINTS = {1: (0.055, 0.075, 0.05), 2: (0.28, 0.07, 0.05), 3: (0.05, 0.075, 0.13), 4: (0.03, 0.02, 0.015), 5: (0.62, 0.36, 0.26), 6: (0.05, 0.03, 0.02), 7: (0.06, 0.07, 0.09), 8: (0.2, 0.09, 0.03)}


def load(kind, name):
    with open(build.path(kind, name), "rb") as handle:
        return pickle.load(handle)


def figure(rig, head, body, tints=None, pose=None, place=(0, 0, 0)):
    """Surfaces of a dressed person: a built head on a built outfit. pose: (turns (22,3,3), pelvis (3,))."""
    tints = {**TINTS, **(tints or {})}
    out = []
    joints = None if pose is None else pose_matrices(rig, pose[0][None], np.asarray(pose[1])[None])[0]

    def posed(piece):
        v = piece.verts if pose is None else skin(rig, piece.verts, piece.weights, pose[0], joints)
        return v + np.asarray(place)

    for model in (body, head):
        color = srgb_to_linear(model["color"].astype(np.float32) / 255.0)
        mask = model["packed"][..., 3:].astype(np.float32) / 255.0
        shade = 0.45 + 0.55 * model["packed"][..., 2:3].astype(np.float32) / 255.0
        for zone, zone2, piece, uv in model["pieces"]:
            picture = color * shade
            if zone > 0:
                tint = np.asarray(tints[zone], np.float32) * 2.0
                other = np.asarray(tints[zone2], np.float32) * 2.0 if zone2 > 0 else tint
                picture = picture * (tint * (1 - mask) + other * mask)
            flat = uv.reshape(-1, 2)
            out.append(Surface(posed(piece), piece.tris, flat, np.arange(len(flat)).reshape(-1, 3), picture.astype(np.float32),
                               gloss=0.5 if piece.kind == "eyes" else 0.06, skin=0.6 if zone == 5 else 0.0))
    if "hair" in head:
        piece = head["hair"]["piece"]
        light = piece.picture[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        middle = np.median(light[piece.picture[..., 3] > 0.5])
        picture = np.dstack([(light / middle)[..., None] * np.asarray(tints[6], np.float32), piece.picture[..., 3]]).astype(np.float32)
        out.append(Surface(posed(piece), piece.tris, piece.uvs, piece.tri_uvs, picture, cutoff=0.45, double=True, gloss=0.12))
    return out


def names():
    return [h["name"] for h in cast.HEADS], [b["name"] for b in cast.BODIES]
