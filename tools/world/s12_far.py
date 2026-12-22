"""Step 12: the towns as seen from the hills. The coarsest level of every building, already
coloured, merged into one mesh per 512 m tile -> res://models/world/kit/far_town.res

Vertex data: UV building row and height of its middle, UV2 middle x, z in the tile,
COLOR square root of the colour, a 1 for window panes."""
import pickle

import numpy as np
from PIL import Image

import meshpack
from common import *

TILE = 512.0
GROUPS = "homes shops farm industry ruins".split()

lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
v3 = lambda *a: np.array(a if len(a) == 3 else a * 3, np.float32)
# Tables of structure.gdshaderinc.
WALL_LAYER = [0, 1, 2, 3, 3, 5, 5, 5, 5, 5, 6, 6, 6, 6, 7, 5]
WALL_TINT = np.array([(0.86, 0.84, 0.84), (0.92, 0.90, 0.88), (0.95,) * 3, (1.0, 0.98, 0.94), (0.60, 0.61, 0.64), (0.94, 0.94, 0.92), (0.96, 0.85, 0.64), (0.80, 0.56, 0.30), (0.50, 0.53, 0.53), (0.80, 0.52, 0.42), (0.95, 0.95, 0.93),
                      (0.42, 0.50, 0.37), (0.30, 0.40, 0.48), (0.42, 0.43, 0.42), (0.55, 0.52, 0.50), (0.62, 0.57, 0.47)])
WALL2_LAYER = [2, 0, 2, 4, 4, 0, 0, 4, 4, 0, 0, 0, 0, 3, 3, 0]
WALL2_TINT = [0.90, 0.85, 0.80, 0.95, 0.62, 0.80, 0.80, 0.85, 0.85, 0.75, 0.75, 0.75, 0.75, 0.8, 0.8, 0.8]
ROOF_LAYER = [9, 8, 8, 8, 10]
ROOF_TINT = np.array([(0.92, 0.92, 0.94), (0.88, 0.80, 0.78), (0.50, 0.46, 0.46), (0.52, 0.46, 0.42), (0.80,) * 3])
TRIM_TINT = np.array([(0.95,) * 3, (0.88, 0.80, 0.62), (0.09, 0.16, 0.10), (0.055,) * 3, (0.30, 0.38, 0.42), (0.20, 0.11, 0.06), (0.26, 0.05, 0.05), (0.62, 0.64, 0.62)])
DOOR_TINT = np.array([(0.07, 0.13, 0.09), (0.30, 0.05, 0.05), (0.05, 0.10, 0.20), (0.05,) * 3, (0.22, 0.12, 0.06), (0.70, 0.68, 0.62), (0.32, 0.40, 0.36), (0.42, 0.26, 0.06), (0.16, 0.22, 0.28), (0.24, 0.14, 0.20), (0.12, 0.24, 0.24), (0.34, 0.20, 0.10)])
PAINT_TINT = np.array([(0.42, 0.43, 0.44), (0.055, 0.06, 0.065), (0.62, 0.62, 0.60), (0.24, 0.035, 0.03), (0.045, 0.085, 0.17), (0.06, 0.12, 0.09), (0.28, 0.27, 0.22), (0.16, 0.17, 0.19), (0.09, 0.17, 0.24), (0.45, 0.36, 0.20), (0.20, 0.10, 0.06), (0.30, 0.33, 0.30)])
ACCENT_TINT = np.array([(0.030, 0.085, 0.052), (0.17, 0.026, 0.024), (0.028, 0.055, 0.12), (0.035,) * 3, (0.36, 0.28, 0.15), (0.055, 0.105, 0.12), (0.24, 0.225, 0.20), (0.085, 0.030, 0.055)])


