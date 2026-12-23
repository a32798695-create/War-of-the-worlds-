"""Turns the parts of a head or a body into game meshes of two sizes plus their pictures.

A game mesh is a dict of arrays: pos, nrm, tan (xyz + sign), uv (v down), look (picture layer, colour zone,
second colour zone, roughness), move (delta in tangent space + kind), bones, weights, tris.
"""
import numpy as np

import bpy  # noqa: F401  (makes mathutils importable)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import atlas
from .raster import dilate, uv_raster
from .reduce import reduce
from .source import vertex_normals

KINDS = 6
EYE = 6


def hidden(piece, covers, reach=0.06, margin=0.045):
    """Triangles of a piece that lie well under other garments: nobody ever sees them."""
    verts = np.concatenate([c.verts for c in covers])
    start = np.cumsum([0] + [len(c.verts) for c in covers])
    tris = np.concatenate([c.tris + s for c, s in zip(covers, start)])
    tree = BVHTree.FromPolygons(verts.tolist(), tris.tolist())
    rim = open_edges(tris, verts)
    normals = vertex_normals(piece.verts, piece.tris)
    under = np.zeros(len(piece.verts), bool)
    for i, (p, n) in enumerate(zip(piece.verts, normals)):
        hit = tree.ray_cast(Vector(p + n * 0.0005), Vector(n), reach)
        if hit[0] is None:
            continue
        under[i] = len(rim) == 0 or np.min(((rim - np.array(hit[0])) ** 2).sum(1)) > margin ** 2
    return np.all(under[piece.tris], axis=1)


def open_edges(tris, verts):
    """Points along the open borders of a mesh."""
    _, welded = np.unique(np.round(verts, 5), axis=0, return_inverse=True)
    t = welded.reshape(-1)[tris]
    edges = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
    unique, first, count = np.unique(edges, axis=0, return_index=True, return_counts=True)
    raw = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])[first[count == 1]]
    return verts[raw].mean(1)


def shrink(part, level):
    """One part reduced for a level of detail. Returns a mesh dict in rest pose without layer and tangents."""
    piece = part.piece
    target = part.triangles[min(level, len(part.triangles) - 1)]
    normals = vertex_normals(piece.verts, piece.tris)
    extras = [normals]
    if part.morph is not None:
        kind, delta = part.morph
        extras += [delta * (kind == k)[:, None] for k in range(1, KINDS)]
    uvs, corners = part.uv.reshape(-1, 2), np.arange(len(part.uv) * 3).reshape(-1, 3)
    v, t, uv, w, extra = reduce(piece.verts, piece.tris, uvs, corners, piece.weights, target, part.keep, np.concatenate(extras, 1),
                                0.2 if level else 1.0)
    n = extra[:, :3] / np.maximum(np.linalg.norm(extra[:, :3], axis=1, keepdims=True), 1e-9)
    kinds, moves = np.zeros(len(v)), np.zeros((len(v), 3))
    if part.morph is not None:
        table = extra[:, 3:].reshape(len(v), KINDS - 1, 3)
        size = np.linalg.norm(table, axis=2)
        best = size.argmax(1)
        some = size.max(1) > 3e-4
        kinds[some] = best[some] + 1
        moves[some] = table[np.arange(len(v)), best][some]
    # Degenerate leftovers of the collapse.
    area = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1)
    t, uv = t[area > 1e-9], uv[area > 1e-9]
    return dict(pos=v, nrm=n, tris=t, corner_uv=uv, weights=w, kind=kinds, move=moves, part=part)


def split(mesh):
    """Give every corner uv its own vertex, add tangents and turn the moves into tangent space."""
    t, uv = mesh["tris"], mesh["corner_uv"]
    v = mesh["pos"]
    e1, e2 = v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]
    d1, d2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    safe = np.where(np.abs(det) < 1e-12, 1e-12, det)[:, None]
    along = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / safe
    size = np.abs(det)[:, None]
    along = along / np.maximum(np.linalg.norm(along, axis=1, keepdims=True), 1e-12) * np.sqrt(size)
    sign = np.where(det < 0, 0, 1)
    key = np.concatenate([t.reshape(-1, 1), np.round(uv.reshape(-1, 2) * 8192).astype(np.int64), np.repeat(sign, 3)[:, None]], 1)
    unique, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inverse = inverse.reshape(-1)
    source = t.reshape(-1)[first]
    tangent = np.zeros((len(unique), 3))
    np.add.at(tangent, inverse, np.repeat(along, 3, 0))
    normal = mesh["nrm"][source]
    tangent -= normal * (tangent * normal).sum(1, keepdims=True)
    length = np.linalg.norm(tangent, axis=1)
    lost = length < 1e-9
    helper = np.where(np.abs(normal[:, 1:2]) < 0.9, np.array([[0, 1.0, 0]]), np.array([[1.0, 0, 0]]))
    tangent[lost] = np.cross(helper, normal)[lost]
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
    hand = np.where(unique[:, 3] == 1, 1.0, -1.0)
    binormal = np.cross(normal, tangent) * hand[:, None]
    move = mesh["move"][source]
    local = np.stack([(move * tangent).sum(1), (move * binormal).sum(1), (move * normal).sum(1)], 1)
    return dict(pos=v[source], nrm=normal, tan=np.concatenate([tangent, hand[:, None]], 1), uv=uv.reshape(-1, 2)[first],
                weights=mesh["weights"][source], kind=mesh["kind"][source], move=local, tris=inverse.reshape(-1, 3), part=mesh["part"])


