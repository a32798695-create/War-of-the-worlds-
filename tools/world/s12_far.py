"""Step 12: buildings and vehicles for the distance and for every shadow. Each one is boiled
down to its walls and roofs; windows become a pattern that the shader draws. Merged into one
mesh per 128 m tile, and per 1024 m for the far distance.   -> res://models/world/kit/horizon.res

h_: 128 m tiles, second level without small parts. x_: 1024 m tiles, second level with the
largest faces only. s_: 256 m tiles of plain shapes that throw the shadows.

Vertex data: UV window field across and up, UV2 (object row, map cell of 64 m + 16384 * pattern),
COLOR square root of the colour, alpha the share of lit rooms (kit/panes.py), 1 for a pane that is
modelled: UV then holds its room and that share. Pattern: columns | rows << 5 | width << 8;
in s_ tiles the step back in centimetres instead, see caster.gdshader."""
import pickle

import bpy  # before bmesh
import bmesh
import numpy as np
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw
from scipy.spatial import cKDTree

import meshpack
from common import *
from kit.panes import LIT, grid, numbers, pieces, windows

TILE, SHADE, WIDE = 128.0, 256.0, 1024.0
GROUPS = "homes shops farm industry ruins vehicles props country".split()
# Things other than buildings that show from afar.
ALSO = ["car", "van", "pickup", "utility", "truck", "bus", "tractor", "trailer", "wagon_open", "wagon_tank", "wagon_flat", "container", "coal_heap", "gravel_heap", "scrap_heap", "muck_heap", "bale_round", "bale_square", "platform", "lychgate", "sail_boat", "tent", "hop_row", "container_stack", "container_pair", "semi_box", "semi_flat", "spoil_heap"]
VEHICLES = ALSO[:11]
# Name -> how much the top is drawn in, across and along.
BLOCKS = {"bale_round": (0.0, 0.36), "bale_square": (0.03, 0.03), "hop_row": (0.0, 0.08), "muck_heap": (0.9, 0.9)}
CARS = ["car_a", "car_b", "car_c"]
UP = np.array([0.0, 1.0, 0.0])
# Share of its field that a window fills, by class.
WIDTHS = np.array([0.30, 0.45, 0.62, 0.84])
# So far, in metres, the corners of a shape that throws a shadow step back into the body.
STEP = 0.14
# A sheet without any inside goes this far away from the light instead.
AWAY = 0.09
# Where the light comes from when two shapes are compared.
SUNS = [(-0.6, 0.5, 0.63), (0.6, 0.5, 0.63), (0.6, 0.5, -0.63), (-0.6, 0.5, -0.63), (0.1, 0.99, 0.1), (0.8, 0.25, 0.1)]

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
FREIGHT_TINT = np.array([(0.21, 0.065, 0.04), (0.075, 0.13, 0.20), (0.34, 0.215, 0.075), (0.075, 0.13, 0.085), (0.25, 0.26, 0.26), (0.125, 0.075, 0.05), (0.40, 0.39, 0.35), (0.06, 0.165, 0.165)])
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
    freight = code % 64 == 54
    c[freight] = FREIGHT_TINT[((int(look[4]) * 5 >> 2) + code[freight] // 64) & 7] * tint[freight]
    for k, v in fixed.items():
        c[code == k] = v
    return c * 0.95

def massing(m):
    """Walls and roofs of the coarsest level, with window fields. Returns the arrays and,
    per triangle, whether it is big enough for the far distance."""
    T = np.asarray(m["lists"][3]).reshape(-1, 3)
    P, code = m["P"], np.round(m["U2"][T[:, 0], 0]).astype(int)
    area = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) / 2
    lab = pieces(T, len(P))
    wins, number = windows(m), numbers(m)
    used = np.zeros(len(wins), bool)
    out, big = [], []
    for l in np.unique(lab):
        sel = lab == l
        t, c, a = T[sel], code[sel][0], area[sel].sum()
        v, inv = np.unique(t, return_inverse=True)
        p, n = P[v], m["N"][v]
        if a < 0.45 or (c in (34, 35, 41, 42, 45, 46) and a < 6.0) or (c == 40 and a < 4.0):
            continue
        uv, pattern, share = np.zeros((len(v), 2)), 0, 0.0
        flat = np.abs(n - n[0]).max() < 0.05 and abs(n[0, 1]) < 0.3
        if flat and c != 40 and wins:
            u = np.cross(UP, n[0])
            pu, pv = p @ u, p[:, 1]
            found = grid(p, n[0], wins)
            if found:
                hit, cu, cv = found
                used[hit] = True
                share = LIT[wins[hit[0]][4]]
                w, h = np.mean([wins[i][2] for i in hit]), np.mean([wins[i][3] for i in hit])
                step = (cu[-1] - cu[0]) / (len(cu) - 1) if len(cu) > 1 else w / 0.45
                kind = int(np.argmin(np.abs(WIDTHS - w / step)))
                step = step if len(cu) > 1 else w / WIDTHS[kind]
                rise = (cv[-1] - cv[0]) / (len(cv) - 1) if len(cv) > 1 else h / 0.55
                uv = np.column_stack([(pu - cu[0]) / step + 0.5, (pv - cv[0]) / rise + 0.5])
                pattern = min(len(cu), 31) | min(len(cv), 7) << 5 | kind << 8
        elif c == 40:
            if any(np.linalg.norm(q - p.mean(0)) < 0.5 and used[i] for i, (q, *_) in enumerate(wins)):
                continue
            # A pane on its own: its room and how likely that is lit.
            uv = np.tile([number[v[0]] // 16, LIT[min(int(round(m["U2"][v[0], 1])), 9)]], (len(v), 1))
        out.append((p, n, uv, np.full(len(v), c), m["C"][v], inv.reshape(-1, 3), np.full(len(v), pattern), np.full(len(v), share)))
        big += [a > 5.0 and c not in (36, 40)] * len(t)
    # Panes that already show as part of a wall's pattern are not drawn again.
    keep = [not (o[3][0] == 40 and any(np.linalg.norm(q - o[0].mean(0)) < 0.6 and used[i] for i, (q, *_) in enumerate(wins))) for o in out]
    big = np.array([b for o, k, bs in zip(out, keep, np.split(np.array(big), np.cumsum([len(o[5]) for o in out])[:-1])) if k for b in bs])
    return join([o for o, k in zip(out, keep) if k]), big


def sheets(P, T, tol=0.004):
    """Cloth and tin are two faces back to back in one place. Returns the triangles without the second
    of each such pair and the points in which a sheet lies."""
    if not len(T):
        return T, np.zeros((0, 3))
    f = np.cross(P[T[:, 2]] - P[T[:, 0]], P[T[:, 1]] - P[T[:, 0]])
    size = np.linalg.norm(f, axis=1)
    f /= np.maximum(size, 1e-9)[:, None]
    tree = BVHTree.FromPolygons(P.tolist(), T.tolist())
    gone, thin = np.zeros(len(T), bool), []
    for i in np.argsort(size):
        if size[i] < 1e-6:
            continue
        behind = []
        for w in ((0.34, 0.33, 0.33), (0.8, 0.1, 0.1), (0.1, 0.8, 0.1), (0.1, 0.1, 0.8)):
            q = np.array(w) @ P[T[i]]
            behind.append([j for _, _, j, _ in tree.find_nearest_range(q.tolist(), tol) if f[j] @ f[i] < -0.99 and not gone[j]])
        if all(behind):
            gone[i] = True
            thin.append(P[T[i]])
            thin.extend(P[T[j]] for b in behind for j in b)
    return T[~gone], np.vstack(thin) if thin else np.zeros((0, 3))


def hull(P, T, weld=0.02):
    """Triangles as a shape that only throws a shadow: welded, coplanar neighbours joined. The last
    array says how many centimetres each corner may step back into the body, see caster.gdshader."""
    T, thin = sheets(np.asarray(P, float), T)
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in P]
    for t in T:
        if len({*t}) == 3 and np.linalg.norm(np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])) > 1e-6:
            try:
                bm.faces.new([v[i] for i in t])
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=weld)
    bmesh.ops.dissolve_limit(bm, angle_limit=np.radians(4), use_dissolve_boundaries=False, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if not q.link_faces], context="VERTS")
    bm.verts.index_update()
    pos = np.array([q.co[:] for q in bm.verts], np.float32).reshape(-1, 3)
    idx = np.array([[q.index for q in f.verts] for f in bm.faces], np.int32).reshape(-1, 3)
    bm.free()
    nrm, room = np.zeros_like(pos), np.full(len(pos), STEP)
    # Seen from outside the corners go round clockwise.
    face = np.cross(pos[idx[:, 2]] - pos[idx[:, 0]], pos[idx[:, 1]] - pos[idx[:, 0]])
    for k in range(3):
        np.add.at(nrm, idx[:, k], face)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
    if len(idx):
        # Not through the other side of a post or a board.
        tree = BVHTree.FromPolygons(pos.tolist(), idx.tolist())
        inward = -face / np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-9)
        for t, n, q in zip(idx, inward, pos[idx]):
            for w in ((0.34, 0.33, 0.33), (0.7, 0.15, 0.15), (0.15, 0.7, 0.15), (0.15, 0.15, 0.7)):
                hit = tree.ray_cast((np.array(w) @ q + n * 0.002).tolist(), n.tolist(), 1.0)
                if hit[3] is not None:
                    room[t] = np.minimum(room[t], 0.4 * hit[3])
        # A sheet has no inside at all.
        if len(thin):
            room[cKDTree(thin).query(pos, distance_upper_bound=weld * 1.5)[0] < weld * 1.5] = 0.0
    return pos, nrm, idx, np.floor(room * 100).astype(int)


