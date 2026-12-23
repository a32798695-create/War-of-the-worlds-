"""Garments of our own, cut from and sewn onto the fitted ones: hi-vis vest, long coats, scarf, apron, hood, boots;
and cloth patterns that no source picture has. Metres, y up, figures look along +Z."""
import numpy as np

from .bodies import cut, luminance
from .figure import Piece
from .source import BONE_INDEX as B
from .source import vertex_normals

# Zone of what is special about an outfit: scarf, vest, apron, tie. Zone 7 is the hat, which belongs to the head.
ACCENT = 8
TRUNK = [B[n] for n in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "clavicle_l", "clavicle_r")]


# -- cutting and sewing --------------------------------------------------------------------------

def trunk_share(piece):
    return piece.weights[:, TRUNK].sum(1)


def outward(piece):
    """Normals that do not split at doubled vertices."""
    _, same = np.unique(np.round(piece.verts, 4), axis=0, return_inverse=True)
    same = same.reshape(-1)
    n = vertex_normals(piece.verts, piece.tris)
    total = np.zeros((same.max() + 1, 3))
    np.add.at(total, same, n)
    n = total[same]
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def puffed(piece, out, name=None):
    """The same piece, a little wider."""
    return Piece(piece.kind, piece.verts + outward(piece) * out, piece.tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, name or piece.name)


def vest(over, out=0.014, hem=0.90, neck=1.425):
    """A sleeveless layer over whatever covers the trunk (one or two pieces)."""
    share = trunk_share(over)
    mid = over.verts[over.tris].mean(1)
    keep = (share[over.tris].min(1) > 0.5) & (mid[:, 1] > hem) & (mid[:, 1] < neck) & (np.abs(mid[:, 0]) < 0.205)
    piece = puffed(cut(over, keep, "vest"), out)
    piece.picture = piece.normal = None
    return piece


def _border(tris, verts):
    """Directed border edges of a mesh, vertices at the same place taken as one."""
    _, same = np.unique(np.round(verts, 4), axis=0, return_inverse=True)
    same = same.reshape(-1)
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    key = np.sort(same[e], 1)
    _, first, count = np.unique(key, axis=0, return_index=True, return_counts=True)
    return e[first[count == 1]]


def cropped(piece, height, above=True, name=None):
    """What lies above (or below) a height, with a straight edge there."""
    mid = piece.verts[piece.tris][:, :, 1].mean(1)
    out = cut(piece, mid > height if above else mid < height, name)
    rim = np.unique(_border(out.tris, out.verts))
    v = out.verts
    near = np.zeros(len(v), bool)
    near[rim] = np.abs(v[rim, 1] - height) < 0.075
    over = v[:, 1] < height if above else v[:, 1] > height
    v[near | over, 1] = height
    return out


