"""Garments of our own, cut from and sewn onto the fitted ones: hi-vis vest, long coats, scarf, apron, hood, boots;
and cloth patterns that no source picture has. Metres, y up, figures look along +Z."""
import numpy as np

from .bodies import cut, luminance
from .figure import Piece
from .source import BONE_INDEX as B
from .source import vertex_normals

# Zone of what is special about an outfit: scarf, vest, apron, tie. Zone 7 is the hat, which belongs to the head.
ACCENT = 8
SLEEVE = [B[n] for n in ("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r")]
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


def vest(over, rig, out=0.014, hem=0.90, hole=0.072, cover=None, deep=0.0):
    """A sleeveless layer over whatever covers the trunk, with smooth holes for the arms and the neck. cover: a thicker
    garment it has to go over as well; deep: how much further down the holes reach under the arms."""
    v = over.verts
    far = (0.85 - over.weights[:, SLEEVE].sum(1)) * 0.2
    for side in "lr":
        # Round the arm, from just above the shoulder joint on: there the edge crosses the top of the shoulder.
        joint, elbow = rig.heads[B["upperarm_" + side]] + (0.012 if side == "l" else -0.012, 0.02, 0.0), rig.heads[B["lowerarm_" + side]]
        along = np.clip((v - joint) @ (elbow - joint) / ((elbow - joint) @ (elbow - joint)), 0, 1)[:, None]
        off = v - joint - along * (elbow - joint)
        away = np.linalg.norm(off, axis=1)
        far = np.minimum(far, away - hole - deep * np.clip(-off[:, 1] / np.maximum(away, 1e-6), 0, 1) ** 2)
    piece = sliced(over, far, "vest")
    v = piece.verts
    low = np.where(v[:, 2] > 0.0, 1.355, 1.40)  # how far down the hole for the neck goes in front and at the back
    piece = sliced(piece, np.maximum(np.hypot(v[:, 0], v[:, 2]) - 0.112, low - v[:, 1]))
    piece = cropped(piece, hem)
    piece = draped(puffed(piece, out)) if cover is None else laid_over(piece, cover, out)
    piece.picture = piece.normal = None
    return piece


