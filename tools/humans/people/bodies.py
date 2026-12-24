"""Outfits: parts of garments put together, with the colours each person can change."""
import bpy  # noqa: F401  (makes mathutils importable)
import numpy as np
import scipy.sparse as sparse
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import csgraph

from . import hands
from .atlas import Part
from .figure import Piece, entry
from .heads import neutral, skin_picture
from .raster import linear_to_srgb, load_picture, srgb_to_linear
from .source import BONE_INDEX

# Colour zones, see paint.gdshaderinc.
PLAIN, TOP, UNDER, LEGS, SHOES, SKIN = 0, 1, 2, 3, 4, 5
FINGER, INDEX = 4, 5

# name: (item, sex it hangs best on, components from large to small)
GARMENTS = {
    "work_shirt": ("outfit_male_casualsuit01", None),
    "jumper": ("outfit_male_casualsuit02", (0,)),
    "jeans": ("outfit_male_casualsuit02", (1,)),
    "shirt": ("outfit_male_casualsuit03", (0,)),
    "field_jacket": ("outfit_male_casualsuit05", (0, 3)),
    "shirt_front": ("outfit_male_casualsuit05", (2,)),
    "blouse": ("outfit_female_elegantsuit01", (0,)),
    "slacks": ("outfit_female_casualsuit01", (1,)),
    "db_trousers": ("outfit_toigo_male_double-breasted_suit", (0,)),
    "db_jacket": ("outfit_toigo_male_double-breasted_suit", (1, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16)),
    "db_shirt": ("outfit_toigo_male_double-breasted_suit", (2, 4, 5, 6)),
    "db_tie": ("outfit_toigo_male_double-breasted_suit", (3,)),
    "ladies_trousers": ("outfit_toigo_female_double-breasted_suit", (0,)),
    "ladies_jacket": ("outfit_toigo_female_double-breasted_suit", (1, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16)),
    "ladies_shirt": ("outfit_toigo_female_double-breasted_suit", (2, 4, 5, 6)),
}


class Wardrobe:
    """Garments fitted to one build and brought onto the shared skeleton."""

    _raw = {}

    def __init__(self, source, rig, macro, details=None):
        self.source, self.rig = source, rig
        points = source.shaped_points(macro, details or {})
        self.points, self.finger, self.index = hands.posed(source, points)
        self.move = rig.conform(source, self.points)

    def get(self, name, end=None):
        """A garment; end: where its sleeves end, see sleeves.hemmed."""
        from . import sleeves
        item_name, wanted = GARMENTS[name]
        source = self.source
        if item_name not in Wardrobe._raw:
            item = source.item(item_name)
            material = entry(source, "outfits", item_name)["material"]
            folder = source.root + "/characters_cc0/textures/"
            normal = load_picture(folder + material["normal"], linear=False)[..., :3] if "normal" in material else None
            Wardrobe._raw[item_name] = (item, load_picture(folder + material["diffuse"])[..., :3], normal, components(item.tris, len(item.refs)))
        item, picture, normal, (order, label) = Wardrobe._raw[item_name]
        weights = item.bone_weights(source.point_weights)
        whole = Piece("cloth", self.move(item.fit(self.points), weights), item.tris, item.uvs, item.tri_uvs, weights, picture, normal, 0.0, name)
        part = whole if wanted is None else cut(whole, np.isin(label[item.tris[:, 0]], order[list(wanted)]))
        return sleeves.hemmed(part, self.rig, end)

    def shoes(self, name):
        source = self.source
        item = source.item("shoes_" + name)
        weights = item.bone_weights(source.point_weights)
        material = entry(source, "shoes", "shoes_" + name)["material"]
        picture = load_picture(source.root + "/characters_cc0/textures/" + material["diffuse"])[..., :3]
        return Piece("cloth", self.move(item.fit(self.points), weights), item.tris, item.uvs, item.tri_uvs, weights, picture, None, 0.0, "shoes")

    def hands(self, skin, forearms=False):
        """The hands (and lower forearms under rolled sleeves), with the way the fingers close."""
        source = self.source
        tris, uvs = hands.faces(source, forearms)
        used = np.unique(tris)
        number = np.full(len(self.points), -1)
        number[used] = np.arange(len(used))
        weights = source.point_weights[used]
        verts = self.move(self.points[used], weights)
        unit = self.move.unit
        finger, index = self.finger[used] * unit, self.index[used] * unit
        more = np.linalg.norm(index, axis=1) > np.linalg.norm(finger, axis=1)
        delta = np.where(more[:, None], index, finger)
        kind = np.where(np.linalg.norm(delta, axis=1) > 5e-4, np.where(more, INDEX, FINGER), 0)
        piece = Piece("skin", verts, number[tris], source.uvs, uvs, weights, skin_picture(source, skin), None, 0.0, "hands")
        keep = np.where(kind > 0, 0.6, 0.35)
        return Part(piece, SKIN, SKIN, 0.6, 1.25, lambda rgb, *_: (neutral(rgb), np.zeros(len(rgb), np.float32)), (440, 120), keep, (kind.astype(float), delta))


