"""Stage 8: everything that is not a raster, sorted by 128 m chunk, written to
_cache/tables.pack. pack_tables.gd turns it into resources/world/valley_tables.res."""
import json
import os
import pickle
import sys

import numpy as np

import catalogue as cat
import design_places as dp
from common import *
from places_lib import BUILT, sample
from s4_land import (CONIFER, GARDEN, GREEN, HAY, MAIZE, MARSH, MEADOW, MOOR, PLAIN, PLOUGH, QUARRY, ROCK, ROUGH, SCREE, STUBBLE, WHEAT, YARD, offset, simplify)
from gardens import open_up, single
from walk import FOOT, Walk

CHUNK, CN = 128.0, 64
# Boundary pieces: name -> length of one modelled piece.
RUNS = {"panel": 1.83, "hedge_low": 2.0, "picket": 2.0, "wall_stone": 3.0, "wall_low": 3.0, "wall_brick": 3.0, "railing": 2.0, "hedge": 3.0, "post_rail": 3.0, "chain": 3.0,
        "wire": 3.0, "hedge_field": 3.0, "wall_field": 3.0, "guardrail": 4.0, "track": 5.0, "mesh_fence": 3.0}
RUN_NAMES = list(RUNS)
TREES = ["oak", "beech", "maple", "birch", "ash", "lime", "poplar", "willow", "pine", "spruce", "larch", "hawthorn", "apple", "ornamental", "sapling", "conifer_small", "yew", "dead", "dead_fallen",
         "shrub_round", "shrub_flower", "shrub_rose", "shrub_wild", "shrub_box", "bramble", "gorse", "fern", "stump", "oak_wood", "beech_wood", "spruce_wood"]


