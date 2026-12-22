"""Stage 1: large landforms. Regional heights + ridges -> river incision ->
droplet erosion -> cliffs. Output: 2 m heights before any man-made change."""
import sys

import numpy as np
from scipy.interpolate import RBFInterpolator
from scipy.ndimage import gaussian_filter, zoom

import design as d
from common import *
from erosion import droplets, evolve

C8 = 8.0


def axes(cell):
    n = int(round(2 * HALF / cell))
    a = -HALF + np.arange(n) * cell
    return np.meshgrid(a, a)


def regional(cell):
    pts, val = [], []
    for z, row in d.ANCHORS.items():
        for x, h in zip(d.ANCHOR_X, row):
            pts.append((x, z))
            val.append(h)
    f = RBFInterpolator(np.array(pts) / 1000.0, np.array(val, float), kernel="thin_plate_spline", smoothing=0.002)
    coarse = 64.0
    n = int(2 * HALF / coarse) + 3
    a = (-HALF - coarse + np.arange(n) * coarse) / 1000.0
    X, Z = np.meshgrid(a, a)
    g = f(np.column_stack([X.ravel(), Z.ravel()])).reshape(n, n)
    from scipy.ndimage import map_coordinates
    m = int(2 * HALF / cell)
    t = (np.arange(m) * cell + coarse) / coarse
    R, C = np.meshgrid(t, t, indexing="ij")
    return map_coordinates(g, [R, C], order=3).astype(np.float32)


def ridge_field(cell):
    """Highest crest influence at each point, with noisy crests and flanks."""
    n = int(2 * HALF / cell)
    best = np.full((n, n), -1e3, np.float32)
    for k, line in enumerate(d.RIDGES):
        p = catmull(np.array(line, float), 12.0)
        f = PolylineField(1500.0, cell=cell)
        f.add(p)
        crest = np.interp(f.idx.ravel(), np.arange(len(p)), p[:, 2]).reshape(n, n)
        dist = f.dist
        fall = 0.44 * dist + 26.0 * (np.exp(-dist / 60.0) - 1.0) - 0.00009 * np.minimum(dist, 1500) ** 2
        best = np.maximum(best, np.where(dist < 1499, crest - fall, -1e3))
    return best


def river_levels():
    up = catmull(d.RIVER_UPPER, 4.0)
    main = catmull(d.RIVER, 4.0)
    for p in (up, main):
        p[:, 2] = np.minimum.accumulate(p[:, 2])
    return up, main


# Places where the ground is calmer than its surroundings: x, z, radius, noise factor.
CALM = [(20, 640, 560, 0.30), (1130, -740, 330, 0.40), (-1470, -290, 260, 0.45), (2620, -1480, 280, 0.50),
        (2300, 2260, 280, 0.45), (2760, 260, 560, 0.12), (1500, -960, 160, 0.3)]