def join(meshes, layer, origin, scale):
    """Several split meshes as one. Their uvs move into the picture at origin (0..1, v up) with the given scale."""
    out, start = {}, 0
    rows = {k: [] for k in ("pos", "nrm", "tan", "uv", "weights", "look", "move", "tris")}
    for m in meshes:
        part, n = m["part"], len(m["pos"])
        for k in ("pos", "nrm", "tan", "weights"):
            rows[k].append(m[k])
        uv = m["uv"] * scale + np.asarray(origin)
        rows["uv"].append(np.stack([uv[:, 0], 1.0 - uv[:, 1]], 1))
        rows["look"].append(np.tile([layer, part.zone, part.zone2, round(part.rough * 255)], (n, 1)))
        move = m["move"]
        kind = m["kind"]
        if part.piece.kind == "eyes":
            # A glance shifts the picture; the rim of the cap stays where it is.
            middle = 0.5 * (part.uv.reshape(-1, 2).min(0) + part.uv.reshape(-1, 2).max(0))
            half = 0.5 * np.ptp(part.uv.reshape(-1, 2), axis=0)
            far = np.linalg.norm((m["uv"] - middle) / half, axis=1)
            share = np.clip((1.0 - far) / 0.45, 0, 1)
            move = np.stack([half[0] * scale * share, half[1] * scale * share, np.zeros(n)], 1)
            kind = np.full(n, float(EYE))
        rows["move"].append(np.concatenate([move, kind[:, None]], 1))
        rows["tris"].append(m["tris"] + start)
        start += n
    for k, v in rows.items():
        out[k] = np.concatenate(v)
    return out


def bake(parts, size, meshes):
    """(albedo RGB sRGB 8 bit, normal+openness+mask RGBA 8 bit) for the packed parts; meshes: split meshes of the finest level."""
    shade = atlas.openness([p.piece for p in parts])
    color, normal, open_, mask, covered = atlas.bake(parts, size, shade)
    flat = np.zeros((size, size, 3), np.float32)
    flat[..., 2] = 1.0
    for m in meshes:
        uv = m["uv"]
        ids, bary = uv_raster(uv, m["tris"], size)
        ys, xs = np.where(ids >= 0)
        t, b = m["tris"][ids[ys, xs]], bary[ys, xs][..., None]
        n, tan = (m["nrm"][t] * b).sum(1), (m["tan"][t][..., :3] * b).sum(1)
        bin_ = (np.cross(m["nrm"][t], m["tan"][t][..., :3]) * m["tan"][t][..., 3:] * b).sum(1)
        basis = np.stack([tan, bin_, n], 2)
        full = normal[ys, xs]
        bad = np.abs(np.linalg.det(basis)) < 1e-3
        basis[bad] = np.eye(3)
        local = np.linalg.solve(basis, full[..., None])[..., 0]
        local[bad] = (0, 0, 1)
        local[:, 2] = np.maximum(local[:, 2], 0.25)
        local /= np.linalg.norm(local, axis=1, keepdims=True)
        flat[ys, xs] = local
        covered[ys, xs] = covered[ys, xs]
    flat = dilate(flat, covered, 8)
    packed = np.stack([flat[..., 0] * 0.5 + 0.5, flat[..., 1] * 0.5 + 0.5, open_, mask], -1)
    return color, np.clip(packed, 0, 1)


def few_bones(weights, count=4):
    """The strongest bones of every vertex."""
    order = np.argsort(-weights, axis=1)[:, :count]
    w = np.take_along_axis(weights, order, 1)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    return order, w
