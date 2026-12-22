"""Source data for the people of the valley: face shapes, garments, skeleton.

THE RULE OF THIS PIPELINE: a figure exists only dressed. `Source` reads the base
mesh and, in the same step, throws away every face that is not head, neck or hand
(plus the lower forearm, which only shows under rolled-up work sleeves). What is
left of the rest are bare points: garments are fitted to them and joints are
measured from them. They are never given faces, saved or drawn.

Space until export: decimetres, +Y up, the person faces +Z, left hand at +X.
"""
import gzip
import json
import os

import numpy as np

from .packs import read_pack

ROOT = os.environ.get("PEOPLE_SOURCE", "/tmp/claude-0/s/567714917402/scratchpad/assets")
# Region numbers of the base mesh.
HEAD, NECK, FOREARM, HAND = 0, 1, 5, 6
# Never read: see the rules for human figures.
FORBIDDEN_TARGETS = ("breast", "buttocks", "genital", "child", "baby", "torso-", "hip/", "pelvis/")
FORBIDDEN_ITEMS = ("body_", "strapless", "halter", "bodice", "cut_out", "flapper", "kimono", "tunic", "sportsuit")

# Our skeleton: the MakeHuman game rig without fingers. (name, parent, joint at its head, joint at its tail)
BONES = [
    ("pelvis", None, "joint-pelvis", "joint-spine-4"),
    ("spine_01", "pelvis", "joint-spine-4", "joint-spine-3"),
    ("spine_02", "spine_01", "joint-spine-3", "joint-spine-2"),
    ("spine_03", "spine_02", "joint-spine-2", "joint-spine-1"),
    ("neck_01", "spine_03", "joint-neck", "joint-head"),
    ("head", "neck_01", "joint-head", "joint-head-2"),
    ("clavicle_l", "spine_03", "joint-l-clavicle", "joint-l-shoulder"),
    ("upperarm_l", "clavicle_l", "joint-l-shoulder", "joint-l-elbow"),
    ("lowerarm_l", "upperarm_l", "joint-l-elbow", "joint-l-hand"),
    ("hand_l", "lowerarm_l", "joint-l-hand", "joint-l-hand-3"),
    ("clavicle_r", "spine_03", "joint-r-clavicle", "joint-r-shoulder"),
    ("upperarm_r", "clavicle_r", "joint-r-shoulder", "joint-r-elbow"),
    ("lowerarm_r", "upperarm_r", "joint-r-elbow", "joint-r-hand"),
    ("hand_r", "lowerarm_r", "joint-r-hand", "joint-r-hand-3"),
    ("thigh_l", "pelvis", "joint-l-upper-leg", "joint-l-knee"),
    ("calf_l", "thigh_l", "joint-l-knee", "joint-l-ankle"),
    ("foot_l", "calf_l", "joint-l-ankle", "joint-l-foot-1"),
    ("ball_l", "foot_l", "joint-l-foot-1", "joint-l-toe-2-4"),
    ("thigh_r", "pelvis", "joint-r-upper-leg", "joint-r-knee"),
    ("calf_r", "thigh_r", "joint-r-knee", "joint-r-ankle"),
    ("foot_r", "calf_r", "joint-r-ankle", "joint-r-foot-1"),
    ("ball_r", "foot_r", "joint-r-foot-1", "joint-r-toe-2-4"),
]
BONE_INDEX = {b[0]: i for i, b in enumerate(BONES)}
PARENTS = np.array([BONE_INDEX[b[1]] if b[1] else -1 for b in BONES])


