"""Stage 6: rasters the game loads. Written as lossless WebP images (16-bit values as low,
high byte in red, green) to resources/world/:
  height      4096 px, 2 m    ground
  far_height  512 px, 16 m    smoothed ground with the water filled in, for the distance
  ground_ids  4096 px, 2 m    low four bits: layer; high four: distance to tracks
  aux_map     2048 px, 4 m    grass height, dryness, crop row direction, distance to paving
  water       1024 px, 8 m    level of the water; wet: one bit per 2 m cell
  land        2048 px, 4 m    land class; biome 1024 px, 8 m"""
import json
import os
import pickle

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, maximum_filter

import design_places as dp
from common import *
from places_lib import BUILT
from s4_land import *
from s7_meshes import joined

LAYER = {n: i for i, n in enumerate(["meadow", "dry_grass", "leaf_litter", "needles", "dirt", "mud", "gravel", "plough", "stubble", "rock_a", "rock_b", "sand", "moss", "scree", "wheat", "moor"])}
H_LOW, H_RANGE = 20.0, 500.0
# Land class -> (main layer, second layer, share of the second, noise strength, grass height in metres)
COVER = {
    MEADOW: ("meadow", "dry_grass", 0.16, 0.55, 0.30), STUBBLE: ("stubble", "dirt", 0.05, 0.35, 0.10), PLOUGH: ("plough", "dirt", 0.0, 0.1, 0.0), WHEAT: ("wheat", "dirt", 0.0, 0.25, 0.12),
    MAIZE: ("dirt", "dry_grass", 0.2, 0.5, 0.0), HAY: ("dry_grass", "meadow", 0.42, 0.5, 0.09), ROUGH: ("meadow", "dry_grass", 0.42, 0.9, 0.55), BROADLEAF: ("leaf_litter", "moss", 0.08, 0.75, 0.10),
    CONIFER: ("needles", "moss", 0.18, 0.9, 0.05), MIXED: ("leaf_litter", "needles", 0.45, 1.0, 0.06), MARSH: ("moss", "mud", 0.35, 0.9, 0.62), PLAIN: ("dry_grass", "meadow", 0.22, 0.6, 0.48),
    MOOR: ("moor", "dry_grass", 0.32, 1.0, 0.32), ROCK: ("rock_a", "rock_b", 0.4, 1.4, 0.0), SCREE: ("scree", "moor", 0.25, 1.0, 0.05), GARDEN: ("meadow", "moss", 0.10, 0.5, 0.09),
    YARD: ("gravel", "scree", 0.22, 0.8, 0.0), QUARRY: ("gravel", "scree", 0.35, 1.0, 0.0), SAND: ("sand", "gravel", 0.3, 0.9, 0.0), GREEN: ("meadow", "moss", 0.06, 0.3, 0.07),
}
BIOME = dict(MEADOW=0, FOREST=1, FARMLAND=2, TOWN=3, INDUSTRIAL=4, HILLS=5, MOUNTAIN=6, WETLAND=7, RIVERSIDE=8, PLAINS=9)


def raster(name, a, mode):
    path = os.path.join(OUT, name + ".webp")
    Image.fromarray(a, mode).save(path, lossless=True, quality=45, method=2, exact=True)
    log(os.path.basename(path), round(os.path.getsize(path) / 1e6, 2), "MB")


def u16(name, value):
    v = np.clip(np.round(value), 0, 65535).astype(np.uint16)
    lo, hi = (v & 255).astype(np.uint8), (v >> 8).astype(np.uint8)
    raster(name, np.dstack([lo, hi, np.zeros_like(lo)]), "RGB")


def steps(x, n):
    """0..1 to bytes in n levels, so the file packs well."""
    return np.round(np.round(np.clip(x, 0, 1) * (n - 1)) * 255 / (n - 1)).astype(np.uint8)


def spread(water, h, road):
    """Let the water sheet run on over low ground until its rim is buried in the bank, but never
    on to a road."""
    w = np.where(water > -1000, water, -1e5).astype(np.float32)
    for step in range(6):
        near = np.full_like(w, -1e5)
        for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            near = np.maximum(near, np.roll(w, (dr, dc), (0, 1)))
        low = (w < -1000) & (near > -1000) & (near - h < 2.5) & ~road
        grow = low & (near > h - (0.0 if step < 5 else 9.0))
        # The last ring always goes under the ground beside it.
        grow[[0, 1, -1, -2]] = False
        grow[:, [0, 1, -1, -2]] = False
        w[grow] = near[grow]
    return w


