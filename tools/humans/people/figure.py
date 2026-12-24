"""Dressed people as one bag of textured pieces on the shared skeleton."""
import numpy as np

from . import raster
from .skin import load_skin
from .source import BONE_INDEX, BONES, quads_to_tris


class Piece:
    """A mesh with uvs and one picture. verts in metres on the shared skeleton."""

    def __init__(self, kind, verts, tris, uvs, tri_uvs, weights, picture=None, normal=None, cutoff=0.0, name=""):
        self.kind, self.name = kind, name
        self.verts, self.tris, self.uvs, self.tri_uvs, self.weights = verts, tris, uvs, tri_uvs, weights
        self.picture, self.normal, self.cutoff = picture, normal, cutoff
        # (height, metres): towards this height its picture fades into plain cloth.
        self.fade = None

    def surface(self, verts=None, color=(1, 1, 1)):
        gloss = {"skin": 0.12, "eyes": 0.6, "hair": 0.18}.get(self.kind, 0.08)
        return raster.Surface(self.verts if verts is None else verts, self.tris, self.uvs, self.tri_uvs, self.picture, color,
                              self.cutoff, self.cutoff > 0, gloss, 0.6 if self.kind == "skin" else 0.0)


def entry(source, section, name):
    for item in source.catalog[section]:
        if item["file"].endswith("/%s.pack" % name):
            return item
    raise KeyError(name)


def wear(source, move, points, name, section, kind, cutoff=0.0):
    """Fit one item to a person and bring it onto the shared skeleton."""
    item = source.item(name)
    material = entry(source, section, name)["material"]
    weights = item.bone_weights(source.point_weights)
    folder = source.root + "/characters_cc0/textures/"
    normal = raster.load_picture(folder + material["normal"], linear=False)[..., :3] if "normal" in material else None
    return Piece(kind, move(item.fit(points), weights), item.tris, item.uvs, item.tri_uvs, weights,
                 raster.load_picture(folder + material["diffuse"]), normal, cutoff, name)
