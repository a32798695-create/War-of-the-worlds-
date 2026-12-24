"""The ends of sleeves: one clean ring over the wrist, and dark inside."""
import numpy as np

import bpy  # noqa: F401  (makes mathutils importable)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import tailor
from .bodies import cut
from .figure import Piece
from .source import BONE_INDEX as B


def _forearm(rig, side):
    """(elbow, direction to the wrist, two directions across) of one forearm at rest."""
    elbow, wrist = rig.heads[B["lowerarm_" + side]], rig.heads[B["hand_" + side]]
    way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
    across = np.cross((0.0, 1.0, 0.0), way)
    across /= np.linalg.norm(across)
    return elbow, way, across, np.cross(way, across)


def _sleeve(piece, side):
    return piece.weights[:, [B["lowerarm_" + side], B["hand_" + side]]].sum(1) > 0.5


def _round_arm(verts, arm):
    """(metres from the elbow, angle, distance from the axis) of points at a forearm."""
    elbow, way, across, up = arm
    along = (verts - elbow) @ way
    off = verts - elbow - along[:, None] * way
    return along, np.arctan2(off @ up, off @ across), np.linalg.norm(off, axis=1)


def hemmed(piece, rig, end=None, points=10):
    """Sleeves that end in one ring straight across the forearm, `end` metres from the elbow or just over the wrist. The
    garments turn their cloth in there: with fewer triangles that became ragged points around every hand."""
    verts, gone = piece.verts.copy(), np.zeros(len(piece.tris), bool)
    number = np.arange(len(verts))
    tree = BVHTree.FromPolygons(verts.tolist(), piece.tris.tolist())
    corner = verts[piece.tris]
    normal = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
    middle = corner.mean(1)
    fine = np.linspace(-np.pi, np.pi, 24, endpoint=False)
    for side in "lr":
        mine = _sleeve(piece, side)
        if mine.sum() < 20:
            continue
        arm = _forearm(rig, side)
        elbow, way = arm[:2]
        tris = np.where(mine[piece.tris].all(1))[0]
        # The lining: looks at the arm and lies under other cloth.
        out = middle[tris] - elbow - ((middle[tris] - elbow) @ way)[:, None] * way
        out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
        for t, o in zip(tris, out):
            if normal[t] @ o < 0.2 * np.linalg.norm(normal[t]) and tree.ray_cast(Vector(middle[t] + o * 0.0008), Vector(o), 0.03)[0] is not None:
                gone[t] = True
        # Where the cloth ends on every side; the ring lies where it is still whole.
        rest = piece.tris[tris[~gone[tris]]]
        rim = np.unique(tailor._border(rest, verts))
        along, turn, _ = _round_arm(verts[rim], arm)
        low = along > along.max() - 0.045
        ends = [along[low & (np.abs((turn - a + np.pi) % (2 * np.pi) - np.pi) < 0.35)] for a in fine]
        ends = np.array([e.max() for e in ends if len(e)])
        ring, to = ends.min() - 0.002, end if end else max(np.median(ends), 0.256)
        gone[tris[(middle[tris] - elbow) @ way > ring]] = True
        rest = np.unique(piece.tris[tris[~gone[tris]]])
        rim = np.unique(tailor._border(piece.tris[tris[~gone[tris]]], verts))
        along, _, _ = _round_arm(verts, arm)
        move = np.zeros(len(verts), bool)
        move[rim[along[rim] > ring - 0.025]] = True
        move[rest[along[rest] > ring]] = True
        verts[move] += (ring - along[move])[:, None] * way
        # An even ring, and as long as it should be.
        along, turn, far = _round_arm(verts, arm)
        order = np.where(move)[0][np.argsort(turn[move])]
        real = np.interp(fine, turn[order], far[order], period=2 * np.pi)
        even = np.clip(real, 0.031, 0.052)
        for _ in range(3):
            even = 0.5 * even + 0.25 * (np.roll(even, 1) + np.roll(even, -1))
        t = np.where(mine, np.clip((along - ring) / 0.07 + 1.0, 0, 1), 0.0) ** 2
        off = verts - elbow - along[:, None] * way
        verts += off * (np.interp(turn, fine, even - real, period=2 * np.pi) * t / np.maximum(far, 1e-6))[:, None]
        verts += ((to - ring) * t)[:, None] * way
        # As many points as every mesh can afford, all the way round.
        k = np.where(move)[0]
        apart = lambda a: np.abs((turn[k] - a + np.pi) % (2 * np.pi) - np.pi)
        few = np.unique([k[apart(a).argmin()] for a in np.linspace(-np.pi, np.pi, points, endpoint=False)])
        number[k] = few[np.abs((turn[k][:, None] - turn[few][None] + np.pi) % (2 * np.pi) - np.pi).argmin(1)]
    tris = number[piece.tris]
    gone |= (tris[:, 0] == tris[:, 1]) | (tris[:, 1] == tris[:, 2]) | (tris[:, 2] == tris[:, 0])
    return cut(Piece(piece.kind, verts, tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, piece.name), ~gone)


def ends(piece, rig):
    """[(side, points of the ring in which the sleeve ends, metres from the elbow)]."""
    out = []
    rim = np.unique(tailor._border(piece.tris, piece.verts))
    for side in "lr":
        k = rim[_sleeve(piece, side)[rim]]
        if len(k) < 6:
            continue
        along = _round_arm(piece.verts[k], _forearm(rig, side))[0]
        ring = along > along.max() - 0.004
        if along.max() > 0.2 and ring.sum() > 5:
            out.append((side, k[ring], along.max()))
    return out


def cuffs(piece, hands, rig):
    """What one sees looking into a sleeve: a dark funnel from the ring in which it ends into the wrist, so that nobody
    looks through a sleeve. None if the piece has no sleeves."""
    rings = []
    for side, k, end in ends(piece, rig):
        arm = _forearm(rig, side)
        elbow, way, across, up = arm
        _, turn, far = _round_arm(piece.verts[k], arm)
        order = np.argsort(turn)
        k, turn, far = k[order], turn[order], far[order]
        round_it = np.cos(turn)[:, None] * across + np.sin(turn)[:, None] * up
        places = np.stack([elbow + way * (end - 0.001) + far[:, None] * round_it, elbow + way * (end - 0.016) + 0.012 * round_it])
        wrist = np.where(_sleeve(hands, side))[0]
        near = wrist[np.linalg.norm(places[1][:, None] - hands.verts[wrist][None], axis=2).argmin(1)]
        funnel = tailor.facing_out(tailor.grid_piece(places, np.stack([piece.weights[k], hands.weights[near]]), "cuffs", closed=True), elbow + way * 0.1)
        rings.append(funnel)
    if len(rings) < 2:
        return rings[0] if rings else None
    a, b = rings
    b.uvs = b.uvs + (0.0, 1.0)
    return Piece(a.kind, np.concatenate([a.verts, b.verts]), np.concatenate([a.tris, b.tris + len(a.verts)]), np.concatenate([a.uvs, b.uvs]),
                 np.concatenate([a.tri_uvs, b.tri_uvs + len(a.uvs)]), np.concatenate([a.weights, b.weights]), None, None, 0.0, "cuffs")


def in_shadow(rgb, point, n, uv, t, b):
    return np.full((len(t), 3), 0.10, np.float32), np.zeros(len(t), np.float32)
