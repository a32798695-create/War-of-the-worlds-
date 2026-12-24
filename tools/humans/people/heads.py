"""Heads: face, neck, eyes, brows, beard, hair or hat, ready for packing."""
import zlib

import numpy as np
from scipy.spatial import cKDTree
import bpy  # noqa: F401  (makes mathutils importable)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from .atlas import Part, islands
from .figure import Piece, entry
from .raster import load_picture, sample
from .skin import load_skin
from .rig import rotation_between
from .source import quads_to_tris, vertex_normals

# Colour zones, see paint.gdshaderinc.
SKIN, HAIR, HAT, PLAIN = 5, 6, 7, 0
# What a vertex of the head does when the face moves.
LID, MOUTH, BROW = 1, 2, 3
_skins = {}


def neutral(rgb, middle=None):
    """Colour relative to its usual value; 0.5 is the usual value."""
    middle = np.median(rgb.reshape(-1, 3), axis=0) if middle is None else middle
    return np.clip(rgb / np.maximum(middle, 1e-4) * 0.5, 0.0, 1.0)


def grey(rgb, middle=None):
    light = rgb @ np.array([0.2126, 0.7152, 0.0722], rgb.dtype)
    middle = np.median(light) if middle is None else middle
    return np.repeat(np.clip(light / max(middle, 1e-4) * 0.5, 0.0, 1.0)[..., None], 3, -1)


def skin_picture(source, name):
    if name not in _skins:
        _skins[name] = load_skin(source, name)
    return _skins[name]


def face_faces(source):
    """Triangles of head and neck without eye sockets; the mouth stays, it shows when people talk."""
    uv = source.uvs[source.skin_face_uvs].mean(1)
    head = source.skin_part == 1
    socket = (uv[:, 0] < 0.16) & (uv[:, 1] > 0.54) & (uv[:, 1] < 0.64)
    mouth = (uv[:, 1] < 0.14) & (uv[:, 0] > 0.7)
    keep = head & ~socket
    tris, origin = quads_to_tris(source.skin_faces[keep])
    uvs, _ = quads_to_tris(source.skin_face_uvs[keep])
    return tris, uvs, mouth[keep][origin]


class Hair:
    """A hairstyle fitted to a head: cards for close by, and where the scalp is covered."""

    def __init__(self, source, move, points, name):
        item = source.item(name)
        material = entry(source, "hair", name)["material"]
        weights = item.bone_weights(source.point_weights)
        picture = load_picture("%s/characters_cc0/textures/%s" % (source.root, material["diffuse"]))
        self.piece = Piece("hair", move(item.fit(points), weights), item.tris, item.uvs, item.tri_uvs, weights, picture, None, 0.45, name)
        self.solid = material.get("alpha") == "opaque"
        verts, tris = self.piece.verts, self.piece.tris
        self.tree = BVHTree.FromPolygons(verts.tolist(), tris.tolist())

    def covers(self, places, normals, reach=0.035):
        """Share of hair over places of the scalp."""
        out = np.zeros(len(places))
        alpha = self.piece.picture[..., 3:]
        for i, (p, n) in enumerate(zip(places, normals)):
            start = Vector(p - n * 0.006)
            left = reach
            for _ in range(5):
                hit = self.tree.ray_cast(start, Vector(n), left)
                if hit[0] is None:
                    break
                a = self._alpha(alpha, hit[2], np.array(hit[0]))
                if a > 0.4:
                    out[i] = 1.0
                    break
                left -= hit[3] + 1e-4
                if left <= 0:
                    break
                start = hit[0] + Vector(n) * 1e-4
        return out

    def _alpha(self, alpha, tri, at):
        piece = self.piece
        a, b, c = piece.verts[piece.tris[tri]]
        v0, v1, v2 = b - a, c - a, at - a
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
        den = max(d00 * d11 - d01 * d01, 1e-18)
        v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        uv = piece.uvs[piece.tri_uvs[tri]]
        return sample(alpha, (uv[0] * (1 - v - w) + uv[1] * v + uv[2] * w)[None])[0, 0]


