"""Texture atlas of the near level.

Every connected piece of the metric UVs becomes a chart. Charts only move and
scale, so the atlas and the tiling layers share one tangent frame and their
normal maps simply add up. Pieces with the same shape share a chart. The detail
of the source model is projected onto the charts:

  R, G  normal in tangent space (+x along u, +y towards the top of the image)
  B     ambient occlusion against the whole standing machine
  A     edge wear, and 1 where bare iron shows through or sits on the ceramic
"""
import math

import numba
import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from meshkit import CERAMIC, GLOW, IRON, STEEL

SIZE = 2048
PAD = 2
# A corner that changes nothing, for the levels without charts of their own.
NEUTRAL = 8
NEUTRAL_UV = NEUTRAL / 2 / SIZE


def find_charts(m):
    """Chart index per triangle: pieces joined through equal corners in UV."""
    t = m["idx"].astype(np.int64)
    n = len(t)
    q = np.round(m["uv"][t].reshape(-1, 2) * 4096).astype(np.int64)
    key = np.column_stack([np.repeat(m["chunk"], 3), q])
    _, corner = np.unique(key, axis=0, return_inverse=True)
    corner = corner.ravel()
    g = coo_matrix((np.ones(n * 3), (np.repeat(np.arange(n), 3), corner + n)), shape=(n + corner.max() + 1,) * 2)
    return np.unique(connected_components(g, directed=False)[1][:n], return_inverse=True)[1].ravel()


def layout(m, density):
    """Place the charts. density(center, occlusion, glows) gives relative texels
    per metre. Returns UV2 per vertex, triangles to draw and the scale."""
    t = m["idx"].astype(np.int64)
    chart = find_charts(m)
    nc = chart.max() + 1
    of_vertex = np.zeros(len(m["pos"]), np.int64)
    of_vertex[t.ravel()] = np.repeat(chart, 3)
    lo, hi = np.full((nc, 2), 1e9), np.full((nc, 2), -1e9)
    np.minimum.at(lo, of_vertex, m["uv"])
    np.maximum.at(hi, of_vertex, m["uv"])
    order = np.argsort(chart, kind="stable")
    start = np.searchsorted(chart[order], np.arange(nc + 1))
    leader, seen, dens = np.arange(nc), {}, np.zeros(nc)
    for c in range(nc):
        tri = t[order[start[c]:start[c + 1]]]
        v = tri.ravel()
        k = (np.round((m["uv"][v] - lo[c]) * 512).astype(np.int32).tobytes(), int(m["mat"][v[0]]), m["share"][int(m["chunk"][order[start[c]]])])
        leader[c] = seen.setdefault(k, c)
        dens[c] = density(m["pos"][v].mean(0), m["ao"][v].mean(), m["mat"][v[0]] == GLOW)
    own = np.nonzero(leader == np.arange(nc))[0]
    np.maximum.at(dens, leader, dens.copy())
    size = hi - lo
    limit = (SIZE - NEUTRAL - 2 * PAD - 2) / np.maximum(size.max(1), 1e-6)  # long pipes stay coarser

    def place(scale):
        w = np.ceil(size[own] * np.minimum(dens[own] * scale, limit[own])[:, None]).astype(np.int64) + 2 * PAD + 1
        return _pack(w[:, 0], w[:, 1], np.lexsort((-w[:, 0], -w[:, 1])), SIZE)

    a, b = 0.0, 6000.0
    for _ in range(18):
        mid = (a + b) / 2
        if place(mid) is not None:
            a = mid
        else:
            b = mid
    at = np.zeros((nc, 2))
    at[own] = place(a)
    at = at[leader]
    dens = np.minimum(dens * a, limit)[leader]
    px = (m["uv"] - lo[of_vertex]) * dens[of_vertex, None] + at[of_vertex] + PAD + 0.5
    print("atlas: %d charts, %d unique, %.0f..%.0f px/m" % (nc, len(own), dens.min(), dens.max()), flush=True)
    return px / SIZE, np.nonzero(leader[chart] == chart)[0], dens


@numba.njit(cache=True)
def _pack(w, h, order, size):
    """Skyline packing, tallest first. None when it does not fit."""
    top = np.zeros(size, np.int64)
    top[:NEUTRAL] = NEUTRAL
    at = np.zeros((len(w), 2))
    queue = np.empty(size, np.int64)
    for i in order:
        wi, best, x_best = w[i], size + 1, -1
        head, tail = 0, 0
        for x in range(size):  # sliding maximum of the skyline over wi columns
            while tail > head and top[queue[tail - 1]] <= top[x]:
                tail -= 1
            queue[tail] = x
            tail += 1
            if queue[head] <= x - wi:
                head += 1
            if x >= wi - 1 and top[queue[head]] < best:
                best, x_best = top[queue[head]], x - wi + 1
        if x_best < 0 or best + h[i] > size:
            return None
        at[i, 0], at[i, 1] = x_best, best
        top[x_best:x_best + wi] = best + h[i]
    return at