def at_bridges(net):
    """The cells under bridges and beside their ends, where water and road do meet."""
    out = np.zeros((N, N), bool)
    for r in net["roads"]:
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(r["p"][:, :2], axis=0).T))])
        for b in r["bridges"]:
            for i in np.nonzero(np.abs(s - b["at"]) < b["half"] + 6)[0]:
                c, k = int((r["p"][i, 0] + HALF) / CELL), int((r["p"][i, 1] + HALF) / CELL)
                out[max(k - 6, 0):k + 7, max(c - 6, 0):c + 7] = True
    return out


def levees(water, h, road):
    """Raise low rims so no sheet of water ends in the air (the dam keeps its drop)."""
    wet = water > -1000
    inner = wet.copy()
    for a in (0, 1):
        for d in (1, -1):
            inner &= np.roll(wet, d, a)
    rim = wet & ~inner & (water - h < 6) & (water - h > -0.10)
    crest = np.where(rim, water + 0.14, -1e5).astype(np.float32)
    out = h.copy()
    for step in range(5):
        dry = ~inner & ~road
        out = np.where(dry, np.maximum(out, crest), out)
        spread_ = crest
        for a in (0, 1):
            for d in (1, -1):
                spread_ = np.maximum(spread_, np.roll(crest, d, a) - 0.55)
        crest = spread_
    for q in (slice(0, 8), slice(-8, None)):
        out[q], out[:, q] = h[q], h[:, q]
    log("levee cells", int((out > h + 0.01).sum()), "highest", round(float((out - h).max()), 2))
    return out.astype(np.float32)


def margins(land, field):
    """Uncut strips along field edges."""
    e = np.zeros_like(land, bool)
    e[1:] |= field[1:] != field[:-1]
    e[:-1] |= field[1:] != field[:-1]
    e[:, 1:] |= field[:, 1:] != field[:, :-1]
    e[:, :-1] |= field[:, 1:] != field[:, :-1]
    m = e & np.isin(land, (STUBBLE, PLOUGH, WHEAT, MAIZE, HAY, MEADOW))
    land[m] = ROUGH
    return land


def banks(land, h, water, slope):
    """Beach sand lies only as high as the water throws it. Above that, and everywhere on the
    raised ends of the bridges, grows what grows beside it. Steep earth is held by stones, down
    into the water."""
    sand = land == SAND
    wet = water > h + 0.03
    away, (r, c) = distance_transform_edt(~wet, return_indices=True)
    over = h - water[r, c]
    raised = load("s5_raised")
    limit = 0.70 + 0.3 * grid_noise(1 / 6, 2, seed=711)
    limit[raised > 0.1] = 0.25
    high = sand & ~wet & (over > limit)
    over[wet] = 0
    stones = sand & ((high & (slope > 0.62)) | (maximum_filter(over, 3) > 1.7))
    # The raised ends of bridges are faced with stones all round where they fall to the river.
    stones |= (raised > 0.3) & (slope > 0.75) & (away * CELL < 14) & ~np.isin(land, (ROCK, YARD, QUARRY))
    r, c = distance_transform_edt(sand, return_distances=False, return_indices=True)
    beside = land[r, c]
    beside[np.isin(beside, (STUBBLE, PLOUGH, WHEAT, MAIZE, HAY, MARSH, YARD))] = ROUGH
    land[high] = beside[high]
    land[stones] = SCREE
    log("sand high above the water:", int(high.sum()), "cells are green now,", int(stones.sum()), "are stones")
    return land, stones