def macro():
    n = int(2 * HALF / C8)
    X, Z = axes(C8)
    base = regional(C8)
    ridge = ridge_field(C8)
    warp_a = grid_noise(1 / 560, 5, seed=11, warp_freq=1 / 900, warp_amp=170, cell=C8)
    broad = grid_noise(1 / 1500, 3, seed=71, warp_freq=1 / 2000, warp_amp=200, cell=C8)
    rid = grid_noise(1 / 900, 6, gain=0.52, seed=23, warp_freq=1 / 1400, warp_amp=260, cell=C8, kind="ridged")
    # How wild the ground is: mountains 1, western hills ~0.5, farmland ~0.1, plain ~0.
    wild = smoothstep(-1500, -2850, Z + 320 * warp_a)
    west = smoothstep(-1300, -2700, X + 300 * warp_a) * smoothstep(1700, 700, Z + 200 * broad)
    plain = smoothstep(1300, 1950, Z + 150 * broad) * smoothstep(-700, -1450, X + 200 * broad)
    calm = np.ones((n, n), np.float32)
    for cx, cz, r, f in CALM:
        calm = np.minimum(calm, lerp(f, 1.0, smoothstep(r * 0.55, r * 1.5, np.hypot(X - cx, Z - cz))))
    rolling = (1 - 0.92 * plain) * calm
    h = smax(base, ridge + 40 * warp_a * np.clip(wild + west, 0, 1), 34.0)
    h = h + (rid - 0.48) * 135 * np.clip(0.95 * wild + 0.45 * west, 0, 1)
    h = h + warp_a * (40 * rolling + 46 * west + 22 * wild)
    h = h + broad * (44 * rolling + 30 * wild)
    h = h + grid_noise(1 / 170, 3, seed=5, cell=C8) * (3.2 * rolling + 0.4)
    # Keep the skyline low: soft ceiling above 390 m.
    h = np.where(h > 390, 390 + 92 * (1 - np.exp(-(h - 390) / 120)), h)

    # Railway and trunk road were laid where the ground was kind.
    import design_roads as dr
    for name, sigma, reach, strength in (("Corrow Valley Line", 190, 380, 0.92), ("Corrow Trunk Road", 120, 260, 0.8)):
        line = next(r for r in dr.R if r["name"] == name)
        f = PolylineField(reach, cell=C8)
        f.add(catmull(np.array(line["pts"]), 12.0))
        k = smoothstep(reach, reach * 0.25, f.dist) * strength * smoothstep(-4000, -3400, X + (name != "Corrow Valley Line") * 900)
        h = lerp(h, gaussian_filter(h, sigma / C8), k)

    # The valley: water level near the river, floodplain, then terraces.
    up, main = river_levels()
    f = PolylineField(1600.0, cell=C8)
    f.add(up, 0)
    f.add(main, 1)
    lv = np.where(f.tag == 1, np.interp(f.idx.ravel(), np.arange(len(main)), main[:, 2]).reshape(n, n),
                  np.interp(f.idx.ravel(), np.arange(len(up)), up[:, 2]).reshape(n, n))
    dist = f.dist
    upper = (f.tag == 0) * 1.0
    gorge = np.clip(smoothstep(-1480, -1850, Z), 0, 1) * (1 - upper)
    lowland = (1 - gorge) * (1 - upper)
    width = lowland * (125 + 150 * broad + 60 * warp_a + 55 * smoothstep(900, 2200, Z)) + gorge * 20 + upper * (34 + 60 * warp_a)
    slope = lowland * (0.045 + 0.05 * np.clip(warp_a, 0, 1)) + gorge * 0.62 + upper * 0.36
    outer = np.maximum(dist - np.maximum(width, 14), 0)
    valley = lv + 1.9 + dist * 0.006 + slope * outer + 0.00006 * outer ** 2 * lowland
    near = smoothstep(1500, 500, dist)
    h = lerp(h, smin(h, valley, 9.0), near)
    # Never let ground near the river fall below the water.
    h = np.maximum(h, np.where(dist < 1500, lv + 1.5 + np.minimum(dist, 400) * 0.004, -1e3))

    lake = poly_mask(catmull(d.ISLEY, 6.0, closed=True), C8)
    ls = signed_distance(lake, C8)
    out = np.maximum(ls, 0)
    ax, az = d.DAM["axis"]
    cx, cz = d.DAM["center"]
    past = (X - cx) * -az + (Z - cz) * ax          # metres downstream of the crest
    across = np.abs((X - cx) * ax + (Z - cz) * az)
    below = smoothstep(-30, 60, past) * smoothstep(420, 200, across) * smoothstep(900, 500, past)
    h = np.where(ls < 700, smin(h, d.ISLEY_LEVEL + 1.0 + out * (0.30 + 0.14 * warp_a) + 0.0007 * out ** 2, 14.0), h)
    rim = d.ISLEY_LEVEL + 1.5 + np.minimum(out, 260) * 0.10 - np.maximum(out - 160, 0) * 0.35
    h = np.where(ls < 500, np.maximum(h, lerp(rim, -1e3, below)), h)
    h[lake] = d.ISLEY_LEVEL

    fixed = lake | (dist < 14)
    h = np.where(dist < 14, lv, h)
    # Streams start as shallow troughs so incision follows the design.
    sf = PolylineField(260.0, cell=C8)
    for i, p in enumerate(d.STREAMS.values()):
        sf.add(catmull(p, 6.0), i)
    trough = 6.5 * np.exp(-(sf.dist / (52 + 40 * warp_a)) ** 2) + 5.0 * np.exp(-(sf.dist / 130) ** 2)
    h = h - trough * (~fixed) * (0.35 + 0.65 * (1 - plain))
    h += np.random.default_rng(4).normal(0, 0.12, h.shape) * (~fixed)
    K = 0.0017 * (0.30 + 1.0 * np.clip(wild + 0.55 * west, 0, 1)) * (1 - 0.85 * plain)
    K *= 1.0 + 0.8 * warp_a
    D = 0.06 + 0.13 * (1 - np.clip(wild + 0.4 * west, 0, 1))
    log("macro shapes ready", float(h.min()), float(h.max()))
    e, area = evolve(h, fixed, K, D, C8, 26.0, 46, log=log)
    log("incised", float(e.min()), float(e.max()))
    save("s1_wild", np.clip(wild + 0.5 * west, 0, 1).astype(np.float32))
    save("s1_plain", plain.astype(np.float32))
    save("s1_area", area.astype(np.float32))
    save("s1_macro", e.astype(np.float32))
    return e


