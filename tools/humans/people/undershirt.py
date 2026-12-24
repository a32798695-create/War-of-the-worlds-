"""The T-shirt that everybody wears below the rest: an open collar shows cloth there and never a gap."""
import numpy as np

import bpy  # noqa: F401  (makes mathutils importable)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from . import tailor
from .atlas import Part
from .source import BONE_INDEX as B

# Neckline from the front (0 degrees) to the back in steps of 22.5: height, and distance from the middle of the neck,
# just wide enough for every head that wears the outfit.
NECKLINE = {
    "m": ([1.456, 1.457, 1.460, 1.464, 1.470, 1.480, 1.492, 1.502, 1.508], [0.066, 0.060, 0.058, 0.060, 0.070, 0.077, 0.064, 0.057, 0.051]),
    "w": ([1.476, 1.476, 1.476, 1.475, 1.475, 1.482, 1.494, 1.503, 1.508], [0.047, 0.046, 0.049, 0.054, 0.065, 0.072, 0.064, 0.058, 0.050]),
}
MIDDLE = 0.035
AROUND = 32
# How far below the neckline each ring lies, and how much wider it is there.
RINGS = ((0.0, 0.0), (0.02, 0.008), (0.05, 0.018), (0.095, 0.032), (0.15, 0.045), (0.21, 0.05))
# Linear light of the cloth: white, grey, black, sand.
TONES = ((0.62, 0.61, 0.58), (0.20, 0.21, 0.22), (0.045, 0.047, 0.052), (0.42, 0.36, 0.26))
PLAIN = 0


def neckline(turn, sit):
    """Height and distance from the middle of the neck, `turn` degrees from the front on either side."""
    return (np.interp(turn, np.arange(9) * 22.5, line) for line in NECKLINE["w" if sit == "w" else "m"])


def inside(verts, sit):
    """Points of a neck. Below the neckline it goes straight down inside the shirt: it spreads towards the shoulders,
    and bits of skin showed through every collar."""
    x, z = verts[:, 0], verts[:, 2] - MIDDLE
    y, r = neckline(np.degrees(np.abs(np.arctan2(x, z))), sit)
    far = np.maximum(np.hypot(x, z), 1e-6)
    down = y - verts[:, 1]
    share = np.where(down > 0, np.minimum(1.0, np.maximum(r - 0.002 - 1.2 * down, 0.02) / far), 1.0)[:, None]
    return np.concatenate([verts[:, :1] * share, verts[:, 1:2], MIDDLE + (verts[:, 2:] - MIDDLE) * share], 1)


def sew(parts, sit, colour):
    """The part to add to an outfit. parts: everything it lies under; sit: "m", "w" or "mw"; colour: see TONES."""
    trees = [BVHTree.FromPolygons(p.piece.verts.tolist(), p.piece.tris.tolist()) for p in parts]
    a = np.linspace(0, 2 * np.pi, AROUND, endpoint=False)
    turn = np.degrees(np.abs((a + np.pi) % (2 * np.pi) - np.pi))
    y, r = neckline(turn, sit)
    wide = np.interp(turn, [0, 90, 180], [1.0, 2.2, 1.3])
    # Folded inwards at the top, so that a thin neck leaves no gap either.
    rings = [(np.full(AROUND, 0.026), y - 0.004), (r - 0.004, y + 0.001)]
    for drop, out in RINGS:
        far = r + wide * out
        if drop > 0:
            # Not only right here: the cloth over it may be nearer a finger's width higher, lower or beside it.
            near = np.array([min(_cloth(trees, a[i] + side, y[i] - drop + up) for up in (-0.012, 0.0, 0.012) for side in (-0.09, 0.0, 0.09)) for i in range(AROUND)])
            far = np.minimum(far, near - 0.009)
        if drop > 0.05:
            # Nothing as far as the armpits: it came through there whenever an arm went up.
            far = np.minimum(far, np.interp(turn, [0, 45, 80, 135, 180], [0.3, 0.2, 0.105, 0.105, 0.2]))
        rings.append((np.maximum(far, 0.03), y - drop))
    grid = np.stack([np.stack([np.sin(a) * far, high, MIDDLE + np.cos(a) * far], 1) for far, high in rings])
    share = np.clip((grid[..., 1] - 1.41) / 0.09, 0, 1) * 0.65
    weights = np.zeros(grid.shape[:2] + (len(B),))
    weights[..., B["neck_01"]], weights[..., B["spine_03"]] = share, 1 - share
    piece = tailor.facing_out(tailor.grid_piece(grid, weights, "undershirt", closed=True), np.array([0.0, 1.36, MIDDLE]))
    tone = np.array(TONES[colour % len(TONES)], np.float32)

    def paint(rgb, point, n, uv, t, b):
        return tone * (1.0 + 0.06 * tailor.grain(point, 0.004))[:, None].astype(np.float32), np.zeros(len(t), np.float32)
    return Part(piece, PLAIN, rough=0.95, density=0.7, paint=paint, triangles=(120, 48))


def _cloth(trees, angle, height):
    """How far it is from the middle to the innermost cloth."""
    way, near = Vector((np.sin(angle), 0.0, np.cos(angle))), 0.4
    for tree in trees:
        hit = tree.ray_cast(Vector((0.0, height, MIDDLE)), way, near)
        if hit[0] is not None:
            near = hit[3]
    return near