def around(pieces, height, angles, middle):
    """Distance of the outermost cloth from the middle, seen from every side at one height."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    verts = np.concatenate([p.verts for p in pieces])
    start = np.cumsum([0] + [len(p.verts) for p in pieces])
    tree = BVHTree.FromPolygons(verts.tolist(), np.concatenate([p.tris + s for p, s in zip(pieces, start)]).tolist())
    out = np.zeros(len(angles))
    for i, a in enumerate(angles):
        way = np.array([np.sin(a), 0.0, np.cos(a)])
        hit = tree.ray_cast(Vector(middle + way * 0.6 + (0, height, 0)), Vector(-way), 0.6)
        out[i] = 0.6 - hit[3] if hit[0] is not None else 0.0
    return out


def lengthened(piece, to_y, flare=0.05, rows=4, from_y=1.0, under=()):
    """A coat out of a jacket: cut it at from_y and sew on a skirt that goes round hips and legs down to to_y."""
    lower = [piece, *under]
    top = cropped(piece, from_y, True)
    edges = _border(top.tris, top.verts)
    a, b = top.verts[edges[:, 0]], top.verts[edges[:, 1]]
    on_rim = (np.abs(a[:, 1] - from_y) < 1e-4) & (np.abs(b[:, 1] - from_y) < 1e-4) & (trunk_share(top)[edges[:, 0]] > 0.8)
    hem = edges[on_rim]
    used, number = np.unique(hem, return_inverse=True)
    number = number.reshape(-1, 2)
    start = top.verts[used]
    middle = np.array([0.0, 0.0, 0.5 * (start[:, 2].min() + start[:, 2].max())])
    angle = np.arctan2(start[:, 0], start[:, 2] - middle[2])
    first_r = np.hypot(start[:, 0], start[:, 2] - middle[2])
    fine = np.linspace(-np.pi, np.pi, 72, endpoint=False)
    legs = np.zeros((len(used), top.weights.shape[1]))
    left = np.clip(0.5 + start[:, 0] / 0.17, 0, 1)
    left = left * left * (3 - 2 * left)
    legs[:, B["thigh_l"]], legs[:, B["thigh_r"]] = left, 1 - left
    hips = np.zeros_like(legs)
    hips[:, B["pelvis"]] = 1.0
    n_old, verts, weights, tris = len(top.verts), [top.verts], [top.weights], [top.tris]
    ring, last = [used], np.zeros(72)
    for r in range(1, rows + 1):
        t = r / rows
        y = from_y + (to_y - from_y) * t
        reach = around(lower, y, fine, middle)
        # Cloth hangs over hollows: every place is at least as far out as the mean of its neighbours, and never
        # farther in than the cloth above it.
        for _ in range(10):
            reach = np.maximum(reach, 0.5 * (np.roll(reach, 1) + np.roll(reach, -1)))
        reach = np.maximum(reach + 0.014 + flare * t, last)
        last = reach
        want = np.interp(angle, np.append(fine, np.pi), np.append(reach, reach[0]))
        # The front edges stay a little apart in depth, the way the jacket overlaps.
        want = np.maximum(want, first_r * (1.0 - 0.0 * t))
        v = np.stack([np.sin(angle) * want, np.full(len(used), y), np.cos(angle) * want + middle[2]], 1)
        share = 0.72 * np.clip((0.93 - y) / 0.25, 0, 1)
        stay = np.clip((from_y - y) / 0.12, 0, 1)
        verts.append(v)
        weights.append((top.weights[used] * (1 - stay) + hips * stay) * (1 - share) + legs * share)
        ring.append(n_old + (r - 1) * len(used) + np.arange(len(used)))
    for r in range(rows):
        up, down = ring[r], ring[r + 1]
        i, k = number[:, 0], number[:, 1]
        tris.append(np.stack([up[k], up[i], down[i]], 1))
        tris.append(np.stack([up[k], down[i], down[k]], 1))
    tris, verts = np.concatenate(tris), np.concatenate(verts)
    # Cloth picture of the new part: round the body and down, a seam where the angle wraps.
    first = len(top.tris)
    fresh = tris[first:]
    turn = np.arctan2(verts[:, 0], verts[:, 2] - middle[2])
    uv = np.stack([turn * 0.19, verts[:, 1]], 1)
    here = turn[fresh]
    wraps = here.max(1) - here.min(1) > np.pi
    index = fresh.copy()
    index[wraps] = np.where(here[wraps] < 0, fresh[wraps] + len(verts), fresh[wraps])
    base = len(top.uvs)
    out = Piece(top.kind, verts, tris, np.concatenate([top.uvs, uv, uv + (2 * np.pi * 0.19, 0)]), np.concatenate([top.tri_uvs, index + base]),
                np.concatenate(weights), top.picture, None, top.cutoff, piece.name + "_long")
    out.fresh_from = first
    return out


def grid_piece(places, weights, name, two_sided=False, closed=False):
    """A piece from a grid of points (rows, columns, 3)."""
    rows, cols = places.shape[:2]
    verts = places.reshape(-1, 3)
    number = np.arange(rows * cols).reshape(rows, cols)
    right = np.roll(number, -1, 1) if closed else number[:, 1:]
    here = number if closed else number[:, :-1]
    a, b, c, d = here[:-1].ravel(), right[:-1].ravel(), right[1:].ravel(), here[1:].ravel()
    tris = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])
    along = np.concatenate([np.zeros((rows, 1)), np.linalg.norm(np.diff(places, axis=1), axis=2).cumsum(1)], 1).mean(0)
    down = np.concatenate([np.zeros((1, cols)), np.linalg.norm(np.diff(places, axis=0), axis=2).cumsum(0)], 0).mean(1)
    uv = np.stack([np.broadcast_to(along, (rows, cols)), np.broadcast_to(-down[:, None], (rows, cols))], -1).reshape(-1, 2)
    tri_uvs = tris.copy()
    if closed:
        extra = np.stack([np.full(rows, along[-1] + np.linalg.norm(places[:, -1] - places[:, 0], axis=1).mean()), -down], 1)
        uv = np.concatenate([uv, extra])
        last = np.isin(tris, number[:, 0]) & (np.isin(tris, number[:, -1]).any(1))[:, None]
        tri_uvs = np.where(last, rows * cols + tris // cols, tris)
    if two_sided:
        tris, tri_uvs = np.concatenate([tris, tris[:, ::-1]]), np.concatenate([tri_uvs, tri_uvs[:, ::-1]])
    return Piece("cloth", verts, tris, uv, tri_uvs, weights.reshape(-1, weights.shape[-1]), None, None, 0.0, name)


def facing_out(piece, middle):
    """Turn the triangles round if they look inwards."""
    n = np.cross(piece.verts[piece.tris[:, 1]] - piece.verts[piece.tris[:, 0]], piece.verts[piece.tris[:, 2]] - piece.verts[piece.tris[:, 0]])
    if (n * (piece.verts[piece.tris].mean(1) - middle)).sum() < 0:
        piece.tris, piece.tri_uvs = piece.tris[:, ::-1].copy(), piece.tri_uvs[:, ::-1].copy()
    return piece


def _weights(shape, **shares):
    out = np.zeros(shape + (len(B),))
    for name, value in shares.items():
        out[..., B[name]] = value
    return out


def long_skirt(trousers, to_y=0.36, waist=1.0, flare=0.075):
    """Falls from the hips of the trousers it is cut after, in soft folds down over the boots."""
    angles = np.linspace(-np.pi, np.pi, 44, endpoint=False)
    heights = np.array([waist, 0.955, 0.905, 0.84, 0.76, 0.66, 0.55, 0.45, to_y])
    belt = trousers.verts[np.abs(trousers.verts[:, 1] - waist) < 0.03]
    middle = np.array([0.0, 0.0, 0.5 * (belt[:, 2].min() + belt[:, 2].max())])
    places, last = np.zeros((len(heights), len(angles), 3)), 0.0
    for r, y in enumerate(heights):
        t = (waist - y) / (waist - to_y)
        reach = around([trousers], max(y, 0.5), angles, middle)
        for _ in range(14):
            reach = np.maximum(reach, 0.5 * (np.roll(reach, 1) + np.roll(reach, -1)))
        last = np.maximum(reach + 0.004 + flare * t, last)
        far = last * (1 + t * (0.035 * np.sin(8 * angles + 0.8) + 0.02 * np.sin(5 * angles)))
        places[r] = np.stack([np.sin(angles) * far, np.full(len(angles), y), np.cos(angles) * far + middle[2]], 1)
    x, y = places[..., 0], places[..., 1]
    left = np.clip(0.5 + x / 0.17, 0, 1)
    left = left * left * (3 - 2 * left)
    legs = 0.72 * np.clip((0.93 - y) / 0.25, 0, 1)
    low = 0.5 * np.clip((0.55 - y) / 0.15, 0, 1)
    weights = _weights(x.shape, pelvis=1 - legs, thigh_l=legs * (1 - low) * left, thigh_r=legs * (1 - low) * (1 - left),
                       calf_l=legs * low * left, calf_r=legs * low * (1 - left))
    return facing_out(grid_piece(places, weights, "long_skirt", closed=True), middle + (0, 0.7, 0))


def scarf(over, tail=0.34, size=1.0):
    """A wrap round the neck and one end hanging over the chest."""
    front = front_of(over)
    a = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    c = np.linspace(0, 2 * np.pi, 8, endpoint=False)
    ring = np.zeros((8, 20, 3))
    for i, t in enumerate(c):
        wide = 0.026 * size * (1.0 + 0.22 * np.sin(3 * a + 1.0))
        high = 0.043 * size * (1.0 + 0.15 * np.sin(2 * a))
        r = np.cos(t) * wide
        ring[i, :, 0] = np.sin(a) * (0.079 + r)
        ring[i, :, 2] = np.cos(a) * (0.083 + r) + 0.008
        ring[i, :, 1] = 1.452 + np.sin(t) * high - 0.022 * np.cos(a) + 0.008 * np.sin(5 * a)
    ring = np.concatenate([ring, ring[:1]], 0)
    wrap = facing_out_ring(grid_piece(ring, _weights((9, 20), neck_01=0.45, spine_03=0.55), "scarf", closed=True))
    n = 7
    y = np.linspace(1.425, 1.425 - tail, n)
    strip = np.zeros((n, 4, 3))
    for k, x in enumerate((0.018, 0.045, 0.072, 0.098)):
        strip[:, k, 0] = x + 0.012 * np.linspace(0, 1, n)
        strip[:, k, 1] = y
        strip[:, k, 2] = np.maximum(front(np.full(n, x), y) + 0.016, 0.0) + (0.006 if k in (1, 2) else 0.0)
    strip[0, :, 2] = np.maximum(strip[0, :, 2], 0.088)
    w = _weights((n, 4))
    share = np.clip((y - 1.10) / 0.2, 0, 1)[:, None]
    w[..., B["spine_03"]], w[..., B["spine_02"]] = share, 1 - share
    end = facing_out(grid_piece(strip, w, "scarf_end", two_sided=False), np.array([0.05, 1.25, -0.5]))
    return wrap, end


def facing_out_ring(piece):
    """A tube round the neck: outside is away from the circle inside the tube."""
    m = piece.verts[piece.tris].mean(1)
    circle = m * (1, 0, 1)
    circle = circle / np.maximum(np.linalg.norm(circle, axis=1, keepdims=True), 1e-9) * 0.081 + (0, 1.452, 0)
    n = np.cross(piece.verts[piece.tris[:, 1]] - piece.verts[piece.tris[:, 0]], piece.verts[piece.tris[:, 2]] - piece.verts[piece.tris[:, 0]])
    if (n * (m - circle)).sum() < 0:
        piece.tris, piece.tri_uvs = piece.tris[:, ::-1].copy(), piece.tri_uvs[:, ::-1].copy()
    return piece


def front_of(*pieces):
    """Function (x, y) -> z of the foremost cloth there."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    verts = np.concatenate([p.verts for p in pieces])
    start = np.cumsum([0] + [len(p.verts) for p in pieces])
    tree = BVHTree.FromPolygons(verts.tolist(), np.concatenate([p.tris + s for p, s in zip(pieces, start)]).tolist())

    def look(xs, ys):
        out = np.full(len(xs), 0.05)
        for i, (x, y) in enumerate(zip(xs, ys)):
            hit = tree.ray_cast(Vector((x, y, 1.0)), Vector((0, 0, -1.0)), 1.3)
            if hit[0] is not None:
                out[i] = hit[0][2]
        return out
    return look


