"""The crowd's shared figures: three tubes-and-rings bodies of falling detail whose points are pulled onto each
head and outfit. All people of one level then are one mesh; where a point lies, which way it faces, what colour
zone it has and which two bones carry it comes from one picture (columns: points, rows: outfits, then heads).

Four numbers per texel, TEXELS texels per point:
  0  place x, y, z; bone a + 32 * bone b
  1  facing x, y, z; weight of bone b
  2  colour zone (+ 16 * second zone); light 0..1; share of the second zone; openness
"""
import numpy as np
import bpy  # noqa: F401  (makes mathutils importable)
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.ndimage import gaussian_filter

from .raster import sample, srgb_to_linear
from .source import BONE_INDEX as B
from .source import BONES, vertex_normals

TEXELS = 3
# Rings around the trunk, a leg, an arm and the head, from bottom to top or from the joint outwards, and points per ring.
LEVELS = [
    dict(trunk=(8, 14), leg=(6, 8), shoe=(3, 6), arm=(6, 7), hand=(2, 5), head=(10, 13)),
    dict(trunk=(4, 8), leg=(4, 5), shoe=(2, 4), arm=(4, 5), hand=(1, 4), head=(5, 8)),
    dict(trunk=(3, 6), leg=(3, 3), shoe=(1, 3), arm=(3, 3), hand=(0, 0), head=(3, 5)),
]
ARMS = [B[n + s] for n in ("upperarm_", "lowerarm_", "hand_") for s in "lr"]
HEADS = [B["head"], B["neck_01"]]


