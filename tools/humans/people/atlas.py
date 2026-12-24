"""Packs the uv islands of all pieces of one figure into a square and bakes their pictures there.

Every texel gets: neutral colour (the game multiplies the person's own colours in), the normal of the
full mesh as seen from the reduced one, how open the place is, and a mask that mixes the second colour in.
"""
import numpy as np
import scipy.sparse as sparse
from scipy.sparse import csgraph

from .raster import dilate, sample, uv_raster
from .source import vertex_normals

PAD = 5


class Part:
    """One piece ready for packing. zone/zone2 pick the person's colours, see paint.gdshaderinc."""

    def __init__(self, piece, zone, zone2=0, rough=0.85, density=1.0, paint=None, triangles=(400, 150), keep=None, morph=None, both_sides=False):
        self.piece, self.zone, self.zone2, self.rough, self.density = piece, zone, zone2, rough, density
        self.paint = paint
        self.triangles, self.keep, self.morph, self.both_sides = triangles, keep, morph, both_sides
        self.uv = None
        # Numbers of the triangles in the piece the paint was made for, once some of them are cut away.
        self.numbers = None
        # Worn over everything else.
        self.outermost = False
        # Patterns that go by the place on the body are painted onto the reduced mesh: its triangles bend them otherwise.
        self.straight = False


def islands(tri_uvs, count):
    edges = np.concatenate([tri_uvs[:, [0, 1]], tri_uvs[:, [1, 2]]])
    graph = sparse.coo_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(count, count))
    _, label = csgraph.connected_components(graph, False)
    used, inverse = np.unique(label[tri_uvs[:, 0]], return_inverse=True)
    return len(used), inverse


class Skyline:
    """Bottom-left packing."""

    def __init__(self, size):
        self.size, self.line = size, [(0, 0, size)]

    def add(self, w, h):
        best = None
        for i, (x, _, _) in enumerate(self.line):
            if x + w > self.size:
                break
            y, left, k = 0, w, i
            while left > 0:
                y = max(y, self.line[k][1])
                left -= self.line[k][2]
                k += 1
            if y + h <= self.size and (best is None or (y, x) < best[:2]):
                best = (y, x)
        if best is None:
            return None
        y, x = best
        new = []
        for sx, sy, sw in self.line:
            if sx + sw <= x or sx >= x + w:
                new.append((sx, sy, sw))
                continue
            if sx < x:
                new.append((sx, sy, x - sx))
            if sx + sw > x + w:
                new.append((x + w, sy, sx + sw - x - w))
        new.append((x, y + h, w))
        new.sort()
        self.line = [new[0]]
        for s in new[1:]:
            last = self.line[-1]
            if last[1] == s[1] and last[0] + last[2] == s[0]:
                self.line[-1] = (last[0], last[1], last[2] + s[2])
            else:
                self.line.append(s)
        return x, y


def pack(parts, size):
    """Give every part new corner uvs `part.uv` (n, 3, 2) in 0..1 (v up) so that all fit into size x size texels."""
    boxes = []
    for p, part in enumerate(parts):
        piece = part.piece
        count, label = islands(piece.tri_uvs, len(piece.uvs))
        corners = piece.uvs[piece.tri_uvs]
        a, b, c = piece.verts[piece.tris[:, 0]], piece.verts[piece.tris[:, 1]], piece.verts[piece.tris[:, 2]]
        area3 = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
        area2 = 0.5 * _areas(corners)
        for i in range(count):
            s = label == i
            low, high = corners[s].reshape(-1, 2).min(0), corners[s].reshape(-1, 2).max(0)
            scale = np.sqrt(area3[s].sum() / max(area2[s].sum(), 1e-12)) * part.density
            boxes.append([p, s, low, (high - low) * scale, scale])
    boxes.sort(key=lambda box: -box[3][1])
    low, high = 20.0, 4000.0
    placed = None
    for _ in range(16):
        middle = np.sqrt(low * high)
        line, spots = Skyline(size), []
        for box in boxes:
            w, h = (np.ceil(box[3] * middle) + 2 * PAD).astype(int)
            spot = line.add(int(max(w, 2 * PAD + 2)), int(max(h, 2 * PAD + 2)))
            if spot is None:
                break
            spots.append(spot)
        if len(spots) == len(boxes):
            low, placed = middle, (middle, spots)
        else:
            high = middle
    if placed is None:
        raise RuntimeError("the islands do not fit")
    density, spots = placed
    for part in parts:
        part.uv = np.zeros((len(part.piece.tris), 3, 2))
    for (p, s, origin, _, scale), (x, y) in zip(boxes, spots):
        corners = parts[p].piece.uvs[parts[p].piece.tri_uvs[s]]
        texel = (corners - origin) * scale * density + (x + PAD, y + PAD)
        parts[p].uv[s] = texel / size
    return density