def apron(top, trousers, low=0.52, waist=1.0, bib=1.27):
    """A bib apron: one panel in front, bound at the waist."""
    front = front_of(top, trousers)
    rows, cols = 15, 9
    y = np.linspace(bib, low, rows)
    half = np.where(y > waist + 0.03, 0.115, np.where(y > waist - 0.03, 0.17, 0.205))
    places = np.zeros((rows, cols, 3))
    for r in range(rows):
        x = np.linspace(-half[r], half[r], cols)
        z = front(x, np.full(cols, y[r]))
        # Cloth spans from thigh to thigh instead of dipping between them.
        for _ in range(4):
            z[1:-1] = np.maximum(z[1:-1], 0.5 * (z[:-2] + z[2:]))
        places[r] = np.stack([x, np.full(cols, y[r]), z + 0.013], 1)
    for r in range(1, rows):
        places[r, :, 2] = np.maximum(places[r, :, 2], places[r - 1, :, 2] - 0.02)
    w = _weights((rows, cols))
    left = np.clip(0.5 + places[..., 0] / 0.2, 0, 1)
    leg = np.clip((0.92 - places[..., 1]) / 0.2, 0, 1) * 0.75
    chest = np.clip((places[..., 1] - 1.0) / 0.25, 0, 1)
    w[..., B["thigh_l"]], w[..., B["thigh_r"]] = leg * left, leg * (1 - left)
    w[..., B["pelvis"]] = (1 - leg) * np.clip(1 - chest * 3, 0, 1)
    w[..., B["spine_03"]] = (1 - leg) * chest * np.clip(chest * 3, 0, 1)
    w[..., B["spine_02"]] = np.clip(1 - w.sum(-1), 0, 1)
    return facing_out(grid_piece(places, w, "apron"), np.array([0, 1.0, -0.5]))