def components(tris, count):
    graph = sparse.coo_matrix((np.ones(len(tris) * 2), (np.r_[tris[:, 0], tris[:, 1]], np.r_[tris[:, 1], tris[:, 2]])), shape=(count, count))
    n, label = csgraph.connected_components(graph, False)
    return np.argsort(-np.bincount(label), kind="stable"), label


def cut(piece, keep, name=None):
    """The triangles of a piece where keep is set."""
    used = np.unique(piece.tris[keep])
    number = np.full(len(piece.verts), -1)
    number[used] = np.arange(len(used))
    out = Piece(piece.kind, piece.verts[used], number[piece.tris[keep]], piece.uvs, piece.tri_uvs[keep], piece.weights[used],
                piece.picture, piece.normal, piece.cutoff, name or piece.name)
    out.fade = piece.fade
    return out


def tucked(shoe, over, rig, room=0.005):
    """Shoes whose upper part stays inside the trousers."""
    tree = BVHTree.FromPolygons(over.verts.tolist(), over.tris.tolist())
    verts = shoe.verts.copy()
    for i, p in enumerate(verts):
        side = "l" if p[0] > 0 else "r"
        ankle, knee = rig.heads[BONE_INDEX["foot_" + side]], rig.heads[BONE_INDEX["calf_" + side]]
        middle = ankle + (knee - ankle) * (p[1] - ankle[1]) / (knee[1] - ankle[1])
        way = (p - middle) * (1, 0, 1)
        far = np.linalg.norm(way)
        if far < 1e-4:
            continue
        hit = tree.ray_cast(Vector(middle), Vector(way / far), 0.2)
        if hit[0] is not None and far > hit[3] - room:
            verts[i] = middle + way / far * max(hit[3] - room, 0.01)
    shoe.verts = verts
    return shoe


# -- colours -----------------------------------------------------------------------------------

def luminance(rgb):
    return rgb @ np.array([0.2126, 0.7152, 0.0722])


def dyed(strength=1.0, middle=None):
    """Only light and shade stay; the person's colour gives the hue."""
    def paint(rgb, point, n, uv, t, b):
        light = luminance(rgb)
        value = light / max(np.median(light) if middle is None else middle, 1e-4)
        value = np.clip(0.5 * value ** strength, 0.0, 1.0)
        return np.repeat(value[:, None], 3, 1).astype(np.float32), np.zeros(len(rgb), np.float32)
    return paint


def kept():
    """The picture's own colours."""
    def paint(rgb, point, n, uv, t, b):
        return rgb.astype(np.float32), np.zeros(len(rgb), np.float32)
    return paint


def washed():
    """Denim: own colours around the usual one, so that blue, black and grey jeans come out of one picture."""
    def paint(rgb, point, n, uv, t, b):
        light = luminance(rgb)
        middle = np.median(light)
        tone = np.clip(0.5 * (light / middle) ** 0.85, 0, 1)
        return np.repeat(tone[:, None], 3, 1).astype(np.float32), np.zeros(len(rgb), np.float32)
    return paint


def height_split(piece, height):
    """Triangles above and below a height, e.g. a shirt and the trousers drawn as one piece."""
    middle = piece.verts[piece.tris][:, :, 1].mean(1)
    return cut(piece, middle > height), cut(piece, middle <= height)