def bake(parts, size, occlusion=None, places=None):
    """Pictures of a packed figure: colour (linear, neutral), turned-up normal in figure space, openness, mask, coverage.
    places: for every texel its place on the reduced mesh, not a number where that has none."""
    color = np.zeros((size, size, 3), np.float32)
    normal = np.zeros((size, size, 3), np.float32)
    open_ = np.ones((size, size), np.float32)
    mask = np.zeros((size, size), np.float32)
    covered = np.zeros((size, size), bool)
    for k, part in enumerate(parts):
        piece = part.piece
        flat = part.uv.reshape(-1, 2)
        ids, bary = uv_raster(flat, np.arange(len(flat)).reshape(-1, 3), size)
        ys, xs = np.where(ids >= 0)
        if len(ys) == 0:
            continue
        t, b = ids[ys, xs], bary[ys, xs]
        old = (piece.uvs[piece.tri_uvs[t]] * b[..., None]).sum(1)
        point = (piece.verts[piece.tris[t]] * b[..., None]).sum(1)
        if part.straight:
            there = places[ys, xs]
            point = np.where(np.isnan(there), point, there)
        smooth = vertex_normals(piece.verts, piece.tris)
        n = (smooth[piece.tris[t]] * b[..., None]).sum(1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        rgb = filtered(piece.picture, old, part, size)[:, :3] if piece.picture is not None else np.full((len(t), 3), 0.5, np.float32)
        if piece.fade is not None:
            left = np.clip((point[:, 1] - piece.fade[0]) / piece.fade[1], 0, 1)[:, None].astype(np.float32)
            rgb = np.median(rgb, axis=0) * (1 - left) + rgb * left
        m = np.zeros(len(t), np.float32)
        if part.paint is not None:
            rgb, m = part.paint(rgb, point, n, old, t if part.numbers is None else part.numbers[t], b)
        if piece.normal is not None:
            fine = detail_normal(piece, t, b, n, filtered(piece.normal, old, part, size))
            n = fine if piece.fade is None else n * (1 - left) + fine * left
        color[ys, xs], normal[ys, xs], mask[ys, xs] = rgb, n, m
        if occlusion is not None:
            open_[ys, xs] = (occlusion[k][piece.tris[t]] * b).sum(1)
        covered[ys, xs] = True
    grown = dilate(np.concatenate([color, normal, open_[..., None], mask[..., None]], -1), covered, 12)
    away = ~dilate(covered[..., None].astype(np.float32), covered, 12).astype(bool)[..., 0]
    mean = grown[covered].mean(0)
    grown[away] = mean
    return grown[..., :3], grown[..., 3:6], grown[..., 6], grown[..., 7], covered


def _areas(uv):
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0])


def filtered(picture, uv, part, size):
    """Box-filtered lookup when the picture has more texels than the atlas gives it."""
    piece = part.piece
    e = piece.uvs[piece.tri_uvs]
    before = _areas(e).sum() * picture.shape[0] * picture.shape[1]
    f = part.uv
    after = _areas(f).sum() * size * size
    step = np.sqrt(max(before / max(after, 1e-9), 1.0))
    if step < 1.25:
        return sample(picture, uv)
    total = 0.0
    spread = (np.arange(3) - 1.0) / 3.0 * step
    for dx in spread:
        for dy in spread:
            total = total + sample(picture, uv + np.array([dx / picture.shape[1], dy / picture.shape[0]]))
    return total / 9.0


def detail_normal(piece, t, b, n, texel):
    """Apply a tangent-space normal picture of the original garment."""
    corners, uv = piece.verts[piece.tris[t]], piece.uvs[piece.tri_uvs[t]]
    e1, e2 = corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]
    d1, d2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    det = np.where(np.abs(det) < 1e-12, 1e-12, det)[:, None]
    tangent = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / det
    up = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / det
    tangent -= n * (tangent * n).sum(1, keepdims=True)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    up -= n * (up * n).sum(1, keepdims=True)
    up /= np.maximum(np.linalg.norm(up, axis=1, keepdims=True), 1e-9)
    d = texel[:, :3] * 2.0 - 1.0
    out = tangent * d[:, 0:1] + up * d[:, 1:2] + n * np.maximum(d[:, 2:3], 0.2)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)


def openness(pieces, rays=40, reach=0.35):
    """How much sky every vertex sees, 0..1, against all pieces of the figure."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    verts, faces, start = [], [], 0
    for p in pieces:
        if p.cutoff > 0:
            continue
        verts.append(p.verts)
        faces.append(p.tris + start)
        start += len(p.verts)
    tree = BVHTree.FromPolygons(np.concatenate(verts).tolist(), np.concatenate(faces).tolist())
    rng = np.random.default_rng(5)
    i = np.arange(rays) + 0.5
    phi, z = i * np.pi * (3 - np.sqrt(5)), np.sqrt(1 - i / rays)
    r = np.sqrt(1 - z * z)
    local = np.stack([r * np.cos(phi), r * np.sin(phi), z], 1)
    out = []
    for p in pieces:
        normals = vertex_normals(p.verts, p.tris)
        result = np.ones(len(p.verts), np.float32)
        helper = np.where(np.abs(normals[:, 1:2]) < 0.9, np.array([[0, 1.0, 0]]), np.array([[1.0, 0, 0]]))
        tx = np.cross(helper, normals)
        tx /= np.maximum(np.linalg.norm(tx, axis=1, keepdims=True), 1e-9)
        ty = np.cross(normals, tx)
        turn = rng.random(len(p.verts)) * 6.283
        for v in range(len(p.verts)):
            c, s = np.cos(turn[v]), np.sin(turn[v])
            origin = Vector(p.verts[v] + normals[v] * 0.004)
            hit = 0.0
            for d in local:
                a, b = d[0] * c - d[1] * s, d[0] * s + d[1] * c
                found = tree.ray_cast(origin, Vector(tx[v] * a + ty[v] * b + normals[v] * d[2]), reach)
                if found[0] is not None:
                    hit += 1.0 - found[3] / reach * 0.6
            result[v] = 1.0 - hit / rays
        out.append(result)
    return out