def hood(size=1.0):
    """A hood that lies on the back."""
    a = np.radians(np.linspace(-118, 118, 17))
    c = np.linspace(0, 2 * np.pi, 9)
    out = np.zeros((9, 17, 3))
    thick = np.cos(a * 0.72)
    for i, t in enumerate(c):
        r = 0.082 + 0.036 * size * thick * (1 + np.cos(t)) * 0.9
        out[i, :, 0] = np.sin(a) * (r + 0.012)
        out[i, :, 2] = -np.cos(a) * r - 0.006
        out[i, :, 1] = 1.435 + 0.046 * size * (0.35 + thick) * np.sin(t) - 0.055 * thick * (1 + np.cos(t)) * 0.5 - 0.02 * (1 - thick)
    return facing_out_ring(grid_piece(out, _weights((9, 17), spine_03=0.85, neck_01=0.15), "hood"))


def boots(trousers, height=0.33, out=0.010):
    """Boot legs over the lower trousers."""
    piece = cropped(cropped(trousers, height, False), 0.05, True, "boot_legs")
    piece = puffed(piece, out)
    piece.picture = piece.normal = None
    return piece


# -- patterns --------------------------------------------------------------------------------------

def metres(piece):
    """Metres of cloth per unit of the piece's uvs."""
    e = piece.uvs[piece.tri_uvs]
    d1, d2 = e[:, 1] - e[:, 0], e[:, 2] - e[:, 0]
    flat = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]).sum()
    v = piece.verts[piece.tris]
    return np.sqrt(np.linalg.norm(np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]), axis=1).sum() / max(flat, 1e-9))