def laid_over(piece, cover, room=0.006, reach=0.12):
    """A plain garment made wide enough to go over another one, without its lapels and pockets."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(cover.verts.tolist(), cover.tris.tolist())
    normals = vertex_normals(piece.verts, piece.tris)
    _, same = np.unique(np.round(piece.verts, 4), axis=0, return_inverse=True)
    same = same.reshape(-1)
    t = same[piece.tris]
    most = np.full(same.max() + 1, -1.0)
    for i, (p, n) in enumerate(zip(piece.verts, normals)):
        start, off = p - n * 0.04, 0.0
        while True:
            hit = tree.ray_cast(Vector(start + n * off), Vector(n), reach + 0.04 - off)
            if hit[0] is None:
                break
            off += hit[3] + 1e-4
            most[same[i]] = max(most[same[i]], off - 0.04)
    known = most > -0.9
    far = np.where(known, most, np.median(most[known]))
    least = np.where(known, most, -1.0)
    for k in range(24):
        total, count = np.zeros(len(far)), np.zeros(len(far))
        for a, b in ((0, 1), (1, 2), (2, 0), (1, 0), (2, 1), (0, 2)):
            np.add.at(total, t[:, a], far[t[:, b]])
            np.add.at(count, t[:, a], 1)
        # First it spans the gaps, in the end it is smooth and still outside.
        far = np.maximum(0.3 * far + 0.7 * total / np.maximum(count, 1), least) if k < 22 else 0.5 * far + 0.5 * total / np.maximum(count, 1)
    verts = piece.verts + normals * (np.maximum(far, 0.0) + room)[same][:, None]
    near = np.array([np.argpartition(((cover.verts - p) ** 2).sum(1), 8)[:8] for p in verts])
    return Piece(piece.kind, verts, piece.tris, piece.uvs, piece.tri_uvs, cover.weights[near].mean(1), None, None, piece.cutoff, piece.name)


def draped(piece, from_y=1.30, slope=0.07):
    """Stiff cloth hangs down from the chest, the shoulder blades and the armpits and does not follow the body back in."""
    v = piece.verts.copy()
    low = v[:, 1] < from_y
    middle = 0.5 * (v[low, 2].min() + v[low, 2].max())
    turn, far = np.arctan2(v[:, 0], v[:, 2] - middle), np.hypot(v[:, 0], v[:, 2] - middle)
    more = np.zeros(len(v))
    for i in np.where(low)[0]:
        above = low & (v[:, 1] > v[i, 1]) & (np.abs((turn - turn[i] + np.pi) % (2 * np.pi) - np.pi) < 0.16)
        if above.any():
            more[i] = max(0.0, (far[above] - slope * (v[above, 1] - v[i, 1])).max() - far[i])
    _, same = np.unique(np.round(v, 4), axis=0, return_inverse=True)
    t = same.reshape(-1)[piece.tris]
    for _ in range(8):
        total, count = np.zeros(len(v)), np.zeros(len(v))
        first = np.zeros(len(v))
        np.maximum.at(first, same.reshape(-1), more)
        for a, b in ((0, 1), (1, 2), (2, 0), (1, 0), (2, 1), (0, 2)):
            np.add.at(total, t[:, a], first[t[:, b]])
            np.add.at(count, t[:, a], 1)
        more = (0.4 * first + 0.6 * total / np.maximum(count, 1))[same.reshape(-1)]
    wide = 1 + more / np.maximum(far, 1e-6)
    v[:, 0] *= wide
    v[:, 2] = middle + (v[:, 2] - middle) * wide
    out = Piece(piece.kind, v, piece.tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, piece.name)
    out.fade = piece.fade
    return out


def follow(piece, under, from_y=1.03, full_y=0.94):
    """The skirt of a jacket moves with the trousers under it, which came through it at every step."""
    weights = piece.weights.copy()
    k = np.where((weights[:, SLEEVE].sum(1) <= 0.5) & (piece.verts[:, 1] < from_y))[0]
    near = np.array([np.argpartition(((under.verts - p) ** 2).sum(1), 9)[:9] for p in piece.verts[k]])
    share = np.clip((from_y - piece.verts[k, 1]) / (from_y - full_y), 0, 1)[:, None]
    weights[k] = weights[k] * (1 - share) + under.weights[near].mean(1) * share
    out = Piece(piece.kind, piece.verts, piece.tris, piece.uvs, piece.tri_uvs, weights, piece.picture, piece.normal, piece.cutoff, piece.name)
    out.fade = piece.fade
    return out


def tucked_under(piece, over, back=0.015, rounds=3, below=9.0):
    """Trousers with room under a jacket: pressed in wherever it lies over them, fading out below its hem."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(over.verts.tolist(), over.tris.tolist())
    normals = vertex_normals(piece.verts, piece.tris)
    covered = np.array([tree.ray_cast(Vector(p - n * 0.006), Vector(n), 0.08)[0] is not None for p, n in zip(piece.verts, normals)])
    _, same = np.unique(np.round(piece.verts, 4), axis=0, return_inverse=True)
    same = same.reshape(-1)
    t = same[piece.tris]
    covered &= piece.verts[:, 1] < below
    share = np.zeros(same.max() + 1)
    np.maximum.at(share, same, covered.astype(float))
    full = share > 0
    for _ in range(rounds):
        total, count = np.zeros(len(share)), np.zeros(len(share))
        for a, b in ((0, 1), (1, 2), (2, 0), (1, 0), (2, 1), (0, 2)):
            np.add.at(total, t[:, a], share[t[:, b]])
            np.add.at(count, t[:, a], 1)
        share = np.where(full, 1.0, total / np.maximum(count, 1))
    out = Piece(piece.kind, piece.verts - normals * (back * share[same])[:, None], piece.tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, piece.name)
    out.fade = piece.fade
    return out


