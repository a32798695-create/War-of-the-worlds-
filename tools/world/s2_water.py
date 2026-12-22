"""Stage 2: lakes, dam valley, quarry, river, streams, ponds, marsh.

Everything that holds water gets a level that never rises downstream, a carved
bed below it and firm ground beside it."""
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d, label, minimum_filter

import design as d
from common import *

A = -HALF + np.arange(N) * CELL
X, Z = np.meshgrid(A.astype(np.float32), A.astype(np.float32))

MARSH = [(430, 2300, 330, 190), (60, 2330, 210, 120), (880, 2130, 150, 150), (-1010, -2160, 230, 170), (760, 2470, 170, 110)]


def window(x, z, r):
    c0, c1 = np.clip([int((x - r + HALF) / CELL), int((x + r + HALF) / CELL) + 2], 0, N)
    r0, r1 = np.clip([int((z - r + HALF) / CELL), int((z + r + HALF) / CELL) + 2], 0, N)
    return slice(r0, r1), slice(c0, c1)


def curvature(p):
    t = np.gradient(gaussian_filter1d(p[:, :2], 6, axis=0), axis=0)
    a = np.unwrap(np.arctan2(t[:, 1], t[:, 0]))
    k = np.gradient(a) / np.maximum(np.linalg.norm(t, axis=1), 1e-6)
    return gaussian_filter1d(k, 10)


def level_ground(h):
    """The Market Green: gently sloping, no bumps, blended into the town."""
    gx, gz = 0.0, 600.0
    s = window(gx, gz, 280)
    x, z = X[s], Z[s]
    dist = np.hypot(x - gx, z - gz)
    m = dist < 74
    A_ = np.column_stack([x[m] - gx, z[m] - gz, np.ones(m.sum())])
    a, b, c = np.linalg.lstsq(A_, h[s][m], rcond=None)[0]
    k = min(1.0, 0.021 / max(np.hypot(a, b), 1e-6))
    plane = c + (a * (x - gx) + b * (z - gz)) * k
    w = smoothstep(215, 76, dist)
    h[s] = lerp(h[s], plane, w)
    log("green at", round(float(c), 2), "slope", round(float(np.hypot(a, b)), 4))


def isley(h):
    poly = catmull(d.ISLEY, 4.0, closed=True)
    mask = poly_mask(poly)
    sd = signed_distance(mask)
    wob = grid_noise(1 / 70, 4, seed=610) * 9
    ax, az = d.DAM["axis"]
    cx, cz = d.DAM["center"]
    past = (X - cx) * -az + (Z - cz) * ax
    across = (X - cx) * ax + (Z - cz) * az
    near = smoothstep(90, 40, np.abs(across) - d.DAM["length"] / 2) * smoothstep(140, 60, np.abs(past))
    sd2 = sd + wob * (1 - near)
    lv = d.ISLEY_LEVEL
    inside = np.maximum(-sd2, 0)
    toward_dam = np.clip(1 - np.hypot(X - cx, Z - cz) / 1000, 0, 1)
    bed = lv - 0.4 - np.minimum(inside * 0.16, 9 + 26 * toward_dam) - np.maximum(inside - 30, 0) * 0.03
    h = np.where(sd2 < 0, np.minimum(h, bed), h)
    # Shore: a drawdown beach, then the hillside.
    out = np.maximum(sd2, 0)
    ds = (past > 0) & (np.abs(across) < d.DAM["length"] / 2 + 160)
    beach = lv + 0.1 + out * 0.16 + np.maximum(out - 14, 0) * 0.5 + np.maximum(out - 60, 0) * 0.7
    h = np.where((sd2 >= 0) & (out < 160) & ~ds, np.minimum(h, beach), h)
    hold = lv + 0.5 + np.minimum(out * 0.10, 2.5) - np.maximum(out - 60, 0) * 0.3
    h = np.where((sd2 >= 0) & (out < 200) & ~ds, np.maximum(h, hold), h)
    # Dam valley: bed profile across the gorge under and below the wall.
    a = np.abs(across) / (d.DAM["length"] / 2)
    river_bed = 112.0
    prof = river_bed + (d.DAM["crest"] + 1.0 - river_bed) * np.clip(a, 0, 3) ** 1.55
    prof = np.minimum(prof, d.DAM["crest"] + 1.0 + (np.maximum(a, 1) - 1) * 12)
    k = smoothstep(-34, -20, past) * smoothstep(150, 40, past) * smoothstep(1.7, 1.1, a)
    h = lerp(h, prof, k)
    # Abutments must stand above the crest.
    k = (smoothstep(-40, -10, past) * smoothstep(40, 12, past)) * smoothstep(1.0, 1.06, a) * smoothstep(1.8, 1.2, a)
    h = np.where(k > 0, np.maximum(h, lerp(h, d.DAM["crest"] + 0.6, k)), h)
    k = smoothstep(-6, 14, past) * smoothstep(130, 80, past) * smoothstep(0.96, 1.04, a) * smoothstep(2.1, 1.7, a)
    h = lerp(h, gaussian_filter(h, 5), k)
    water = np.where((sd2 < 6) & (past < 2), lv, -1e5)
    return h.astype(np.float32), water.astype(np.float32)


