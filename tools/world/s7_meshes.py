"""Stage 7: surfaces that must fit the ground exactly: carriageways, pavements, kerbs,
paved plots, ballast and water. Roads are cut out of the terrain's own triangles, so they
lie on the ground without gaps or flicker. Output: s7_meshes.pkl, one entry per chunk."""
import json
import pickle

import numpy as np
from numba import njit

from common import *
from s4_land import offset

CHUNK = 128.0
SIDE = 64
FOOT = {"high_street": 3.0, "street": 2.1}
KIND = {"highway": 0, "slip": 1, "main": 1, "country": 2, "high_street": 3, "street": 4, "lane": 5, "yard": 6}
RANK = {"highway": 0, "main": 1, "slip": 2, "high_street": 1, "country": 3, "street": 4, "yard": 4, "lane": 5}
PATCH = {k: i for i, k in enumerate(["slab", "flag", "gravel", "tarmac", "concrete", "bed", "yard_dirt", "zebra", "stop", "bay", "pitch"])}


@njit(cache=True)
def _clip(poly, n, f0, na):
    """Clip a polygon to attribute column f0 < 0. poly: (16, na)."""
    out = np.empty((16, na))
    m = 0
    for i in range(n):
        j = (i + 1) % n
        a, b = poly[i, f0], poly[j, f0]
        if a <= 0:
            out[m] = poly[i]
            m += 1
        if (a < 0 and b > 0) or (a > 0 and b < 0):
            t = a / (a - b)
            out[m] = poly[i] + (poly[j] - poly[i]) * t
            m += 1
    return out, m


@njit(cache=True)
def cut(F, ncut, x0, z0, cell, owner, U, S, pick):
    """Triangles of the grid where the first `ncut` fields are all negative.
    F: (nf, r, c). owner per node picks the road whose U, S are interpolated.
    Returns rows x, z, fields..., u, s, owner."""
    nf, rows, cols = F.shape
    na = 2 + nf + 2
    out = []
    corners = ((0, 0), (0, 1), (1, 1)), ((0, 0), (1, 1), (1, 0))
    poly = np.empty((16, na))
    for r in range(rows - 1):
        for c in range(cols - 1):
            hit = True
            for k in range(ncut):
                if min(F[k, r, c], F[k, r + 1, c], F[k, r, c + 1], F[k, r + 1, c + 1]) > 0:
                    hit = False
            if not hit:
                continue
            for t in range(2):
                best = 1e9
                own = 0
                for i in range(3):
                    rr, cc = r + corners[t][i][0], c + corners[t][i][1]
                    if pick[rr, cc] < best:
                        best = pick[rr, cc]
                        own = owner[rr, cc]
                for i in range(3):
                    rr, cc = r + corners[t][i][0], c + corners[t][i][1]
                    poly[i, 0] = x0 + cc * cell
                    poly[i, 1] = z0 + rr * cell
                    for k in range(nf):
                        poly[i, 2 + k] = F[k, rr, cc]
                    poly[i, 2 + nf] = U[own, rr, cc]
                    poly[i, 3 + nf] = S[own, rr, cc]
                q, n = poly.copy(), 3
                for k in range(ncut):
                    q, n = _clip(q, n, 2 + k, na)
                    if n < 3:
                        break
                if n < 3:
                    continue
                for i in range(1, n - 1):
                    for j in (0, i, i + 1):
                        v = np.empty(na + 1)
                        v[:na] = q[j]
                        v[na] = own
                        out.append(v)
    return out