def cast(H, sun):
    """Where the corners stand while the shadows are drawn (caster.gdshader)."""
    pos, nrm, _, room = H
    inside = room[:, None] * 0.01
    return pos - nrm * inside - np.asarray(sun, float) / np.linalg.norm(sun) * np.maximum(AWAY - 0.65 * inside, 0.0)


def light_errors(m, H, n=600):
    """How much of what the sun hits is dark all the same, and how much of what lies in the shade is
    lit: shares of the surface, for the worst direction of the light. Surfaces with something right
    in front of them do not count, nor the shade of anything nearer than half a metre."""
    T = np.asarray(m["lists"][0]).reshape(-1, 3)
    glass = np.isin(np.round(m["U2"][T[:, 0], 0]).astype(int), (40, 41, 48, 49))
    P = np.asarray(m["P"], float)
    f = np.cross(P[T[:, 2]] - P[T[:, 0]], P[T[:, 1]] - P[T[:, 0]])
    size = np.linalg.norm(f, axis=1) / 2
    rng = np.random.default_rng(5)
    pick = rng.choice(len(T), n, p=np.where(glass, 0, size) / np.where(glass, 0, size).sum())
    w = rng.dirichlet((1, 1, 1), n)
    at, up = np.einsum("ij,ijk->ik", w, P[T[pick]]), f[pick] / np.maximum(2 * size[pick], 1e-9)[:, None]
    true = BVHTree.FromPolygons(P.tolist(), T[~glass].tolist())
    free = np.array([y > 0 and true.ray_cast(q, u, 0.25)[3] is None for y, q, u in zip(at[:, 1], (at + up * 0.01).tolist(), up.tolist())])
    at, up = (at + up * 0.03)[free], up[free]
    dark, leak = 0.0, 0.0
    for s in SUNS:
        d = np.asarray(s, float) / np.linalg.norm(s)
        ours = BVHTree.FromPolygons(cast(H, d).tolist(), H[2].tolist())
        hits = [(true.ray_cast(q, d.tolist(), 60.0)[3], ours.ray_cast(q, d.tolist(), 60.0)[3]) for q in at[up @ d > 0.12].tolist()]
        dark = max(dark, sum(a is None and b is not None for a, b in hits) / len(at))
        leak = max(leak, sum(a is not None and a > 0.5 and b is None for a, b in hits) / len(at))
    return dark, leak