def control(land, h, slope, forest, soft, paved, fields, field):
    lut0, lut1, share, amp, tall = (np.zeros(20, t) for t in (np.uint8, np.uint8, np.float32, np.float32, np.float32))
    for k, (a, b, s, m, g) in COVER.items():
        lut0[k], lut1[k], share[k], amp[k], tall[k] = LAYER[a], LAYER[b], s, m, g
    n1, n2, n3 = grid_noise(1 / 7, 3, seed=701), grid_noise(1 / 26, 3, seed=702), grid_noise(1 / 95, 3, seed=703)
    a, b = lut0[land].copy(), lut1[land].copy()
    w = share[land] + amp[land] * (0.30 * n1 + 0.45 * n2 + 0.40 * n3)
    # Woodland floor thins out toward the edge; gaps let grass in.
    wood = np.isin(land, (BROADLEAF, CONIFER, MIXED))
    edge = wood & (forest < 0.32)
    b[edge] = LAYER["meadow"]
    w[edge] = (0.9 - forest[edge] * 2.4) + 0.5 * n1[edge]
    fern = wood & ~edge & (n2 < -0.28)
    b[fern] = LAYER["dirt"]
    w[fern] = 0.45
    # Worn slopes show soil or rock.
    steep = (slope > 0.42) & ~np.isin(land, (ROCK, SCREE, YARD, QUARRY))
    b[steep] = np.where(h[steep] > 190, LAYER["rock_a"], LAYER["dirt"])
    w[steep] = np.clip((slope[steep] - 0.42) * 2.6 + 0.35 * n1[steep], 0, 0.85)
    high = (land == ROCK) & (h > 260)
    a[high], b[high] = LAYER["rock_b"], LAYER["rock_a"]
    ledge = (land == ROCK) & (slope < 0.95) & (n2 > 0.05)
    b[ledge] = np.where(h[ledge] > 210, LAYER["moor"], LAYER["moss"])
    w[ledge] = 0.35 + 0.5 * n1[ledge]
    # Verges.
    v = (paved > 0) & (paved < 1.6) & ~np.isin(land, (ROCK, YARD, QUARRY))
    b[v] = LAYER["dirt"]
    w[v] = np.maximum(0.55 - 0.42 * paved[v] + 0.35 * n1[v], 0) * np.where(np.isin(land[v], (GARDEN, GREEN)), 0.72, 1.0)
    w = np.clip(w, 0, 1)
    grass = tall[land] * (1 + 0.55 * n2 + 0.35 * n3)
    # Every pasture is grazed differently.
    rng = np.random.default_rng(5)
    graze = rng.uniform(0.35, 1.5, field.max() + 1).astype(np.float32)
    m = (land == MEADOW) & (field > 0)
    grass[m] *= graze[field[m]]
    grass[edge] = np.maximum(grass[edge], 0.34 * (1 - forest[edge] * 2.5))
    grass *= smoothstep(1.05, 0.55, slope)
    dry = np.clip(0.42 + 0.34 * n3 + 0.22 * n2, 0, 1)
    dry_field = rng.uniform(-0.22, 0.24, field.max() + 1).astype(np.float32)
    dry = np.clip(dry + np.where(field > 0, dry_field[field], 0), 0, 1)
    return a, b, w.astype(np.float32), grass.astype(np.float32), dry.astype(np.float32)


def one_layer(a, b, w, paved, soft):
    """A single layer per cell: the share of the second one becomes ragged patches."""
    rng = np.random.default_rng(66)
    pick = w > 0.5 + 0.42 * (rng.random(w.shape, np.float32) - 0.5)
    # Lone cells would show their square shape.
    pick = gaussian_filter(pick.astype(np.float32), 0.75) > 0.5
    ids = np.where(pick, b, a).astype(np.uint8)
    lanes = np.clip(np.round((soft + 1.6) / 0.16), 0, 15).astype(np.uint8)
    return ids | (lanes << 4)


def far_ground(h, water):
    """Heights every 16 m, water filled up, for the coarse levels of the terrain."""
    full = np.where((water > h) & (water > -1000), water + 0.03, h)
    soft = gaussian_filter(full, 2.6)
    # Water stays level.
    wet = gaussian_filter(((water > h) & (water > -1000)).astype(np.float32), 1.5)
    out = np.where(wet > 0.6, full, soft)
    return out[::8, ::8]


def write_water(water, h):
    """Mean level of the wet cells in every 8 m cell (0 where there is none) and one bit per
    wet 2 m cell. Water that lies deep under the ground, beside a higher stream, is left out."""
    has = (water > -1000) & (water > h - 0.8)
    n = has.reshape(1024, 4, 1024, 4).sum((1, 3))
    s = np.where(has, water, 0).astype(np.float64).reshape(1024, 4, 1024, 4).sum((1, 3))
    level = np.where(n > 0, s / np.maximum(n, 1), 0)
    u16("water", np.where(level > 0, (level - H_LOW) / H_RANGE * 65535, 0))
    raster("wet", np.packbits(has, axis=1, bitorder="little"), "L")