def _border(tris, verts):
    """Directed border edges of a mesh, vertices at the same place taken as one."""
    _, same = np.unique(np.round(verts, 4), axis=0, return_inverse=True)
    same = same.reshape(-1)
    e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    key = np.sort(same[e], 1)
    _, first, count = np.unique(key, axis=0, return_index=True, return_counts=True)
    return e[first[count == 1]]


def sliced(piece, far, name=None):
    """The part of a piece where `far` (a number per point) is above zero. Triangles across the border are cut through,
    so that the edge runs as smoothly as the numbers do."""
    far = np.where(np.abs(far) < 1e-6, 1e-6, far)
    here = far[piece.tris] > 0
    count = here.sum(1)
    tris, tri_uvs = [piece.tris[count == 3]], [piece.tri_uvs[count == 3]]
    points, places = {}, {}

    def between(a, b, share_of, number, first):
        """The new point on the edge from a to b; both triangles at the edge get the same one."""
        key = (min(a, b), max(a, b))
        if key not in number:
            number[key] = (first + len(number), share_of if a == key[0] else 1 - share_of)
        return number[key][0]

    for t in np.where((count == 1) | (count == 2))[0]:
        k = int(np.where(here[t] == (count[t] == 1))[0][0])  # the corner that is alone on its side
        (a, b, c), (ua, ub, uc) = np.roll(piece.tris[t], -k), np.roll(piece.tri_uvs[t], -k)
        s, r = far[a] / (far[a] - far[b]), far[a] / (far[a] - far[c])
        p, q = between(a, b, s, points, len(piece.verts)), between(a, c, r, points, len(piece.verts))
        up, uq = between(ua, ub, s, places, len(piece.uvs)), between(ua, uc, r, places, len(piece.uvs))
        if count[t] == 1:
            tris.append([[a, p, q]]), tri_uvs.append([[ua, up, uq]])
        else:
            tris.append([[p, b, c], [p, c, q]]), tri_uvs.append([[up, ub, uc], [up, uc, uq]])

    def mixed(values, number):
        if not number:
            return values
        edge, share_of = np.array(list(number)), np.array([s for _, s in number.values()])[:, None]
        return np.concatenate([values, values[edge[:, 0]] * (1 - share_of) + values[edge[:, 1]] * share_of])

    whole = Piece(piece.kind, mixed(piece.verts, points), np.concatenate(tris), mixed(piece.uvs, places), np.concatenate(tri_uvs), mixed(piece.weights, points),
                  piece.picture, piece.normal, piece.cutoff, name or piece.name)
    whole.fade = piece.fade
    return cut(whole, np.ones(len(whole.tris), bool))


def cropped(piece, height, above=True, name=None):
    """What lies above (or below) a height, with a straight edge there. Sleeves hang down as far and stay whole."""
    sleeve = piece.weights[:, SLEEVE].sum(1) > 0.5
    out = sliced(piece, np.where(sleeve, 1.0, (piece.verts[:, 1] - height) * (1 if above else -1)), name)
    edge = (np.abs(out.verts[:, 1] - height) < 1e-5) & (out.weights[:, SLEEVE].sum(1) <= 0.5)
    out.verts[edge, 1] = height
    return out