def upsample(a, order=3):
    """Double the resolution keeping sample 0 in place."""
    from scipy.ndimage import map_coordinates
    n = a.shape[0]
    t = np.minimum(np.arange(2 * n) * 0.5, n - 1)
    R, C = np.meshgrid(t, t, indexing="ij")
    return map_coordinates(a.astype(np.float64), [R, C], order=order, mode="nearest")


def strata(h, cell, wild):
    """Bands of hard rock: where strength is high, slopes break into cliffs and ledges."""
    X, Z = axes(cell)
    gz, gx = np.gradient(gaussian_filter(h, 24.0 / cell), cell)
    slope = np.hypot(gx, gz)
    pick = grid_noise(1 / 430, 3, seed=301, cell=cell)
    strength = smoothstep(0.02, 0.22, pick) * smoothstep(0.22, 0.42, slope) * smoothstep(0.25, 0.6, wild)
    # Places that must have real cliffs.
    for x, z, r, s in [(700, -3340, 330, 1.0), (-2500, -3230, 360, 1.0), (640, -1780, 230, 0.9), (2050, -3300, 300, 1.0),
                       (-3300, -1050, 380, 0.9), (-900, -3420, 260, 0.95), (3480, -3050, 280, 0.9), (420, -1880, 200, 0.8)]:
        f = smoothstep(r, r * 0.45, np.hypot(X - x, Z - z)) * smoothstep(0.12, 0.30, slope) * s
        strength = np.maximum(strength, f)
    warp = grid_noise(1 / 260, 3, seed=88, cell=cell) * 0.55 + grid_noise(1 / 38, 2, seed=89, cell=cell) * 0.10
    T = 31.0
    g = h / T + warp
    k = np.floor(g)
    f = g - k
    lo = 0.60 + 0.12 * grid_noise(1 / 150, 2, seed=93, cell=cell)
    sharp = 0.16 * f + 0.84 * smoothstep(lo, lo + 0.24, f)
    out = T * (k + lerp(f, sharp, 0.92 * strength) - warp)
    return out, strength


def detail(e8):
    wild = upsample(upsample(load("s1_wild"), 1), 1)
    plain = upsample(upsample(load("s1_plain"), 1), 1)
    w4, p4 = wild[::2, ::2], plain[::2, ::2]
    h = upsample(e8)
    gz, gx = np.gradient(h, 4.0)
    steep = np.clip(np.hypot(gx, gz) / 0.5, 0, 1)
    h += (grid_noise(1 / 130, 4, seed=41, cell=4.0, kind="ridged") - 0.5) * 11.0 * w4 * (0.3 + 0.7 * steep)
    h += grid_noise(1 / 48, 3, seed=42, cell=4.0) * 1.6 * (0.10 + w4) * (1 - 0.8 * p4)
    h, cliff = strata(h, 4.0, w4)
    tile = 256
    dens = w4.reshape(2048 // tile, tile, 2048 // tile, tile).mean((1, 3))
    log("droplets at 4 m")
    hard = (0.05 + 0.95 * w4) * (1 - 0.75 * cliff) * (1 - 0.9 * p4)
    h = droplets(h, hard, 0.55, steps=70, seed=10, tile=tile, density=0.25 + 0.75 * dens, erode=0.28, deposit=0.28, radius=3)
    h2 = upsample(h)
    c2 = np.clip(upsample(cliff, 1), 0, 1)
    # Broken rock on the faces, soft humps elsewhere.
    h2 += (grid_noise(1 / 21, 3, seed=52, kind="ridged") - 0.45) * (0.5 * wild + 3.4 * c2)
    h2 += grid_noise(1 / 30, 3, seed=53) * (0.22 + 0.5 * wild) * (1 - 0.7 * plain)
    log("droplets at 2 m")
    hard = (0.03 + 0.9 * wild) * (1 - 0.8 * c2)
    dens = wild.reshape(4096 // tile, tile, 4096 // tile, tile).mean((1, 3))
    h2 = droplets(h2, hard, 0.22, steps=60, seed=20, tile=tile, density=dens, erode=0.22, deposit=0.25, radius=2)
    log("landforms", float(h2.min()), float(h2.max()))
    save("s1_cliff", c2.astype(np.float32))
    save("s1_height", h2.astype(np.float32))
    save("s1_wild2", wild.astype(np.float32))
    save("s1_plain2", plain.astype(np.float32))


if __name__ == "__main__":
    e = load("s1_macro") if "--keep-macro" in sys.argv else macro()
    detail(e)
