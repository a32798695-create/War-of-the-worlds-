"""Stage 4: what covers the land. Woods, fields, moor, marsh, verges, and the
hedges, walls and fences between fields. Output: land class, field and distance
rasters at 2 m plus boundary polylines."""
import pickle

import numpy as np
from numba import njit, prange
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter, label, maximum_filter

import design as d
import design_places as dp
from common import *
from common import _hash

A = -HALF + np.arange(N) * CELL
X, Z = np.meshgrid(A.astype(np.float32), A.astype(np.float32))

# Land classes
MEADOW, STUBBLE, PLOUGH, WHEAT, MAIZE, HAY, ROUGH, BROADLEAF, CONIFER, MIXED, MARSH, PLAIN, MOOR, ROCK, SCREE, GARDEN, YARD, QUARRY, SAND, GREEN = range(20)
NAMES = ["meadow", "stubble", "plough", "wheat", "maize", "hay", "rough", "broadleaf", "conifer", "mixed", "marsh", "plain", "moor", "rock",
         "scree", "garden", "yard", "quarry", "sand", "green"]
PAVED = ("highway", "slip", "main", "country", "high_street", "street", "lane", "yard")


def offset(p, dist):
    t = np.gradient(p[:, :2], axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    return p[:, :2] + np.column_stack([-t[:, 1], t[:, 0]]) * dist


def road_fields(net):
    paved = PolylineField(60.0)
    soft = PolylineField(60.0)
    rail = PolylineField(60.0)
    for i, r in enumerate(net["roads"]):
        p = r["p"]
        if r["kind"] == "highway":
            for s in (-9.2, 9.2):
                paved.add(offset(p, s), i, r["half"])
            continue
        if r["kind"] in PAVED:
            walk = {"street": 2.1, "high_street": 3.0}.get(r["kind"], 0.0)
            paved.add(p, i, r["half"] + walk)
        elif r["kind"] in ("rail", "siding"):
            q = p if r.get("tunnel") is None else p[:r["tunnel"]]
            rail.add(q, i, r["half"])
        else:
            soft.add(p, i, r["half"])
    return paved, soft, rail


def settled(net):
    """0..1: how much a point belongs to a town, village or works."""
    f = PolylineField(120.0)
    for r in net["roads"]:
        if r["kind"] in ("street", "high_street", "yard"):
            f.add(r["p"], 0, r["half"])
    m = np.zeros((N, N), np.float32)
    for s in dp.SETTLEMENTS:
        x, z = s["center"]
        q = np.hypot(X - x, Z - z)
        m = np.maximum(m, smoothstep(s["radius"] * 1.12, s["radius"] * 0.98, q))
    near = smoothstep(64, 40, f.dist)
    town = near * m
    for s in dp.SETTLEMENTS:
        if s["name"] in ("Ganton Quarry", "Isley Dam", "Sorrel End"):
            x, z = s["center"]
            town = np.maximum(town, 0.6 * smoothstep(s["radius"] * 0.8, s["radius"] * 0.55, np.hypot(X - x, Z - z)))
    return town


def woods(h, slope, wild, plain, wet_dist):
    best = np.full((N, N), -1.0, np.float32)
    kind = np.zeros((N, N), np.int8)
    big = grid_noise(1 / 330, 4, seed=1201, warp_freq=1 / 500, warp_amp=90)
    fine = grid_noise(1 / 62, 3, seed=1202)
    for x, z, a, b, ang, k, s in dp.WOODS:
        u = (X - x) * np.cos(ang) + (Z - z) * np.sin(ang)
        v = -(X - x) * np.sin(ang) + (Z - z) * np.cos(ang)
        q = (1.0 - np.sqrt((u / a) ** 2 + (v / b) ** 2)) * s
        kind = np.where(q > best, {"b": 1, "c": 2, "m": 3}[k], kind)
        best = np.maximum(best, q)
    # Mountain flanks are wooded to the tree line; steep farmland keeps hanging woods.
    mid = grid_noise(1 / 130, 3, seed=1205)
    edge = grid_noise(1 / 700, 3, seed=1206)
    flank = smoothstep(-1500, -2350, Z + 900 * edge) * smoothstep(372, 300, h + 40 * big) * 0.52
    kind = np.where((flank > 0.05) & (flank - 0.1 > best), 2, kind)
    best = np.where(flank > 0.05, np.maximum(best, flank - 0.1 + 0.2 * smoothstep(0.75, 0.35, slope) - 0.16), best)
    hang = smoothstep(0.13, 0.26, gaussian_filter(slope, 6)) * (1 - wild) * 0.55 - 0.18
    kind = np.where(hang > best, 1, kind)
    best = np.maximum(best, hang)
    copse = grid_noise(1 / 260, 2, seed=1290) * 1.5 - 0.62 - 0.6 * plain
    kind = np.where(copse > best, 1, kind)
    best = np.maximum(best, copse)
    m = best + big * 0.85 + mid * 0.42 + fine * 0.13
    # Glades inside the big woods.
    glade = grid_noise(1 / 210, 3, seed=1333, warp_freq=1 / 200, warp_amp=40)
    m -= smoothstep(0.28, 0.5, glade) * 0.55
    m -= smoothstep(0.85, 1.25, slope) * 0.7
    m -= smoothstep(330, 372, h + 30 * big) * 1.4
    # Broadleaf woods give way to conifers with height.
    mix = grid_noise(1 / 180, 3, seed=1340)
    kind = np.where((kind == 1) & (h + 90 * mix > 170), 3, kind)
    kind = np.where((kind == 3) & (h + 120 * mix > 235), 2, kind)
    kind = np.where((kind == 3) & (h + 110 * mix < 95), 1, kind)
    return m.astype(np.float32), kind


def enclose(farm, ang, town_dist, seed=4242):
    """Divide open farmland the way it was enclosed: again and again across the
    long side, along the lie of the land, until each piece is one field."""
    rng = np.random.default_rng(seed)
    out = np.zeros(farm.size, np.int32)
    first, _ = label(farm)
    order = np.argsort(first, axis=None, kind="stable")
    keys = first.ravel()[order]
    start = np.searchsorted(keys, np.arange(1, keys[-1] + 2))
    stack = [order[start[i]:start[i + 1]] for i in range(len(start) - 1)]
    px = CELL * CELL
    n = 0
    while stack:
        idx = stack.pop()
        area = len(idx) * px
        if area < 1500:
            continue
        step = max(1, len(idx) // 4000)
        some = idx[::step]
        r, c = some // N, some % N
        t = np.arctan2(np.sin(4 * ang[r, c]).mean(), np.cos(4 * ang[r, c]).mean()) / 4 + rng.normal(0, 0.05)
        near = float(town_dist[r, c].mean())
        want = np.exp(rng.normal(np.log(lerp(11000, 34000, min(near / 900.0, 1.0))), 0.42))
        ca, sa = np.cos(t), np.sin(t)
        x, z = c * CELL, r * CELL
        u, v = x * ca + z * sa, -x * sa + z * ca
        lu, lv = np.ptp(u), np.ptp(v)
        if area < want * 1.35 and max(lu, lv) < 3.3 * min(lu, lv) + 60:
            n += 1
            out[idx] = n
            continue
        if area < 5200:
            n += 1
            out[idx] = n
            continue
        r, c = idx // N, idx % N
        x, z = (c * CELL).astype(np.float32), (r * CELL).astype(np.float32)
        if lu > lv:
            k = x * ca + z * sa
            o = -x * sa + z * ca
        else:
            k = -x * sa + z * ca
            o = x * ca + z * sa
        k = k + o * rng.normal(0, 0.035) + rng.uniform(0, 5) * np.sin(o / rng.uniform(70, 160) + rng.uniform(0, 6))
        cut = np.quantile(k[::step], rng.uniform(0.40, 0.60))
        m = k < cut
        stack.append(idx[m])
        stack.append(idx[~m])
    return out.reshape(farm.shape)


@njit(cache=True)
def _cell_info(lab, count, x0, z0, cell):
    n = np.zeros(count, np.int64)
    sx = np.zeros(count)
    sz = np.zeros(count)
    for r in range(lab.shape[0]):
        for c in range(lab.shape[1]):
            i = lab[r, c]
            if i > 0:
                n[i] += 1
                sx[i] += x0 + c * cell
                sz[i] += z0 + r * cell
    return n, sx / np.maximum(n, 1), sz / np.maximum(n, 1)


def fields(net, farm, paved, slope):
    """Label farmland into fields that follow the lie of the land and the roads."""
    # Direction: along the nearest regional road when close, else a slow swirl.
    swirl = grid_noise(1 / 2400, 2, seed=55) * 2.4 + 0.35
    f = PolylineField(420.0)
    lines = [r for r in net["roads"] if r["kind"] in ("main", "country", "lane", "highway")]
    for i, r in enumerate(lines):
        f.add(r["p"][::3], i)
    ang = swirl.copy()
    for i, r in enumerate(lines):
        p = r["p"][::3]
        t = np.gradient(p, axis=0)
        a = np.unwrap(np.arctan2(t[:, 1], t[:, 0]))
        a = np.convolve(np.pad(a, 12, mode="edge"), np.ones(25) / 25, mode="valid")
        m = f.tag == i
        ang[m] = np.interp(f.idx[m], np.arange(len(p)), a)
    # Blend on the doubled angle so directions stay perpendicular-symmetric.
    k = smoothstep(420, 200, f.dist)
    c4 = lerp(np.cos(4 * swirl), np.cos(4 * ang), k)
    s4 = lerp(np.sin(4 * swirl), np.sin(4 * ang), k)
    ang = (np.arctan2(gaussian_filter(s4, 12), gaussian_filter(c4, 12)) / 4).astype(np.float32)
    near = np.full((N, N), 1e9, np.float32)
    for q in dp.SETTLEMENTS:
        near = np.minimum(near, np.hypot(X - q["center"][0], Z - q["center"][1]) - q["radius"])
    # Roads, water and woods already cut the land into pieces.
    cells = enclose(farm, ang, np.maximum(near, 0))
    lab = np.zeros((N, N), np.int32)
    edges = np.zeros((N, N), bool)
    edges[1:, :] |= cells[1:, :] != cells[:-1, :]
    edges[:, 1:] |= cells[:, 1:] != cells[:, :-1]
    lab, count = label(farm & ~edges)
    lab = lab.astype(np.int32)
    n, cx, cz = _cell_info(lab, count + 1, -HALF, -HALF, CELL)
    small = n * CELL * CELL < 2600
    lab[small[lab]] = 0
    # Give edge pixels back to the nearest field.
    dist, (ir, ic) = distance_transform_edt(lab == 0, return_indices=True)
    grown = lab[ir, ic]
    lab = np.where(farm & (dist <= 3.0), grown, 0)
    ids = np.unique(lab)
    remap = np.zeros(count + 2, np.int32)
    remap[ids[ids > 0]] = np.arange(1, (ids > 0).sum() + 1)
    lab = remap[lab]
    return lab, ang


def field_types(lab, ang, h, plain):
    count = lab.max() + 1
    n, cx, cz = _cell_info(lab, count, -HALF, -HALF, CELL)
    rng = np.random.default_rng(77)
    u = rng.random(count)
    rows = np.zeros(count, np.float32)
    kind = np.full(count, MEADOW, np.uint8)
    alt = sample(h, cx, cz)
    up = np.clip((alt - 105) / 50, 0, 1)
    for i in range(1, count):
        # Pasture on high ground, crops lower down.
        g = 0.36 + 0.5 * up[i]
        x = u[i]
        if x < g:
            kind[i] = MEADOW
        else:
            y = (x - g) / (1 - g)
            kind[i] = STUBBLE if y < 0.34 else PLOUGH if y < 0.56 else WHEAT if y < 0.79 else HAY if y < 0.90 else MAIZE
        if n[i] * CELL * CELL < 6500 and kind[i] in (PLOUGH, MAIZE, STUBBLE):
            kind[i] = MEADOW
    rr = np.clip(((cz + HALF) / CELL).astype(int), 0, N - 1)
    cc = np.clip(((cx + HALF) / CELL).astype(int), 0, N - 1)
    rows = ang[rr, cc] + np.where(rng.random(count) < 0.35, np.pi / 2, 0)
    return kind, np.mod(rows, np.pi).astype(np.float32), np.column_stack([cx, cz, n * CELL * CELL])


def boundaries(lab, step=1):
    """Polylines along the borders between two fields."""
    pairs = {}
    for axis in (0, 1):
        a = lab[1:, :] if axis == 0 else lab[:, 1:]
        b = lab[:-1, :] if axis == 0 else lab[:, :-1]
        m = (a != b) & (a > 0) & (b > 0)
        r, c = np.nonzero(m)
        lo = np.minimum(a[m], b[m]).astype(np.int64)
        hi = np.maximum(a[m], b[m]).astype(np.int64)
        x = -HALF + c * CELL + (CELL / 2 if axis == 1 else 0)
        z = -HALF + r * CELL + (CELL / 2 if axis == 0 else 0)
        key = lo * 1000003 + hi
        o = np.argsort(key, kind="stable")
        key, x, z = key[o], x[o], z[o]
        cut = np.nonzero(np.diff(key))[0] + 1
        for k, xs, zs in zip(key[np.concatenate([[0], cut])] if len(key) else [], np.split(x, cut), np.split(z, cut)):
            pairs.setdefault(int(k), []).append(np.column_stack([xs, zs]))
    out = []
    for k, parts in pairs.items():
        p = np.vstack(parts)
        if len(p) < 8:
            continue
        c = p.mean(0)
        _, _, vt = np.linalg.svd(p - c, full_matrices=False)
        t = (p - c) @ vt[0]
        o = np.argsort(t)
        p, t = p[o], t[o]
        # Average in 6 m bins along the main direction, split at gaps.
        bins = np.floor(t / 6.0).astype(int)
        ub, start = np.unique(bins, return_index=True)
        pts = np.array([q.mean(0) for q in np.split(p, start[1:])])
        jump = np.nonzero(np.hypot(*np.diff(pts, axis=0).T) > 16)[0] + 1
        for seg in np.split(pts, jump):
            if len(seg) < 3 or np.hypot(*(seg[-1] - seg[0])) < 14:
                continue
            q = seg.copy()
            q[1:-1] = (seg[:-2] + 2 * seg[1:-1] + seg[2:]) / 4
            out.append((k // 1000003, k % 1000003, simplify(q, 0.9)))
    return out


def simplify(p, tol):
    keep = np.zeros(len(p), bool)
    keep[[0, -1]] = True
    stack = [(0, len(p) - 1)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        ab = p[b] - p[a]
        l = np.hypot(*ab)
        w = p[a + 1:b] - p[a]
        dist = np.abs(ab[0] * w[:, 1] - ab[1] * w[:, 0]) / max(l, 1e-9)
        i = int(np.argmax(dist))
        if dist[i] > tol:
            i += a + 1
            keep[i] = True
            stack += [(a, i), (i, b)]
    return p[keep]


def main():
    h = load("s3_height")
    water = load("s3_water")
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    wild = load("s1_wild2")
    plain = np.clip(load("s1_plain2") + grid_noise(1 / 380, 4, seed=1501) * 1.15, 0, 1).astype(np.float32)
    cliff = load("s1_cliff")
    marsh = load("s2_marsh")
    marsh = np.where(marsh > 0, marsh + grid_noise(1 / 70, 3, seed=1502) * 0.7, 0)
    gz, gx = np.gradient(gaussian_filter(h, 1.0), CELL)
    slope = np.hypot(gx, gz).astype(np.float32)
    paved, soft, rail = road_fields(net)
    road = np.minimum(paved.dist, soft.dist)
    wet = water > h + 0.03
    wet_dist = (distance_transform_edt(~wet) * CELL).astype(np.float32)
    town = settled(net)
    log("fields of distance ready")

    clear = np.zeros((N, N), bool)
    for name, x, z, r in dp.EMERGENCE:
        clear |= np.hypot(X - x, Z - z) < r + 8
    m, kind = woods(h, slope, wild, plain, wet_dist)
    forest = (m > 0) & (town < 0.25) & ~clear & (road > 2.5) & (rail.dist > 6) & (wet_dist > 3) & (marsh < 0.4)
    # Drop crumbs and close pinholes.
    dens = gaussian_filter(forest.astype(np.float32), 4)
    forest = (dens > 0.45) & (road > 2.2) & (rail.dist > 6) & (wet_dist > 2.5) & (town < 0.25) & ~clear
    log("woodland", round(float(forest.mean()) * 100, 1), "% of the map")

    smooth_slope = gaussian_filter(slope, 5)
    farm = (~forest) & (town < 0.3) & (wild < 0.55) & (plain < 0.35) & (marsh < 0.35) & (smooth_slope < 0.25) & (road > 1.6) & (rail.dist > 5) & (wet_dist > 5) & ~clear
    farm &= h < 168
    farm = gaussian_filter(farm.astype(np.float32), 2) > 0.55
    farm &= (road > 1.6) & (wet_dist > 4)
    if PLAN:
        lab, ang = fields(net, farm, paved, slope)
        ftype, frow, finfo = field_types(lab, ang, h, plain)
        borders = boundaries(lab)
    else:
        # The fields of the plan, but for new roads and water.
        lab = np.where(forest | (road <= 1.6) | (wet_dist <= 4), 0, load("s4_field", True))
        F = pickle.load(open(cache_path("s4_fields.pkl", True), "rb"))
        ftype, frow, finfo, borders = F["type"], F["row"], F["info"], F["borders"]
    log("fields:", len(ftype) - 1, {NAMES[k]: int((ftype[1:] == k).sum()) for k in np.unique(ftype)})

    land = np.full((N, N), ROUGH, np.uint8)
    land[plain > 0.35] = PLAIN
    upland = (h > 175) & (wild > 0.35)
    land[upland] = MOOR
    land[lab > 0] = ftype[lab[lab > 0]]
    land[forest & (kind == 1)] = BROADLEAF
    land[forest & (kind == 2)] = CONIFER
    land[forest & (kind == 3)] = MIXED
    land[(marsh > 0.35) & ~forest] = MARSH
    n = grid_noise(1 / 35, 3, seed=990)
    steep = slope + 0.14 * n
    land[steep > 0.78] = ROCK
    land[(steep > 0.62) & (steep <= 0.78) & (wild > 0.4) & ~forest] = SCREE
    land[(cliff > 0.3) & (steep > 0.7)] = ROCK
    q = np.hypot((X + 2330) / 1.28, Z + 1774) < 108
    land[q & (h < 172) & (slope < 0.5)] = QUARRY
    land[q & (slope >= 0.5)] = ROCK
    land[(town > 0.3) & (land != ROCK)] = GARDEN
    s = next(s for s in dp.SETTLEMENTS if s["name"] == "Kessler Works")
    works = (X > 2440) & (X < 3120) & (Z > 30) & (Z < 560)
    land[works & (town > 0.02)] = YARD
    land[(Z > 425) & (Z < 535) & (X > 2380) & (X < 3260)] = YARD
    river_d = wet_dist
    land[(river_d < 3.0 + 2.5 * n) & (land != ROCK) & (marsh < 0.4) & (h < 200)] = SAND
    gd = np.hypot(X, Z - 600)
    land[(gd < 62) & (paved.dist > 0.0)] = GREEN
    save("s4_land", land)
    save("s4_field", lab.astype(np.int32))
    save("s4_forest", np.clip(m * 2.2, 0, 1).astype(np.float32) * forest)
    save("s4_paved", paved.dist)
    save("s4_soft", soft.dist)
    save("s4_rail", rail.dist)
    save("s4_wet", wet_dist)
    save("s4_town", town)
    save("s4_slope", slope)
    log("boundaries:", len(borders), "km", round(sum(arclength(q)[-1] for *_, q in borders) / 1000, 1))
    pickle.dump(dict(type=ftype, row=frow, info=finfo, borders=borders), open(cache_path("s4_fields.pkl"), "wb"))


PALETTE = np.array([(118, 142, 70), (196, 172, 100), (112, 84, 62), (104, 150, 76), (150, 140, 60), (168, 172, 92), (128, 134, 76), (120, 104, 44),
                    (48, 76, 48), (92, 92, 48), (104, 112, 70), (164, 156, 98), (122, 110, 78), (126, 122, 118), (150, 146, 138), (110, 134, 74),
                    (132, 126, 118), (176, 168, 154), (178, 168, 138), (112, 150, 66)], np.float32) / 255

if __name__ == "__main__":
    main()
    land = load("s4_land")
    h = load("s3_height")
    w = load("s3_water")
    sh = hillshade(h, CELL, ve=1.6)
    img = PALETTE[land] * (0.45 + 0.8 * sh[..., None])
    img[load("s4_paved") < 0] = (0.35, 0.35, 0.36)
    img[load("s4_soft") < 0] = (0.72, 0.64, 0.5)
    img[load("s4_rail") < 0] = (0.2, 0.18, 0.17)
    img[w > h] = (0.2, 0.36, 0.5)
    b = pickle.load(open(cache_path("s4_fields.pkl"), "rb"))["borders"]
    from PIL import Image, ImageDraw
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    dr = ImageDraw.Draw(im)
    for *_, q in b:
        dr.line([((x + HALF) / CELL, (z + HALF) / CELL) for x, z in q], fill=(38, 58, 30), width=2)
    im.save(cache_path("v_land.png"))
    im.resize((1600, 1600), Image.LANCZOS).save(cache_path("v_land_s.png"))
    im.crop((1650, 2050, 2750, 2950)).save(cache_path("v_land_t.png"))