def outline(P, T, sun, box=None, n=128):
    """What of the light from there the triangles stop, as a mask."""
    d = np.asarray(sun, float) / np.linalg.norm(sun)
    u = np.cross(UP, d)
    u /= np.linalg.norm(u)
    q = np.column_stack([P @ u, P @ np.cross(d, u)])
    lo, hi = box or (q.min(0), q.max(0))
    picture = Image.new("L", (n + 1, n + 1))
    pen = ImageDraw.Draw(picture)
    for t in np.round((q - lo) / (hi - lo).max() * n)[T] if len(T) else ():
        pen.polygon([tuple(c) for c in t], fill=1, outline=1)
    return np.array(picture, bool), (lo, hi)


def shade(m, walls, name):
    """The plainest shape that stops as much light as the building itself, but for one part in
    sixteen: its large faces, or one of its coarser levels without the glass."""
    best, least = None, 9.0
    every = np.asarray(m["lists"][0]).reshape(-1, 3)
    true = [outline(m["P"], every, s) for s in SUNS]
    for level in ("walls", 3, 2, 1):
        if level == "walls":
            H = hull(*walls)
        else:
            T = np.asarray(m["lists"][level]).reshape(-1, 3)
            H = hull(m["P"], T[~np.isin(np.round(m["U2"][T[:, 0], 0]).astype(int), (40, 41))])
        if len(H[2]) > 1000:
            break
        miss = max((a & ~outline(H[0], H[2], s, box)[0]).sum() / a.sum() for s, (a, box) in zip(SUNS, true))
        if best is None or miss < least - 0.02:
            best, least, found = H, miss, level
        if miss < 0.062:
            break
    if least > 0.10:
        log(f"  {name:16s} shadow from level {found} misses {100 * least:.0f} %")
    return best