def build(source, rig, spec):
    """Parts of one head. spec: macro, details, skin, eyes, brow, hair, beard, smile, ..."""
    from . import undershirt  # not at the top: it needs the garments, and those need the skin from here
    macro, details = spec["macro"], dict(spec.get("details", {}))
    points = source.shaped_points(macro, details)
    race = max(macro["race"], key=macro["race"].get)
    unit = "expression/units/%s/" % race
    for name, share in spec.get("expression", {}).items():
        idx, delta = source.target(unit + name)
        points[idx] += delta * share
    move = rig.conform(source, points)
    table = source.point_weights
    tris, uvs, mouth = face_faces(source)
    used = np.unique(tris)
    number = np.full(len(points), -1)
    number[used] = np.arange(len(used))
    verts, weights = undershirt.inside(move(points[used], table[used]), spec["sit"]), table[used]
    # Moving parts of the face, as deltas in metres.
    moves = {LID: ("eye-left-closure", "eye-right-closure"), MOUTH: ("mouth-open",), BROW: ("eyebrows-left-inner-up", "eyebrows-right-inner-up", "eyebrows-left-up", "eyebrows-right-up")}
    best, kind, delta = np.zeros(len(used)), np.zeros(len(used)), np.zeros((len(used), 3))
    lips = None
    for k, names in moves.items():
        full = np.zeros_like(points)
        for name in names:
            idx, d = source.target(unit + name)
            full[idx] += d * (0.5 if k == BROW else 1.0)
        full = full[used] * move.unit
        if k == MOUTH:
            lips = lip_line(verts, full)
        size = np.linalg.norm(full, axis=1)
        wins = size > np.maximum(best, 2e-4)
        best[wins], kind[wins], delta[wins] = size[wins], k, full[wins]
    face = Piece("skin", verts, number[tris], source.uvs, uvs, weights, skin_picture(source, spec["skin"]), None, 0.0, "face")
    hair = Hair(source, move, points, spec["hair"]) if spec.get("hair") else None
    centres = [rig.extra["l-eye"], rig.extra["r-eye"]]
    if hair is not None:
        face.verts = ears_in(face.verts, hair, centres[0][1])
    eyes, centres = eye_pieces(source, move, points, spec.get("eyes", "brown"), lid_rims(face, centres))
    look = Look(source, face, points, move, hair, spec, eyes, used, lips, mouth)
    keep = face_keep(face, eyes, centres, look, kind)
    parts = [Part(face, SKIN, HAIR, 0.55, 1.9, look.paint, (1180, 640), keep, (kind, delta))]
    for eye in eyes:
        parts.append(Part(eye, PLAIN, PLAIN, 0.12, 3.0, None, (48, 16)))
    return parts, hair, dict(points=points, move=move, look=look)