def hung(piece, under, to_y=0.905, from_y=1.17, room=0.009):
    """A top whose hem hangs down over the waistband of what is worn under it, and that without the waistband, which
    would come through at the back. The women's shirts ended a finger's width above it."""
    body = piece.weights[:, SLEEVE].sum(1) <= 0.5
    middle = np.array([0.0, 0.0, 0.5 * (piece.verts[body, 2].min() + piece.verts[body, 2].max())])
    turn = np.arctan2(piece.verts[:, 0], piece.verts[:, 2] - middle[2])
    fine = np.linspace(-np.pi, np.pi, 72, endpoint=False)
    apart = lambda a: np.abs((turn - a + np.pi) % (2 * np.pi) - np.pi)
    hem = np.array([piece.verts[body & (apart(a) < 0.12), 1].min() for a in fine])
    for _ in range(3):
        hem = 0.5 * hem + 0.25 * (np.roll(hem, 1) + np.roll(hem, -1))
    lowest = np.interp(turn, fine, hem, period=2 * np.pi)
    t = np.where(body, np.clip((from_y - piece.verts[:, 1]) / (from_y - lowest), 0, 1), 0.0)
    verts, weights = piece.verts.copy(), piece.weights.copy()
    # The curve of the hem stays, a little flatter.
    verts[:, 1] -= t * (lowest - to_y - 0.4 * (lowest - hem.mean()))
    levels = np.linspace(verts[body, 1].min(), 1.01, 14)
    rings = []
    for y in levels:
        ring = around([under], y, fine, middle)
        for _ in range(10):
            ring = np.maximum(ring, 0.5 * (np.roll(ring, 1) + np.roll(ring, -1)))
        rings.append(ring)
    rings = np.array(rings)
    row = np.clip((verts[:, 1] - levels[0]) / (levels[1] - levels[0]), 0, len(levels) - 1.001)
    column = (turn + np.pi) / (2 * np.pi) * 72
    r, c = row.astype(int), np.floor(column).astype(int) % 72
    fr, fc = row - r, column - np.floor(column)
    least = (rings[r, c] * (1 - fc) + rings[r, (c + 1) % 72] * fc) * (1 - fr) + (rings[r + 1, c] * (1 - fc) + rings[r + 1, (c + 1) % 72] * fc) * fr
    far = np.hypot(verts[:, 0], verts[:, 2] - middle[2])
    low = body & (verts[:, 1] < levels[-1]) & (least > 0.05)
    wide = np.where(low, np.maximum(far, least + room), far) / np.maximum(far, 1e-6)
    verts[:, 0] *= wide
    verts[:, 2] = middle[2] + (verts[:, 2] - middle[2]) * wide
    # It moves with the cloth it lies on.
    k = np.where(low)[0]
    near = np.array([np.argpartition(((under.verts - p) ** 2).sum(1), 4)[:4] for p in verts[k]])
    share = np.clip((1.0 - verts[k, 1]) / 0.07, 0, 1)[:, None]
    weights[k] = weights[k] * (1 - share) + under.weights[near].mean(1) * share
    top = Piece(piece.kind, verts, piece.tris, piece.uvs, piece.tri_uvs, weights, piece.picture, piece.normal, piece.cutoff, piece.name)
    return top, cropped(under, to_y + 0.04, False)


def evened(piece, size=2.5):
    """The same cloth without its weave (pinstripes, twill), so that what is sewn on looks like it. Buttons stay."""
    from scipy.ndimage import gaussian_filter

    from .raster import uv_raster
    side = piece.picture.shape[0]
    inside = (uv_raster(piece.uvs, piece.tri_uvs, side)[0] >= 0).astype(np.float32)[..., None]
    share = np.maximum(gaussian_filter(inside, (size, size, 0)), 1e-4)
    soft = lambda picture: np.where(inside > 0, gaussian_filter(picture * inside, (size, size, 0)) / share, picture).astype(np.float32)
    out = Piece(piece.kind, piece.verts, piece.tris, piece.uvs, piece.tri_uvs, piece.weights, soft(piece.picture), None, piece.cutoff, piece.name)
    if piece.normal is not None:
        out.normal = soft(piece.normal)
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


def _left(x, wide):
    """Share of the left leg in what hangs over both: from one side to the other within `wide` metres."""
    share = np.clip(0.5 + x / wide, 0, 1)
    return share * share * (3 - 2 * share)