def quarry(h):
    """Ganton Quarry: benches blasted into the south face of the ridge."""
    cx, cz, floor = -2330.0, -1800.0, 158.0
    s = window(cx, cz, 260)
    x, z = X[s], Z[s]
    n1 = fbm(x[0, 0], z[0, 0], CELL, *x.shape, 1 / 46.0, 3, 0.5, 2.0, 901, 0.0, 0.0)
    n2 = fbm(x[0, 0], z[0, 0], CELL, *x.shape, 1 / 13.0, 2, 0.5, 2.0, 902, 0.0, 0.0)
    r = np.hypot((x - cx) / 1.28, (z - cz - 26) / 1.0)
    e = 112.0 - r + n1 * 15 + n2 * 2.4          # metres inside the pit outline
    level = floor + 13.5 * (smoothstep(43, 39.5, e) + smoothstep(29, 25.5, e) + smoothstep(15, 11.5, e)) + 60 * smoothstep(2.5, -1.5, e)
    level += n2 * 0.35 + n1 * 0.5
    a = h[s]
    out = np.where(e > -2, np.minimum(a, level), a)
    # Fill the mouth so the floor runs out level to the road.
    mouth = smoothstep(20, 34, e)
    out = lerp(out, np.maximum(out, floor + n2 * 0.25), mouth)
    ramp = smoothstep(120, 60, np.abs(x - cx)) * smoothstep(-1790, -1760, z) * smoothstep(-1570, -1680, z)
    out = lerp(out, lerp(floor, out, smoothstep(-1700, -1600, z)), ramp * 0.9)
    h[s] = out
    pool = np.hypot((x + 2392) / 1.5, z + 1812) + n1 * 9
    h[s] = np.where(pool < 26, np.minimum(h[s], floor - 0.9 - np.minimum((21 - pool) * 0.22, 3.2)), h[s])
    w = np.full(a.shape, -1e5, np.float32)
    w[pool < 24] = floor - 0.75
    log("quarry floor", floor, "rim", float(a[e > 0].max()))
    return s, w


