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
    "w": ([1.472, 1.472, 1.472, 1.472, 1.474, 1.482, 1.494, 1.503, 1.508], [0.047, 0.046, 0.049, 0.054, 0.065, 0.072, 0.064, 0.058, 0.050]),
}
MIDDLE = 0.035
AROUND = 32
# How far below the neckline each ring lies, and how much wider it is there.
RINGS = ((0.0, 0.0), (0.02, 0.008), (0.05, 0.018), (0.095, 0.032), (0.15, 0.045), (0.21, 0.05))
# Linear light of the cloth: white, grey, black, sand.
TONES = ((0.62, 0.61, 0.58), (0.20, 0.21, 0.22), (0.045, 0.047, 0.052), (0.42, 0.36, 0.26))
PLAIN = 0


def sew(parts, sit, number):
    """The part to add to an outfit. parts: everything it lies under; sit: "m", "w" or "mw"."""
    trees = [BVHTree.FromPolygons(p.piece.verts.tolist(), p.piece.tris.tolist()) for p in parts]
    a = np.linspace(0, 2 * np.pi, AROUND, endpoint=False)
    turn = np.degrees(np.abs((a + np.pi) % (2 * np.pi) - np.pi))
    y, r = (np.interp(turn, np.arange(9) * 22.5, line) for line in NECKLINE["w" if sit == "w" else "m"])
    wide = np.interp(turn, [0, 90, 180], [1.0, 2.2, 1.3])
    # Folded inwards at the top, so that a thin neck leaves no gap either.
    rings = [(np.full(AROUND, 0.026), y - 0.004), (r - 0.004, y + 0.001)]
    for drop, out in RINGS:
        far = r + wide * out
        if drop > 0:
            far = np.minimum(far, np.array([_cloth(trees, a[i], y[i] - drop) for i in range(AROUND)]) - 0.006)
        rings.append((np.maximum(far, 0.03), y - drop))
    grid = np.stack([np.stack([np.sin(a) * far, high, MIDDLE + np.cos(a) * far], 1) for far, high in rings])
    share = np.clip((grid[..., 1] - 1.41) / 0.09, 0, 1) * 0.65
    weights = np.zeros(grid.shape[:2] + (len(B),))
    weights[..., B["neck_01"]], weights[..., B["spine_03"]] = share, 1 - share
    piece = tailor.facing_out(tailor.grid_piece(grid, weights, "undershirt", closed=True), np.array([0.0, 1.36, MIDDLE]))
    tone = np.array(TONES[number % len(TONES)], np.float32)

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