def _straight(piece, from_y, hip_y, flare, under, most=0.75, height=0.24):
    """A coat hangs from the shoulder blades to the hips and does not follow the small of the back as a jacket does."""
    body = cut(piece, trunk_share(piece)[piece.tris].min(1) > 0.5)
    middle = np.array([0.0, 0.0, 0.5 * (body.verts[:, 2].min() + body.verts[:, 2].max())])
    fine = np.linspace(-np.pi, np.pi, 72, endpoint=False)
    levels = np.linspace(from_y - 0.03, from_y + height, 8)
    rings = np.array([around([body], y, fine, middle) for y in levels])
    hips = around([body, *under], hip_y, fine, middle) + 0.014 + flare
    share = (levels[:, None] - hip_y) / (levels[-1] - hip_y)
    room = np.where((rings > 0.01) & (rings[-1:] > 0.01), most * np.maximum(hips * (1 - share) + rings[-1:] * share - rings, 0.0), 0.0)
    for _ in range(4):
        room = 0.5 * room + 0.25 * (np.roll(room, 1, 1) + np.roll(room, -1, 1))
    v = piece.verts.copy()
    turn, y = np.arctan2(v[:, 0], v[:, 2] - middle[2]), v[:, 1]
    row = np.clip((y - levels[0]) / (levels[1] - levels[0]), 0, len(levels) - 1.001)
    column = (turn + np.pi) / (2 * np.pi) * 72
    r, c = row.astype(int), column.astype(int) % 72
    fr, fc = row - r, column - np.floor(column)
    out = (room[r, c] * (1 - fc) + room[r, (c + 1) % 72] * fc) * (1 - fr) + (room[r + 1, c] * (1 - fc) + room[r + 1, (c + 1) % 72] * fc) * fr
    out = np.where((y < levels[-1]) & (trunk_share(piece) > 0.5), out, 0.0)
    v[:, 0] += np.sin(turn) * out
    v[:, 2] += np.cos(turn) * out
    return Piece(piece.kind, v, piece.tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, piece.name)