class Source:
    """Lazily loaded source data."""

    def __init__(self, root=ROOT):
        self.root = root
        meta, arrays = read_pack(root + "/characters_cc0/base.pack")
        # Attachment points only, see above.
        self._points = arrays["positions"].reshape(-1, 3).astype(np.float64)
        self.uvs = arrays["uvs"].reshape(-1, 2).astype(np.float64)
        self.regions = arrays["regions"].copy()
        faces = arrays["faceVerts"].reshape(-1, 4).astype(np.int64)
        face_uvs = arrays["faceUVs"].reshape(-1, 4).astype(np.int64)
        shown = self._shown_faces(faces)
        self.skin_faces, self.skin_face_uvs, self.skin_part = faces[shown > 0], face_uvs[shown > 0], shown[shown > 0]
        del faces, face_uvs
        tmeta, tarrays = read_pack(root + "/characters_cc0/targets.pack")
        self._targets, self._tdata = tmeta["targets"], tarrays
        self._cache = {}
        with open(root + "/characters_cc0/catalog.json") as handle:
            self.catalog = json.load(handle)
        groups = json.load(open(root + "/mpfb2_cc0/mesh_metadata/basemesh_vertex_groups.json"))
        self.joint_cubes = {k: np.concatenate([np.arange(a, b + 1) for a, b in v]) for k, v in groups.items() if k.startswith("joint-")}
        self.point_weights = self._load_weights()

    def _shown_faces(self, faces):
        """1 head and neck, 2 hand, 3 lower forearm, 0 dropped."""
        region = self.regions[faces]
        head = np.all((region == HEAD) | (region == NECK), axis=1)
        hand = np.all(region == HAND, axis=1)
        x = np.abs(self._points[faces, 0]).mean(1)
        low_arm = np.all((region == HAND) | (region == FOREARM), axis=1) & ~hand
        wrist = np.abs(self._points[self.regions == HAND, 0]).min()
        low_arm &= x > wrist - 1.15
        return np.where(head, 1, np.where(hand, 2, np.where(low_arm, 3, 0)))

    def _load_weights(self):
        """Weights of every attachment point on our 22 bones; fingers belong to the hand."""
        rig = json.load(open(self.root + "/mpfb2_cc0/rigs/standard/weights.game_engine.json"))["weights"]
        table = np.zeros((len(self._points), len(BONES)))
        for name, pairs in rig.items():
            if name in BONE_INDEX:
                target = BONE_INDEX[name]
            elif name.split("_")[0] in ("index", "middle", "ring", "pinky", "thumb"):
                target = BONE_INDEX["hand_" + name[-1]]
            else:
                continue
            if pairs:
                pairs = np.array(pairs, dtype=np.float64)
                np.add.at(table, (pairs[:, 0].astype(np.int64), target), pairs[:, 1])
        total = table.sum(1, keepdims=True)
        return table / np.maximum(total, 1e-9)

    # -- shapes ------------------------------------------------------------
    def has_target(self, name):
        self._allowed(name)
        return name in self._targets or os.path.exists(self._text_path(name))

    def target_names(self, prefix=""):
        return sorted(k for k in self._targets if k.startswith(prefix) and not any(w in k for w in FORBIDDEN_TARGETS))

    @staticmethod
    def _allowed(name):
        if any(word in name for word in FORBIDDEN_TARGETS):
            raise PermissionError("target %s is not used here" % name)

    def _text_path(self, name):
        return self.root + "/mpfb2_cc0/targets/" + name + ".target.gz"

    def target(self, name):
        """(indices, deltas) of one shape target."""
        self._allowed(name)
        if name in self._cache:
            return self._cache[name]
        if name in self._targets:
            start, count, scale = self._targets[name]
            part = slice(start, start + count)
            idx = np.cumsum(self._tdata["idx"][part].astype(np.int64))
            axes = []
            for axis in "xyz":
                raw = self._tdata[axis + "lo"][part].astype(np.uint16) | (self._tdata[axis + "hi"][part].astype(np.uint16) << 8)
                axes.append(np.cumsum(raw.astype(np.int16).astype(np.int64)) * scale)
            result = (idx, np.stack(axes, 1))
        else:
            ids, deltas = [], []
            with gzip.open(self._text_path(name), "rt") as handle:
                for line in handle:
                    parts = line.split()
                    if len(parts) == 4 and not line.startswith("#"):
                        ids.append(int(parts[0]))
                        deltas.append([float(x) for x in parts[1:]])
            result = (np.array(ids, dtype=np.int64), np.array(deltas, dtype=np.float64).reshape(-1, 3))
        self._cache[name] = result
        return result

    def shaped_points(self, macro, details):
        """Attachment points for an adult of the given shape."""
        points = self._points.copy()
        for name, weight in macro_targets(macro) + self._detail_targets(details):
            idx, delta = self.target(name)
            points[idx] += delta * weight
        return points

    def _detail_targets(self, details):
        """Expand {"nose/nose-hump": 0.4} into targets. Two-way sliders take -1..1;
        names without an l-/r- prefix are mirrored."""
        pairs = (("decr", "incr"), ("down", "up"), ("in", "out"), ("backward", "forward"), ("concave", "convex"),
                 ("compress", "uncompress"), ("pointed", "triangle"), ("square", "round"))
        out = []
        for name, value in (details or {}).items():
            if abs(value) < 1e-5:
                continue
            folder, leaf = name.split("/", 1)
            found = False
            for stem in ([leaf], ["l-" + leaf, "r-" + leaf]):
                for part in stem:
                    full = "%s/%s" % (folder, part)
                    if self.has_target(full):
                        out.append((full, value))
                        found = True
                        continue
                    for low, high in pairs:
                        if self.has_target("%s-%s" % (full, low)) and self.has_target("%s-%s" % (full, high)):
                            out.append(("%s-%s" % (full, high if value > 0 else low), abs(value)))
                            found = True
                            break
                if found:
                    break
            if not found:
                raise KeyError("unknown shape detail %s" % name)
        return out

    # -- things to wear ----------------------------------------------------
    def item(self, name):
        """A garment, hairstyle, shoe, hat or eye mesh that attaches to the points."""
        if any(word in name for word in FORBIDDEN_ITEMS):
            raise PermissionError("%s is not used here" % name)
        meta, arrays = read_pack(self.root + "/characters_cc0/proxies/%s.pack" % name)
        return Item(name, meta, arrays)