def carve(h, water, p, kind):
    """p: x, z, level, half width per sample. Cuts bed and banks, raises low ground beside."""
    reach = 90.0 if kind == "river" else 46.0
    x0, x1 = p[:, 0].min() - reach, p[:, 0].max() + reach
    z0, z1 = p[:, 1].min() - reach, p[:, 1].max() + reach
    c0, c1 = max(0, int((x0 + HALF) / CELL)), min(N, int((x1 + HALF) / CELL) + 2)
    r0, r1 = max(0, int((z0 + HALF) / CELL)), min(N, int((z1 + HALF) / CELL) + 2)
    s = (slice(r0, r1), slice(c0, c1))
    f = PolylineField(reach, -HALF + c0 * CELL, -HALF + r0 * CELL, CELL, r1 - r0, c1 - c0)
    f.add(p[:, :2])
    near = f.dist < reach
    i = np.arange(len(p))
    lv = np.interp(f.idx, i, p[:, 2])
    hw = np.interp(f.idx, i, p[:, 3])
    dist = f.dist
    x, z = X[s], Z[s]
    n = fbm(x[0, 0], z[0, 0], CELL, *x.shape, 1 / 26.0, 3, 0.5, 2.0, 77, 0.0, 0.0)
    g = h[s]
    if kind == "river":
        k = np.interp(f.idx, i, curvature(p)) * f.side      # > 0 on the inside of a bend
        inner = np.clip(k * 130, -1, 1)
        gorge = np.interp(f.idx, i, p[:, 4])
        w = hw * (1 + 0.10 * n) + 2.5 * np.clip(inner, 0, 1)
        t = np.clip(dist / np.maximum(w, 0.1), 0, 1)
        depth = (1.9 + 0.9 * np.interp(f.idx, i, np.sin(p[:, 5] / 41.0))) * (1 - 0.35 * gorge)
        bed = lv - 0.12 - depth * (1 - t ** lerp(3.2, 1.25, np.clip(inner * 0.5 + 0.5, 0, 1)))
        o = np.maximum(dist - w, 0) + n * 0.6
        o = np.maximum(o, 0)
        steep = np.minimum(o * 0.85, 1.5) + np.maximum(o - 1.8, 0) * 0.22
        beach = np.minimum(o * 0.11, 1.1) + np.maximum(o - 10, 0) * 0.25
        rise = lerp(steep, beach, smoothstep(0.05, 0.6, inner))
        rise = lerp(rise, o * 0.9, gorge)
        hold = 0.55 + np.minimum(o * 0.10, 0.9) - np.maximum(o - 34, 0) * 0.05 - 0.002 * np.maximum(o - 34, 0) ** 2
    else:
        w = hw + 0.7 + 0.5 * n
        t = np.clip(dist / np.maximum(w, 0.1), 0, 1)
        bed = lv - 0.18 - (0.22 + 0.11 * hw) * (1 - t ** 2)
        o = np.maximum(dist - w + n * 0.5, 0)
        n2 = fbm(x[0, 0], z[0, 0], CELL, *x.shape, 1 / 75.0, 2, 0.5, 2.0, 78, 0.0, 0.0)
        rise = 0.12 + np.minimum(o * (0.36 + 0.25 * n2), 1.1) + np.maximum(o - 2.6, 0) * (0.34 + 0.5 * n2)
        hold = 0.32 + np.minimum(o * 0.09, 0.5) - np.maximum(o - 12, 0) * 0.055 - 0.003 * np.maximum(o - 12, 0) ** 2
    cut = np.where(dist <= w, bed, np.minimum(g, lv + rise))
    out = np.where(dist <= w, np.minimum(bed, g), np.maximum(cut, lv + hold))
    # Ground may never close over the channel.
    out = np.where(dist <= w, bed, out)
    h[s] = np.where(near, out, g).astype(np.float32)
    wide = dist < w + (3.0 if kind == "river" else 1.4)
    water[s] = np.where(near & wide, lv, water[s])


def stream_profile(h, p, end_level):
    side = np.gradient(p[:, :2], axis=0)
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    nrm = np.column_stack([-side[:, 1], side[:, 0]])
    g = np.min([sample(h, p[:, 0] + nrm[:, 0] * k, p[:, 1] + nrm[:, 1] * k) for k in (-6, -3, 0, 3, 6)], axis=0)
    g = gaussian_filter1d(g, 5) - 0.75
    cut = np.minimum.accumulate(g)
    fill = np.maximum.accumulate(g[::-1])[::-1]
    w = 0.72 * cut + 0.28 * fill
    s = arclength(p)
    w = np.maximum(w, end_level + (s[-1] - s) * 0.0012)
    w = np.minimum.accumulate(gaussian_filter1d(w, 6))
    w = np.minimum.accumulate(np.maximum(w, end_level))
    w[-6:] = np.minimum(w[-6:], end_level + 0.02)
    return w