@numba.njit(cache=True)
def _raster(p, size):
    """Triangle and barycentrics per texel centre, with a one texel margin."""
    tri = np.full((size, size), -1, np.int64)
    bary = np.zeros((size, size, 2))
    miss = np.full((size, size), 1e9)
    for i in range(len(p)):
        ax, ay, bx, by, cx, cy = p[i, 0, 0], p[i, 0, 1], p[i, 1, 0], p[i, 1, 1], p[i, 2, 0], p[i, 2, 1]
        det = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(det) < 1e-9:
            continue
        x0, x1 = max(0, int(min(ax, bx, cx) - 1.5)), min(size - 1, int(max(ax, bx, cx) + 1.5))
        y0, y1 = max(0, int(min(ay, by, cy) - 1.5)), min(size - 1, int(max(ay, by, cy) + 1.5))
        la, lb, lc = math.hypot(cx - bx, cy - by), math.hypot(cx - ax, cy - ay), math.hypot(bx - ax, by - ay)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                qx, qy = x + 0.5, y + 0.5
                v = ((qx - ax) * (cy - ay) - (qy - ay) * (cx - ax)) / det
                w = ((bx - ax) * (qy - ay) - (by - ay) * (qx - ax)) / det
                u = 1 - v - w
                # Distance outside the triangle in texels.
                out = max(-u * abs(det) / max(la, 1e-9), -v * abs(det) / max(lb, 1e-9), -w * abs(det) / max(lc, 1e-9), 0.0)
                if out < 1.1 and out < miss[y, x]:
                    miss[y, x] = out
                    tri[y, x] = i
                    u, v, w = max(u, 0.0), max(v, 0.0), max(w, 0.0)
                    s = u + v + w
                    bary[y, x, 0], bary[y, x, 1] = v / s, w / s
    return tri, bary


def bake(m, uv2, draw, source, whole, rays, turn=lambda p: p):
    """Project the source onto the charts. source: finalized arrays of the same
    part, whole: Scene of the standing machine, turn: part space -> rig space."""
    import raycast
    t = m["idx"].astype(np.int64)[draw]
    tri, bary = _raster(uv2[t] * SIZE, SIZE)
    y, x = np.nonzero(tri >= 0)
    f, b = t[tri[y, x]], bary[y, x]
    w = np.column_stack([1 - b.sum(1), b])[..., None]
    mixed = lambda a: (a[f] * w).sum(1)
    unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)
    pos, nrm = mixed(m["pos"]), unit(mixed(m["nrm"]))
    tan = mixed(m["tan"][:, :3])
    tan = unit(tan - nrm * (tan * nrm).sum(1, keepdims=True))
    side = np.cross(nrm, tan) * m["tan"][f[:, 0], 3:4]
    mat = m["mat"][f[:, 0]].astype(int)
    names = {n: i for i, n in enumerate(source["bones"])}
    bone = np.array([names.get(n, -2) for n in m["bones"]], np.int32)

    # How far out may a ray start? Not beyond another part of the near level.
    near = raycast.Scene(m["pos"][m["idx"].astype(np.int64)], m["ja"][m["idx"][:, 0].astype(np.int64)])
    reach = np.where(mat == GLOW, 0.95, 0.3)
    block, _ = near.closest(pos + nrm * 0.004, nrm, reach, m["ja"][f[:, 0]].astype(np.int32))
    out = np.where(np.isfinite(block), np.minimum(reach, block * 0.55), reach)

    s = source["idx"].astype(np.int64)
    rough = raycast.Scene(source["pos"][s], source["ja"][s[:, 0]])
    d, hit = rough.closest(pos + nrm * out[:, None], -nrm, out + 0.32, bone[m["ja"][f[:, 0]]], True)
    ok = hit >= 0
    at = np.where(ok[:, None], pos + nrm * (out - np.where(ok, d, 0))[:, None], pos)
    h = s[np.maximum(hit, 0)]
    e1, e2, r = source["pos"][h[:, 1]] - source["pos"][h[:, 0]], source["pos"][h[:, 2]] - source["pos"][h[:, 0]], at - source["pos"][h[:, 0]]
    d11, d12, d22, r1, r2 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1), (r * e1).sum(1), (r * e2).sum(1)
    det = np.maximum(d11 * d22 - d12 * d12, 1e-18)
    v, u = (d22 * r1 - d12 * r2) / det, (d11 * r2 - d12 * r1) / det
    k = np.clip(np.column_stack([1 - v - u, v, u]), 0, 1)
    fine = unit((source["nrm"][h] * k[..., None]).sum(1))
    fine = np.where(ok[:, None], fine, nrm)
    wear = np.where(ok, (source["wear"][h] * k).sum(1), 0.0)
    under = source["mat"][h[:, 0]].astype(int)
    wear = np.where(ok & (mat == CERAMIC) & ((under == IRON) | (under == STEEL)), 1.0, wear)
    ao = whole.occlusion(turn(at), turn(fine), rays, 5.0)
    ao = np.where(mat == GLOW, np.where(ok & (under == GLOW), 1.0, 0.0), ao)
    nx, ny, nz = (fine * tan).sum(1), (fine * side).sum(1), np.maximum((fine * nrm).sum(1), 0.12)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)

    img = np.zeros((SIZE, SIZE, 4))
    img[..., 2] = 1.0
    img[y, x] = np.column_stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, np.clip(ao, 0, 1), np.clip(wear, 0, 1)])
    cover = np.zeros((SIZE, SIZE), bool)
    cover[y, x] = True
    # Few rays leave grain: average the occlusion inside the charts only.
    soft = gaussian_filter(img[..., 2] * cover, 0.8) / np.maximum(gaussian_filter(cover.astype(float), 0.8), 1e-6)
    img[..., 2] = np.where(cover, soft, 1.0)
    _, (iy, ix) = distance_transform_edt(~cover, return_indices=True)
    img = img[iy, ix]
    img[:NEUTRAL, :NEUTRAL] = (0.5, 0.5, 1.0, 0.0)
    print("bake: %.0f %% used, %.0f %% hit, occlusion %.2f, wear %.2f" % (cover.mean() * 100, ok.mean() * 100, ao.mean(), wear.mean()), flush=True)
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