class Cloth:
    """All solid surfaces of one built head or outfit, to shoot at."""

    def __init__(self, model, shoulder):
        verts, tris, start = [], [], 0
        weights, uv, zones = [], [], []
        for zone, zone2, piece, corner in model["pieces"]:
            verts.append(piece.verts)
            tris.append(piece.tris + start)
            weights.append(piece.weights)
            uv.append(corner)
            zones.append(np.tile([zone, zone2, 0], (len(piece.tris), 1)))
            start += len(piece.verts)
        # A point stands for a hand's breadth of cloth or skin, so it takes the middle tone there.
        self.color = _blurred(srgb_to_linear(model["color"].astype(np.float32) / 255.0), 5 if "corner" in model else 14)
        self.packed = _blurred(model["packed"].astype(np.float32) / 255.0, 5 if "corner" in model else 14)
        self.hair = None
        if "hair" in model:
            piece = model["hair"]["piece"]
            light = piece.picture[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
            middle = np.median(light[piece.picture[..., 3] > 0.5])
            self.hair = np.dstack([np.clip(0.5 * light / middle, 0, 1), piece.picture[..., 3]]).astype(np.float32)
            verts.append(piece.verts)
            tris.append(piece.tris + start)
            weights.append(piece.weights)
            uv.append(piece.uvs[piece.tri_uvs])
            zones.append(np.tile([6, 6, 1], (len(piece.tris), 1)))
        self.verts, self.tris, self.weights = np.concatenate(verts), np.concatenate(tris), np.concatenate(weights)
        self.uv, self.zones = np.concatenate(uv), np.concatenate(zones)
        self.normals = vertex_normals(self.verts, self.tris)
        arm = self.weights[self.tris].mean(1)[:, ARMS].sum(1)
        out = np.abs(self.verts[self.tris][:, :, 0].mean(1)) > shoulder + 0.015
        lower = np.isin(self.zones[:, 0], (3, 4))
        # Trunk rays must not stop at the sleeves nor at the trousers, leg rays not at the jacket.
        self.parts = {"arm": arm > 0.25, "trunk": ~((arm > 0.45) & out) & ~lower, "leg": lower, "head": np.ones(len(arm), bool)}
        self.trees = {}

    def tree(self, region):
        if region not in self.trees:
            keep = np.where(self.parts[region])[0]
            self.trees[region] = (BVHTree.FromPolygons(self.verts.tolist(), self.tris[keep].tolist()), keep)
        return self.trees[region]

    def shoot(self, region, start, way, reach):
        """First solid thing from start along way: (place, normal, zone, zone2, light, share, openness, weights) or None."""
        tree, keep = self.tree(region)
        at, left = np.asarray(start, float), reach
        for _ in range(14):
            hit = tree.ray_cast(Vector(at), Vector(way), left)
            if hit[0] is None:
                return None
            place, tri = np.array(hit[0]), keep[hit[2]]
            corners = self.verts[self.tris[tri]]
            bary = _bary(corners, place)
            uv = (self.uv[tri] * bary[:, None]).sum(0)[None]
            zone, zone2, hair = self.zones[tri]
            if hair:
                texel = sample(self.hair, uv)[0]
                if texel[1] < 0.4:
                    at = place + np.asarray(way) * 1e-4
                    left -= hit[3] + 1e-4
                    if left <= 0:
                        return None
                    continue
                light, share, open_ = texel[0], 0.0, 1.0
            else:
                rgb, more = sample(self.color, uv)[0], sample(self.packed, uv)[0]
                light, share, open_ = float(rgb @ (0.2126, 0.7152, 0.0722)), more[3], more[2]
            normal = (self.normals[self.tris[tri]] * bary[:, None]).sum(0)
            if normal @ np.asarray(way) > 0:
                normal = -normal
            return place, normal / max(np.linalg.norm(normal), 1e-9), zone, zone2, light, share, open_, (self.weights[self.tris[tri]] * bary[:, None]).sum(0)
        return None


def _blurred(image, radius):
    return np.stack([gaussian_filter(image[..., c], radius) for c in range(image.shape[2])], -1)


def _bary(corners, p):
    a, b, c = corners
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
    den = max(d00 * d11 - d01 * d01, 1e-18)
    v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    return np.array([1 - v - w, v, w])


def layout(rig, level, hem, collar, crown, body=True):
    """Points to pull in: list of (region, kind, centre, way, side limit) and triangles, for the outfit or the head."""
    plan = LEVELS[level]
    rays, tris = [], []

    def tube(region, rings, count, closed_start=None, closed_end=None, outward=0.0):
        """rings: list of (centre, x axis, y axis). Returns the index of its first point."""
        first = len(rays)
        for r, (centre, ax, ay) in enumerate(rings):
            for k in range(count):
                a = 2 * np.pi * (k + outward) / count
                rays.append((region, np.asarray(centre), ax * np.cos(a) + ay * np.sin(a)))
        for r in range(len(rings) - 1):
            for k in range(count):
                a, b = first + r * count + k, first + r * count + (k + 1) % count
                c, d = a + count, b + count
                tris.extend([(a, b, c), (b, d, c)] if (r + k) % 2 == 0 else [(a, b, d), (a, d, c)])
        for closed, r in ((closed_start, 0), (closed_end, len(rings) - 1)):
            if closed is not None:
                tip = len(rays)
                rays.append((region, np.asarray(closed[0]), np.asarray(closed[1])))
                base = first + r * count
                for k in range(count):
                    a, b = base + k, base + (k + 1) % count
                    tris.append((b, a, tip) if closed is closed_start else (a, b, tip))
        return first

    x, y, z = np.eye(3)
    joint = lambda n: rig.heads[B[n]]
    if body:
        rings, count = plan["trunk"]
        ys = np.linspace(hem + 0.012, collar, rings)
        if rings > 4:
            # More rings where the shoulders round off.
            ys = np.concatenate([np.linspace(hem + 0.012, 1.30, rings - 3), [1.375, 1.43, collar]])
        elif rings == 4:
            ys = np.array([hem + 0.012, 1.12, 1.36, collar])
        else:
            ys = np.array([hem + 0.012, 1.34, collar - 0.02])
        middle = lambda h: np.array([0, h, np.interp(h, [0.5, 0.9, 1.14, 1.468], [0.02, 0.016, rig.heads[B["spine_03"], 2], joint("neck_01")[2]])])
        # A column of points exactly in front, where jackets open.
        tube("trunk", [(middle(h), z, x) for h in ys], count)
        for side, sign in (("l", 1.0), ("r", -1.0)):
            hip, knee, ankle, ball = joint("thigh_" + side), joint("calf_" + side), joint("foot_" + side), joint("ball_" + side)
            rings, count = plan["leg"]
            top = hem + 0.045
            heights = np.linspace(top, 0.10, rings)
            if rings >= 4:
                heights = np.unique(np.concatenate([np.linspace(top, 0.52, rings - 2), [0.44, 0.10]]))[::-1][:rings]
            at = lambda h: np.array([np.interp(h, [ankle[1], knee[1], hip[1]], [ankle[0], knee[0], hip[0]]), h,
                                     np.interp(h, [ankle[1], knee[1], hip[1]], [ankle[2], knee[2], hip[2]])])
            tube("leg_" + side, [(at(h), x, z) for h in heights], count, None, None)
            rings, count = plan["shoe"]
            toe = ball + (ball - ankle) * (1, 0, 1) / np.linalg.norm((ball - ankle)[[0, 2]]) * 0.06
            way = (toe - ankle) * (1, 0, 1)
            way /= np.linalg.norm(way)
            across = np.cross(y, way)
            if rings == 1:
                centre = ankle * (1, 0, 1) + (0, 0.045, 0) + way * 0.04
                tube("shoe_" + side, [(centre, across, y)], count, None, (centre, way))
            else:
                spots = np.linspace(-0.03, 0.13, rings)
                centres = [ankle * (1, 0, 1) + (0, 0.05 - 0.012 * i, 0) + way * s for i, s in enumerate(spots)]
                tube("shoe_" + side, [(c, across, y) for c in centres], count, (centres[0], -way), (centres[-1], way))
            shoulder, elbow, wrist = joint("upperarm_" + side), joint("lowerarm_" + side), joint("hand_" + side)
            rings, count = plan["arm"]
            spots = np.concatenate([[-0.06], np.linspace(0.09, 1.0, rings - 1)]) if rings > 3 else np.array([-0.06, 0.5, 1.0])
            row = []
            la, lb = np.linalg.norm(elbow - shoulder), np.linalg.norm(wrist - elbow)
            for s in spots:
                d = s * (la + lb) - 0.012
                on_upper = d <= la
                centre = shoulder + (elbow - shoulder) * d / la if on_upper else elbow + (wrist - elbow) * (d - la) / lb
                blend = np.clip((d - la) / 0.1 + 0.5, 0, 1)
                along = (elbow - shoulder) / la * (1 - blend) + (wrist - elbow) / lb * blend
                along /= np.linalg.norm(along)
                ax = np.cross(along, z)
                ax /= np.linalg.norm(ax)
                row.append((centre, ax, np.cross(along, ax)))
            hands_rings, hand_count = plan["hand"]
            fingers = rig.tails[B["hand_" + side]] - wrist
            size = np.linalg.norm(fingers)
            fingers = fingers / size
            if hands_rings == 0:
                tube("arm_" + side, row, count, None, (wrist + fingers * 0.04, fingers))
            else:
                tube("arm_" + side, row, count, (shoulder, (shoulder - elbow) / la), None)
                ax = np.cross(fingers, z)
                ax /= np.linalg.norm(ax)
                ay = np.cross(fingers, ax)
                spots = [0.055] if hands_rings == 1 else [0.02, 0.075]
                tube("hand_" + side, [(wrist + fingers * s, ax, ay) for s in spots], hand_count, None, (wrist + fingers * 0.09, fingers))
    else:
        rings, count = plan["head"]
        neck, top = joint("neck_01"), crown
        low = neck[1] - 0.025
        if rings >= 8:
            ys = np.concatenate([[low, 1.505], np.linspace(1.545, top - 0.018, rings - 2)])
        elif rings >= 5:
            ys = np.array([low, 1.535, 1.60, 1.665, top - 0.02])
        else:
            ys = np.array([low, 1.60, top - 0.03])
        middle = lambda h: np.array([0, h, np.interp(h, [neck[1], 1.53, 1.60, top], [neck[2] + 0.005, joint("head")[2] + 0.02, joint("head")[2] + 0.035, joint("head")[2] + 0.025])])
        tube("head", [(middle(h), z, x) for h in ys], count, None, (middle(top - 0.03), y))
    return rays, np.array(tris)


# How far out rays start for each part, so that they meet the outermost cloth but not the neighbour.
REACH = {"trunk": 0.42, "leg": 0.24, "shoe": 0.17, "arm": 0.13, "hand": 0.13, "head": 0.2}


def pull(rig, cloth, rays):
    """Rows of (len(rays), TEXELS, 4)."""
    out = np.zeros((len(rays), TEXELS, 4), np.float32)
    found = np.zeros(len(rays), bool)
    for i, (region, centre, way) in enumerate(rays):
        kind = region.split("_")[0]
        reach = REACH[kind]
        side = 0.0 if "_" not in region else (1.0 if region.endswith("_l") else -1.0)
        if kind in ("leg", "shoe") and side * way[0] < 0:
            # Never start on the other leg's side.
            reach = min(reach, (side * centre[0] - 0.002) / max(-side * way[0], 1e-6))
        group = {"hand": "arm", "shoe": "leg"}.get(kind, kind)
        hit = cloth.shoot(group, centre + way * reach, -way, reach + 0.03)
        if hit is None:
            place, normal = centre + way * min(reach, 0.05), way
            zone, zone2, light, share, open_, weights = 0, 0, 0.2, 0.0, 0.5, None
            if kind == "leg":
                # Between the halves of a skirt: the middle.
                place = centre + way * min(reach, 0.09)
        else:
            place, normal, zone, zone2, light, share, open_, weights = hit
            found[i] = True
        if weights is None:
            weights = np.zeros(len(BONES))
            weights[{"trunk": B["spine_02"], "head": B["head"]}.get(kind, 0)] = 1.0
            if kind in ("leg", "shoe", "arm", "hand"):
                s = region[-1]
                weights[:] = 0
                weights[B[{"leg": "thigh_", "shoe": "foot_", "arm": "lowerarm_", "hand": "hand_"}[kind] + s]] = 1.0
        a, b = np.argsort(-weights)[:2]
        wb = weights[b] / max(weights[a] + weights[b], 1e-9)
        out[i, 0] = (*place, a + 32 * b)
        out[i, 1] = (*normal, wb)
        out[i, 2] = (zone + 16 * zone2, light, share, open_)
    # Points that met nothing take their colour from the nearest neighbour that did.
    for i in np.where(~found)[0]:
        near = [j for j in np.where(found)[0] if rays[j][0] == rays[i][0]]
        if near:
            j = min(near, key=lambda q: ((out[q, 0, :3] - out[i, 0, :3]) ** 2).sum())
            out[i, 2] = out[j, 2]
            out[i, 0, 3], out[i, 1, 3] = out[j, 0, 3], out[j, 1, 3]
    return out, found


def _draw_eyes(points, model, level):
    """Two darker spots are all that is left of the eyes from far away."""
    skin, eye = 5, 0
    zones = points[:, 2, 0].astype(int) % 16
    points[zones == eye, 2] = (skin + 16 * skin, 0.42, 0.0, 1.0)
    if level > 0:
        return
    for _, _, piece, _ in model["pieces"][1:3]:
        middle = piece.verts.mean(0)
        near = np.linalg.norm(points[:, 0, :3] - middle - (0.0, 0.004, 0.0), axis=1).argmin()
        if int(points[near, 2, 0]) % 16 == skin:
            points[near, 2, 1] = 0.24


def heights(model, body):
    """Hem and collar of an outfit, or the crown of a head."""
    if not body:
        top = max(p[2].verts[:, 1].max() for p in model["pieces"])
        if "hair" in model:
            top = max(top, model["hair"]["piece"].verts[:, 1].max())
        return top
    tops = [p[2] for p in model["pieces"] if p[0] == 1]
    verts = np.concatenate([p.verts[p.weights[:, ARMS].sum(1) < 0.4] for p in tops])
    return float(np.percentile(verts[:, 1], 0.4)), float(min(verts[:, 1].max(), 1.50))


def build(rig, models, body):
    """Points of all levels for a list of built models. Returns (rows (n, points, TEXELS, 4), [tris per level], [first point per level])."""
    rows, shapes, starts = [], [], []
    for m, model in enumerate(models):
        cloth = Cloth(model, rig.heads[B["upperarm_l"], 0])
        parts = []
        for level in range(len(LEVELS)):
            if body:
                hem, collar = heights(model, True)
                rays, tris = layout(rig, level, hem, collar, 0.0, True)
            else:
                rays, tris = layout(rig, level, 0.0, 0.0, heights(model, False), False)
            points, found = pull(rig, cloth, rays)
            if not body:
                _draw_eyes(points, model, level)
            parts.append(points)
            if m == 0:
                shapes.append(tris)
                starts.append(sum(len(p) for p in parts[:-1]))
        rows.append(np.concatenate(parts))
    return np.stack(rows), shapes, starts