def grain(point, size, seed=0):
    """Random tone per little cell, -1..1."""
    cell = np.floor(point / size).astype(np.int64)
    h = (cell[:, 0] * 73856093 ^ cell[:, 1] * 19349663 ^ cell[:, 2] * 83492791 ^ (seed * 2654435761)) & 0xFFFFFF
    return ((h * 1103515245 + 12345) & 0xFFFF) / 32767.5 - 1.0


def folds(rgb, strength=1.0):
    """Light and shade of the source picture around 0.5, without its colours."""
    light = luminance(rgb)
    return np.clip(0.5 * (light / max(np.median(light), 1e-4)) ** strength, 0.12, 1.0)


def _done(tone, mask=None):
    tone = np.clip(tone, 0.03, 1.0)
    return np.repeat(tone[:, None], 3, 1).astype(np.float32), (np.zeros(len(tone)) if mask is None else np.clip(mask, 0, 1)).astype(np.float32)


def cloth(piece, kind="plain", strength=0.7, scale=1.0, soft=None):
    """Paint function: the folds of the source picture (when there is one) under a pattern of our own. The mask
    leads to the second colour of the part."""
    k = metres(piece)
    fresh = getattr(piece, "fresh_from", None)

    def paint(rgb, point, n, uv, t, b):
        tone = folds(rgb, strength) if piece.picture is not None else np.full(len(t), 0.5)
        if fresh is not None:
            tone = np.where(t >= fresh, 0.5, tone)
        u, v = (uv * k / scale).T
        if fresh is not None:
            new = t >= fresh
            u, v = np.where(new, uv[:, 0] / scale, u), np.where(new, uv[:, 1] / scale, v)
        mask = None
        if kind == "plaid":
            wide = lambda x, p, w: (np.abs((x / p) % 1.0 - 0.5) < w).astype(float)
            mask = 0.5 * wide(u, 0.075, 0.19) + 0.5 * wide(v, 0.075, 0.19)
            tone = tone * (1 - 0.28 * wide(u + 0.0375, 0.075, 0.03) - 0.28 * wide(v + 0.0375, 0.075, 0.03))
        elif kind == "tweed":
            zig = np.abs(((v + np.abs(((u / 0.028) % 1.0) - 0.5) * 0.022) / 0.011) % 1.0 - 0.5)
            tone = tone * (0.90 + 0.28 * zig + 0.10 * grain(point, 0.0035))
        elif kind == "wool":
            tone = tone * (1.0 + 0.09 * grain(point, 0.004) + 0.05 * grain(point, 0.012, 3))
        elif kind == "knit":
            rib = 0.5 + 0.5 * np.cos(2 * np.pi * u / 0.011)
            cable = 0.5 + 0.5 * np.cos(2 * np.pi * v / 0.007)
            tone = tone * (0.80 + 0.26 * rib * (0.75 + 0.25 * cable))
        elif kind == "cord":
            tone = tone * (0.84 + 0.24 * (0.5 + 0.5 * np.cos(2 * np.pi * u / 0.0085)))
        elif kind == "quilt":
            y = (point[:, 1] / 0.062) % 1.0
            puff = np.sin(np.pi * y)
            tone = tone * (0.72 + 0.38 * puff ** 0.6) * np.where(np.minimum(y, 1 - y) < 0.055, 0.62, 1.0)
        elif kind == "diamond":
            p, q = (u + v) / 0.062 % 1.0, (u - v) / 0.062 % 1.0
            edge = np.minimum(np.minimum(p, 1 - p), np.minimum(q, 1 - q))
            tone = tone * np.where(edge < 0.05, 0.6, 0.86 + 0.5 * edge)
        elif kind == "stripes":
            mask = (np.abs((point[:, 1] / 0.05) % 1.0 - 0.5) < 0.22).astype(float)
        elif kind == "fleece":
            tone = tone * (1.0 + 0.12 * grain(point, 0.0055) + 0.10 * grain(point, 0.016, 5))
        elif kind == "wax":
            tone = tone * (1.0 + 0.10 * np.sin(point[:, 1] * 37 + 9 * np.sin(point[:, 0] * 23)) * 0.5 + 0.05 * grain(point, 0.02, 2))
        return _done(tone, mask)
    return paint


def hi_vis(rgb, point, n, uv, t, b):
    """Bright cloth, grey bands that throw light back."""
    x, y = np.abs(point[:, 0]), point[:, 1]
    band = ((y > 0.985) & (y < 1.035)) | ((y > 1.13) & (y < 1.18)) | ((x > 0.088) & (x < 0.132) & (y >= 1.18))
    zip_line = (x < 0.006) & (point[:, 2] > 0)
    tone = np.where(band, 0.5 * (1 + 0.08 * grain(point, 0.006)), 0.5)
    return _done(np.where(zip_line, 0.12, tone), band.astype(float))


def rubber(rgb, point, n, uv, t, b):
    return _done(np.full(len(t), 0.5) * np.where(np.abs(point[:, 1] - 0.315) < 0.008, 0.7, 1.0))


def fringe(rgb, point, n, uv, t, b):
    """Scarf: wide stripes across, the second colour in every other one."""
    return _done(0.5 + 0.05 * grain(point, 0.004), ((point[:, 1] / 0.085) % 1.0 < 0.38).astype(float))