# How much of a leg's swing the cloth over it takes along (here and in long_skirt and apron) was found by trying: these
# numbers let the fewest legs come through in all the ways people stand, walk and run.
def lengthened(piece, to_y, flare=0.05, rows=4, from_y=1.0, under=()):
    """A coat out of a jacket: cut it at from_y and sew on one panel that goes round hips and legs down to to_y. In
    front it is open as far as the jacket is. Where the jacket is closed it is one tube, with the edge of the left side
    standing out over the right: two loose sides gaped with every step."""
    piece = _straight(piece, from_y, from_y + (to_y - from_y) / rows, flare / rows, under)
    top = cropped(piece, from_y, True)
    body = cut(piece, trunk_share(piece)[piece.tris].min(1) > 0.5)  # without the sleeves
    edges = _border(top.tris, top.verts)
    rim = np.unique(edges[(np.abs(top.verts[edges][..., 1] - from_y) < 1e-4).all(1)])
    rim = rim[trunk_share(top)[rim] > 0.5]
    place = top.verts[rim]
    middle = np.array([0.0, 0.0, 0.5 * (place[:, 2].min() + place[:, 2].max())])
    turn = np.arctan2(place[:, 0], place[:, 2] - middle[2])
    left, right = turn[turn > 0].min(), -turn[turn < 0].max()
    is_open = left + right > 0.3
    angle = np.linspace(left, 2 * np.pi - right, 42) if is_open else np.linspace(-0.24, 2 * np.pi - 0.24, 46)
    fine = np.linspace(-np.pi, np.pi, 72, endpoint=False)

    def seen(ring):
        hit = ring > 0.01
        return np.interp(angle, fine[hit], ring[hit], period=2 * np.pi)

    # Two rings lie on the jacket, the second at the cut; from there it hangs.
    heights, far = [from_y + 0.012, from_y], []
    for y in heights:
        far.append(seen(around([body], y, fine, middle)) + 0.002)
    # The cut edge lies right under them: its points come from lower down, some from the lining, and stood out or
    # drew a dark bar over the seam.
    flat = np.where((np.abs(top.verts[:, 1] - from_y) < 1e-4) & (top.weights[:, SLEEVE].sum(1) <= 0.5))[0]
    turn = np.arctan2(top.verts[flat, 0], top.verts[flat, 2] - middle[2])
    at = np.interp(turn, angle, far[1], period=2 * np.pi) - 0.0015
    top.verts[flat] = np.stack([np.sin(turn) * at, np.full(len(flat), from_y), np.cos(turn) * at + middle[2]], 1)
    place = top.verts[rim]
    last = np.zeros(72)
    for r in range(1, rows + 1):
        t = r / rows
        y = from_y + (to_y - from_y) * t
        reach = around([body, *under], y, fine, middle)
        # Cloth hangs over hollows: every place is at least as far out as the mean of its neighbours, and never
        # farther in than the cloth above it.
        for _ in range(10):
            reach = np.maximum(reach, 0.5 * (np.roll(reach, 1) + np.roll(reach, -1)))
        last = np.maximum(reach + 0.014 + flare * t, last)
        heights.append(y)
        far.append(np.maximum(seen(last), far[1]) * (1 + 0.016 * t * np.sin(7 * angle + 1.3)))
    y, far = np.repeat(np.array(heights)[:, None], len(angle), 1), np.array(far)
    if not is_open:
        far = far + 0.006 * np.clip((0.55 - angle) / 0.3, 0, 1) * np.clip((from_y - y) / 0.1, 0, 1)
    places = np.stack([np.sin(angle) * far, y, np.cos(angle) * far + middle[2]], -1)

    near = np.argsort(np.linalg.norm(places[1][:, None] - place[None], axis=2), axis=1)[:, :3]
    seam = top.weights[rim][near].mean(1)
    side = _left(places[..., 0], 0.30)
    share = 0.9 * np.clip((1.0 - y) / 0.2, 0, 1)
    stay = np.clip((from_y - y) / 0.12, 0, 1)[..., None]
    weights = (seam[None] * (1 - stay) + _weights(y.shape, pelvis=1.0) * stay) * (1 - share[..., None])
    weights += _weights(y.shape, thigh_l=share * side, thigh_r=share * (1 - side))
    skirt = facing_out(grid_piece(places, weights, "coat_skirt", closed=not is_open), middle + (0, 0.5 * (from_y + to_y), 0))

    uv = np.stack([np.broadcast_to(angle * 0.19, y.shape), y], -1).reshape(-1, 2)
    if not is_open:
        uv = np.concatenate([uv, np.stack([np.full(len(y), angle[-1] * 0.19 + 0.01), y[:, 0]], 1)])
    out = Piece(top.kind, np.concatenate([top.verts, skirt.verts]), np.concatenate([top.tris, skirt.tris + len(top.verts)]),
                np.concatenate([top.uvs, uv]), np.concatenate([top.tri_uvs, skirt.tri_uvs + len(top.uvs)]),
                np.concatenate([top.weights, skirt.weights]), top.picture, None, top.cutoff, piece.name + "_long")
    out.fresh_from = len(top.tris)
    # Else pockets of the jacket end at the seam as if cut through.
    out.fade = (from_y, 0.08)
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


def long_skirt(trousers, to_y=0.36, waist=1.0, flare=0.115):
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
        last = np.maximum(reach + 0.004 + flare * t ** 1.6, last)
        far = last * (1 + t * (0.035 * np.sin(8 * angles + 0.8) + 0.02 * np.sin(5 * angles)))
        places[r] = np.stack([np.sin(angles) * far, np.full(len(angles), y), np.cos(angles) * far + middle[2]], 1)
    x, y = places[..., 0], places[..., 1]
    left = _left(x, 0.2 + 0.1 * np.clip((0.7 - y) / 0.34, 0, 1))
    legs = 0.8 * np.clip((0.98 - y) / 0.2, 0, 1)
    low = np.clip((0.82 - y) / 0.2, 0, 1)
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
        # Cloth spans from thigh to thigh instead of dipping between them, and its edges do not wrap round the legs.
        for _ in range(14):
            z[1:-1] = np.maximum(z[1:-1], 0.5 * (z[:-2] + z[2:]))
        z = np.maximum(z, z.max() - 0.06)
        places[r] = np.stack([x, np.full(cols, y[r]), z + 0.013 + 0.009 * np.clip((1.06 - y[r]) / 0.1, 0, 1)], 1)
    for r in range(1, rows):
        places[r, :, 2] = np.maximum(places[r, :, 2], places[r - 1, :, 2] - 0.02)
    w = _weights((rows, cols))
    left = _left(places[..., 0], 0.14)
    leg = 0.9 * np.clip((0.97 - places[..., 1]) / 0.2, 0, 1)
    chest = np.clip((places[..., 1] - 1.0) / 0.25, 0, 1)
    w[..., B["thigh_l"]], w[..., B["thigh_r"]] = leg * left, leg * (1 - left)
    w[..., B["pelvis"]] = (1 - leg) * np.clip(1 - chest * 3, 0, 1)
    w[..., B["spine_03"]] = (1 - leg) * chest * np.clip(chest * 3, 0, 1)
    w[..., B["spine_02"]] = np.clip(1 - w.sum(-1), 0, 1)
    return facing_out(grid_piece(places, w, "apron"), np.array([0, 1.0, -0.5]))