@njit(cache=True)
def contour(F, G, x0, z0, cell):
    """Segments of F = 0 where G < 0, with F < 0 on the left-hand side."""
    rows, cols = F.shape
    out = []
    corners = ((0, 0), (0, 1), (1, 1)), ((0, 0), (1, 1), (1, 0))
    for r in range(rows - 1):
        for c in range(cols - 1):
            for t in range(2):
                p = np.empty((2, 3))
                m = 0
                sign = np.zeros(3)
                xs, zs = np.empty(3), np.empty(3)
                for i in range(3):
                    rr, cc = r + corners[t][i][0], c + corners[t][i][1]
                    sign[i] = F[rr, cc]
                    xs[i], zs[i] = x0 + cc * cell, z0 + rr * cell
                for i in range(3):
                    j = (i + 1) % 3
                    a, b = sign[i], sign[j]
                    if (a <= 0) != (b <= 0) and m < 2:
                        k = a / (a - b)
                        ri, ci = r + corners[t][i][0], c + corners[t][i][1]
                        rj, cj = r + corners[t][j][0], c + corners[t][j][1]
                        p[m, 0] = xs[i] + (xs[j] - xs[i]) * k
                        p[m, 1] = zs[i] + (zs[j] - zs[i]) * k
                        p[m, 2] = G[ri, ci] + (G[rj, cj] - G[ri, ci]) * k
                        m += 1
                if m < 2:
                    continue
                a, b = p[0].copy(), p[1].copy()
                if a[2] > 0 and b[2] > 0:
                    continue
                if a[2] > 0:
                    a = a + (b - a) * (a[2] / (a[2] - b[2]))
                elif b[2] > 0:
                    b = b + (a - b) * (b[2] / (b[2] - a[2]))
                # Orient: negative F on the left of a -> b (x east, z south).
                i = int(np.argmin(sign))
                side = (b[0] - a[0]) * (zs[i] - a[1]) - (b[1] - a[1]) * (xs[i] - a[0])
                if side > 0:
                    a, b = b, a
                if (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 > 1e-6:
                    out.append((a[0], a[1], b[0], b[1]))
    return out


def smooth_union(D, d, k):
    h = np.clip(1 - np.abs(D - d) / np.maximum(k, 1e-3), 0, None)
    return np.minimum(D, d) - h * h * k * 0.25


def chunk_fields(roads, x0, z0):
    """Fields on the 65 x 65 nodes of a chunk (one extra ring is not needed: nodes are shared)."""
    n = SIDE + 1
    D = np.full((n, n), 50.0)
    W = np.full((n, n), 50.0)
    # The edge at the side alone, without the square ends at bridges.
    R = np.full((n, n), 50.0)
    T = np.zeros((n, n, 2))
    pick = np.full((n, n), 99.0)
    owner = np.zeros((n, n), np.int64)
    U, S, meta = [], [], []
    for road in roads:
        p = road["p"]
        half, foot = road["half"], FOOT.get(road["kind"], 0.0)
        m = (p[:, 0] > x0 - 14) & (p[:, 0] < x0 + CHUNK + 14) & (p[:, 1] > z0 - 14) & (p[:, 1] < z0 + CHUNK + 14)
        if not m.any():
            continue
        i = np.nonzero(m)[0]
        a, b = max(i[0] - 4, 0), min(i[-1] + 5, len(p))
        f = PolylineField(26.0, x0, z0, CELL, n, n)
        q = p[a:b]
        f.add(q)
        idx = np.clip(f.idx + a, 0, len(p) - 1.001)
        s = np.interp(idx, np.arange(len(p)), road["_s"])
        d = side = f.dist - half
        # Open ends that continue on a bridge are cut square.
        for lo, hi in road["_gaps"]:
            near = (s > lo - 9) & (s < hi + 9)
            d = np.where(near, np.maximum(d, np.minimum(s - lo, hi - s)), d)
        t = road["_t"][idx.astype(int)]
        cross = np.abs(t[..., 0] * T[..., 1] - t[..., 1] * T[..., 0])
        k = 9.0 * cross * (np.minimum(D, d) < 7) * (cross > 0.25)
        closer = d < D
        D = smooth_union(D, d, k)
        R = smooth_union(R, side, k)
        T[closer] = t[closer]
        if foot:
            w = d - foot
            W = smooth_union(W, w, k)
        r = RANK[road["kind"]]
        # The more important road keeps its markings through a junction.
        score = np.where(d < 0.3, r * 0.01 + np.maximum(d, -1) * 0.001, 1.0 + d)
        better = score < pick
        owner[better] = len(meta)
        pick = np.where(better, score, pick)
        U.append(f.dist * f.side)
        S.append(s)
        meta.append(road)
    if not meta:
        return None
    return D, W, pick, owner, np.array(U, float), np.array(S, float), meta, R


def junction_fade(road, s):
    """0 inside a junction, 1 from five metres outside it. Markings stop at its edge, wear
    fades out over the whole way (see paving.gdshaderinc)."""
    out = np.ones_like(s)
    for at, r in road["_nodes"]:
        out = np.minimum(out, np.clip((np.abs(s - at) - r) / 5.0, 0, 1))
    return out


def weld(rows, decimals=3):
    """Index a triangle soup."""
    key = np.round(rows, decimals)
    u, inv = np.unique(key, axis=0, return_inverse=True)
    return u.astype(np.float32), inv.reshape(-1).astype(np.int32)


def gives_way(r, k, others, v):
    """Does a road end here at others that pass, instead of going on as one of them?"""
    last = len(r["p"]) - 1
    if 2 < k < last - 2:
        return False

    def leaves(q, i):
        j = i + 6 if i < len(q["p"]) / 2 else i - 6
        d = q["p"][int(np.clip(j, 0, len(q["p"]) - 1)), :2] - q["p"][int(np.clip(i, 0, len(q["p"]) - 1)), :2]
        return d / max(np.hypot(*d), 1e-6)
    away = leaves(r, k)
    for q in others:
        i = next(i for i, w in q["nodes"].items() if w == v)
        if not 2 < i < len(q["p"]) - 3 and float(leaves(q, i) @ away) < -0.8:
            return False
    return True


def prepare_roads(net):
    out = []
    node_kind = {}
    for r in net["roads"]:
        if r["kind"] in KIND:
            for k, v in r["nodes"].items():
                node_kind.setdefault(v, []).append(r)
    for r in net["roads"]:
        if r["kind"] not in KIND:
            continue
        lanes = [(-9.2, "L"), (9.2, "R")] if r["kind"] == "highway" else [(0.0, "")]
        for o, tag in lanes:
            p = r["p"] if o == 0 else offset(r["p"], o)
            s = arclength(p)
            base = arclength(r["p"])
            t = np.gradient(p, axis=0)
            t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
            gaps = []
            for b in r["bridges"]:
                lo, hi = b["at"] - b["half"], b["at"] + b["half"]
                gaps.append((np.interp(lo, base, s), np.interp(hi, base, s)))
            nodes = []
            for k, v in r["nodes"].items():
                others = [q for q in node_kind.get(v, []) if q is not r]
                if others and r["kind"] != "highway":
                    big = max(q["half"] for q in others)
                    # Through traffic keeps its centre line where only lesser roads join.
                    if RANK[r["kind"]] >= min(RANK[q["kind"]] for q in others) or r["kind"] in ("street", "high_street") or gives_way(r, k, others, v):
                        nodes.append((float(np.interp(k * 2.0, base, s)), big + 2.2))
            out.append(dict(name=r["name"] + tag, kind=r["kind"], half=r["half"], p=p, _s=s, _t=t, _gaps=gaps, _nodes=nodes, side=tag))
    return out


def near_chunk(roads, boxes, x0, z0):
    return [r for r, (lo, hi) in zip(roads, boxes) if hi[0] > x0 and lo[0] < x0 + CHUNK and hi[1] > z0 and lo[1] < z0 + CHUNK]


def joined(net):
    """Distance to the edge of the carriageways and of the pavements on the height grid, and the
    kind of the nearest road. Plain distances to the roads miss the rounded corners of junctions."""
    roads = prepare_roads(net)
    boxes = [(r["p"].min(0) - 14, r["p"].max(0) + 14) for r in roads]
    D, W = np.full((N, N), 50.0, np.float32), np.full((N, N), 50.0, np.float32)
    K = np.zeros((N, N), np.uint8)
    for cz in range(64):
        for cx in range(64):
            x0, z0 = -HALF + cx * CHUNK, -HALF + cz * CHUNK
            f = chunk_fields(near_chunk(roads, boxes, x0, z0), x0, z0)
            if f is None:
                continue
            q = np.s_[cz * SIDE:(cz + 1) * SIDE, cx * SIDE:(cx + 1) * SIDE]
            D[q], W[q] = f[0][:SIDE, :SIDE], f[1][:SIDE, :SIDE]
            K[q] = np.array([KIND[r["kind"]] for r in f[6]], np.uint8)[f[3][:SIDE, :SIDE]]
    return D, W, K


def main():
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    P = pickle.load(open(cache_path("s5_places.pkl"), "rb"))
    roads = prepare_roads(net)
    chunks = {}
    boxes = [(r["p"].min(0) - 14, r["p"].max(0) + 14) for r in roads]
    total = [0, 0, 0, 0]
    for cz in range(64):
        for cx in range(64):
            x0, z0 = -HALF + cx * CHUNK, -HALF + cz * CHUNK
            f = chunk_fields(near_chunk(roads, boxes, x0, z0), x0, z0)
            if f is None:
                continue
            D, W, pick, owner, U, S, meta, R = f
            entry = {}
            soup = cut(np.array([D, R]), 1, x0, z0, CELL, owner, U, S, pick)
            if soup:
                v = np.array(soup)
                own = v[:, -1].astype(int)
                rows = np.zeros((len(v), 8))
                rows[:, 0], rows[:, 1] = v[:, 0] - x0, v[:, 1] - z0
                rows[:, 2], rows[:, 3] = v[:, 4], v[:, 5]
                # How far inside the edge, rounded corners included.
                rows[:, 7] = np.clip(-v[:, 3], 0, 1)
                for i, road in enumerate(meta):
                    m = own == i
                    if m.any():
                        rows[m, 4] = KIND[road["kind"]]
                        if road["side"] == "L":
                            # Lanes are drawn from the median outward.
                            rows[m, 2] *= -1
                        rows[m, 5] = road["half"]
                        rows[m, 6] = junction_fade(road, v[m, 5])
                        shift = np.floor(v[m, 5].min() / 720.0) * 720.0
                        rows[m, 3] -= shift
                entry["road"] = weld(rows)
                total[0] += len(rows) // 3
            if (W < 0).any():
                soup = cut(np.array([W, -D]), 2, x0, z0, CELL, owner, U, S, pick)
                if soup:
                    v = np.array(soup)
                    # u: distance from the kerb, s: along the street.
                    flags = np.array([road["kind"] == "high_street" or road["name"] in ("Market Ring", "Church Street") for road in meta])[v[:, -1].astype(int)]
                    rows = np.column_stack([v[:, 0] - x0, v[:, 1] - z0, -v[:, 3], v[:, 5] - np.floor(v[:, 5].min() / 720) * 720, -v[:, 2], flags])
                    entry["walk"] = weld(rows)
                    total[1] += len(rows) // 3
                kerb = contour(D, W, x0, z0, CELL)
                edge = contour(W, -D, x0, z0, CELL)
                k = [np.array(kerb, np.float32).reshape(-1, 4), np.array(edge, np.float32).reshape(-1, 4)]
                for q in k:
                    q[:, 0::2] -= x0
                    q[:, 1::2] -= z0
                entry["kerb"], entry["edge"] = k
                total[2] += len(k[0]) + len(k[1])
            if entry:
                chunks[cz * 64 + cx] = entry
    log("road triangles", total[0], "pavement", total[1], "kerb segments", total[2], "chunks", len(chunks))
    # Paved rectangles.
    by = {}
    for k, x, z, yaw, hw, hd in P["patches"]:
        R = np.hypot(hw, hd)
        for cz in range(int((z - R + HALF) // CHUNK), int((z + R + HALF) // CHUNK) + 1):
            for cx in range(int((x - R + HALF) // CHUNK), int((x + R + HALF) // CHUNK) + 1):
                if 0 <= cx < 64 and 0 <= cz < 64:
                    by.setdefault(cz * 64 + cx, []).append((k, x, z, yaw, hw, hd))
    for key, items in by.items():
        x0, z0 = -HALF + key % 64 * CHUNK, -HALF + key // 64 * CHUNK
        soups = []
        for j, (k, x, z, yaw, hw, hd) in enumerate(items):
            R = np.hypot(hw, hd) + CELL
            c0, c1 = max(int((x - R - x0) // CELL), 0), min(int((x + R - x0) // CELL) + 2, SIDE)
            r0, r1 = max(int((z - R - z0) // CELL), 0), min(int((z + R - z0) // CELL) + 2, SIDE)
            if c1 <= c0 or r1 <= r0:
                continue
            gx = x0 + np.arange(c0, c1 + 1) * CELL
            gz = (z0 + np.arange(r0, r1 + 1) * CELL)[:, None]
            c, s = np.cos(yaw), np.sin(yaw)
            u = (gx - x) * c - (gz - z) * s
            v = (gx - x) * s + (gz - z) * c
            F = np.array([u - hw, -u - hw, v - hd, -v - hd])
            z1 = np.zeros(u.shape)
            soup = cut(F, 4, gx[0], gz[0, 0], CELL, np.zeros(u.shape, np.int64), u[None], v[None], z1)
            if soup:
                a = np.array(soup)
                # Position, local coordinates, kind, distance to the edge.
                e = -a[:, 2:6].max(1)
                soups.append(np.column_stack([a[:, 0] - x0, a[:, 1] - z0, a[:, 6], a[:, 7], np.full(len(a), PATCH[k]), e, np.full(len(a), j % 16 / 16.0)]))
        if soups:
            chunks.setdefault(key, {})["patch"] = weld(np.vstack(soups))
            total[3] += sum(len(q) for q in soups) // 3
    log("patch triangles", total[3])
    pickle.dump(chunks, open(cache_path("s7_meshes.pkl"), "wb"))


if __name__ == "__main__":
    main()