def chunk_of(x, z):
    return (np.clip((np.asarray(z) + HALF) // CHUNK, 0, CN - 1) * CN + np.clip((np.asarray(x) + HALF) // CHUNK, 0, CN - 1)).astype(np.int64)


def by_chunk(rows, chunks):
    """Sort rows by chunk; returns rows and start offsets (CN * CN + 1)."""
    order = np.argsort(chunks, kind="stable")
    start = np.zeros(CN * CN + 1, np.int32)
    np.add.at(start, chunks + 1, 1)
    return rows[order], np.cumsum(start).astype(np.int32), order


def bounds(h):
    """Lowest and highest ground per terrain patch, finest level first."""
    out = []
    pad = np.pad(h, ((0, 1), (0, 1)), mode="edge")
    lo = np.empty((128, 128), np.float32)
    hi = lo.copy()
    for r in range(128):
        for c in range(128):
            w = pad[r * 32:r * 32 + 33, c * 32:c * 32 + 33]
            lo[r, c], hi[r, c] = w.min(), w.max()
    while True:
        out.append(np.dstack([lo, hi]).ravel().astype(np.float32))
        if len(lo) == 1:
            return out
        q = lambda a, f: f(f(a[0::2, 0::2], a[1::2, 0::2]), f(a[0::2, 1::2], a[1::2, 1::2]))
        lo, hi = q(lo, np.minimum), q(hi, np.maximum)


def basis(yaw, tilt=None):
    """Rows of a Godot transform basis (3 x 3) with the up axis leaning to `tilt`."""
    c, s = np.cos(yaw), np.sin(yaw)
    x, z = np.array([c, 0, -s]), np.array([s, 0, c])
    y = np.array([0.0, 1.0, 0.0])
    if tilt is not None:
        y = tilt / np.linalg.norm(tilt)
        z = np.cross(x, y)
        z /= np.linalg.norm(z)
        x = np.cross(y, z)
    return np.column_stack([x, y, z])


TILTED = {"car", "van", "bus", "pickup", "utility", "truck", "tractor", "trailer", "bale_round", "bale_square", "barrels", "crates", "pallet_stack", "log_pile", "muck_heap", "coal_heap", "scrap_heap", "gravel_heap", "container",
          "bench", "gravestone", "water_trough", "hay_feeder", "plough_tool", "car_wreck", "beam_stack", "container_stack", "container_pair", "semi_box", "semi_flat", "forklift", "skip", "spoil_heap", "stone_blocks", "billet_row", "beam_row", "pipe_row", "coil_row",
          "pipe_stack", "steel_coils", "cable_drums",
          "goal", "swings", "slide", "climbing_dome", "roundabout", "picnic_table", "stall", "molehills", "allotment_a", "allotment_b", "allotment_c",
          "tent", "awning", "cafe_table", "flower_tub", "pumpkins", "beehives", "stooks", "orchard_set", "road_works"}


def objects(P, h, paved):
    names = list(cat.NAMES)
    index = {n: i for i, n in enumerate(names)}
    rows, look, kind, xz = [], [], [], []
    walls = {n: i for i, n in enumerate(cat.WALL_NAMES)}
    roofs = {n: i for i, n in enumerate(cat.ROOF_NAMES)}
    for b in P["buildings"]:
        m = basis(b["yaw"])
        rows.append(np.column_stack([m, [b["x"], b["y"], b["z"]]]).ravel())
        look.append((walls[b["wall"]], roofs[b["roof"]], b["trim"], b["door"], b["seed"]))
        kind.append(index[b["type"]])
        xz.append((b["x"], b["z"]))
    n_buildings = len(rows)
    for name, x, z, yaw, variant, lift, ground in P["props"]:
        if name not in index:
            index[name] = len(names)
            names.append(name)
        y = sample(h, [x], [z])[0] + lift + (0.12 if ground == "walk" and sample(paved, [x], [z])[0] < 0 else 0.0)
        tilt = None
        if name in PARKED:
            # On its four wheels, two of them on the pavement for some.
            c, sn = np.cos(yaw), np.sin(yaw)
            wheels = np.array([(-0.72, -1.35), (0.72, -1.35), (-0.72, 1.35), (0.72, 1.35)])
            wx, wz = x + wheels[:, 0] * c + wheels[:, 1] * sn, z - wheels[:, 0] * sn + wheels[:, 1] * c
            wy = sample(h, wx, wz) + P.get("kerbed", {}).get((round(x, 3), round(z, 3)), np.zeros(4))
            y = float(wy.mean()) + lift
            corner = np.column_stack([wx, wy, wz])
            tilt = np.cross(corner[2] - corner[1], corner[3] - corner[0])
            tilt = tilt if tilt[1] > 0 else -tilt
        elif name in TILTED:
            e = 1.6
            gx = (sample(h, [x + e], [z])[0] - sample(h, [x - e], [z])[0]) / (2 * e)
            gz = (sample(h, [x], [z + e])[0] - sample(h, [x], [z - e])[0]) / (2 * e)
            tilt = np.array([-gx, 1.0, -gz])
        rows.append(np.column_stack([basis(yaw, tilt), [x, y, z]]).ravel())
        look.append((0, 0, variant % 8, variant % 12, variant))
        kind.append(index[name])
        xz.append((x, z))
    # Masts of the power lines.
    for k, pts in P["lines"]:
        name = "pylon" if k == "pylon" else "pole_wood"
        if name not in index:
            index[name] = len(names)
            names.append(name)
        for i, p in enumerate(pts):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            yaw = float(np.arctan2(d[0], d[1]))
            y = sample(h, [p[0]], [p[1]])[0]
            rows.append(np.column_stack([basis(yaw), [p[0], y - 0.05, p[1]]]).ravel())
            look.append((0, 0, 0, 0, int(p[0] * 7 + p[1] * 13) & 255))
            kind.append(index[name])
            xz.append(p[:2])
    rows, look, kind, xz = np.array(rows, np.float32), np.array(look, np.uint8), np.array(kind, np.int32), np.array(xz)
    rows, start, order = by_chunk(rows, chunk_of(xz[:, 0], xz[:, 1]))
    return names, rows, look[order], kind[order], start, order, n_buildings


def wires(P, h):
    """Spans between masts: both ends, sag and thickness."""
    out = []
    arms = {"pole": [(-0.75, 7.72), (0.75, 7.72), (-0.42, 7.72), (0.42, 7.72)], "pylon": [(-4.4, 21.6), (4.4, 21.6), (-6.0, 26.4), (6.0, 26.4), (-4.0, 31.2), (4.0, 31.2), (0.0, 36.2)]}
    for k, pts in P["lines"]:
        yaw = []
        for i in range(len(pts)):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            yaw.append(np.arctan2(d[0], d[1]))
        y = sample(h, pts[:, 0], pts[:, 1])
        for i in range(len(pts) - 1):
            l = np.hypot(*(pts[i + 1] - pts[i]))
            for o, up in arms[k]:
                a = (pts[i, 0] + o * np.cos(yaw[i]), y[i] + up, pts[i, 1] - o * np.sin(yaw[i]))
                b = (pts[i + 1, 0] + o * np.cos(yaw[i + 1]), y[i + 1] + up, pts[i + 1, 1] - o * np.sin(yaw[i + 1]))
                out.append((*a, *b, l * (0.019 if k == "pole" else 0.026) * (0.7 if up > 36 else 1.0), 0.011 if k == "pole" else 0.021))
    out = np.array(out, np.float32)
    mid = (out[:, 0:3] + out[:, 3:6]) / 2
    rows, start, _ = by_chunk(out, chunk_of(mid[:, 0], mid[:, 2]))
    return rows, start


def pieces(kind, p, scale=1.0):
    """Cut a polyline into modelled pieces: x, z, yaw, length factor."""
    L = RUNS[kind]
    out = []
    for a, b in zip(p[:-1], p[1:]):
        d = b - a
        l = float(np.hypot(*d))
        if l < 0.25:
            continue
        n = max(int(round(l / L)), 1)
        yaw = float(np.arctan2(-d[1], d[0]))
        for i in range(n):
            c = a + d * (i + 0.5) / n
            out.append((c[0], c[1], yaw, l / (n * L)))
    return out


def boundaries(P, F, net, h, land, field, forest, paved, soft, occ, deep, slope, rng):
    """Garden fences as placed, plus hedges, walls and wire around fields and beside lanes."""
    runs = {k: [] for k in RUNS}
    trees, gates = [], []
    for k, ps in single(P["fences"], pieces, RUNS).items():
        runs[k] += ps
    n1 = grid_noise(1 / 900, 2, seed=871)
    upland = smoothstep(95, 150, h) * 0.9 + 0.55 * n1

    def style(x, z, l):
        """What people build here."""
        x, z = float(np.clip(x, -HALF, HALF - 4)), float(np.clip(z, -HALF, HALF - 4))
        u = float(sample(upland, [x], [z])[0])
        q = rng.random()
        if land[int((z + HALF) / 2), int((x + HALF) / 2)] == PLAIN:
            return "wire" if q < 0.35 else ""
        if u > 0.45:
            return "wall_field" if q < 0.66 else "wire" if q < 0.93 else ""
        return "hedge_field" if q < 0.64 else "wire" if q < 0.82 else "post_rail" if q < 0.90 else "wall_field" if q < 0.93 else ""

    def lay(kind, p, gate_chance=0.45):
        """Drop pieces that would stand on roads, in water, in houses or deep in a wood."""
        if not kind:
            return
        ps = np.array(pieces(kind, p))
        if not len(ps):
            return
        x, z = ps[:, 0], ps[:, 1]
        r, c = np.clip((z + HALF).astype(int), 0, 8191), np.clip((x + HALF).astype(int), 0, 8191)
        ok = (sample(paved, x, z) > 1.0) & (sample(soft, x, z) > 0.55) & (occ[r, c] == 0) & (sample(deep, x, z) < 0.02) & (sample(slope, x, z) < 0.75)
        if kind == "hedge_field":
            ok &= sample(forest, x, z) < 0.30
        if len(ps) > 14 and rng.random() < gate_chance and kind != "guardrail":
            g = int(rng.integers(5, len(ps) - 5))
            if ok[g]:
                ok[g] = False
                gates.append((x[g], z[g], ps[g, 2]))
        runs[kind] += [tuple(q) for q in ps[ok]]
        if kind in ("hedge_field", "wall_field", "wire"):
            s = rng.uniform(4, 40)
            i = int(s / RUNS[kind])
            while i < len(ps):
                if ok[i] and sample(forest, [x[i]], [z[i]])[0] < 0.1:
                    u = float(sample(upland, [x[i]], [z[i]])[0])
                    k = str(rng.choice(["oak", "ash", "hawthorn", "maple", "beech"], p=[0.3, 0.26, 0.24, 0.1, 0.1] if u < 0.45 else [0.08, 0.30, 0.5, 0.02, 0.10]))
                    trees.append((x[i] + rng.normal(0, 0.4), z[i] + rng.normal(0, 0.4), k, rng.uniform(0.7, 1.1)))
                i += int(rng.exponential({"hedge_field": 34, "wall_field": 90, "wire": 120}[kind]) / RUNS[kind]) + 3
    for a, b, p in F["borders"]:
        m = p.mean(0)
        lay(style(m[0], m[1], arclength(p)[-1]), np.asarray(p, float))
    # Both sides of country roads and lanes.
    for road in net["roads"]:
        k = road["kind"]
        if k not in ("country", "main", "lane", "highway", "gravel"):
            continue
        p = road["p"]
        for side in (-1, 1):
            o = road["half"] + {"country": 2.7, "main": 3.6, "lane": 1.7, "highway": 21.0, "gravel": 1.6}[k]
            q = offset(p, o * side)
            beyond = offset(p, (o + 5) * side)
            r, c = np.clip(((beyond[:, 1] + HALF) / 2).astype(int), 0, N - 1), np.clip(((beyond[:, 0] + HALF) / 2).astype(int), 0, N - 1)
            farmed = (field[r, c] > 0) & np.isin(land[r, c], (MEADOW, STUBBLE, PLOUGH, WHEAT, MAIZE, HAY, ROUGH, PLAIN))
            i = 0
            while i < len(p) - 6:
                j = min(i + int(rng.uniform(60, 190)), len(p) - 1)
                st = "wire" if k == "highway" else style(q[i, 0], q[i, 1], 0)
                if k == "gravel" and st == "hedge_field" and rng.random() < 0.4:
                    st = "wire"
                a = i
                while a < j:
                    while a < j and not farmed[a]:
                        a += 1
                    b = a
                    while b < j and farmed[b]:
                        b += 1
                    if b - a > 4:
                        lay(st, simplify(q[a:b + 1], 0.35), 0.3)
                    a = b + 1
                i = j
    hw = next(r for r in net["roads"] if r["kind"] == "highway")
    s = arclength(hw["p"])
    start = 0.0
    for a, b in barrier_gaps(net) + [(s[-1], s[-1])]:
        if a - start > 2.0:
            i = np.nonzero((s > start + 0.1) & (s < a - 0.1))[0]
            ends = [np.array([[np.interp(q, s, hw["p"][:, k]) for k in (0, 1)]]) for q in (start, a)]
            runs["guardrail"] += pieces("guardrail", simplify(np.vstack([ends[0], hw["p"][i, :2], ends[1]]), 0.05))
        start = b
    for r in net["roads"]:
        if r["kind"] in ("rail", "siding"):
            q = r["p"] if r.get("tunnel") is None else r["p"][:r["tunnel"]]
            q = resample(q[:, :2], 5.0)
            ps = np.array(pieces("track", q))
            keep = np.ones(len(ps), bool)
            for b in r["bridges"]:
                d = np.hypot(ps[:, 0] - np.interp(b["at"], arclength(r["p"]), r["p"][:, 0]), ps[:, 1] - np.interp(b["at"], arclength(r["p"]), r["p"][:, 1]))
                keep &= d > b["half"] + 0.5
            runs["track"] += [tuple(q) for q in ps[keep]]
    return runs, trees, gates


def barrier_gaps(net):
    """Openings in the crash barrier of the trunk road, as stretches along it: wherever the graph
    changes from one carriageway to the other, people on foot walk through."""
    hw = next(r for r in net["roads"] if r["kind"] == "highway")
    p, s = hw["p"][:, :2], arclength(hw["p"])
    t = np.gradient(p, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    P, E = road_graph(net)[:2]

    def across(q):
        i = int(np.argmin(np.hypot(*(p - q[[0, 2]]).T)))
        d = q[[0, 2]] - p[i]
        # Roads that cross above or below do not count.
        return s[i] + d @ t[i], t[i, 0] * d[1] - t[i, 1] * d[0], abs(q[1] - hw["h"][i]) < 2.0
    near = [i for i in range(len(P)) if np.hypot(*(p - P[i, [0, 2]]).T).min() < 14.0]
    at = {i: across(P[i]) for i in near}
    found = []
    for a, b in E:
        if a in at and b in at and at[a][1] * at[b][1] < 0 and at[a][2] and at[b][2]:
            u = abs(at[a][1]) / (abs(at[a][1]) + abs(at[b][1]))
            found.append(at[a][0] + (at[b][0] - at[a][0]) * u)
    out = []
    for q in sorted(found):
        if out and q - out[-1][1] < 14.0:
            out[-1] = (out[-1][0], q + 1.7)
        else:
            out.append((q - 1.7, q + 1.7))
    log("openings in the crash barrier:", [tuple(int(np.interp((a + b) / 2, s, p[:, k])) for k in (0, 1)) for a, b in out])
    return out


def road_graph(net):
    """Points about every 9 m along all drivable roads, with neighbours and speeds; half the
    width of the carriageway there, how fast one drives (m/s), and which way: 0 both, 1 or -1
    only towards the higher or the lower number. One drives on the right."""
    pts, edges, cost, half, pace, way = [], [], [], [], [], []
    usual = {"highway": 27.0, "slip": 14.0, "main": 19.0, "country": 15.0, "high_street": 8.5, "street": 9.0, "lane": 9.0, "yard": 5.0, "gravel": 6.0, "drive": 4.0}
    speed = {"highway": 1.0, "slip": 1.3, "main": 1.15, "country": 1.35, "high_street": 1.7, "street": 1.9, "lane": 2.0, "yard": 2.0, "gravel": 3.2, "drive": 4.0}
    node_pts = {}
    for road in net["roads"]:
        if road["kind"] not in speed:
            continue
        lanes = (-9.2, 9.2) if road["kind"] == "highway" else (0.0,)
        for o in lanes:
            p = road["p"] if o == 0 else offset(road["p"], o)
            marks = sorted(set(list(range(0, len(p), 5)) + list(road["nodes"]) + [len(p) - 1]))
            last = None
            for i in marks:
                if last is not None and i - marks[marks.index(i) - 1] < 2 and i not in road["nodes"] and i != len(p) - 1:
                    continue
                pts.append((p[i, 0], road["h"][i], p[i, 1]))
                half.append(road["half"])
                pace.append(usual[road["kind"]])
                # offset() goes to the right of the direction the points are numbered in.
                way.append(int(np.sign(o)))
                k = len(pts) - 1
                cost.append(speed[road["kind"]])
                if last is not None:
                    edges.append((last, k))
                last = k
                if i in road["nodes"]:
                    node_pts.setdefault(road["nodes"][i], []).append(k)
    for ks in node_pts.values():
        for i in range(1, len(ks)):
            edges.append((ks[0], ks[i]))
    # Loose ends (farm drives) join the nearest road.
    P = np.array(pts, np.float32)
    E = np.array(edges, np.int32)
    deg = np.bincount(E.ravel(), minlength=len(P))
    for i in np.nonzero(deg <= 1)[0]:
        d = np.hypot(P[:, 0] - P[i, 0], P[:, 2] - P[i, 2])
        nb = set(E[(E == i).any(1)].ravel().tolist())
        d[list(nb | {i})] = 1e9
        j = int(np.argmin(d))
        if d[j] < 26:
            edges.append((int(i), j))
    return P, np.array(edges, np.int32), np.array(cost, np.float32), np.array(half, np.float32), np.array(pace, np.float32), np.array(way, np.int32)


def decks(net):
    """Bridge decks as strips: x, y, z along the centre line."""
    pts, info = [], []
    for road in net["roads"]:
        s = arclength(road["p"])
        for b in road["bridges"]:
            lo, hi = b["at"] - b["half"], b["at"] + b["half"]
            q = np.unique(np.concatenate([[lo], np.arange(np.ceil(lo / 2) * 2, hi, 2.0), [hi]]))
            x, z, y = np.interp(q, s, road["p"][:, 0]), np.interp(q, s, road["p"][:, 1]), np.interp(q, s, road["h"])
            foot = FOOT.get(road["kind"], 0.0)
            wide = 9.2 + road["half"] if road["kind"] == "highway" else road["half"]
            mid = [float(np.interp((lo + hi) / 2, s, road["p"][:, 0])), float(np.interp((lo + hi) / 2, s, road["p"][:, 1]))]
            info.append(dict(mid=mid, road=road["name"], kind=road["kind"], over=b["over"], style=b["style"], level=None if b["level"] is None else float(b["level"]), half=float(wide), foot=foot, start=len(pts), count=len(q), at=float(b["at"]), water_half=None if b["water_half"] is None else float(b["water_half"])))
            pts += list(zip(x, y, z))
    return np.array(pts, np.float32), info


def walls(info):
    """The side walls of underpasses, for the collision."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "kit"))
    import bridges
    for D, q in zip(bridges.DECKS, info):
        if q["style"] == "underpass":
            q["walls"] = [v for w in bridges.Passage(bridges.Deck(D.road, D.b, True)).solid() for v in w]


# Things that stop whoever walks into them: half width, half depth, height.
SOLID = {"car": (0.95, 2.2, 1.45), "van": (1.0, 2.55, 2.1), "pickup": (0.98, 2.5, 1.68), "utility": (0.95, 2.1, 1.95), "truck": (1.25, 4.3, 3.2), "bus": (1.25, 4.8, 3.0), "tractor": (1.0, 1.9, 2.6), "container": (1.22, 3.05, 2.6), "container_stack": (3.75, 3.08, 7.8), "container_pair": (2.5, 3.08, 5.2), "semi_box": (1.25, 5.0, 3.7), "semi_flat": (1.25, 5.0, 1.3), "skip": (0.95, 1.9, 1.35),
            "spoil_heap": (6.4, 5.0, 3.6), "stone_blocks": (2.6, 0.9, 1.9), "billet_row": (7.0, 1.7, 1.0), "beam_row": (5.2, 3.9, 1.1), "pipe_row": (4.2, 3.1, 1.5), "coil_row": (4.5, 0.7, 2.3), "forklift": (0.55, 1.0, 2.1), "wagon_open": (1.4, 4.6, 2.6), "wagon_tank": (1.4, 4.6, 3.4),
            "wagon_flat": (1.4, 5.0, 1.4), "muck_heap": (2.2, 2.2, 1.6), "coal_heap": (5.0, 5.0, 3.6), "scrap_heap": (3.4, 3.4, 2.6), "gravel_heap": (5.0, 5.0, 3.4), "steel_coils": (2.2, 1.6, 1.6), "beam_stack": (1.1, 4.0, 1.2), "pipe_stack": (1.3, 3.2, 1.5),
            "bandstand": (2.9, 2.9, 4.6), "stall": (1.5, 0.95, 2.3), "climbing_dome": (1.4, 1.4, 1.6), "slide": (0.4, 1.9, 1.9), "roundabout": (0.9, 0.9, 0.8),
            "bale_round": (0.62, 0.7, 1.3), "stooks": (0.6, 0.6, 1.3), "tent": (1.1, 1.5, 1.4), "phone_box": (0.48, 0.48, 2.5), "village_pump": (0.45, 0.45, 1.9), "sail_boat": (0.8, 2.4, 1.0), "rowing_boat": (0.6, 1.7, 0.5)}


# --- Parked cars ------------------------------------------------------------------------------------

# Half width and half length of what one can drive, and how much room one that is moved gets on both
# sides: enough to open a door, less only where there is no such place.
PARKED = {"car": (0.86, 2.24), "pickup": (0.92, 2.48), "van": (0.95, 2.48), "utility": (0.90, 2.05)}
ROOM = (0.80, 0.45, 0.10)
# How much of a boundary's middle line is solid to either side.
THICK = {"hedge": 0.45, "hedge_field": 0.55, "hedge_low": 0.28, "wall_stone": 0.25, "wall_field": 0.3}


def fleet(P, net, runs, hedge_trees):
    """Turns some of the parked cars into utility vehicles, as people have them on farms and out in the
    country, and moves those that stand in a wall, a hedge or a tree: in the drives beside the houses
    about every second one stood half in the house. All of it by the place alone: no
    row is added, taken away or renumbered."""
    props = P["props"]
    farms = np.array([(b["x"], b["z"]) for b in P["buildings"] if cat.B[b["type"]]["group"] in ("farm", "yard")])
    homes = np.array([(b["x"], b["z"]) for b in P["buildings"] if cat.B[b["type"]]["group"] in ("home", "shop")])
    mine = [i for i, q in enumerate(props) if q[0] in PARKED]
    turned = 0
    for i in mine:
        name, x, z, *rest = props[i]
        if name == "van":
            continue
        dice = (int(round(x * 10)) * 73856093 ^ int(round(z * 10)) * 19349663) % 1000 / 1000
        crowd = int((np.hypot(homes[:, 0] - x, homes[:, 1] - z) < 90).sum())
        rural = np.hypot(farms[:, 0] - x, farms[:, 1] - z).min() < 70 or crowd < 6
        if dice < ({"pickup": 0.55, "car": 0.16} if rural else {"pickup": 0.30, "car": 0.035})[name]:
            props[i] = ("utility", x, z, *rest)
            turned += 1
    # What is solid: boxes, the pieces of the boundaries as thin boxes, trunks.
    boxes = [tuple(q[:5]) for q in blockers(P)]
    first = len(boxes) - sum(1 for q in props if q[0] in SOLID)
    own = {i: first + n for n, i in enumerate(i for i, q in enumerate(props) if q[0] in SOLID)}
    for i, n in own.items():
        if props[i][0] in PARKED:
            boxes[n] = (*boxes[n][:2], *PARKED[props[i][0]], boxes[n][4])
    for kind, rows in runs.items():
        for q in rows:
            boxes.append((q[0], q[1], RUNS[kind] * q[3] / 2, THICK.get(kind, 0.12), q[2]))
    trunks = np.array([q[:2] for q in list(P["trees"]) + list(hedge_trees) if not (q[2].startswith("shrub") or q[2] in ("bramble", "hawthorn", "gorse", "fern"))], float)
    boxes += [(q[1], q[2], 0.6 if q[0] == "gate_small" else 1.8, 0.15, q[3]) for q in props if q[0] in ("gate_small", "gate_field")]
    boxes = np.array(boxes, float)
    boxes = np.vstack([boxes, np.column_stack([trunks, np.full((len(trunks), 2), 0.28), np.zeros(len(trunks))])])
    moved, stuck, tight = [], [], 0
    ways = [(r * np.sin(a), r * np.cos(a)) for r in np.concatenate([np.arange(0.15, 3.05, 0.15), np.arange(3.3, 7.0, 0.3)]) for a in np.arange(16) / 16 * 2 * np.pi]
    for i in mine:
        name, x, z, yaw, *rest = props[i]
        near = np.hypot(boxes[:, 0] - x, boxes[:, 1] - z) < 9.0 + np.maximum(boxes[:, 2], boxes[:, 3])
        near[own[i]] = False
        here = boxes[near]
        half = PARKED[name]
        if not touches(x, z, yaw, half, here):
            continue
        c, s = np.cos(yaw), np.sin(yaw)
        for room, (u, v) in ((r, w) for r in ROOM for w in ways):
            a, b = x + u * c + v * s, z - u * s + v * c
            # In another square of the map it would get another number, and all after it as well.
            if chunk_of(a, b) == chunk_of(x, z) and not touches(a, b, yaw, (half[0] + room, half[1] + 0.10), here):
                props[i] = (name, a, b, yaw, *rest)
                boxes[own[i], :2] = a, b
                moved.append(float(np.hypot(u, v)))
                tight += room < ROOM[0]
                break
        else:
            stuck.append((name, round(x, 1), round(z, 1)))
    log("fleet: utility vehicles", turned, "moved", len(moved), "metres (half, nine tenths, most) %.2f %.2f %.2f," % tuple(np.quantile(moved or [0.0], (0.5, 0.9, 1.0))), "narrow", tight, "no room for", stuck)
    kerbside(P, net, mine, boxes, own)


# How far a car at a kerb stands on the pavement, as people park where the street is narrow: beside it
# two others can pass each other. Less where something is in the way.
KERB = (0.55, 0.42, 0.28, 0.12)
KERB_THINGS = {"lamp_street": 0.12, "lamp_old": 0.15, "sign_street": 0.1, "sign_road": 0.1, "sign_bus": 0.1, "sign_arm": 0.12, "bin_wheeled": 0.35, "bin_litter": 0.3, "litter_bin": 0.3, "hydrant": 0.2, "junction_box": 0.4, "bollard": 0.12, "bench": 0.8, "post_box": 0.35,
               "phone_box": 0.6, "flower_tub": 0.5, "pole_wood": 0.18, "cafe_table": 0.8, "notice_board": 0.6, "road_works": 1.2, "gate_small": 0.6}


def kerbside(P, net, mine, boxes, own):
    """Puts the cars that are parked along a street with two wheels on the pavement."""
    props = P["props"]
    q, u, wide = [], [], []
    for road in net["roads"]:
        if road["kind"] in ("street", "high_street"):
            p = np.asarray(road["p"], float)[:, :2]
            d = np.gradient(p, axis=0)
            q.append(p)
            u.append(d / np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)[:, None])
            wide.append(np.full(len(p), road["half"]))
    q, u, wide = np.vstack(q), np.vstack(u), np.concatenate(wide)
    small = np.array([(o[1], o[2], KERB_THINGS[o[0]], KERB_THINGS[o[0]], o[3]) for o in props if o[0] in KERB_THINGS], float)
    done, left, P["kerbed"] = [], [], {}
    for i in mine:
        name, x, z, yaw, *rest = props[i]
        j = int(np.argmin(np.hypot(q[:, 0] - x, q[:, 1] - z)))
        n = np.array([-u[j][1], u[j][0]])
        r = np.array([x, z]) - q[j]
        beside, along = float(r @ n), float(r @ u[j])
        ahead = np.array([-np.sin(yaw), -np.cos(yaw)])
        if abs(along) > 4.0 or not 1.0 < abs(beside) < wide[j] + 0.4 or abs(ahead @ u[j]) < 0.95:
            continue
        side, half = np.sign(beside), PARKED[name]
        near = np.hypot(boxes[:, 0] - x, boxes[:, 1] - z) < 12.0 + np.maximum(boxes[:, 2], boxes[:, 3])
        near[own[i]] = False
        here = np.vstack([boxes[near], small[np.hypot(small[:, 0] - x, small[:, 1] - z) < 9.0]])
        for up, step in ((k, a) for k in KERB for a in (0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.6, -2.6, 3.4, -3.4)):
            a, b = q[j] + n * side * (wide[j] - half[0] + up) + u[j] * (along + step)
            if chunk_of(a, b) == chunk_of(x, z) and not touches(a, b, yaw, (half[0] + 0.12, half[1] + 0.4), here):
                props[i] = (name, float(a), float(b), yaw, *rest)
                boxes[own[i], :2] = a, b
                done.append(up)
                # The wheels on the side of the pavement stand higher; which one that is depends on
                # the way the car points.
                right = np.array([np.cos(yaw), -np.sin(yaw)]) @ n * side > 0
                up_there = 0.12 if up > 0.2 else 0.0
                P["kerbed"][(round(float(a), 3), round(float(b), 3))] = np.array([0.0, up_there] * 2 if right else [up_there, 0.0] * 2)
                break
        else:
            left.append((name, round(x, 1), round(z, 1)))
    log("at the kerb with two wheels on the pavement", len(done), "metres on it %.2f," % np.mean(done or [0.0]), "no room", len(left), left[:4])


def touches(x, z, yaw, half, boxes):
    """Whether a turned box on the ground overlaps any of the others."""
    if not len(boxes):
        return False
    d = np.column_stack([boxes[:, 0] - x, boxes[:, 1] - z])
    axes = lambda t: (np.stack([np.cos(t), -np.sin(t)], -1), np.stack([np.sin(t), np.cos(t)], -1))
    mu, mv = axes(np.float64(yaw))
    ou, ov = axes(boxes[:, 4])
    free = np.zeros(len(boxes), bool)
    for ax in (np.broadcast_to(mu, d.shape), np.broadcast_to(mv, d.shape), ou, ov):
        reach = half[0] * np.abs(ax @ mu) + half[1] * np.abs(ax @ mv) + boxes[:, 2] * np.abs((ax * ou).sum(1)) + boxes[:, 3] * np.abs((ax * ov).sum(1))
        free |= np.abs((ax * d).sum(1)) > reach
    return not free.all()


def blockers(P):
    rows = []
    for b in P["buildings"]:
        c, s = np.cos(b["yaw"]), np.sin(b["yaw"])
        for cx, cz, hw, hd, top in cat.B[b["type"]]["boxes"]:
            rows.append((b["x"] + cx * c + cz * s, b["z"] - cx * s + cz * c, hw, hd, b["yaw"], b["y"] + top))
    for name, x, z, yaw, *_ in P["props"]:
        if name in SOLID:
            hw, hd, top = SOLID[name]
            rows.append((x, z, hw, hd, yaw, top))
    return np.array(rows, np.float32)


def outside(x, z, boxes, room=0.35):
    """Moves a point that lies in a box (a parked car in front of a door) to just beside it."""
    for _ in range(3):
        dx, dz = x - boxes[:, 0], z - boxes[:, 1]
        c, s = np.cos(boxes[:, 4]), np.sin(boxes[:, 4])
        u, v = dx * c - dz * s, dx * s + dz * c
        hit = np.nonzero((np.abs(u) < boxes[:, 2] + room) & (np.abs(v) < boxes[:, 3] + room))[0]
        if not len(hit):
            break
        k = hit[0]
        a, b = float(u[k]), float(v[k])
        if boxes[k, 2] - abs(a) < boxes[k, 3] - abs(b):
            a = np.copysign(boxes[k, 2] + room + 0.05, a)
        else:
            b = np.copysign(boxes[k, 3] + room + 0.05, b)
        x, z = float(boxes[k, 0] + a * c[k] + b * s[k]), float(boxes[k, 1] - a * s[k] + b * c[k])
    return x, z


def depth_in(p, q, boxes, room):
    """Metres of the straight way p-q that lie inside each box, grown by `room`."""
    c, s = np.cos(boxes[:, 4]), np.sin(boxes[:, 4])
    local = lambda x: np.stack([(x[0] - boxes[:, 0]) * c - (x[1] - boxes[:, 1]) * s, (x[0] - boxes[:, 0]) * s + (x[1] - boxes[:, 1]) * c], 1)
    a, half = local(p), boxes[:, 2:4] + room
    d = local(q) - a
    d = np.where(np.abs(d) < 1e-9, 1e-9, d)
    u, v = (-half - a) / d, (half - a) / d
    enter, leave = np.minimum(u, v).max(1).clip(0, 1), np.maximum(u, v).min(1).clip(0, 1)
    return np.maximum(leave - enter, 0) * np.hypot(q[0] - p[0], q[1] - p[1])


def go_round(pts, edges, boxes, room=0.3):
    """Bends the ways of a walk graph round whatever stands on them: parked cars, house corners."""
    pts = [np.array(outside(p[0], p[1], boxes)) for p in pts]
    out = []
    for a, b in edges:
        hit = np.nonzero(depth_in(pts[a], pts[b], boxes, room) > 0.02)[0]
        best = None
        if len(hit):
            near = boxes[np.hypot(boxes[:, 0] - pts[a][0], boxes[:, 1] - pts[a][1]) < 60]
            clear = lambda p, q: depth_in(p, q, near, room).max() <= 0.02
            corners = []
            for x, z, hw, hd, yaw, _ in boxes[hit]:
                c, s = np.cos(yaw), np.sin(yaw)
                corners += [np.array([x + u * c + v * s, z - u * s + v * c]) for u in (-hw - room - 0.1, hw + room + 0.1) for v in (-hd - room - 0.1, hd + room + 0.1)]
            ways = [[p] for p in corners] + [[p, q] for p in corners for q in corners if p is not q]
            ways.sort(key=lambda w: sum(np.hypot(*(q - p)) for p, q in zip([pts[a]] + w, w + [pts[b]])))
            best = next((w for w in ways if all(clear(p, q) for p, q in zip([pts[a]] + w, w + [pts[b]]))), None)
        last = a
        for p in best or ():
            pts.append(p)
            out.append((last, len(pts) - 1))
            last = len(pts) - 1
        out.append((last, b))
    return np.array(pts).reshape(-1, 2), np.array(out, int).reshape(-1, 2)


def streams(water, h):
    """Middle of the river and of every stream, from source to mouth, a point every ~12 m."""
    out = []
    courses = np.load(cache_path("s2_courses.npz"))
    for name in courses.files:
        p = courses[name][::6, :2]
        p = p[(np.abs(p) < HALF - 20).all(1)]
        if len(p) > 10:
            out.append(p.astype(np.float32).reshape(-1))
    return out


def bucket(rows, cell=32.0, n=256):
    """Spatial hash: every box is listed in all cells it touches."""
    lists = [[] for _ in range(n * n)]
    for i, (x, z, hw, hd, yaw, _) in enumerate(rows):
        c, s = abs(np.cos(yaw)), abs(np.sin(yaw))
        ex, ez = hw * c + hd * s, hw * s + hd * c
        for r in range(int((z - ez + HALF) // cell), int((z + ez + HALF) // cell) + 1):
            for q in range(int((x - ex + HALF) // cell), int((x + ex + HALF) // cell) + 1):
                if 0 <= r < n and 0 <= q < n:
                    lists[r * n + q].append(i)
    start = np.cumsum([0] + [len(l) for l in lists]).astype(np.int32)
    return start, np.array([i for l in lists for i in l], np.int32)


def main():
    P = pickle.load(open(cache_path("s5_places.pkl"), "rb"))
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    F = pickle.load(open(cache_path("s4_fields.pkl"), "rb"))
    h, water, land, field, forest = load("s6_height"), load("s6_water"), load("s6_land"), load("s4_field"), load("s6_forest")
    paved, soft, occ = load("s4_paved"), load("s5_soft"), load("s5_occ")
    deep = np.maximum(np.where(water > -1000, water - h, 0), 0).astype(np.float32)
    gz, gx = np.gradient(h, CELL)
    slope = np.hypot(gx, gz).astype(np.float32)
    rng = np.random.default_rng(88)
    A, meta = {}, {}
    for i, b in enumerate(bounds(h)):
        A[f"bounds_{i}"] = b
    meta["levels"] = i + 1
    runs, hedge_trees, gates = boundaries(P, F, net, h, land, field, forest, paved, soft, occ, deep, slope, rng)
    P["props"] += [("gate_field", x, z, yaw, int(rng.integers(0, 255)), 0.0, "terrain") for x, z, yaw in gates]
    todo = places(P, rng)
    boxes = blockers(P)
    trunks = [q[:2] for q in P["trees"] if not (q[2].startswith("shrub") or q[2] in ("bramble", "hawthorn"))]
    for t in todo:
        if "company" in t:
            continue  # its ways were laid through its own gates
        R = t["radius"] * 1.12
        doors = [w for b in P["buildings"] if np.hypot(b["x"] - t["center"][0], b["z"] - t["center"][1]) < R and b["type"] not in NO_DOOR and cat.B[b["type"]]["group"] != "ruin" for w, _ in doors_of(b)]
        doors = [outside(x, z, boxes[np.hypot(boxes[:, 0] - x, boxes[:, 1] - z) < 40]) for x, z in doors]
        P["props"] += [("gate_small", x, z, yaw, int(rng.integers(0, 255)), 0.0, "terrain") for x, z, yaw in open_up(runs, RUNS, boxes, doors, t["center"], t["radius"], t["name"], trunks)]
    # Last, so that nothing else in the valley changes its place or its number.
    fleet(P, net, runs, hedge_trees)
    log("boundary pieces", {k: len(v) for k, v in runs.items()}, "gates", len(gates), "hedgerow trees", len(hedge_trees))
    names, rows, look, kind, start, order, nb = objects(P, h, paved)
    A.update(object_xform=rows, object_look=look, object_kind=kind, object_start=start)
    np.savez(cache_path("s8_objects.npz"), xform=rows, look=look, kind=kind, names=np.array(names), buildings=len(cat.NAMES))
    meta["object_names"], meta["building_kinds"] = names, len(cat.NAMES)
    size = np.zeros((len(names), 4), np.float32)
    for i, n in enumerate(cat.NAMES):
        q = cat.B[n]
        size[i] = q["w"], q["d"], q["h"], 1.0 if q["open"] else 0.0
    for i, n in enumerate(names):
        if n in SOLID:
            size[i, :3] = SOLID[n][0] * 2, SOLID[n][1] * 2, SOLID[n][2]
    A["kind_size"] = size
    log("objects", len(rows))
    allr = np.array([(RUN_NAMES.index(k), *q) for k, v in runs.items() for q in v], np.float32)
    allr = allr[(np.abs(allr[:, 1:3]) < HALF - 3).all(1)]
    # From the middle of a piece to where its model starts.
    half = np.array([RUNS[n] for n in RUN_NAMES], np.float32)[allr[:, 0].astype(int)] * allr[:, 4] / 2
    allr[:, 1] -= np.cos(allr[:, 3]) * half
    allr[:, 2] += np.sin(allr[:, 3]) * half
    r, st, _ = by_chunk(allr, chunk_of(allr[:, 1], allr[:, 2]))
    A.update(run_data=r, run_start=st)
    meta["run_names"] = RUN_NAMES
    T = [(x, z, TREES.index(k), s) for x, z, k, s in list(P["trees"]) + hedge_trees]
    T = np.array(T, np.float32)
    np.save(cache_path("s8_trees.npy"), T)  # merged with the woods in s10_trees.py
    np.save(cache_path("s8_runs.npy"), r)
    A["wire_data"], A["wire_start"] = wires(P, h)
    A["road_points"], A["road_edges"], A["road_cost"], A["road_half"], A["road_pace"], A["road_way"] = road_graph(net)
    A["deck_points"], meta["decks"] = decks(net)
    walls(meta["decks"])
    b = blockers(P)
    b[len([1 for q in P["buildings"] for _ in cat.B[q["type"]]["boxes"]]):, 5] += sample(h, *[b[len([1 for q in P["buildings"] for _ in cat.B[q["type"]]["boxes"]]):, i].astype(float) for i in (0, 1)])
    A["blockers"] = b
    A["blocker_start"], A["blocker_items"] = bucket(b)
    log("roads", len(A["road_points"]), "blockers", len(b), "wires", len(A["wire_data"]))
    tiles = np.load(cache_path("s6_tiles.npz"))
    look_up = np.full(128 * 128, -1, np.int32)
    look_up[tiles["tiles"]] = np.arange(len(tiles["tiles"]))
    codes = tiles["data"].reshape(-1)
    A["tile_index"], A["tile_data"] = look_up, codes[0::2] | (codes[1::2] << 4)
    settle(P, net, todo, h, paved, occ, deep, land, A, meta, rng)
    sites(P, h, meta)
    for i, line in enumerate(streams(water, h)):
        A[f"stream_{i}"] = line
    json.dump(meta, open(cache_path("tables.json"), "w"))
    write_pack(cache_path("tables.pack"), A, meta, level=3)


# Drives that do not lead to a farm, and where they lead.
ELSEWHERE = {"Airfield Lane": "Plain Airfield", "Sawmill Lane": "Forest Sawmill", "Observatory Lane": "Skarn Observatory", "Scrapyard Lane": "Kessler Scrapyard"}


def places(P, rng):
    """Settlements, the farms at the end of their drives, and the places with visitors or workers of their own (company() in s5_country.py)."""
    todo = [dict(s) for s in dp.SETTLEMENTS]
    company = {c["name"]: dict(c, company=True) for c in P["company"]}
    farmhouses = [b for b in P["buildings"] if b["type"].startswith("farmhouse")]
    for d in P["drives"]:
        people = int(rng.integers(3, 9))
        if d["name"] in ELSEWHERE:
            todo.append(company.pop(ELSEWHERE[d["name"]]))
            continue
        f = min(farmhouses, key=lambda b: min(np.hypot(b["x"] - d["p"][0][0], b["z"] - d["p"][0][1]), np.hypot(b["x"] - d["p"][-1][0], b["z"] - d["p"][-1][1])))
        todo.append(dict(name=d["name"].replace(" Lane", ""), kind="FARM", center=(f["x"], f["z"]), radius=75, population=people, plaza=(f["x"] - 14 * np.sin(f["yaw"]), f["z"] - 14 * np.cos(f["yaw"]))))
    return todo + list(company.values())


def doors_of(b):
    """Every door of a building: a point before it, and the direction out."""
    co, si = np.cos(b["yaw"]), np.sin(b["yaw"])
    for dx, dz, nx, nz in cat.B[b["type"]]["doors"]:
        px, pz = dx + nx * 0.7, dz + nz * 0.7
        yield (b["x"] + px * co + pz * si, b["z"] - px * si + pz * co), (nx * co + nz * si, -nx * si + nz * co)


NO_DOOR = ("shed_a", "shed_b", "outhouse", "boarded_house")
SPOTS = ["bench", "shopfront", "plaza", "doorway", "bus_stop", "yard", "work", "field", "church", "viewpoint", "stall", "counter", "table"]


def spots_at(name, x, z, yaw):
    """Where one sits or stands at a piece of furniture. One faces -Z of the yaw."""
    at = lambda u, v: (x + u * np.cos(yaw) + v * np.sin(yaw), z - u * np.sin(yaw) + v * np.cos(yaw))
    if name == "bench":
        return [("bench", x, z, yaw, 2)]
    if name == "stall":
        return [("stall", *at(0.2, 0.72), yaw, 1), ("counter", *at(0.0, -1.42), yaw + np.pi, 3)]
    if name == "picnic_table":
        return [("table", *at(0.0, 0.66), yaw, 2), ("table", *at(0.0, -0.66), yaw + np.pi, 2)]
    return []


def settle(P, net, todo, h, paved, occ, deep, land, A, meta, rng):
    """Walk graph, doors and social spots of every settlement; farms count as hamlets."""
    W = Walk(occ, paved, deep, net["level"])
    walk_h = lambda x, z: sample(h, x, z)
    out = []
    roads = list(net["roads"]) + P["drives"]
    spots_all, doors_all = [], []
    for i, t in enumerate(todo):
        c, R = np.array(t["center"], float), t["radius"]
        extra = []
        if t["name"] == "Fennick":
            g = np.array([0.0, 600.0])
            ring = [g + 63.0 * np.array([np.sin(a), np.cos(a)]) for a in np.linspace(0, 2 * np.pi, 9)[:-1]]
            inner = [g + 26.0 * np.array([np.sin(a), np.cos(a)]) for a in np.linspace(0, 2 * np.pi, 9)]
            extra = [np.array(inner)]
            for k in range(8):
                extra.append(np.array([inner[k], (inner[k] + ring[k]) / 2, ring[k]]))
        own = t.get("company", False)
        pts, edges = W.build(roads, c, R * 1.08, t["ways"] if own else extra, joined=own)
        near = [b for b in P["buildings"] if np.hypot(b["x"] - c[0], b["z"] - c[1]) < R * 1.12]
        doors, spots = list(t["doors"]) if own else [], list(t["spots"]) if own else []
        for b in near:
            info = cat.B[b["type"]]
            if own and info["open"]:
                continue
            for k, (w, n) in enumerate(doors_of(b)):
                yaw = float(np.arctan2(-n[0], -n[1]))
                if b["type"] not in NO_DOOR and info["group"] not in ("ruin",):
                    doors.append((w[0], w[1]))
                if info["group"] in ("shop", "pub") and k == 0:
                    spots.append(("shopfront", w[0] + n[0] * 0.9, w[1] + n[1] * 0.9, yaw + np.pi, 3 if info["group"] == "shop" else 5))
                elif info["group"] == "church" and k == 0:
                    spots.append(("church", w[0] + n[0] * 3, w[1] + n[1] * 3, yaw + np.pi, 6))
                elif info["group"] == "public" and k == 0:
                    spots.append(("doorway", w[0] + n[0], w[1] + n[1], yaw, 4))
                elif info["group"] == "industry" or b["type"] in ("workshop", "barn_a", "stable", "cowshed"):
                    spots.append(("work", w[0] + n[0] * 3, w[1] + n[1] * 3, yaw + np.pi, 4))
                elif info["group"] in ("home", "farm") and k == 0 and rng.random() < 0.30:
                    spots.append(("doorway", w[0], w[1], yaw, 2))
                elif info["group"] in ("home", "farm") and k == 1 and rng.random() < 0.4:
                    spots.append(("yard", w[0] + n[0] * 3, w[1] + n[1] * 3, yaw + np.pi, 3))
            if b["type"] == "bus_shelter":
                spots.append(("bus_stop", b["x"] - 0.2 * np.sin(b["yaw"]), b["z"] - 0.2 * np.cos(b["yaw"]), b["yaw"], 4))
        for name, x, z, yaw, *_ in P["props"]:
            if name in ("bench", "stall", "picnic_table") and np.hypot(x - c[0], z - c[1]) < R * 1.1:
                spots += spots_at(name, x, z, yaw)
        q = np.array(t["plaza"], float)
        ring = [(22, 5), (40, 7)] if t["name"] == "Fennick" else [] if own else [(5, 3)]
        for rad, count in ring:
            for k in range(count):
                a = 2 * np.pi * (k + 0.3 * (rad % 7)) / count
                x, z = q + rad * np.array([np.sin(a), np.cos(a)])
                if sample(deep, [x], [z])[0] < 0.01 and occ[int(z + HALF), int(x + HALF)] != BUILT:
                    spots.append(("plaza", x, z, a + rng.uniform(-1, 1), 5))
        for k in range({"TOWN": 6, "VILLAGE": 5, "FARM": 2}.get(t["kind"], 0)):
            for _ in range(20):
                a, d = rng.uniform(0, 6.28), R * rng.uniform(0.75, 1.1)
                x, z = c + d * np.array([np.sin(a), np.cos(a)])
                if land[int((z + HALF) / 2), int((x + HALF) / 2)] in (MEADOW, STUBBLE, HAY, WHEAT) and sample(deep, [x], [z])[0] < 0.01:
                    spots.append(("field", x, z, a, 3))
                    break
        close = A["blockers"][np.hypot(A["blockers"][:, 0] - c[0], A["blockers"][:, 1] - c[1]) < R * 1.3]
        doors = [outside(x, z, close) for x, z in doors]
        pts, edges = go_round(pts, edges, close.astype(float))
        A[f"walk_points_{i}"] = np.column_stack([pts, np.zeros(len(pts))]).astype(np.float32) if len(pts) else np.zeros((0, 3), np.float32)
        A[f"walk_edges_{i}"] = np.asarray(edges, np.int32).reshape(-1, 2)
        A[f"doors_{i}"] = np.array(doors, np.float32).reshape(-1, 2)
        A[f"spots_{i}"] = np.array([(SPOTS.index(k), x, z, yaw, cap) for k, x, z, yaw, cap in spots], np.float32).reshape(-1, 5)
        meta["spot_kinds"] = SPOTS
        out.append(dict(name=t["name"], kind=t["kind"], center=[float(v) for v in c], radius=float(R), population=int(t["population"]), plaza=[float(v) for v in t["plaza"]]))
        if i < 9 or own:
            log(f"{t['name']}: walk {len(pts)} points {len(edges)} edges, doors {len(doors)}, spots {len(spots)}")
    meta["settlements"] = out


def clear_spot(g):
    """Where somebody can stand in an open building, as close to its middle as may be."""
    u, v = np.meshgrid(np.arange(-g["w"] / 2 + 1, g["w"] / 2 - 0.9, 0.25), np.arange(-g["d"] / 2 + 1, g["d"] / 2 - 0.9, 0.25))
    u, v = np.append(0.0, u), np.append(0.0, v)
    ok = np.all([(np.abs(u - a) > hw + 0.6) | (np.abs(v - c) > hd + 0.6) for a, c, hw, hd, *_ in g["boxes"]], 0) if g["boxes"] else np.ones(len(u), bool)
    i = np.where(ok, np.hypot(u, v), 1e9).argmin()
    return float(u[i]), float(v[i])


def sites(P, h, meta):
    out = []

    def add(kind, name, x, z, radius, yaw=0.0):
        out.append([kind, name, float(x), float(z), float(radius), float(yaw)])
    for name, x, z, r in dp.EMERGENCE:
        add("emergence", name, x, z, r)
    for name, x, z, r, yaw in dp.EVACUATION:
        add("evacuation", name, x, z, r, yaw)
    face = lambda x, z, lx, lz: float(np.arctan2(-(lx - x), -(lz - z)))
    n, x, z, lx, lz = dp.PLAYER_START
    add("player_start", n, x, z, 3, face(x, z, lx, lz))
    n, x, z, lx, lz = dp.MENU_VIEW
    add("menu_view", n, x, z, 3, face(x, z, lx, lz))
    for n, x, z, lx, lz in dp.VIEWPOINTS:
        add("viewpoint", n, x, z, 5, face(x, z, lx, lz))
    nice = {"church": "St Aldry's Church", "town_hall": "Fennick Town Hall", "castle_keep": "Skarrow Keep", "radio_mast": "Harl Mast", "powerhouse": "Isley Powerhouse", "gasholder": "Gasholder", "furnace_house": "Kessler Furnace",
            "water_tower": "Works Water Tower", "rail_halt": "Corrow Halt", "monument": "Market Cross", "ruin_chapel": "Chapel of Sorrel End", "fire_tower": "Watch Tower", "school": "School", "mill_a": "Mill", "boathouse": "Isley Boathouse"}
    last = {}
    for b in P["buildings"]:
        t = b["type"]
        g = cat.B[t]
        front = (b["x"] - (g["d"] / 2 + 2) * np.sin(b["yaw"]), b["z"] - (g["d"] / 2 + 2) * np.cos(b["yaw"]))
        if t in nice and not (t in last and np.hypot(last[t][0] - b["x"], last[t][1] - b["z"]) < 200):
            last[t] = (b["x"], b["z"])
            add("landmark", (b["place"] + " " + nice[t]).strip() if t in ("school", "mill_a") else nice[t], b["x"], b["z"], max(g["w"], g["d"]) / 2 + 6, b["yaw"])
        if t == "carousel":
            add("carousel", "Carousel", b["x"], b["z"], g["w"] / 2, b["yaw"])
        if g["open"] and t not in ("filling_station",):
            u, v = clear_spot(g)
            sx, sz = b["x"] + u * np.cos(b["yaw"]) + v * np.sin(b["yaw"]), b["z"] - u * np.sin(b["yaw"]) + v * np.cos(b["yaw"])
            add("shelter", dict(barn_a="Barn", dutch_barn="Hay Barn", nissen="Shed", workshop="Workshop", bus_shelter="Bus Shelter", boathouse="Boathouse", bandstand="Bandstand", big_top="Big Tent", dodgems="Dodgems", hangar="Hangar", sawmill="Sawmill").get(t, "Ruin"), sx, sz, max(g["w"], g["d"]) / 2, b["yaw"])
        if t in ("shop_f", "filling_station", "surgery", "fire_station", "warehouse_a", "warehouse_b", "farmhouse_a", "farmhouse_b", "pub_a", "pub_b") or t.startswith("shop_"):
            add("supply", dict(shop_f="General Store", filling_station="Filling Station", surgery="Surgery", fire_station="Fire Station", warehouse_a="Warehouse", warehouse_b="Warehouse", pub_a="Inn", pub_b="Inn").get(t, "Shop" if t.startswith("shop") else "Farmhouse"),
                front[0], front[1], 3, b["yaw"])
    add("landmark", "Isley Dam", 420, -1960, 90)
    add("landmark", "The Listeners", -1640, 2870, 30)
    meta["sites"] = out
    from collections import Counter
    log("sites", dict(Counter(s[0] for s in out)))


if __name__ == "__main__":
    main()