# Seen from afar: asphalt, pavement, gravel, concrete, track.
PAVED_FAR = np.array([[0, 0, 0], [0.104, 0.104, 0.107], [0.225, 0.215, 0.20], [0.235, 0.195, 0.135], [0.27, 0.26, 0.24], [0.205, 0.165, 0.108]], np.float32)


def far_colours(a, b, w, dry, land, h, canopy, forest, water, code):
    """What the ground looks like from far away."""
    mean = np.zeros((16, 3), np.float32)
    here = cache_path("ground")
    for n, i in LAYER.items():
        t = np.asarray(Image.open(os.path.join(here, n + "_a.png")), np.float32)[..., :3] / 255
        mean[i] = (np.where(t <= 0.04045, t / 12.92, ((t + 0.055) / 1.055) ** 2.4)).mean((0, 1))
    np.save(cache_path("ground_means.npy"), mean)
    # The same tint as in terrain.gdshader: greener dips, drier knolls.
    lush, parched = np.array([0.86, 0.98, 0.80], np.float32), np.array([1.22, 1.08, 0.80], np.float32)
    t = dry[..., None]
    tint = lush * (1 - t) + parched * t
    grassy = np.where(np.isin(np.arange(16), (0, 1, 15)), 1.0, 0.25).astype(np.float32)[..., None]
    c = mean[a] * (1 + (tint - 1) * grassy[a]) * (1 - w[..., None]) + mean[b] * (1 + (tint - 1) * grassy[b]) * w[..., None]
    # Crop rows and tramlines read as faint texture from the air.
    # Woods: crowns of about 8 m in the season's colours.
    crown = grid_noise(1 / 7.5, 2, seed=811)
    drift = grid_noise(1 / 120, 3, seed=812)
    r = np.clip(0.5 + 0.55 * drift + 0.35 * grid_noise(1 / 14, 2, seed=813), 0, 1)[..., None]
    leaf = np.array([[0.050, 0.075, 0.020], [0.120, 0.110, 0.028], [0.205, 0.125, 0.030], [0.150, 0.068, 0.022]], np.float32)
    k = r * 2.999
    i = k.astype(int)[..., 0]
    f = k - i[..., None]
    broad = leaf[i] * (1 - f) + leaf[np.minimum(i + 1, 3)] * f
    fir = np.array([0.020, 0.036, 0.016], np.float32) * (1 + 0.35 * drift[..., None])
    m = np.isin(land, (MIXED,))[..., None]
    fir_share = np.where(land == CONIFER, 0.93, np.where(land == MIXED, 0.5 + 0.8 * grid_noise(1 / 22, 2, seed=814), 0.0))[..., None]
    fir_share = np.clip(fir_share, 0, 1)
    top = (broad * (1 - fir_share) + fir * fir_share) * (0.80 + 0.55 * crown[..., None])
    cover = smoothstep(0.02, 0.30, forest)[..., None]
    # Crowns are painted tree by tree in s10_trees.py; here only the shade between them.
    c = c * (1 - 0.85 * cover) + top * 0.42 * 0.85 * cover
    # Water, mostly the sky's colour in the end; tracks and roads from the 1 m codes.
    q = smoothstep(-0.10, 0.25, np.where(water > -1000, water - h, -1))[..., None]
    c = c * (1 - q) + np.array([0.040, 0.048, 0.036], np.float32) * q
    # Far map texels are centred on even metres.
    code = np.roll(code, 1, (0, 1))
    on = (code > 0).astype(np.float32)
    share = gaussian_filter(on, 0.55).reshape(4096, 2, 4096, 2).mean((1, 3))
    tone = np.zeros((4096, 4096, 3), np.float32)
    for k in range(1, 6):
        m = gaussian_filter((code == k).astype(np.float32), 0.55).reshape(4096, 2, 4096, 2).mean((1, 3))
        tone += m[..., None] * PAVED_FAR[k]
    c = c * (1 - share[..., None]) + tone
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def biomes(land, h, wet, forest, town):
    b = np.full(land.shape, BIOME["MEADOW"], np.uint8)
    b[np.isin(land, (STUBBLE, PLOUGH, WHEAT, MAIZE, HAY)) | (load("s4_field") > 0)] = BIOME["FARMLAND"]
    b[(land == PLAIN)] = BIOME["PLAINS"]
    b[(h > 165) & np.isin(land, (MOOR, ROUGH, SCREE, ROCK, MEADOW))] = BIOME["HILLS"]
    b[wet < 32] = BIOME["RIVERSIDE"]
    b[forest > 0.05] = BIOME["FOREST"]
    b[(h > 285)] = BIOME["MOUNTAIN"]
    b[(land == MARSH)] = BIOME["WETLAND"]
    b[town > 0.25] = BIOME["TOWN"]
    b[(land == YARD) | (land == QUARRY)] = BIOME["INDUSTRIAL"]
    return b[2::4, 2::4]