def pressed(piece, over, back=0.016):
    """Cloth under an apron, pressed against the body: it needs room to move, and nobody sees that it is flatter."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(over.verts.tolist(), over.tris.tolist())
    rim = over.verts[np.unique(_border(over.tris, over.verts))]
    normals, verts = vertex_normals(piece.verts, piece.tris), piece.verts.copy()
    for i, (p, n) in enumerate(zip(piece.verts, normals)):
        hit = tree.ray_cast(Vector(p), Vector((0, 0, 1.0)), 0.12)
        if n[2] > 0.0 and hit[0] is not None:
            inside = np.sqrt(((rim - np.array(hit[0])) ** 2).sum(1).min())
            verts[i] -= n * back * np.clip((inside - 0.005) / 0.04, 0, 1)
    return Piece(piece.kind, verts, piece.tris, piece.uvs, piece.tri_uvs, piece.weights, piece.picture, piece.normal, piece.cutoff, piece.name)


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


def _band(off, half):
    """1 up to `half` metres from the middle of a band, with an edge as soft as the picture is fine."""
    return np.clip((half - off) / 0.0025 + 0.5, 0, 1)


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
            wide = lambda x, p, w: _band(np.abs((x / p) % 1.0 - 0.5) * p, w * p)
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
            mask = _band(np.abs((point[:, 1] / 0.05) % 1.0 - 0.5) * 0.05, 0.011)
        elif kind == "fleece":
            tone = tone * (1.0 + 0.12 * grain(point, 0.0055) + 0.10 * grain(point, 0.016, 5))
        elif kind == "wax":
            tone = tone * (1.0 + 0.10 * np.sin(point[:, 1] * 37 + 9 * np.sin(point[:, 0] * 23)) * 0.5 + 0.05 * grain(point, 0.02, 2))
        return _done(tone, mask)
    return paint


def hi_vis(rgb, point, n, uv, t, b):
    """Bright cloth, grey bands that throw light back."""
    x, y = np.abs(point[:, 0]), point[:, 1]
    band = np.maximum(np.maximum(_band(np.abs(y - 1.01), 0.025), _band(np.abs(y - 1.155), 0.025)), _band(np.abs(x - 0.11), 0.022) * (y >= 1.155))
    zip_line = _band(x, 0.004) * (point[:, 2] > 0)
    tone = 0.5 * (1 + 0.08 * band * grain(point, 0.006))
    return _done(tone + (0.12 - tone) * zip_line, band * (1 - zip_line))


def rubber(rgb, point, n, uv, t, b):
    return _done(np.full(len(t), 0.5) * np.where(np.abs(point[:, 1] - 0.315) < 0.008, 0.7, 1.0))


def fringe(rgb, point, n, uv, t, b):
    """Scarf: wide stripes across, the second colour in every other one."""
    return _done(0.5 + 0.05 * grain(point, 0.004), _band(np.abs((point[:, 1] / 0.085 + 0.31) % 1.0 - 0.5) * 0.085, 0.19 * 0.085))