def core(m):
    """A heap for its own shadow: the second level drawn in a little. A coarser one, or a box, would
    look out of the hollows of the round heap that is seen and darken them."""
    use, tris = np.unique(np.asarray(m["lists"][1]), return_inverse=True)
    return np.asarray(m["P"][use], float) * 0.965, tris.reshape(-1, 3)


def join(parts):
    base, cols = 0, [[] for _ in parts[0]]
    for o in parts:
        for i in range(len(cols)):
            cols[i].append(o[i] + base if i == 5 else o[i])
        base += len(o[0])
    return [np.concatenate(c) for c in cols]


def box(lo, hi, code, tint, taper=(0.0, 0.0), top=None):
    """Five faces; the top may be drawn in by taper (x, z)."""
    (a, b, c), (d, e, f) = lo, hi
    tx, tz = taper
    q = np.array([(a, b, c), (d, b, c), (d, b, f), (a, b, f), (a + tx, e, c + tz), (d - tx, e, c + tz), (d - tx, e, f - tz), (a + tx, e, f - tz)], float)
    out = []
    for ids, cc in (((1, 0, 4, 5), code), ((2, 1, 5, 6), code), ((3, 2, 6, 7), code), ((0, 3, 7, 4), code), ((5, 4, 7, 6), top or code)):
        p = q[list(ids)]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        n = -n / np.linalg.norm(n)
        t = np.array([(0, 1, 2), (0, 2, 3)])
        if n @ (p.mean(0) - q.mean(0)) < 0:
            n, t = -n, t[:, ::-1]
        out.append((p, np.tile(n, (4, 1)), np.zeros((4, 2)), np.full(4, cc), np.tile([*tint, 0.9], (4, 1)), t, np.zeros(4, int), np.zeros(4)))
    return out