def metres(q):
    """The middles of 1 m cells out of a 2 m grid of corners."""
    p = np.pad(q, ((0, 1), (0, 1)), mode="edge")
    rows = np.empty((2 * N, N + 1), np.float32)
    rows[0::2], rows[1::2] = 0.75 * p[:-1] + 0.25 * p[1:], 0.25 * p[:-1] + 0.75 * p[1:]
    out = np.empty((2 * N, 2 * N), np.float32)
    out[:, 0::2], out[:, 1::2] = 0.75 * rows[:, :-1] + 0.25 * rows[:, 1:], 0.25 * rows[:, :-1] + 0.75 * rows[:, 1:]
    return out


def detail_tiles(net, drives, D, W, K):
    """1 m surface codes under and beside roads: 1 asphalt, 2 pavement, 3 gravel, 4 concrete, 5 track."""
    code = np.zeros((8192, 8192), np.uint8)
    roads = net["roads"] + drives

    def stamp_road(p, half, value, only=None):
        for i in range(0, len(p) - 1, 60):
            q = p[i:i + 61]
            x0, z0 = np.floor(q.min(0) - half - 2)
            x1, z1 = np.ceil(q.max(0) + half + 2)
            f = PolylineField(half + 2.0, x0 + 0.5, z0 + 0.5, 1.0, int(z1 - z0), int(x1 - x0))
            f.add(q)
            r, c = int(z0 + HALF), int(x0 + HALF)
            if r < 0 or c < 0 or r + f.dist.shape[0] > 8192 or c + f.dist.shape[1] > 8192:
                yy, xx = np.nonzero(f.dist < half)
                yy, xx = yy + r, xx + c
                k = (yy >= 0) & (xx >= 0) & (yy < 8192) & (xx < 8192)
                code[yy[k], xx[k]] = value
                continue
            w = code[r:r + f.dist.shape[0], c:c + f.dist.shape[1]]
            m = f.dist < half
            if only is not None:
                m &= np.isin(w, only)
            w[m] = value
    foot = {"high_street": 3.0, "street": 2.1}
    for r in roads:
        if r["kind"] in ("gravel", "track", "drive", "path"):
            stamp_road(r["p"], r["half"], 5 if r["kind"] in ("track", "path") else 3)
    for r in roads:
        if r["kind"] in foot:
            stamp_road(r["p"], r["half"] + foot[r["kind"]], 2)
    for r in roads:
        if r["kind"] in PAVED:
            if r["kind"] == "highway":
                for s in (-9.2, 9.2):
                    stamp_road(offset(r["p"], s), r["half"], 1)
            else:
                stamp_road(r["p"], r["half"], 4 if r["kind"] == "yard" else 1)
    # Rounded corners, from the height grid to the middles of 1 m cells.
    drive, walk = (metres(q) < 0 for q in (D, W))
    yard = np.repeat(np.repeat(K == 6, 2, 0), 2, 1)
    code[drive] = np.where(yard, 4, 1)[drive]
    code[walk & (code == 0)] = 2
    for r in roads:
        if r["kind"] in ("rail", "siding"):
            q = r["p"] if r.get("tunnel") is None else r["p"][:r["tunnel"]]
            stamp_road(q, r["half"], 3)
    np.save(cache_path("s6_code.npy"), code)
    tiles, data = [], []
    for r in range(0, 8192, 64):
        for c in range(0, 8192, 64):
            t = code[r:r + 64, c:c + 64]
            if t.any():
                tiles.append(c // 64 + (r // 64) * 128)
                data.append(t.copy())
    return np.array(tiles, np.int32), np.array(data, np.uint8)


def main():
    P = pickle.load(open(cache_path("s5_places.pkl"), "rb"))
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    F = pickle.load(open(cache_path("s4_fields.pkl"), "rb"))
    h, water, land, forest, field = load("s5_height"), load("s3_water"), load("s5_land"), load("s4_forest"), load("s4_field")
    paved, soft, wet, town = load("s4_paved"), load("s5_soft"), load("s4_wet"), load("s4_town")
    # Footpaths: never thinner than the 2 m cells can show.
    f = PolylineField(8.0)
    for i, p in enumerate([r["p"][:, :2] for r in net["roads"] if r["kind"] == "path"] + P["paths"]):
        f.add(p, i, 1.25)
    soft = np.minimum(soft, f.dist)
    f = PolylineField(8.0)
    for i, (p, half) in enumerate(P["tracks"]):
        f.add(p, i, half)
    soft = np.minimum(soft, f.dist)
    # The carriageways as they are drawn, with rounded corners: nothing grows or lies in their way.
    D, W, K = joined(net)
    paved = np.minimum(paved, np.minimum(D, W))
    gz, gx = np.gradient(h, CELL)
    slope = np.hypot(gx, gz).astype(np.float32)
    built = load("s5_occ") == BUILT
    b_dist = distance_transform_edt(~built).astype(np.float32)[::2, ::2]
    forest = forest * (b_dist > 5)
    os.makedirs(OUT, exist_ok=True)
    road = (D < W + 0.5) & ~at_bridges(net)
    water = spread(water, h, road)
    h = levees(water, h, road)
    save("s6_water", water)
    save("s6_height", h)
    u16("height", (h - H_LOW) / H_RANGE * 65535)
    u16("far_height", (far_ground(h, water) - H_LOW) / H_RANGE * 65535)
    write_water(water, h)
    land, stones = banks(margins(land, field), h, water, slope)
    a, b, w, grass, dry = control(land, h, slope, forest, soft, paved, F, field)
    # Grass takes hold between the stones of a bank, not the heather of the mountains.
    b[stones] = LAYER["meadow"]
    w[stones] *= 0.6
    grass[(paved < 0.25) | (soft < -0.2) | (b_dist < 0.6)] = 0
    grass[water > h] *= 0.0
    # A mown pitch is drawn as one piece, without blades of grass.
    for kind, x, z, yaw, hw, hd in P["patches"]:
        if kind == "pitch":
            k = int(np.hypot(hw, hd) / CELL) + 2
            r0, c0 = int((z + HALF) / CELL) - k, int((x + HALF) / CELL) - k
            dz, dx = np.meshgrid(np.arange(r0, r0 + 2 * k) * CELL - HALF - z, np.arange(c0, c0 + 2 * k) * CELL - HALF - x, indexing="ij")
            cut = (np.abs(dx * np.cos(yaw) - dz * np.sin(yaw)) < hw) & (np.abs(dx * np.sin(yaw) + dz * np.cos(yaw)) < hd)
            grass[r0:r0 + 2 * k, c0:c0 + 2 * k][cut] = 0
    # 1.2 m marks standing maize for the plant layers.
    grass[(land == MAIZE) & (grass >= 0) & (soft > 0.6) & (paved > 1.0)] = 1.2
    raster("ground_ids", one_layer(a, b, w, paved, soft), "L")
    tall = np.where(land == CONIFER, 21.0, np.where(land == MIXED, 18.0, 15.5)).astype(np.float32)
    canopy = smoothstep(0.02, 0.35, forest) * tall * (0.9 + 0.25 * grid_noise(1 / 60, 2, seed=900))
    ang = np.zeros(h.shape, np.float32)
    ang[field > 0] = F["row"][field[field > 0]]
    # Rows beyond the edge of a field keep its direction.
    _, (ir, ic) = distance_transform_edt(field[::2, ::2] == 0, return_indices=True)
    ang2 = ang[::2, ::2][ir, ic]
    raster("aux_map", np.dstack([steps(grass[::2, ::2] / 1.2, 52), steps(dry[::2, ::2], 32), steps(ang2 / np.pi, 256), steps((np.minimum(paved, 11.9) + 4)[::2, ::2] / 16, 64)]), "RGBA")
    raster("land", land.astype(np.uint8)[::2, ::2], "L")
    raster("biome", biomes(land, h, wet, forest, town), "L")
    tiles, data = detail_tiles(net, P["drives"], D, W, K)
    np.savez(cache_path("s6_tiles.npz"), tiles=tiles, data=data)
    far = far_colours(a, b, w, dry, land, h, canopy, forest, water, np.load(cache_path("s6_code.npy")))
    save("s6_far", far.astype(np.float16))
    log("detail tiles:", len(tiles))
    save("s6_land", land)
    save("s6_forest", forest.astype(np.float32))
    save("s6_grass", grass)


if __name__ == "__main__":
    main()