def ears_in(verts, hair, eye_y):
    """Ears that long hair covers lie flat against the head. Standing out, they come through the hair as soon as that has
    fewer triangles."""
    side, up = np.abs(verts[:, 0]), verts[:, 1] - eye_y
    level = (up > -0.065) & (up < 0.03)
    wide = np.percentile(side[level], 99.5)
    ear = np.where(level & (side > wide - 0.017))[0]
    some = ear[::max(len(ear) // 60, 1)]
    if hair.covers(verts[some], np.sign(verts[some, :1]) * np.array([[1.0, 0.0, 0.0]]), 0.05).mean() < 0.7:
        return verts
    flat = verts.copy()
    near = np.clip((0.03 - up) / 0.012, 0, 1) * np.clip((up + 0.065) / 0.012, 0, 1)
    flat[:, 0] -= np.sign(verts[:, 0]) * np.maximum(side - (wide - 0.019), 0) * 0.8 * near
    return flat


def lip_line(verts, opening):
    """Middle of the closed mouth, and which points of the two lips touch each other: neighbours of which only
    one goes down when the mouth opens. (The mouth joint of the source lies far behind and above the lips.)"""
    down = -opening[:, 1]
    lower = np.where((np.abs(verts[:, 0]) < 0.003) & (down > 0.6 * down.max()))[0]
    middle = verts[lower[verts[lower, 1].argmax()]]
    near = np.where(np.linalg.norm(verts - middle, axis=1) < 0.036)[0]
    pairs = near[cKDTree(verts[near]).query_pairs(0.0022, output_type="ndarray")]
    touching = np.zeros(len(verts), bool)
    touching[pairs[np.abs(down[pairs[:, 0]] - down[pairs[:, 1]]) > 0.35 * down.max()]] = True
    # Here and there both lips move alike; the line runs on through those points.
    line = verts[touching][np.argsort(verts[touching, 0])]
    beside = [verts[near, i] - np.interp(verts[near, 0], line[:, 0], line[:, i]) for i in (1, 2)]
    touching[near[(np.hypot(*beside) < 0.0013) & (np.abs(verts[near, 0]) < line[-1, 0])]] = True
    return middle, touching & (verts[:, 2] > middle[2] - 0.004 - 0.45 * np.abs(verts[:, 0]))


def face_keep(face, eyes, centres, look, kind):
    """Where the decimator should spend triangles: eyes, nose, mouth, ears; not the back of the head."""
    keep = np.full(len(face.verts), 0.25)
    for c in centres:
        d = np.linalg.norm(face.verts - c, axis=1)
        keep = np.maximum(keep, np.clip(1.5 - d / 0.022, 0, 1))
    keep = np.maximum(keep, np.where(kind == MOUTH, 0.75, 0))
    # The line between the lips tears if points of both are joined.
    keep = np.where(look.touching, 1.0, keep)
    d = np.linalg.norm(face.verts - look.nose, axis=1)
    keep = np.maximum(keep, 0.85 * np.clip(1.6 - d / 0.022, 0, 1))
    front = face.verts[:, 2] > look.middle[2] + 0.03
    keep = np.where(front, np.maximum(keep, 0.45), keep)
    ears = (np.abs(face.verts[:, 0]) > 0.066) & (face.verts[:, 1] > look.mouth[1]) & (face.verts[:, 1] < look.brow_y + 0.02)
    keep = np.where(ears, np.maximum(keep, 0.55), keep)
    return keep


def lid_rims(face, centres):
    """Places round the opening of each eye, where the lids end."""
    edges = np.sort(np.concatenate([face.tris[:, [0, 1]], face.tris[:, [1, 2]], face.tris[:, [2, 0]]]), axis=1)
    edges, count = np.unique(edges, axis=0, return_counts=True)
    rim = face.verts[np.unique(edges[count == 1])]
    return [rim[np.linalg.norm(rim - c, axis=1) < 0.03] for c in centres]


def eye_pieces(source, move, points, colour, rims):
    """Two smooth caps with the iris in the middle of the uv square, so that a shift of the uv is a glance. The outermost
    ring leaves the ball and ends behind the lids: at the corners an eye is wider than its ball."""
    item = source.item("eyes_high-poly")
    weights = item.bone_weights(source.point_weights)
    verts = move(item.fit(points), weights)
    picture = load_picture("%s/characters_cc0/textures/eyes_%s.png" % (source.root, colour))
    # The clear outer shell of the source eye is left away.
    solid = sample(picture, item.uvs[item.tri_uvs].mean(1))[:, 3] > 0.5
    faces, face_uvs = item.tris[solid], item.tri_uvs[solid]
    tree = BVHTree.FromPolygons(verts.tolist(), faces.tolist())
    out, centres = [], []
    head = weights[0]
    rings, segments, size, wide = 5, 12, 160, np.radians(80.0)
    ring = lambda r, s: 1 + (r - 1) * segments + s % segments
    polar, tris = [np.zeros(2)], []
    for r in range(1, rings + 1):
        for s in range(segments):
            a = 2 * np.pi * (s + 0.5 * (r % 2)) / segments
            polar.append(np.array([np.cos(a), np.sin(a)]) * r / rings)
    for s in range(segments):
        tris.append((0, ring(1, s), ring(1, s + 1)))
        for r in range(1, rings):
            a, b, c, d = ring(r, s), ring(r, s + 1), ring(r + 1, s), ring(r + 1, s + 1)
            tris += [(a, c, d), (a, d, b)] if r % 2 == 0 else [(a, c, b), (b, c, d)]
    polar, tris = np.array(polar), np.array(tris)
    yy, xx = np.mgrid[0:size, 0:size]
    disc = np.stack([(xx + 0.5) / size * 2 - 1, 1 - (yy + 0.5) / size * 2], -1).reshape(-1, 2)
    for sign in (1.0, -1.0):
        mine = verts[np.unique(faces[verts[faces[:, 0], 0] * sign > 0])]
        centre = 0.5 * (mine.min(0) + mine.max(0))
        radius = 0.5 * (mine.max(0) - mine.min(0)).max()
        ahead = mine[mine[:, 2].argmax()] - centre
        turn = rotation_between(np.array([0, 0, 1.0]), ahead)

        def look(places):
            far = np.linalg.norm(places, axis=1)
            angle, unit = wide * np.minimum(far, 1.0), places / np.maximum(far, 1e-9)[:, None]
            ways = np.stack([np.sin(angle) * unit[:, 0], np.sin(angle) * unit[:, 1], np.cos(angle)], 1) @ turn.T
            return [tree.ray_cast(Vector(centre + way * radius * 1.6), Vector(-way), radius * 1.6) for way in ways], ways

        hits, ways = look(polar)
        cap = np.array([np.array(h[0]) if h[0] is not None else centre + w * radius for h, w in zip(hits, ways)])
        rim = min(rims, key=lambda r: np.linalg.norm(r.mean(0) - centre))
        around = np.arctan2(rim[:, 1] - centre[1], rim[:, 0] - centre[0])
        for i in range(len(cap) - segments, len(cap)):
            a = np.arctan2(cap[i, 1] - centre[1], cap[i, 0] - centre[0])
            off = np.abs((around - a + np.pi) % (2 * np.pi) - np.pi)
            close = np.exp(-(off / 0.2) ** 2) + 1e-9
            edge = (rim * close[:, None]).sum(0) / close.sum()
            cap[i] = edge + np.array([np.cos(a) * 0.0034, np.sin(a) * 0.0034, -0.0022])
        colours = np.full((len(disc), 3), 0.36, np.float32)
        for i, hit in enumerate(look(disc)[0]):
            if hit[0] is None:
                continue
            tri = faces[hit[2]]
            m = np.vstack([np.stack([verts[tri[0]], verts[tri[1]], verts[tri[2]]], 1), np.ones(3)])
            bary = np.linalg.lstsq(m, np.append(np.array(hit[0]), 1.0), rcond=None)[0]
            colours[i] = sample(picture, (item.uvs[face_uvs[hit[2]]] * bary[:, None]).sum(0)[None])[0, :3]
        painted = colours.reshape(size, size, 3)
        # Shade under the upper lid, and never a pure white.
        shade = np.clip((disc[:, 1].reshape(size, size) - 0.10) / 0.35, 0, 1)
        grey = (painted @ np.array([0.2126, 0.7152, 0.0722], np.float32))[..., None]
        painted = painted + (grey - painted) * (0.4 if "brown" in colour else 0.2)
        painted = np.clip(painted * 1.15, 0, 0.44) * (1.0 - 0.45 * shade[..., None])
        # The corners: flesh in the shade of the lids.
        corner = np.clip((np.linalg.norm(disc, axis=1).reshape(size, size) - 0.80) / 0.16, 0, 1)[..., None]
        painted = painted + (np.array([0.13, 0.062, 0.05], np.float32) - painted) * corner
        out.append(Piece("eyes", cap, tris, polar * 0.5 + 0.5, tris, np.repeat(head[None], len(cap), 0), painted.astype(np.float32), None, 0.0, "eye"))
        centres.append(cap[0])
    return out, centres


class Look:
    """Paints brows, lashes, beard and covered scalp into the skin."""

    def __init__(self, source, face, points, move, hair, spec, eyes, used, lips, inside):
        self.face, self.hair, self.spec, self.inside = face, hair, spec, inside
        table = source.point_weights
        at = lambda name: move(points[source.joint_cubes["joint-" + name]].mean(0)[None], table[used][face.verts[:, 1].argmax()][None])[0]
        self.mouth, self.touching = lips
        self.middle = at("head")
        front = np.abs(face.verts[:, 0]) < 0.012
        nose = np.where(front, face.verts[:, 2], -1)
        self.nose = face.verts[nose.argmax()]
        self.chin_y = self.mouth[1] - 0.045
        self.brow_y = max(e.verts[:, 1].max() for e in eyes) + 0.012
        self.brow = self._cards(source, move, points, "eyebrows_" + spec.get("brow", "eyebrow001"), "eyebrows")
        self.lash = self._cards(source, move, points, "eyelashes_eyelashes01", "eyelashes")
        self.eyes = [e.verts.mean(0) for e in eyes]
        self.middle_skin = None
        self.normals = vertex_normals(face.verts, face.tris)
        # Face and neck are apart in the picture. A beard ends before that line: the simpler mesh cuts its corners.
        _, part = islands(face.tri_uvs, len(face.uvs))
        low, high = face.verts[:, 1].argmin(), face.verts[:, 2].argmax()
        neck, front = (part[(face.tris == i).any(1)][0] for i in (low, high))
        self.on_face = part == front
        self.seam = cKDTree(face.verts[np.intersect1d(face.tris[self.on_face], face.tris[part == neck])])
        self.scalp = np.zeros(len(face.verts))
        if hair is not None:
            high = face.verts[:, 1] > self.nose[1] - 0.02
            self.scalp[high] = hair.covers(face.verts[high], self.normals[high])
            for _ in range(2):
                self.scalp = self._soften(self.scalp)
        elif spec.get("scalp"):
            self.scalp = self._natural_scalp()
        covered = face.verts[self.scalp > 0.6]
        self.hairline = cKDTree(covered) if len(covered) else None
        self.rng = np.random.default_rng(zlib.crc32(spec["name"].encode()))

    def _natural_scalp(self):
        v = self.face.verts
        back = self.middle[2] + 0.055 - v[:, 2]
        up = v[:, 1] - self.nose[1] - 0.01
        return np.clip(np.minimum(back, up) / 0.012, 0, 1)

    def _soften(self, value):
        t = self.face.tris
        total, count = np.zeros(len(value)), np.zeros(len(value))
        for a, b in ((0, 1), (1, 2), (2, 0)):
            np.add.at(total, t[:, a], value[t[:, b]])
            np.add.at(total, t[:, b], value[t[:, a]])
            np.add.at(count, t[:, a], 1)
            np.add.at(count, t[:, b], 1)
        return 0.5 * value + 0.5 * total / np.maximum(count, 1)

    @staticmethod
    def _cards(source, move, points, name, section):
        item = source.item(name)
        material = entry(source, section, name)["material"]
        w = item.bone_weights(source.point_weights)
        verts = move(item.fit(points), w)
        picture = load_picture("%s/characters_cc0/textures/%s" % (source.root, material["diffuse"]))
        return verts, item, picture, BVHTree.FromPolygons(verts.tolist(), item.tris.tolist())

    @staticmethod
    def _near(cards, places, reach):
        """Opacity of the nearest card at each place."""
        verts, item, picture, tree = cards
        low, high = verts.min(0) - reach, verts.max(0) + reach
        out = np.zeros(len(places), np.float32)
        for i in np.where(np.all((places > low) & (places < high), axis=1))[0]:
            hit = tree.find_nearest(Vector(places[i]), reach)
            if hit[0] is None:
                continue
            tri = item.tris[hit[2]]
            a, b, c = verts[tri]
            v0, v1, v2 = b - a, c - a, np.array(hit[0]) - a
            d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
            den = max(d00 * d11 - d01 * d01, 1e-18)
            v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
            uv = item.uvs[item.tri_uvs[hit[2]]]
            alpha = sample(picture[..., 3:], (uv[0] * (1 - v - w) + uv[1] * v + uv[2] * w)[None])[0, 0]
            out[i] = alpha * (1 - hit[3] / reach) ** 0.5
        return out

    def beard(self, p, t):
        """0..1 where a beard grows, by place on the face and its triangle."""
        x, up, front = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        lip = self.mouth[1]
        soft = lambda v, w: np.clip(v / w + 0.5, 0, 1)
        jaw = soft(self.nose[1] - 0.012 - np.clip((x - 0.028) * -0.2, 0, 1) - up + np.clip(x - 0.045, 0, 1) * 1.9, 0.034)
        low = np.clip((self.seam.query(p)[0] - 0.004) / 0.012, 0, 1) * self.on_face[t]
        side = soft(front - (self.middle[2] + 0.012 + np.clip(up - self.nose[1] - 0.017, 0, 1) * 0.25), 0.026)
        cheek = 1 - soft(up - lip - 0.006 - np.clip(x - 0.03, 0, 1) * 1.3, 0.014) * soft(x - 0.026, 0.01)
        mouth = np.hypot(x / 0.0245, (up - lip - 0.0005) / 0.0088)
        lips = np.clip((mouth - 0.92) / 0.22, 0, 1)
        return jaw * low * side * cheek * lips

    def _lively(self, rgb, point, mask, grow):
        """Blood under the skin, deeper eyes and shade below the hair: what a face shows from three steps away."""
        side, y, z = np.abs(point[:, 0]), point[:, 1], point[:, 2]
        spot = lambda at, size: np.exp(-((side - abs(at[0])) ** 2 + (y - at[1]) ** 2 + (z - at[2]) ** 2) / size ** 2)
        nose = self.nose
        wide = np.abs(self.face.verts[np.abs(self.face.verts[:, 1] - nose[1]) < 0.03, 0]).max()
        ear = np.clip((side - wide + 0.016) / 0.008, 0, 1) * np.clip(1.4 - np.abs(y - nose[1] - 0.018) / 0.035, 0, 1) * (z < self.middle[2] + 0.05)
        warm = spot((0.043, nose[1] - 0.001, nose[2] - 0.036), 0.025) + spot((0, nose[1], nose[2]), 0.018) + 1.1 * ear + 0.4 * spot((0, self.chin_y, nose[2] - 0.022), 0.02)
        rgb = rgb * (1 + np.clip(warm, 0, 1.3)[:, None] * np.array([0.09, -0.11, -0.14]) * self.spec.get("blush", 1.0))
        deep = np.max([spot(e, 0.021) for e in self.eyes], axis=0)
        rgb = rgb * (1 - deep[:, None] * np.array([0.13, 0.17, 0.14]))
        if self.spec["macro"]["sex"] > 0.5:
            rgb = rgb * (1 - np.clip(grow, 0, 1)[:, None] * np.array([0.15, 0.12, 0.08]))
        if self.hairline is not None:
            far = self.hairline.query(point, distance_upper_bound=0.03)[0]
            edge = np.clip(1 - far / 0.022, 0, 1) ** 1.5 * (1 - mask)
            rgb = rgb * (1 - edge[:, None] * np.array([0.42, 0.46, 0.48]))
        return rgb

    def _mouth(self, point, t):
        """How dark it is between the lips and behind them, and what lies inside the mouth."""
        side, up = np.abs(point[:, 0]), np.abs(point[:, 1] - self.mouth[1])
        behind = self.mouth[2] - 0.45 * side - point[:, 2]
        line = np.clip((behind - 0.0002) / 0.0028, 0, 1) * np.clip((0.030 - side) / 0.004, 0, 1) * np.clip((0.0085 - up) / 0.004, 0, 1)
        within = self.inside[t]
        return np.where(within, np.clip(0.62 + behind / 0.05, 0.62, 0.9), 0.8 * line), within

    def _strands(self, point):
        """Short strokes downwards, each as wide as a texel: anything finer would turn into wood grain."""
        dice = lambda n: np.modf(np.abs(np.sin(n * 12.9898 + 4.1) * 43758.5453))[0]
        column = np.floor(np.arctan2(point[:, 0], point[:, 2] - self.middle[2]) * 34.0)
        row = np.floor(point[:, 1] / 0.011 + dice(column))
        return dice(column * 131.0 + row)

    def paint(self, rgb, point, n, uv, t, b):
        face = self.face
        if self.middle_skin is None:
            cheek = (np.abs(point[:, 0]) < 0.06) & (point[:, 2] > self.middle[2] + 0.05) & (point[:, 1] > self.mouth[1]) & (point[:, 1] < self.brow_y + 0.03)
            self.middle_skin = np.median(rgb[cheek], axis=0) if cheek.any() else np.median(rgb, axis=0)
        rgb = neutral(rgb, self.middle_skin)
        # Even out the very dark or bright spots of the photographs a little.
        rgb = 0.5 + (rgb - 0.5) * self.spec.get("contrast", 0.92)
        mask = (self.scalp[face.tris[t]] * b).sum(1)
        grain = self.rng.random(len(rgb))
        mask = np.clip(mask * 1.15 - 0.1 * grain, 0, 1)
        grow, beard = self.beard(point, t), self.spec.get("beard", 0.0)
        if beard > 0:
            # Thinner towards its edge, where single hairs are left.
            mask = np.maximum(mask, np.clip(grow * 1.25 - 0.45 * (1 - grow) * grain - 0.25 * grain, 0, 1) * beard)
        if self.spec.get("moustache", 0.0) > 0:
            x, up = np.abs(point[:, 0]), point[:, 1] - self.mouth[1]
            m = np.clip((0.034 - x) / 0.008, 0, 1) * np.clip((up - 0.004 + x * 0.12) / 0.004, 0, 1) * np.clip((0.019 - up - x * 0.25) / 0.005, 0, 1)
            mask = np.maximum(mask, m * (point[:, 2] > self.middle[2]) * self.spec["moustache"] * (0.8 + 0.2 * grain))
        brow = np.clip(self._near(self.brow, point, 0.008) * self.spec.get("brow_strength", 1.4), 0, 0.95)
        lash = self._near(self.lash, point, 0.0035)
        mask = np.maximum(mask, brow)
        rgb = rgb * (1 - 0.72 * lash[:, None])
        # Where hair takes over, the skin below only gives grain.
        rgb = self._lively(rgb, point, mask, grow)
        dark, within = self._mouth(point, t)
        rgb = rgb * (1 - dark[:, None] * np.array([0.90, 0.95, 0.95]))
        mask = np.where(within, 0, mask)
        hairy = np.repeat((0.24 + 0.10 * grain + 0.16 * self._strands(point))[:, None], 3, 1)
        rgb = rgb * (1 - mask[:, None]) + hairy * mask[:, None]
        return rgb.astype(np.float32), mask.astype(np.float32)