def vehicle(m):
    """A body and a glazed cabin."""
    t = np.unique(np.asarray(m["lists"][3]))
    P, code = m["P"][t], np.round(m["U2"][t, 0]).astype(int)
    lo, hi = P.min(0), P.max(0)
    paint = m["C"][t][code == 37]
    tint = np.median(paint[:, :3], 0) if len(paint) else (1, 1, 1)
    base = 37 if len(paint) else int(np.bincount(code).argmax())
    glass = P[code == 43]
    if len(glass) == 0 or hi[1] > 2.6:
        return join(box((lo[0], 0.4, lo[2]), hi, base, tint))
    y = glass[:, 1].min()
    cab = P[P[:, 1] > y + 0.12]
    parts = box((lo[0], 0.22, lo[2]), (hi[0], y, hi[2]), base, tint)
    parts += box((cab[:, 0].min(), y, max(cab[:, 2].min() - 0.35, lo[2])), (cab[:, 0].max(), hi[1], min(cab[:, 2].max() + 0.3, hi[2])), 43, (1, 1, 1), (0.14, 0.42), base)
    return join(parts)


def block(m, taper):
    """One tapered box in the main colour, for small things that stand about in hundreds."""
    t = np.unique(np.asarray(min((l for l in m["lists"] if len(l)), key=len)))
    P, code = m["P"][t], np.round(m["U2"][t, 0]).astype(int)
    base = int(np.bincount(code).argmax())
    lo, hi = P.min(0), P.max(0)
    return join(box((lo[0], max(lo[1], 0.0), lo[2]), hi, base, m["C"][t][code == base][:, :3].mean(0), taper))


def own_colour(u2):
    """Material codes; freight has its step to another colour in the bits above."""
    code = np.round(u2[:, 0]).astype(int)
    return np.where(code == 54, code + 64 * (np.round(u2[:, 1]).astype(int) >> 1), code)