class Item:
    def __init__(self, name, meta, arrays):
        self.name, self.meta = name, meta
        self.refs = arrays["refs"].reshape(-1, 3).astype(np.int64)
        self.weights = arrays["weights"].reshape(-1, 3).astype(np.float64)
        self.offsets = arrays["offsets"].reshape(-1, 3).astype(np.float64)
        self.uvs = arrays["uvs"].reshape(-1, 2).astype(np.float64)
        sizes = arrays["faceSizes"].astype(np.int64)
        self.tris, self.tri_uvs = _triangulate(sizes, arrays["faceVerts"].astype(np.int64), arrays["faceUVs"].astype(np.int64))

    def fit(self, points):
        scale = np.ones(3)
        for axis, entry in enumerate(self.meta.get("scale") or []):
            if entry:
                a, b, den = entry
                scale[axis] = abs(points[int(a), axis] - points[int(b), axis]) / den
        return (points[self.refs] * self.weights[..., None]).sum(1) + self.offsets * scale

    def bone_weights(self, table):
        out = (table[self.refs] * np.maximum(self.weights, 0.0)[..., None]).sum(1)
        return out / np.maximum(out.sum(1, keepdims=True), 1e-9)


def _triangulate(sizes, verts, uvs):
    stride = len(verts) // max(len(sizes), 1)
    if stride == 4 and len(verts) == 4 * len(sizes):
        v, t, quads = verts.reshape(-1, 4), uvs.reshape(-1, 4), sizes == 4
        return (np.concatenate([v[:, [0, 1, 2]], v[quads][:, [0, 2, 3]]]),
                np.concatenate([t[:, [0, 1, 2]], t[quads][:, [0, 2, 3]]]))
    tris, tuvs, offset = [], [], 0
    for n in sizes:
        for k in range(1, n - 1):
            tris.append((verts[offset], verts[offset + k], verts[offset + k + 1]))
            tuvs.append((uvs[offset], uvs[offset + k], uvs[offset + k + 1]))
        offset += n
    return np.array(tris), np.array(tuvs)


def quads_to_tris(faces):
    """Quads (a triangle repeats its last vertex) to triangles, and which quad each came from."""
    real = faces[:, 3] != faces[:, 2]
    keep = np.concatenate([np.arange(len(faces)), np.where(real)[0]])
    return np.concatenate([faces[:, [0, 1, 2]], faces[real][:, [0, 2, 3]]]), keep


def _split(value):
    """Low, middle and high share of a 0..1 slider."""
    high, low = max(0.0, value * 2.0 - 1.0), max(0.0, 1.0 - value * 2.0)
    return low, 1.0 - high - low, high


def macro_targets(p):
    """(target, weight) for the adult build in dict `p`: sex 0 woman .. 1 man, age 25..90,
    muscle, weight, height 0..1, race {caucasian, asian, african: share}."""
    age = p.get("age", 35.0)
    if age < 20.0:
        raise ValueError("adults only")
    old = float(np.clip((age - 25.0) / 65.0, 0.0, 1.0))
    ages = {"young": 1.0 - old, "old": old}
    sexes = {"female": 1.0 - p["sex"], "male": p["sex"]}
    muscles = dict(zip(("minmuscle", "averagemuscle", "maxmuscle"), _split(p.get("muscle", 0.5))))
    weights = dict(zip(("minweight", "averageweight", "maxweight"), _split(p.get("weight", 0.5))))
    low, _, high = _split(p.get("height", 0.5))
    heights = {"minheight": low, "maxheight": high}
    total = sum(p["race"].values())
    out = []
    for sex, ws in sexes.items():
        for old_name, wa in ages.items():
            for race, wr in p["race"].items():
                out.append(("macrodetails/%s-%s-%s" % (race, sex, old_name), ws * wa * wr / total))
            for mus, wm in muscles.items():
                for wei, ww in weights.items():
                    w = ws * wa * wm * ww
                    if w <= 1e-6:
                        continue
                    out.append(("macrodetails/universal-%s-%s-%s-%s" % (sex, old_name, mus, wei), w))
                    for hei, wh in heights.items():
                        out.append(("macrodetails/height/%s-%s-%s-%s-%s" % (sex, old_name, mus, wei, hei), w * wh))
    return [(n, w) for n, w in out if w > 1e-6]


def vertex_normals(positions, tris):
    n = np.zeros_like(positions)
    a, b, c = positions[tris[:, 0]], positions[tris[:, 1]], positions[tris[:, 2]]
    f = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(n, tris[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