def ponds(h, water):
    out = []
    smooth = gaussian_filter(h, 4)
    for x, z, r, el, ang, name in d.PONDS:
        # Settle into the nearest natural hollow.
        reach = 90 if r < 30 else 130
        s = window(x, z, reach)
        g = smooth[s]
        rad = np.hypot(X[s] - x, Z[s] - z)
        wet = water[s] > -1e4
        from scipy.ndimage import binary_dilation
        blocked = binary_dilation(wet, iterations=int((r * el + 26) / CELL))
        cost = g + 0.02 * rad + np.where(rad > reach - 6, 1e4, 0) + np.where(blocked, 1e4, 0)
        k = np.unravel_index(np.argmin(cost), cost.shape)
        x, z = float(X[s][k]), float(Z[s][k])
        s = window(x, z, r * el + 90)
        xx, zz = X[s] - x, Z[s] - z
        u = (xx * np.cos(ang) + zz * np.sin(ang)) / np.sqrt(el)
        v = (-xx * np.sin(ang) + zz * np.cos(ang)) * np.sqrt(el)
        n = fbm(X[s][0, 0], Z[s][0, 0], CELL, *xx.shape, 1 / (r * 1.5), 3, 0.5, 2.0, int(abs(x) + abs(z)), 0.0, 0.0)
        q = np.hypot(u, v) - r * (1 + 0.42 * n)          # signed distance-ish, < 0 in water
        ring = (q > 3) & (q < 9)
        lv = float(np.percentile(h[s][ring], 22)) - 0.35
        depth = 1.9 if r < 30 else 4.5
        bed = lv - 0.15 - depth * smoothstep(0, r * 0.75, -q)
        o = np.maximum(q, 0)
        g = h[s]
        shore = np.minimum(g, lv + 0.10 + o * 0.20 + np.maximum(o - 5, 0) * 0.25)
        shore = np.maximum(shore, lv + 0.3 + np.minimum(o * 0.06, 0.5) - np.maximum(o - 10, 0) * 0.07)
        h[s] = np.where(q < 0, bed, np.where(o < 50, shore, g))
        water[s] = np.where(q < 2.5, lv, water[s])
        out.append((x, z, r, lv, name))
    return out


def marsh(h, water):
    """Reed beds with shallow pools near the slow lower streams."""
    zone = np.zeros((N, N), np.float32)
    for x, z, a, b in MARSH:
        s = window(x, z, max(a, b) * 1.5)
        q = np.hypot((X[s] - x) / a, (Z[s] - z) / b)
        zone[s] = np.maximum(zone[s], smoothstep(1.15, 0.7, q))
    n = grid_noise(1 / 44, 3, seed=701, warp_freq=1 / 90, warp_amp=20)
    base = gaussian_filter(h, 9)
    flat = minimum_filter(base, 25)
    ok = (water < -1e4) & (zone > 0.3)
    h[:] = np.where(water < -1e4, lerp(h, lerp(h, flat + 0.55 + n * 0.5, 0.85), zone * 0.9), h)
    pool = ok & (n > 0.16) & (zone > 0.6)
    lab, cnt = label(pool)
    if cnt:
        idx = np.arange(1, cnt + 1)
        from scipy.ndimage import maximum_filter, minimum, sum as nsum
        size = nsum(pool, lab, idx)
        lv = minimum(h, lab, idx) - 0.10
        table = np.concatenate([[-1e5], np.where(size > 14, lv, -1e5)])
        wl = table[lab].astype(np.float32)
        keep = wl > -1e4
        h[:] = np.where(keep, wl - 0.12 - 0.9 * np.clip((n - 0.16) * 3.2, 0, 1), h)
        grow = maximum_filter(wl, 3)
        water[:] = np.where((water < -1e4) & (grow > -1e4), grow, water)
        log("marsh pools", int((size > 14).sum()))
    return zone