def main():
    mean = layer_means()
    kit = {}
    for g in GROUPS:
        kit.update(pickle.load(open(cache_path(f"kit_{g}.pkl"), "rb")))
    o = np.load(cache_path("s8_objects.npz"))
    X, look, kind, names, nb = o["xform"], o["look"], o["kind"], [str(n) for n in o["names"]], int(o["buildings"])
    ready = {}
    for k, name in enumerate(names):
        if k >= nb and name not in ALSO:
            continue
        for v in (CARS if name == "car" else [name]):
            m = kit[v]
            if k >= nb:
                if name in VEHICLES:
                    a = vehicle(m)
                elif name in BLOCKS:
                    a = block(m, BLOCKS[name])
                else:
                    t = np.asarray(min((l for l in m["lists"] if len(l)), key=len)).reshape(-1, 3)
                    u, inv = np.unique(t, return_inverse=True)
                    a = [m["P"][u], m["N"][u], np.zeros((len(u), 2)), own_colour(m["U2"][u]), m["C"][u], inv.reshape(-1, 3), np.zeros(len(u), int), np.zeros(len(u))]
                b = np.zeros(len(a[5]), bool)
            else:
                a, b = massing(m)
            size = np.linalg.norm(np.cross(a[0][a[5][:, 1]] - a[0][a[5][:, 0]], a[0][a[5][:, 2]] - a[0][a[5][:, 0]]), axis=1) / 2
            huge = b & (size > 7.0)
            heap = name.endswith("_heap")
            H = shade(m, (a[0], a[5][b]), v) if k < nb else hull(*core(m)) if heap else hull(a[0], a[5])
            # Which side of a face is out follows from the normals of the source.
            ready.setdefault(k, []).append((a, b, huge if huge.sum() > 3 else b, H))
            if k < nb or heap:
                dark, leak = light_errors(m, H)
                log(f"  {v:16s} {len(m['lists'][3]):5d} -> {len(a[5]):4d}, far {int(b.sum()):4d}, farther {int(huge.sum()):4d}, shadow {len(H[2]):4d} (wrongly dark {100 * dark:2.0f} %, lit {100 * leak:2.0f} %), window fields {len(np.unique(a[6][a[6] > 0]))}")
    tiles = {}
    count = {}
    for i in range(len(kind)):
        if kind[i] not in ready:
            continue
        (P, N, UV, code, C, T, pat, share), big, huge, (hp, hn, ht, room) = ready[kind[i]][int(look[i, 4]) % len(ready[kind[i]])]
        M = X[i].reshape(3, 4)
        w = P @ M[:, :3].T + M[:, 3]
        n = N @ np.linalg.inv(M[:, :3])
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        x, z = M[0, 3] + HALF, M[2, 3] + HALF
        cell = int(z // 64) * 128 + int(x // 64)
        col = colours(code, C[:, :3], look[i], mean) * (0.55 + 0.45 * C[:, 3:4])
        rgba = np.round(np.column_stack([np.sqrt(np.clip(col, 0, 1)) * 255, np.where(code == 40, 255, share * 255)])).astype(np.uint8)
        turn = np.linalg.inv(M[:, :3])
        none = np.zeros(len(T), bool)
        for tag, size, t, less in (("h", TILE, T, big if kind[i] < nb else ~none), ("x", WIDE, T[big] if kind[i] < nb else T[:0], huge[big]), ("s", SHADE, ht, None)):
            if not len(t):
                continue
            side = int(2 * HALF / size)
            key = f"{tag}_{int(z // size) * side + int(x // size)}"
            corner = np.array([x // size * size - HALF, 0, z // size * size - HALF])
            if tag == "s":
                s = tiles.setdefault(key, [[], [], [], [], 0])
                q = hn @ turn
                s[0].append(hp @ M[:, :3].T + M[:, 3] - corner); s[1].append(q / np.linalg.norm(q, axis=1, keepdims=True))
                s[2].append(np.column_stack([np.full(len(hp), float(i)), cell + 16384.0 * room]))
                s[3].append(t + s[4])
                s[4] += len(hp)
                count[tag] = count.get(tag, 0) + len(t)
                continue
            v, inv = np.unique(t, return_inverse=True)
            s = tiles.setdefault(key, [[], [], [], [], [], [], 0, []])
            s[7].append(inv.reshape(-1, 3)[less] + s[6])
            s[0].append(w[v] - corner); s[1].append(n[v]); s[2].append(UV[v])
            s[3].append(np.column_stack([np.full(len(v), float(i)), cell + 16384.0 * pat[v]]))
            s[4].append(rgba[v]); s[5].append(inv.reshape(-1, 3) + s[6])
            s[6] += len(v)
            count[tag] = count.get(tag, 0) + len(t)
            count[tag + " less"] = count.get(tag + " less", 0) + int(less.sum())
    out = {}
    for k, t in tiles.items():
        if k[0] == "s":
            out[k] = [meshpack.surface(np.vstack(t[0]), np.vstack(t[3]), np.vstack(t[1]), uv2=np.vstack(t[2]))]
        else:
            less = np.vstack(t[7])
            out[k] = [meshpack.surface(np.vstack(t[0]), np.vstack(t[5]), np.vstack(t[1]), np.vstack(t[2]), np.vstack(t[3]), np.vstack(t[4]), lods=[(1.0, less)] if 0 < len(less) < sum(len(q) for q in t[5]) else [])]
    log("tiles", len(out), "triangles", count, "largest", {k: max(len(s[0]["idx"]) // 3 for q, s in out.items() if q[0] == k) for k in "hxs"})
    meshpack.write("horizon", out, "res://models/world/kit/horizon.res", compress=False)


if __name__ == "__main__":
    main()