def layer_means():
    a = lin(np.array(Image.open(os.path.join(ROOT, "textures/world/structure_albedo.webp")).convert("RGB").resize((512, 1024), Image.BOX), np.float32) / 255)
    return np.array([a[(i // 4) * 128:(i // 4) * 128 + 128, (i % 4) * 128:(i % 4) * 128 + 128].mean((0, 1)) for i in range(32)])


def colours(code, tint, look, mean):
    """Linear colour of each vertex, the way shade_face() would average out."""
    wall, roof, trim, door, seed = int(look[0]) & 15, min(int(look[1]), 4), int(look[2]) & 7, int(look[3]) % 12, look[4] / 255
    table = np.zeros((64, 3))
    table[:32] = mean
    table[32] = mean[WALL_LAYER[wall]] * WALL_TINT[wall]
    table[33] = mean[11 if roof == 4 and seed > 0.55 else ROOF_LAYER[roof]] * ROOF_TINT[roof]
    table[34] = mean[16] * TRIM_TINT[trim]
    table[35] = mean[16] * DOOR_TINT[door]
    table[36] = mean[WALL2_LAYER[wall]] * WALL2_TINT[wall]
    table[37] = mean[17] * PAINT_TINT[int(seed * 251) % 12] * 1.15
    table[38] = mean[16] * ACCENT_TINT[int(seed * 251) & 7]
    fixed = {40: (0.030, 0.034, 0.038), 41: (0.3, 0.29, 0.26), 42: (0.12, 0.11, 0.09), 43: (0.02,) * 3, 44: (0.30,) * 3, 45: (0.022,) * 3, 46: (0.12, 0.02, 0.015), 47: (0.012,) * 3, 48: (0.03, 0.04, 0.03), 49: (0.4, 0.42, 0.42), 50: (0.15,) * 3, 51: (0.25,) * 3}
    c = np.where((code < 39)[:, None], table[np.minimum(code, 63)] * tint, 0)
    for k, v in fixed.items():
        c[code == k] = v
    return c * 0.95


def main():
    mean = layer_means()
    kit = {}
    for g in GROUPS:
        kit.update(pickle.load(open(cache_path(f"kit_{g}.pkl"), "rb")))
    o = np.load(cache_path("s8_objects.npz"))
    X, look, kind, names, nb = o["xform"], o["look"], o["kind"], o["names"], int(o["buildings"])
    ready = {}
    for k in range(nb):
        m = kit[str(names[k])]
        lists = m["lists"]
        idx = lists[-1] if len(lists[-1]) else lists[0]
        use, inv = np.unique(idx, return_inverse=True)
        ready[k] = (m["P"][use], m["N"][use], m["U2"][use], m["C"][use], inv.reshape(-1, 3), (m["P"].min(0) + m["P"].max(0)) / 2)
    tiles = {}
    for i in np.nonzero(kind < nb)[0]:
        P, N, U2, C, T, mid = ready[kind[i]]
        M = X[i].reshape(3, 4)
        w = P @ M[:, :3].T + M[:, 3]
        n = N @ M[:, :3].T
        c = M[:, :3] @ mid + M[:, 3]
        key = int((c[2] + HALF) // TILE) * 16 + int((c[0] + HALF) // TILE)
        corner = np.array([key % 16 * TILE - HALF, 0, key // 16 * TILE - HALF])
        code = np.round(U2[:, 0]).astype(int)
        col = colours(code, C[:, :3], look[i], mean) * (0.55 + 0.45 * C[:, 3:4])
        rgba = np.column_stack([np.sqrt(np.clip(col, 0, 1)) * 255, np.where(code == 40, 255, 0)])
        t = tiles.setdefault(key, [[], [], [], [], [], [], 0])
        k = len(w)
        t[0].append(w - corner); t[1].append(n)
        t[2].append(np.tile([float(i), c[1]], (k, 1))); t[3].append(np.tile([c[0] - corner[0], c[2] - corner[2]], (k, 1)))
        t[4].append(np.round(rgba).astype(np.uint8)); t[5].append(T + t[6])
        t[6] += k
    out = {k: [meshpack.surface(np.vstack(t[0]), np.vstack(t[5]), np.vstack(t[1]), np.vstack(t[2]), np.vstack(t[3]), np.vstack(t[4]))] for k, t in tiles.items()}
    log("far tiles", len(out), "triangles", sum(len(s[0]["idx"]) // 3 for s in out.values()), "largest", max(len(s[0]["idx"]) // 3 for s in out.values()), "buildings", int((kind < nb).sum()))
    meshpack.write("far_town", out, "res://models/world/kit/far_town.res", compress=False)


if __name__ == "__main__":
    main()