def fill_hollows(h):
    """Closed hollows would be lakes. Raise them to their spill level, keeping a
    little of the relief, so that water always finds the river."""
    from erosion import drain
    from scipy.ndimage import zoom
    a = h[::2, ::2].astype(np.float64)
    f = PolylineField(20.0, cell=4.0)
    main_ = catmull(d.RIVER, 4.0)
    up = catmull(d.RIVER_UPPER, 4.0)
    f.add(main_, 0)
    f.add(up, 1)
    lake = poly_mask(catmull(d.ISLEY, 6.0, closed=True), 4.0)
    fixed = lake | (f.dist < 10)
    lv = np.where(f.tag == 0, np.interp(f.idx, np.arange(len(main_)), main_[:, 2]), np.interp(f.idx, np.arange(len(up)), up[:, 2]))
    a = np.where(f.dist < 10, lv + 0.4, a)
    a[lake] = d.ISLEY_LEVEL
    order = np.zeros(a.size, np.int64)
    recv = np.zeros(a.size, np.int64)
    filled = np.zeros_like(a)
    drain(a, fixed, order, recv, filled)
    deep = np.maximum(filled - a, 0)
    deep = np.where(deep > 0.8, deep - 0.25 * np.minimum(deep, 2.0), 0)
    deep = gaussian_filter(deep, 3)
    from s1_terrain import upsample
    log("hollows filled, deepest", float(deep.max()))
    return (h + upsample(deep, 1)).astype(np.float32)


def main():
    h = load("s1_height")
    before = load("s1_macro")
    from s1_terrain import upsample
    base = upsample(upsample(before, 1), 1)
    h = np.maximum(h, base - 13.0).astype(np.float32)       # no runaway pits
    h = fill_hollows(h)
    level_ground(h)
    h, water = isley(h)
    qs, qw = quarry(h)

    courses = {}
    up = catmull(d.RIVER_UPPER, 2.0)
    main_ = catmull(d.RIVER, 2.0)
    for name, p, g in (("upper", up, 0.55), ("corrow", main_, None)):
        lv = np.minimum.accumulate(gaussian_filter1d(p[:, 2], 12))
        s = arclength(p)
        gorge = np.full(len(p), g) if g is not None else smoothstep(-1500, -1850, p[:, 1])
        q = np.column_stack([p[:, 0], p[:, 1], lv, p[:, 3] * 0.5, gorge, s])
        if name == "upper":
            q[:, 2] = np.maximum(q[:, 2], d.ISLEY_LEVEL)
            open_water = sample((water > h).astype(np.float32), q[:, 0], q[:, 1]) > 0.5
            q = q[:max(10, int(np.argmax(open_water)) + 6)]
        courses[name] = q
    carve(h, water, courses["upper"], "river")
    carve(h, water, courses["corrow"], "river")
    river = courses["corrow"]
    zone = marsh(h, water)
    # River and marsh first, then streams cut through to meet them.
    for name, pts in d.STREAMS.items():
        p = catmull(pts, 2.0)
        j = np.argmin(np.hypot(river[:, 0] - p[-1, 0], river[:, 1] - p[-1, 1]))
        lv = stream_profile(h, p, river[j, 2])
        q = np.column_stack([p[:, 0], p[:, 1], lv, np.maximum(p[:, 2] * 0.5, 0.9), np.zeros(len(p)), arclength(p)])
        keep = np.hypot(river[j, 0] - p[:, 0], river[j, 1] - p[:, 1]) > river[j, 3] * 0.55
        q = q[keep]
        courses[name] = q
        carve(h, water, q, "stream")
        log(f"{name}: {lv[0]:.1f} -> {lv[-1]:.1f} m over {arclength(p)[-1]:.0f} m")
    carve(h, water, courses["corrow"], "river")
    pond_list = ponds(h, water)
    w = water[qs]
    water[qs] = np.where(qw > -1e4, qw, w)
    # Lake again, so nothing spilled into it.
    lake = water == np.float32(d.ISLEY_LEVEL)
    wet = water > h + 0.02
    log("water area km2", float(wet.sum() * CELL * CELL / 1e6), "pits", float(h.min()))
    save("s2_height", h.astype(np.float32))
    save("s2_water", water.astype(np.float32))
    save("s2_marsh", zone.astype(np.float32))
    np.savez(cache_path("s2_courses.npz"), **{k.replace(" ", "_"): v for k, v in courses.items()})
    json.dump(pond_list, open(cache_path("s2_ponds.json"), "w"))


if __name__ == "__main__":
    main()
