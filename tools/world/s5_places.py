"""Stage 5: towns, villages, farms, works. Fills streets with buildings, gardens and
street furniture and levels the ground under them. Output: s5_height, s5_land and
s5_places.pkl (buildings, props, trees, fences, paving, plots)."""
import heapq
import pickle

import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter

import catalogue as cat
import design_places as dp
import s5_country as country
import s5_greens as greens
import s5_yards as yards
from approaches import raise_approaches
from common import *
from places_lib import *
from s4_land import (GARDEN, GREEN, MEADOW, PLOUGH, QUARRY, ROUGH, WHEAT, YARD, X, Z)

S = None


# --- Streets ---------------------------------------------------------------------------------

def choose(mix):
    k = list(mix)
    w = np.array([mix[i] for i in k], float)
    return k[int(S.rng.choice(len(k), p=w / w.sum()))]


def plot(rec, setback, gap, depth, fence, zone, drive=0.0, tidy=1.0):
    """Claim a garden behind and in front of a building and dress it."""
    b = cat.B[rec["type"]]
    x, z, yaw = rec["x"], rec["z"], rec["yaw"]
    hw = b["w"] / 2 + gap / 2
    front = -b["d"] / 2 - setback
    # How far back can the garden go?
    back = b["d"] / 2
    u = np.linspace(-b["w"] / 2 - 0.2, b["w"] / 2 + 0.2, 9)
    while back < b["d"] / 2 + depth:
        px, pz = S.local(x, z, yaw, u, np.full(9, back + 1.0))
        r, c = S._cells(px, pz)
        if (S.occ[r, c] != FREE).sum() > 1 or sample(S.paved, px, pz).min() < 0.4 or sample(S.soft, px, pz).min() < 0.8 or sample(S.rail, px, pz).min() < 7 or sample(S.wet, px, pz).min() < 4:
            break
        back += 1.0
    cx, cz = S.local(x, z, yaw, 0, (front + back) / 2)
    S.claim(cx, cz, yaw, hw, (back - front) / 2, PLOT, only_free=True)
    S.plots.append((float(cx), float(cz), float(yaw), float(hw), float((back - front) / 2), zone))
    L = lambda a, c: S.local(x, z, yaw, a, c)
    deep = back - b["d"] / 2
    r = S.rng
    door = b["doors"][0] if b["doors"] else (0, -b["d"] / 2, 0, -1)
    if setback > 1.5:
        # Path to the door.
        S.patch("slab" if zone != "old" else "flag", *L(door[0], (front + 0.05 - b["d"] / 2) / 2), yaw, 0.6, (setback - 0.05) / 2)
        kinds = {"brick": ["wall_low", "wall_low", "railing"], "old": ["wall_stone", "picket", "hedge_low"], "suburb": ["hedge_low", "wall_low", "picket", "hedge_low", "none"],
                 "board": ["picket", "picket", "hedge_low", "none"], "moor": ["wall_stone", "wall_stone", "none"], "farm": ["wall_stone"]}[zone]
        k = str(r.choice(kinds))
        side = 1 if door[0] < 0 else -1
        gates = [(door[0] - 0.85, door[0] + 0.85)]
        if drive and hw > 5.4:
            dc = side * (hw - 1.75)
            gates.append((dc - 1.5, dc + 1.5))
            S.patch(str(r.choice(["slab", "gravel", "tarmac", "concrete"])), *L(dc, (front + 0.2 + b["d"] * 0.1) / 2), yaw, 1.4, (abs(front) - 0.2 + b["d"] * 0.1) / 2)
            behind = b["d"] * 0.1 + 3.6
            gx, gz = L(dc, behind)
            if r.random() < 0.5 and deep > 6 and hw - abs(dc) >= 1.7 and b["w"] / 2 < abs(dc) - 1.8:
                S.put("garage_a", gx, gz, yaw, style=dict(rec, trim=rec["trim"]), check=False, place=rec["place"])
            if r.random() < drive:
                S.prop("car", *L(dc + r.normal(0, 0.12), front + setback * 0.5 + r.uniform(1.6, 2.6)), yaw + (np.pi if r.random() < 0.6 else 0) + r.normal(0, 0.02))
        if k != "none":
            cuts = sorted(gates)
            a = -hw
            for g0, g1 in cuts:
                if g0 - a > 0.4:
                    S.fence(k, [L(a, front + 0.25), L(g0, front + 0.25)])
                a = max(a, g1)
            if hw - a > 0.4:
                S.fence(k, [L(a, front + 0.25), L(hw, front + 0.25)])
            if r.random() < 0.55:
                S.prop("gate_small", *L(door[0], front + 0.25), yaw)
        low = "picket" if k == "picket" else k
        if k != "none" and r.random() < 0.8:
            S.fence(low, [L(-hw, front + 0.25), L(-hw, -b["d"] / 2)])
        # Front garden planting.
        for _ in range(int(r.integers(1, 4))):
            a, c = r.uniform(-hw + 0.8, hw - 0.8), r.uniform(front + 0.9, -b["d"] / 2 - 0.7) if setback > 2.4 else front + 0.8
            if abs(a - door[0]) > 1.0 and not (drive and abs(a - side * (hw - 1.75)) < 2.1):
                S.tree(*L(a, c), str(r.choice(["shrub_round", "shrub_flower", "shrub_box", "shrub_rose"])), r.uniform(0.6, 1.1), 0.3)
        if setback > 5.5 and r.random() < 0.4:
            a = r.uniform(-hw + 1.5, hw - 1.5)
            if abs(a - door[0]) > 1.8:
                S.tree(*L(a, front + 1.8), str(r.choice(["birch", "ornamental", "sapling", "ornamental"])), r.uniform(0.6, 0.95), 1.0)
    if deep > 3.5:
        tall = {"brick": ["wall_brick", "panel", "panel"], "old": ["wall_stone", "hedge", "panel"], "suburb": ["panel", "hedge", "panel"], "board": ["panel", "hedge", "picket"],
                "moor": ["wall_stone"], "farm": ["hedge", "wall_stone"]}[zone]
        k = str(r.choice(tall))
        z0 = b["d"] / 2 if gap < 1 else -b["d"] * 0.1
        S.fence(k, [L(-hw, z0), L(-hw, back)])
        if gap >= 1 or r.random() < 0.5:
            S.fence(k, [L(hw, z0), L(hw, back)])
        S.fence(str(r.choice(tall)), [L(-hw, back), L(hw, back)])
        # Terrace behind the house, then sheds, beds, trees, washing.
        S.patch("slab", *L(0, b["d"] / 2 + 1.3), yaw, min(hw - 0.4, b["w"] * 0.42), 1.3)
        if deep > 8:
            sx = r.choice([-1, 1])
            name = str(r.choice(["shed_a", "shed_a", "shed_b", "greenhouse_a", "outhouse"], p=[0.34, 0.2, 0.2, 0.16, 0.10]))
            q = cat.B[name]
            if hw > q["w"] / 2 + 0.8:
                S.put(name, *L(sx * (hw - q["w"] / 2 - 0.6), back - q["d"] / 2 - 0.7), yaw, style=dict(wall="board_grey", roof="tin", trim=rec["trim"], door=rec["door"]), check=False, place=rec["place"])
            if r.random() < 0.6:
                S.prop("washing_line", *L(-sx * hw * 0.35, b["d"] / 2 + 4.6), yaw + np.pi / 2 + r.normal(0, 0.1))
            if r.random() < 0.45 * tidy and hw > 3:
                S.patches.append(("bed", *[float(v) for v in L(-sx * (hw - 1.7), back - 3.0)], float(yaw), 1.2, 2.0))
            for _ in range(int(r.integers(1, 3 if deep > 14 else 2))):
                S.tree(*L(r.uniform(-hw + 1.4, hw - 1.4), r.uniform(b["d"] / 2 + 5, back - 1.4)), str(r.choice(["apple", "birch", "ornamental", "beech", "apple", "conifer_small", "maple"])), r.uniform(0.5, 0.95), 1.5)
        for _ in range(int(r.integers(1, 5))):
            S.tree(*L(r.choice([-1, 1]) * (hw - 0.8), r.uniform(b["d"] / 2 + 1, back - 0.8)), str(r.choice(["shrub_round", "shrub_flower", "shrub_wild", "shrub_rose"])), r.uniform(0.7, 1.4), 0.5)
        if r.random() < 0.5:
            S.prop("bin_wheeled", *L(-hw + 0.7, b["d"] / 2 + 0.6), yaw)
    elif r.random() < 0.5:
        S.prop("bin_wheeled", *L(b["w"] / 2 - 0.5, front + 0.5 if setback > 1.5 else -b["d"] / 2 - 0.45), yaw + np.pi)


def along(name, side, mix, zone, start=9.0, end=9.0, gap=(1.5, 4.0), run=None, depth=24.0, drive=0.55, setback=None, place="Fennick", chance=1.0, near=None, garden=True):
    """Fill one side of a street. `run` (lo, hi) joins houses into terraces."""
    road = S.roads[name]
    if isinstance(side, str):
        side = side_of(road, COMPASS[side])
    total = road["_s"][-1]
    foot = FOOT.get(road["kind"], 0.6)
    s = start
    placed = 0
    r = S.rng
    while s < total - end:
        n = 1 if run is None else int(r.integers(run[0], run[1] + 1))
        style = S.style(zone)
        kinds = [choose(mix)] * n if run is not None and run[0] > 1 and len(mix) == 1 else [choose(mix) for _ in range(n)]
        widths = [cat.B[k]["w"] for k in kinds]
        while kinds and s + sum(widths) > total - end + 4:
            kinds.pop(); widths.pop()
        if not kinds:
            break
        q0, _, _ = frame(road, s, side)
        mid, t, normal = frame(road, s + sum(widths) / 2, side)
        if near is not None and np.hypot(mid[0] - near[0], mid[1] - near[1]) > near[2]:
            s += 6
            continue
        if n > 1:
            q1, _, _ = frame(road, s + sum(widths), side)
            t = (q1 - q0) / max(np.hypot(*(q1 - q0)), 1e-6)
            normal = side * np.array([-t[1], t[0]])
            # Curved street: shorten the terrace instead of cutting the pavement.
            bow = (mid - q0) @ normal
            if abs(bow) > 1.1 and n > 2:
                kinds, widths = kinds[:max(2, n // 2)], widths[:max(2, n // 2)]
                q1, _, _ = frame(road, s + sum(widths), side)
                t = (q1 - q0) / max(np.hypot(*(q1 - q0)), 1e-6)
                normal = side * np.array([-t[1], t[0]])
                mid, _, _ = frame(road, s + sum(widths) / 2, side)
                bow = (mid - q0) @ normal
        else:
            bow = 0.0
        yaw = float(np.arctan2(normal[0], normal[1]))
        u = 0.0
        ok_any = False
        back = r.uniform(*(setback or cat.B[kinds[0]]["setback"]))
        for k, w in zip(kinds, widths):
            b = cat.B[k]
            if r.random() > chance:
                u += w
                continue
            base = q0 + t * (u + w / 2) if n > 1 else mid
            c = base + normal * (max(bow, 0) + road["half"] + foot + back + b["d"] / 2)
            rec = S.put(k, c[0], c[1], yaw, zone, style if n > 1 and zone in ("brick",) else None, place, margin=-0.9 if n > 1 else 0.3, relief=2.6, road=0.06, skin=0.0 if n > 1 else 0.4)
            u += w
            if rec:
                ok_any = True
                placed += 1
                rec["_plot"] = (back, 0.0 if n > 1 else 3.0, depth, zone, drive if n == 1 else 0.0) if garden else None
        if ok_any:
            s += sum(widths) + r.uniform(*gap)
        else:
            s += 3.0
    return placed


def finish_plots():
    """Gardens come after every building stands, so they never block a house."""
    for rec in list(S.buildings):
        p = rec.pop("_plot", None)
        if p:
            plot(rec, p[0], p[1], p[2], "x", p[3], p[4])


def special(name, x, z, face, zone="old", place="", push=None, limit=40, **kw):
    """Place a landmark facing a point or angle; `push` moves it away until it fits."""
    yaw = face if np.isscalar(face) else float(np.arctan2(x - face[0], z - face[1]))
    for k in range(limit):
        px, pz = (x, z) if push is None else (x + push[0] * k, z + push[1] * k)
        rec = S.put(name, px, pz, yaw, zone, place=place, **kw)
        if rec:
            return rec
    for k in range(260):
        q = 1.25 * np.sqrt(k)
        px, pz = x + 2 * q * np.cos(k * 2.4), z + 2 * q * np.sin(k * 2.4)
        yaw = face if np.isscalar(face) else float(np.arctan2(px - face[0], pz - face[1]))
        rec = S.put(name, px, pz, yaw, zone, place=place, **kw)
        if rec:
            return rec
    log("no room for", name, x, z)
    return None


# --- Fennick ------------------------------------------------------------------------------------------

def fennick():
    g = np.array([0.0, 600.0])
    # The view from Chapel Rise over the meadow to the green stays open.
    S.keep_circle(-120, 520, 38)
    S.keep_circle(-165, 480, 30)
    S.keep_circle(-90, 545, 14)
    S.keep_circle(-190, 445, 14)
    for v in range(-20, 24, 6):
        S.keep_circle(-80, 592 + v, 6)
    church = special("church", -108, 592, -np.pi / 2, "old", "Fennick", push=(-1.5, 0), relief=4.0)
    church["wall"] = "stone"
    churchyard(church)
    a = -0.62
    special("town_hall", 88 * np.cos(a), 600 + 88 * np.sin(a), g, "market", "Fennick", push=(0.8 * np.cos(a), 0.8 * np.sin(a)), relief=3.0)["wall"] = "stone"
    special("pub_b", 62, 676, g, "old", "Fennick", push=(0.5, 0.6), relief=3)
    special("shop_e", -24, 690, g, "market", "Fennick", push=(-0.2, 0.7), relief=3)
    special("school", -256, 716, np.pi, "suburb", "Fennick", push=(0, 1.0), relief=3.2)
    special("fire_station", 74, 962, np.pi / 2 * 0.86, "brick", "Fennick", push=(1, 0), relief=3)
    special("filling_station", -45, 1036, -np.pi / 2 * 0.86, "suburb", "Fennick", push=(-1, 0.2), relief=3)
    special("chapel", -262, 356, (-240, 390), "old", "Fennick", push=(0.5, -0.9), relief=3)
    special("surgery", -70, 316, (-52, 335), "suburb", "Fennick", push=(-0.4, -1.0), relief=3)
    special("gasholder", 238, 1026, 0.0, "works", "Fennick", push=(1, 0), relief=5)
    special("workshop", 128, 1024, (150, 1050), "works", "Fennick", push=(-1, -0.6), relief=3)
    special("rail_halt", 262, 1112, 0.10, "brick", "Fennick", push=(0, -0.5), relief=3)
    special("mill_a", 480, 726, 0.0, "brick", "Fennick", push=(0, 0.6), relief=5)
    special("warehouse_a", 492, 804, 0.3, "brick", "Fennick", push=(-0.6, 0), relief=5)
    special("warehouse_a", 356, 926, 2.3, "works", "Fennick", push=(0.7, 0.7), relief=5)
    special("warehouse_b", 90, 1090, 0.42, "works", "Fennick", push=(0, 0.8), relief=5)
    ring = lambda q: q - g
    market = dict(shop_a=3, shop_b=3, shop_c=2, shop_d=2, shop_g=2, shop_e=0.6)
    # Shops around the green and down the High Street.
    along("Market Ring", side_of(S.roads["Market Ring"], ring), market, "market", 0, 0, (0.0, 2.5), (2, 4), 14, garden=False)
    for sd in "NS":
        along("High Street", sd, market, "market", 8, 205, (0.0, 2.2), (2, 5), 14, garden=False)
        along("High Street", sd, dict(shop_d=2, terrace_a=4, shop_g=1), "brick", 280, 100, (1.2, 3), (3, 5), 14)
    along("South Road", "E", market, "market", 6, 0, (0, 2.5), (2, 4), 12, garden=False, near=(35, 700, 48))
    along("South Road", "W", market, "market", 6, 0, (0, 2.5), (2, 4), 12, garden=False, near=(35, 700, 48))
    along("North Row", "E", dict(shop_d=1, shop_a=1), "market", 6, 150, (0, 2), (2, 3), 12, garden=False)
    row, bay = dict(terrace_a=1), dict(terrace_b=1)
    for name, m in (("Weaver Street", row), ("Foundry Row", row), ("Bell Lane", bay), ("Chandler Street", bay), ("Priory Street", bay)):
        for sd in "EW":
            along(name, sd, m, "brick", 13, 13, (1.6, 3.2), (4, 8), 17, drive=0)
    for name, m in (("Cooper Street", row), ("Tanner Street", row), ("Barley Street", bay), ("Malt Street", bay)):
        for sd in "NS":
            along(name, sd, m, "brick", 13, 13, (1.6, 3.2), (4, 8), 17, drive=0)
    along("North Row", "E", bay, "brick", 50, 14, (2, 3), (3, 6), 17, drive=0)
    along("North Row", "W", bay, "brick", 14, 14, (2, 3), (3, 6), 17, drive=0)
    along("Quay Street", side_of(S.roads["Quay Street"], lambda q: np.array([200, 790]) - q), row, "brick", 14, 14, (2, 3), (3, 6), 16, drive=0)
    homes = dict(semi_a=3, semi_b=3, villa_b=1.2, estate_a=1)
    villas = dict(villa_a=3, villa_b=3, semi_a=1.4)
    along("Pell Road", "E", dict(villa_a=2, villa_b=2, terrace_b=0), "suburb", 0, 0, (3, 7), None, 26, near=(80, 420, 150))
    along("Pell Road", "W", dict(villa_a=2, villa_b=2, semi_a=1), "suburb", 0, 0, (3, 7), None, 26, near=(80, 420, 190))
    along("Mill Lane", "N", dict(semi_a=2, semi_b=2, estate_b=1), "suburb", 10, 12, (3, 6), None, 24)
    along("Mill Lane", "S", bay, "brick", 14, 120, (2, 3), (3, 6), 16, drive=0)
    along("Mill Lane", "E", dict(estate_a=1, semi_b=1), "suburb", 290, 12, (3, 6), None, 20)
    for sd in "NS":
        along("Orchard Road", sd, homes, "suburb", 10, 10, (3, 6), None, 26)
    along("Abbot Street", side_of(S.roads["Abbot Street"], lambda q: q - np.array([10, 460])), villas, "suburb", 12, 12, (4, 8), None, 28)
    along("Abbot Street", side_of(S.roads["Abbot Street"], lambda q: np.array([10, 460]) - q), homes, "suburb", 12, 12, (3, 6), None, 24)
    cott = dict(cottage_a=3, cottage_b=3, cottage_c=2)
    along("Chapel Rise", side_of(S.roads["Chapel Rise"], COMPASS["NE"]), cott, "old", 12, 6, (2, 6), None, 20, 0.3, (1.5, 4))
    along("Chapel Rise", side_of(S.roads["Chapel Rise"], COMPASS["SW"]), cott, "old", 210, 6, (2, 6), None, 20, 0.3, (1.5, 4))
    bung = dict(bungalow_a=3, bungalow_b=3, estate_a=0.4)
    for sd in "EW":
        along("Fernside", sd, bung if sd == "W" else homes, "suburb", 10, 10, (3, 6), None, 24)
        along("Hill Road", sd, homes, "suburb", 10, 10, (3, 6), None, 24)
        along("West Crescent", sd, bung, "suburb", 10, 10, (3, 6), None, 24)
        along("School Lane", sd, dict(estate_a=2, estate_b=2, semi_b=2), "suburb", 12, 12, (3, 6), None, 22)
        along("Garth Close", "N" if sd == "E" else "S", bung, "suburb", 10, 10, (3, 6), None, 22)
        along("Vicarage Lane", sd, dict(villa_a=1, cottage_a=1), "old", 8, 60, (6, 12), None, 26)
        along("South Road", sd, dict(terrace_b=1), "brick", 110, 0, (2, 4), (3, 6), 18, 0, near=(30, 850, 150))
        along("South Road", sd, dict(semi_a=1, semi_b=1, villa_b=1), "suburb", 240, 0, (4, 8), None, 26, near=(-20, 1010, 130))
        along("Eastbank", sd, dict(cottage_a=2, cottage_b=1, clapboard_a=2), "board", 8, 8, (3, 8), None, 24)
        along("Eastbank South", sd, dict(cottage_c=1, clapboard_b=2, clapboard_a=2), "board", 8, 8, (3, 8), None, 24)
        along("Mill Road", "N" if sd == "E" else "S", villas, "suburb", 0, 0, (4, 9), None, 28, near=(-270, 650, 250))
        along("Station Road", "N" if sd == "E" else "S", dict(terrace_a=1), "brick", 14, 150, (2, 4), (3, 6), 16, 0)
    along("Station Road", "N", dict(pub_a=1), "old", 214, 60, (30, 40), None, 14, 0)
    along("Station Road", "S", dict(cottage_b=1, cottage_a=1), "brick", 190, 40, (4, 8), None, 18, 0.2)
    # Allotments beside the path, open to the view.
    for i in range(6):
        for j in range(3):
            x, z = -246 - j * 17 - 3 * (i % 2), 452 + i * 15
            if S.free(x, z, 0.12, 7.4, 6.2, relief=3.0):
                S.claim(x, z, 0.12, 7.2, 6.0, PLOT)
                S.patches.append(("bed", float(x), float(z), 0.12, 6.4, 5.2))
                S.plots.append((float(x), float(z), 0.12, 7.2, 6.0, "allotment"))
                if S.rng.random() < 0.6:
                    S.put(str(S.rng.choice(["shed_a", "shed_b", "greenhouse_a"])), *S.local(x, z, 0.12, 5.2, 3.6), 0.12 + np.pi / 2, style=dict(wall="board_grey", roof="tin", trim=0, door=1), check=False, place="Fennick")
    green()


def churchyard(rec):
    x, z, yaw = rec["x"], rec["z"], rec["yaw"]
    r = S.rng
    pts = [S.local(x, z, yaw, u, v) for u, v in ((-17, -21), (-17, 25), (24, 25), (24, -21))]
    gate = [S.local(x, z, yaw, u, -21) for u in (-1.6, 1.6)]
    S.fence("wall_stone", [gate[0], pts[0], pts[1], pts[2], pts[3], gate[1]])
    S.prop("lychgate", *S.local(x, z, yaw, 0, -21), yaw)
    S.patch("gravel", *S.local(x, z, yaw, 0, -20.2), yaw, 1.3, 1.4)
    for i in range(70):
        u, v = r.uniform(9.6, 22.5), r.uniform(-19, 23)
        if i % 4 == 0:
            u = r.uniform(-15.6, -9.6)
        u, v = round(u / 1.9) * 1.9 + r.normal(0, 0.1), round(v / 2.7) * 2.7 + r.normal(0, 0.12)
        S.prop("gravestone", *S.local(x, z, yaw, u, v), yaw + np.pi / 2 + r.normal(0, 0.05))
    for u, v in ((-14, -17), (21, -17), (21, 21), (-14, 20)):
        S.tree(*S.local(x, z, yaw, u, v), "yew", r.uniform(0.8, 1.1))
    S.claim(*S.local(x, z, yaw, 3.5, 2), yaw, 20.5, 23, PLOT, only_free=True)


def green():
    """The Market Green stays clear inside 56 m; its edge is dressed."""
    r = S.rng
    for k in range(26):
        a = k / 26 * 2 * np.pi + 0.05
        x, z = 60.3 * np.cos(a), 600 + 60.3 * np.sin(a)
        if sample(S.paved, [x], [z])[0] < 0.9:
            x, z = 58.0 * np.cos(a), 600 + 58.0 * np.sin(a)
        yaw = float(np.arctan2(x, z - 600))
        if k % 3 == 0:
            S.prop("bench", x, z, yaw)
            S.prop("litter_bin", x - 1.5 * np.sin(a), z + 1.5 * np.cos(a), yaw)
        elif k % 3 == 1 and not 2.6 < a < 5.0:
            S.tree(x, z, str(r.choice(["lime", "maple", "lime"])), r.uniform(0.75, 1.0), 0.8)
    S.put("monument", 41.5, 641.5, np.pi * 0.25, "old", place="Fennick", check=False)
    S.prop("sign_board", -40.5, 556.5, float(np.arctan2(-1, -1)))
    S.keep_circle(0, 600, 57)


# --- Other settlements -----------------------------------------------------------------------------------

def pell():
    P = "Pell Crossing"
    special("pub_b", 1066, -734, np.pi, "old", P, push=(-1, 0), relief=4, wet=3)
    special("mill_a", 1040, -790, np.pi / 2, "old", P, push=(-1, 0), relief=5, wet=2)
    special("chapel", 940, -745, np.pi, "old", P, push=(-0.6, -0.6), relief=3)
    special("filling_station", 1440, -690, (1430, -712), "suburb", P, push=(0.8, 0.8), relief=4)
    special("boathouse", 1090, -560, -np.pi / 2, "board", P, push=(-1, 0), relief=4, wet=0.4)
    special("warehouse_a", 1072, -470, np.pi / 2, "works", P, push=(0.4, 0), relief=5, wet=3)
    shops = dict(shop_a=2, shop_b=1, shop_d=3, shop_g=2, shop_c=1)
    for sd in "NS":
        along("Crossing Street", sd, shops, "market", 6, 250, (0, 2.5), (2, 4), 14, place=P, garden=False)
        along("Crossing Street", sd, shops, "market", 238, 12, (0.5, 3), (2, 3), 14, place=P, garden=False)
        along("Pell Road", sd, dict(villa_b=1, semi_a=2, semi_b=2, cottage_a=1), "suburb", 0, 6, (4, 9), None, 24, place=P, near=(840, -670, 170))
        along("Tow Street", sd, dict(terrace_a=1), "brick", 12, 12, (2, 4), (3, 6), 16, 0, place=P)
        along("Eel Street", sd, dict(cottage_a=1, cottage_b=1, cottage_c=1), "old", 10, 10, (3, 7), None, 20, 0.3, place=P)
        along("Dunmoor Road", sd, dict(clapboard_a=1, clapboard_b=1, cottage_b=1), "board", 10, 0, (5, 12), None, 26, place=P, near=(1430, -770, 120))
        along("Kessler Road", sd, dict(estate_a=1, semi_b=1), "suburb", 10, 0, (5, 12), None, 24, place=P, near=(1430, -710, 110))
    for sd in "EW":
        along("Lock Street", sd, dict(terrace_a=1), "brick", 12, 12, (2, 4), (3, 6), 16, 0, place=P)
        along("Ferry Lane", sd, dict(terrace_b=2, cottage_a=1, cottage_c=1), "old", 12, 12, (3, 10), None, 18, 0.2, (2, 4), place=P)
        along("Bridge End", sd, dict(clapboard_a=2, clapboard_b=2, cottage_b=1), "board", 12, 6, (5, 14), None, 24, place=P)
        along("Copper Lane", sd, dict(clapboard_a=2, clapboard_b=2, cottage_b=1), "board", 12, 6, (5, 14), None, 24, place=P)
        along("Upper Copper Lane", sd, dict(villa_b=1, clapboard_a=2), "board", 12, 12, (4, 8), None, 24, place=P)
        along("Dam Road", sd, dict(cottage_a=1, cottage_b=1), "old", 0, 6, (5, 12), None, 24, 0.3, place=P, near=(890, -790, 130))
        along("Tanyard Lane", sd, dict(cottage_c=1, cottage_b=1), "old", 10, 10, (4, 8), None, 18, 0.2, place=P)


def village(name, zone, mix, streets, church=None, extra=(), radius=None):
    info = next(s for s in dp.SETTLEMENTS if s["name"] == name)
    c = info["center"]
    for args in extra:
        special(*args[:4], zone=args[4], place=name, push=args[5], relief=4)
    for st in streets:
        for sd in (1, -1):
            along(st, sd, mix, zone, 8, 8, (4, 11), None, 26, 0.45, None if zone != "old" else (2, 6), place=name, near=(c[0], c[1], radius or info["radius"]))


def villages():
    village("Orin's Mill", "old", dict(cottage_a=3, cottage_b=3, cottage_c=2, villa_b=0.5), ["Wheel Street", "Beck Side", "Mill Road", "Forest Road"],
            extra=[("chapel", -1500, -262, (-1470, -240), "old", (0, -0.8)), ("mill_a", -1330, -318, 0.3, "old", (0.8, 0.2)), ("pub_a", -1420, -205, (-1430, -225), "old", (0.6, 0.6)),
                   ("workshop", -1590, -150, (-1580, -190), "works", (0, 0.8))])
    village("Dunmoor", "moor", dict(cottage_a=3, cottage_b=3, villa_b=1, estate_b=1), ["Moor Street", "Peat Lane", "Tarn Street", "Dunmoor Road"],
            extra=[("chapel", 2570, -1560, (2590, -1560), "moor", (-0.8, 0)), ("pub_a", 2628, -1470, (2600, -1476), "moor", (0.8, 0)), ("shop_d", 2618, -1420, (2600, -1425), "moor", (0.6, 0)),
                   ("fire_tower", 2790, -1650, 0.0, "moor", (0.8, -0.8))])
    village("Low Tarrow", "board", dict(clapboard_a=3, clapboard_b=3, cottage_b=1, estate_a=1, bungalow_a=1), ["Church Path", "Cress Lane", "Tarrow Road", "Brook Lane"],
            extra=[("chapel", 2286, 2380, (2286, 2300), "board", (0, 0.8)), ("pub_a", 2330, 2270, (2320, 2300), "board", (0.6, -0.6)), ("shop_f", 2370, 2270, (2360, 2300), "board", (0.8, -0.4)),
                   ("school", 2180, 2350, np.pi / 2, "suburb", (-0.8, 0))])
    village("Kessler Works", "brick", dict(terrace_a=1), [], radius=0)
    for st in ("Kessler Row", "Ingot Street", "Anvil Street"):
        for sd in (1, -1):
            along(st, sd, dict(terrace_a=1), "brick", 12, 12, (2, 4), (4, 7), 16, 0, place="Kessler Works")


def roadside():
    """Lone houses and cottages out in the country."""
    mix = dict(cottage_a=2, cottage_b=2, villa_b=1, bungalow_a=1, clapboard_a=1)
    for name in ("Pell Road", "Mill Road", "Kessler Road", "Dunmoor Road", "Tarrow Road", "South Road", "East Road", "Orchard Lane", "Brook Lane", "Dam Road", "Chapel Rise Lane", "Hanger Lane", "Forest Road"):
        if name not in S.roads:
            continue
        for sd in (1, -1):
            along(name, sd, mix, "old" if S.rng.random() < 0.6 else "suburb", 60, 60, (260, 620), None, 30, 0.6, (6, 14), place="")


def works():
    """Kessler Works and the quarry, laid out by hand."""
    K = "Kessler Works"
    for name, x, z, yaw in [
        ("hall_a", 2688, 158, 0.0), ("furnace_house", 2742, 122, 0.0), ("furnace_house", 2742, 172, 0.0), ("hall_b", 2796, 150, 0.0), ("chimney_a", 2768, 104, 0.0), ("chimney_a", 2768, 196, 0.0),
        ("boiler_house", 2850, 128, np.pi / 2), ("chimney_b", 2872, 112, 0.0), ("chimney_b", 2872, 144, 0.0), ("tank_b", 2836, 176, 0.0), ("tank_b", 2850, 176, 0.0), ("tank_b", 2864, 176, 0.0),
        ("warehouse_b", 2690, 322, 0.0), ("warehouse_b", 2726, 322, 0.0), ("warehouse_a", 2760, 330, 0.0), ("gantry_crane", 2816, 318, 0.0), ("gantry_crane", 2816, 352, 0.0), ("warehouse_a", 2870, 326, 0.0),
        ("works_office", 2540, 216, np.pi), ("gatehouse", 2470, 238, np.pi), ("warehouse_a", 2580, 300, 0.0), ("water_tower", 2536, 300, 0.0), ("workshop", 2500, 286, 0.0),
        ("gasholder", 3010, 196, 0.0), ("tank_a", 3052, 176, 0.0), ("tank_a", 3052, 210, 0.0), ("tank_a", 2990, 320, 0.0), ("tank_a", 3014, 320, 0.0), ("hopper", 3000, 366, 0.0), ("conveyor", 2984, 352, 0.0),
        ("mill_a", 2580, 160, 0.0), ("boiler_house", 2610, 120, 0.0), ("signal_box", 2560, 424, 0.0), ("conveyor", 2716, 206, np.pi / 2), ("hopper", 2660, 214, 0.0), ("crusher", 2950, 130, 0.0),
        ("substation", 2500, 150, np.pi / 2), ("nissen", 2950, 286, np.pi / 2), ("nissen", 2950, 300, np.pi / 2),
    ]:
        b = cat.B[name]
        done = False
        for k in range(36):
            r = 1.5 * np.sqrt(k) * 1.7
            px, pz = x + r * np.cos(k * 2.4), z + r * np.sin(k * 2.4)
            if S.put(name, px, pz, yaw, "works", place=K, margin=1.0, relief=9.0, road=0.8):
                done = True
                break
        if not done:
            log("works: no room for", name, x, z)
    r = S.rng
    for x, z, yaw, n in ((2688, 214, 0, 4), (2790, 262, np.pi / 2, 6), (2920, 246, np.pi / 2, 5)):
        for i in range(n):
            px, pz = S.local(x, z, yaw, 0, i * 24.0)
            S.put("pipe_rack", px, pz, yaw, "works", place=K, margin=0.0, relief=6.0, road=0.3)
    stock = ["container", "pallet_stack", "steel_coils", "pipe_stack", "barrels", "scrap_heap", "crates", "container", "beam_stack", "cable_drums", "coal_heap"]
    first = len(S.props)
    for _ in range(420):
        x, z = r.uniform(2450, 3110), r.uniform(60, 420)
        k = str(r.choice(stock))
        yaw = r.choice([0, np.pi / 2]) + r.normal(0, 0.03)
        size = 3.4 if k in ("container", "scrap_heap", "coal_heap", "pipe_stack", "beam_stack") else 1.6
        if S.free(x, z, yaw, size, size, road=1.0, relief=2.0):
            S.claim(x, z, yaw, size, size, PLOT)
            S.prop(k, x, z, yaw)
    # s5_yards.py puts order into this.
    S.strewn = (first, len(S.props))
    for x, z, yaw, k in ((2462, 262, 0.1, "truck"), (2590, 262, np.pi / 2, "truck"), (2900, 224, np.pi / 2, "truck"), (2660, 262, np.pi / 2, "van"), (2760, 290, 0, "truck"), (3000, 280, 0.4, "tractor")):
        S.prop(k, x, z, yaw)
    # Yard fence with a gate on the works road.
    S.fence("chain", [(2452, 232), (2452, 74), (2640, 40), (2900, 40), (3096, 120), (3096, 236)])
    S.fence("chain", [(2452, 268), (2452, 418), (2560, 416), (3096, 420), (3096, 288)])

    Q = "Ganton Quarry"
    for name, x, z, yaw in (("crusher", -2262, -1716, -0.6), ("hopper", -2246, -1742, 0.0), ("conveyor", -2262, -1746, 0.35), ("workshop", -2292, -1662, 2.6), ("gatehouse", -2268, -1640, 0.5)):
        for k in range(40):
            if S.put(name, x + k * 0.8 * np.cos(k), z + k * 0.8 * np.sin(k), yaw, "works", place=Q, margin=0.4, relief=5.0, road=-9, soft=-9):
                break
    for x, z, yaw, k in ((-2300, -1690, 0.7, "truck"), (-2352, -1700, 2.2, "truck"), (-2284, -1676, 0.2, "pickup"), (-2250, -1700, 0.3, "container"), (-2380, -1716, 1.1, "gravel_heap"), (-2394, -1734, 0.1, "gravel_heap"),
                         (-2372, -1690, 0.1, "gravel_heap"), (-2230, -1760, 0.1, "gravel_heap")):
        S.prop(k, x, z, yaw)


def dam():
    import design as d
    c, a = np.array(d.DAM["center"], float), np.array(d.DAM["axis"], float)
    down = np.array([-a[1], a[0]])
    if down[1] < 0:
        down = -down
    p = c + down * 78 + a * 34
    yaw = float(np.arctan2(-down[0], -down[1]))
    for turn, k in ((turn, k) for k in range(12) for turn in (0.0, -0.45, -0.9)):
        q = p + down * k * 1.2
        if S.put("powerhouse", q[0], q[1], yaw + np.pi + turn, "works", place="Isley Dam", relief=9, wet=0.5, road=0.3):
            break
    else:
        log("no room for the powerhouse")
    for x, z, yaw, name in ((300, -1968, 2.6, "works_office"), (318, -2010, 2.6, "garage_a"), (268, -1950, 2.6, "cottage_b"), (236, -1934, 2.6, "cottage_a")):
        for k in range(50):
            if S.put(name, x - k * 0.9, z + k * 0.7, yaw, "old", place="Isley Dam", relief=4):
                break


def substations():
    for x, z, yaw, place in ((1500, -950, 0.2, ""), (770, 930, 0.0, "")):
        for k in range(120):
            r = 1.6 * np.sqrt(k) * 1.7
            px, pz = x + r * np.cos(k * 2.4), z + r * np.sin(k * 2.4)
            if S.put("substation", px, pz, yaw, "works", place=place, relief=3.5, margin=2, road=6):
                c = [S.local(px, pz, yaw, u, v) for u, v in ((-15.5, -11.5), (15.5, -11.5), (15.5, 11.5), (-15.5, 11.5), (-15.5, -11.5))]
                S.fence("chain", c)
                S.patch("gravel", px, pz, yaw, 15.2, 11.2)
                break


def infill():
    """Trees and thickets in the open middle of blocks and along town edges."""
    r = S.rng
    for info in dp.SETTLEMENTS:
        if info["kind"] not in ("TOWN", "VILLAGE"):
            continue
        cx, cz = info["center"]
        n = 0
        for _ in range(int(info["radius"] ** 2 * 0.012)):
            a, q = r.uniform(0, 6.283), info["radius"] * np.sqrt(r.random())
            x, z = cx + q * np.cos(a), cz + q * np.sin(a)
            rr, cc = S._cells([x], [z])
            w = S.occ[rr[0] - 3:rr[0] + 4, cc[0] - 3:cc[0] + 4]
            if w.shape != (7, 7) or (w != FREE).any() or sample(S.paved, [x], [z])[0] < 4 or sample(S.wet, [x], [z])[0] < 3 or S.land[int((z + HALF) / 2), int((x + HALF) / 2)] not in (GARDEN, 0, ROUGH):
                continue
            k = str(r.choice(["oak", "beech", "maple", "birch", "ash", "hawthorn", "shrub_wild", "conifer_small", "apple"], p=[0.12, 0.13, 0.13, 0.13, 0.11, 0.12, 0.14, 0.06, 0.06]))
            if S.tree(x, z, k, r.uniform(0.6, 1.0), 4.0):
                S.occ[rr[0] - 1:rr[0] + 2, cc[0] - 1:cc[0] + 2] = PLOT
                n += 1
        log("infill", info["name"], n)


# --- Farms ---------------------------------------------------------------------------------------------------------

LAYOUTS = [
    # name, u, v, extra turn. The yard is 44 x 34 with its mouth toward the road (-v).
    [("farmhouse_a", -31, -10, 0.0), ("barn_a", 14, 18, 0.0), ("cowshed", -10, 24, np.pi / 2), ("silo_a", 30, 6, 0), ("silo_a", 30, 12.5, 0), ("stable", 24, -10, -np.pi / 2), ("shed_b", -26, 8, 0.0)],
    [("farmhouse_b", 30, -9, 0.0), ("dutch_barn", -20, 18, 0.0), ("barn_b", 4, 24, np.pi / 2), ("silo_b", -34, 8, 0), ("cowshed", -31, -8, np.pi), ("outhouse", 22, 10, 0.0)],
    [("farmhouse_a", 0, 26, 0.0), ("barn_b", -25, 2, 0.0), ("barn_a", 26, 4, 0.0), ("stable", -14, -16, np.pi / 2 * 0), ("silo_a", 38, -8, 0), ("greenhouse_b", -38, 0, 0.0)],
    [("farmhouse_b", -28, 2, 0.0), ("nissen", 24, 14, 0.0), ("dutch_barn", 4, 26, 0.0), ("shed_a", -14, 16, 0.0), ("silo_b", 34, 0, 0), ("silo_b", 34, 5.4, 0)],
]


def farm_score(x, z):
    px, pz = S.rect(x, z, 0.0, 34, 34, 8.0)
    q = sample(S.h, px, pz)
    r, c = np.clip(((pz + HALF) / CELL).astype(int), 0, N - 1), np.clip(((px + HALF) / CELL).astype(int), 0, N - 1)
    ok = np.isin(S.land[r, c], (0, 1, 2, 3, 4, 5, 6))
    return ok.mean(), q.max() - q.min()


def farms():
    r = S.rng
    spots = []
    names = ["Hollis", "Carrow", "Netherby", "Tansy", "Blackbarn", "Ellery", "Marlpit", "Sedge", "Thornham", "Longacre", "Upper Pell", "Wether", "Cold Ash", "Bracken", "Kiln", "Larkfield", "Mossop", "Hazel", "Drover's",
             "Greaves", "Withy", "Crane", "Tolland", "Stonecroft", "Beck", "Quillan", "Redmire", "Fallow", "Hartle", "Sallow", "Merrow", "Yarrick", "Pinder", "Oxley", "Tern", "Garland", "Brindle"]
    candidates = [(-1e9, -690.0, 1190.0, None)]
    for road in S.net["roads"]:
        if road["kind"] not in ("main", "country", "lane", "track"):
            continue
        for s in np.arange(40, road["_s"][-1] - 40, 45):
            for sd in (1, -1):
                q, t, n = frame(road, s, sd)
                dist = r.uniform(62, 175)
                p = q + n * (road["half"] + dist)
                candidates.append((r.random(), p[0], p[1], (road, s, sd)))
    candidates.sort(key=lambda c: c[0])
    town = [(s["center"][0], s["center"][1], s["radius"]) for s in dp.SETTLEMENTS]
    for _, x, z, where in candidates:
        if len(spots) >= 33:
            break
        if abs(x) > 3800 or abs(z) > 3800 or any(np.hypot(x - a, z - b) < 400 for a, b, *_ in spots):
            continue
        if any(np.hypot(x - a, z - b) < c + 110 for a, b, c in town) or any(np.hypot(x - e[1], z - e[2]) < e[3] + 70 for e in dp.EMERGENCE):
            continue
        if where is None:
            # Hollis Farm: search near its field.
            best = None
            for k in range(200):
                a, b = x + 9 * np.sqrt(k) * np.cos(k * 2.4), z + 9 * np.sqrt(k) * np.sin(k * 2.4)
                if S.free(a, b, 0, 36, 34, relief=4.2, wet=12) and farm_score(a, b)[0] > 0.98:
                    best = (a, b)
                    break
            if best is None:
                continue
            x, z = best
            q = min((rd["p"][i] for rd in S.net["roads"] if rd["kind"] in ("main", "country", "lane") for i in [int(np.argmin(np.hypot(rd["p"][:, 0] - x, rd["p"][:, 1] - z)))]), key=lambda w: np.hypot(w[0] - x, w[1] - z))
        else:
            road, s, sd = where
            q, _, _ = frame(road, s, sd)
        yaw = float(np.arctan2(x - q[0], z - q[1]))
        good, relief = farm_score(x, z)
        if good < 0.97 or relief > 5.0 or not S.free(x, z, yaw, 40, 34, relief=5.0, wet=12, road=8, soft=8):
            continue
        farm(names[len(spots)] + " Farm", x, z, yaw, q, len(spots))
        spots.append((x, z, yaw, names[len(spots)] + " Farm"))
    log("farms:", len(spots))
    return spots


def farm(name, x, z, yaw, road_point, index):
    r = S.rng
    layout = LAYOUTS[index % len(LAYOUTS)]
    flip = -1 if r.random() < 0.5 else 1
    L = lambda u, v: S.local(x, z, yaw, u * flip, v)
    S.pads.append((float(x), float(z), yaw, 27.0, 20.0, None, 16.0))
    houses = S.style("farm")
    barns = dict(S.style("farm"), wall=str(r.choice(["board_dark", "stone", "brick_red", "board_dark"])))
    for kind, u, v, turn in layout:
        px, pz = L(u, v)
        style = houses if kind.startswith("farmhouse") else barns
        rec = S.put(kind, px, pz, yaw + turn * flip, style=dict(style), place=name, relief=6.0, margin=0.2)
        if rec and kind.startswith("farmhouse"):
            rec["_plot"] = (6.0, 9.0, 16.0, "farm", 0.0)
    S.patch(str(r.choice(["concrete", "yard_dirt", "gravel"])), x, z, yaw, 17.5, 13.0)
    # Lane to the road: the straight line, bowed a little.
    a, b = np.array(L(0, -13.0)), np.array(road_point, float)
    v = b - a
    bow = np.array([-v[1], v[0]]) * r.uniform(-0.10, 0.10)
    t = np.linspace(0, 1, 9)[:, None]
    lane = catmull((a + v * t + bow * np.sin(np.pi * t))[::2], 2.0)
    S.drives.append(dict(name=name + " Lane", kind="drive", p=lane, half=1.7))
    k = resample(lane, 2.0)
    rr, cc = S._cells(k[:, 0], k[:, 1])
    for dr in range(-2, 3):
        for dc in range(-2, 3):
            q = S.occ[np.clip(rr + dr, 0, M - 1), np.clip(cc + dc, 0, M - 1)]
            S.occ[np.clip(rr + dr, 0, M - 1), np.clip(cc + dc, 0, M - 1)] = np.where(q == FREE, KEEP, q)
    items = ["tractor", "trailer", "bale_round", "bale_round", "bale_round", "water_trough", "crates", "barrels", "pallet_stack", "muck_heap", "log_pile", "plough_tool", "pickup", "bale_square", "hay_feeder"]
    for k in items:
        for _ in range(12):
            u, w = r.uniform(-19, 19), r.uniform(-11, 15)
            if abs(u) < 4 and w < 4:
                continue
            px, pz = L(u, w)
            if S.free(px, pz, yaw, 1.9, 1.9, relief=5, soft=0.2):
                S.claim(px, pz, yaw, 1.9, 1.9, PLOT)
                S.prop(k, px, pz, yaw + r.choice([0, np.pi / 2, np.pi, -np.pi / 2]) + r.normal(0, 0.15))
                break
    if index % 3 == 1:
        S.put("windpump", *L(-44, 20), yaw, "farm", place=name, relief=6)
    hedge = str(r.choice(["hedge", "wall_stone", "post_rail"]))
    S.fence(hedge, [L(-3.2, -24), L(-46, -24), L(-46, 36), L(44, 36), L(44, -24), L(3.2, -24)])
    S.prop("gate_field", *L(0, -24), yaw)
    for _ in range(9):
        u, w = r.uniform(-52, 50), r.uniform(-30, 42)
        if abs(u) > 38 or w > 32:
            S.tree(*L(u, w), str(r.choice(["oak", "beech", "maple", "poplar", "birch", "ash"])), r.uniform(0.7, 1.05), 2.0)
    S.claim(x, z, yaw, 44, 32, PLOT, only_free=True)


# --- Ruins and landmarks --------------------------------------------------------------------------------------------

def ruins():
    r = S.rng
    E = "Sorrel End"
    cx, cz = -2440, 2590
    for k, (name, u, v) in enumerate((("ruin_house", -30, -14), ("ruin_cottage", 12, -24), ("boarded_house", 34, 6), ("ruin_barn", -34, 26), ("ruin_cottage", 6, 34), ("ruin_house", 48, -26), ("well", 2, 4), ("ruin_cottage", -62, 6), ("nissen", 62, 34))):
        for i in range(60):
            q = 1.4 * np.sqrt(i) * 1.7
            px, pz = cx + u + q * np.cos(i * 2.4), cz + v + q * np.sin(i * 2.4)
            if S.put(name, px, pz, float(np.arctan2(u, v)) + r.normal(0, 0.25), "old", place=E, relief=3.0):
                break
    for _ in range(26):
        a, q = r.uniform(0, 6.28), r.uniform(14, 86)
        S.tree(cx + q * np.cos(a), cz + q * np.sin(a), str(r.choice(["hawthorn", "shrub_wild", "ash", "dead", "shrub_wild", "bramble"])), r.uniform(0.7, 1.2))
    S.prop("car_wreck", cx + 22, cz + 18, 0.7)
    # Skarrow Keep on its knoll.
    kx, kz = -650, 1326
    for i in range(200):
        q = 6 * np.sqrt(i)
        px, pz = kx + q * np.cos(i * 2.4), kz + q * np.sin(i * 2.4)
        if S.put("castle_keep", px, pz, 0.5, "old", place="Skarrow Keep", relief=5):
            for k, a in enumerate((0.3, 1.25, 2.2, 3.5, 4.6)):
                S.put("castle_wall", px + 27 * np.cos(a), pz + 27 * np.sin(a), float(np.pi / 2 - a), "old", place="Skarrow Keep", relief=7)
            break
    # The Listeners: a ring of standing stones on the plain.
    for k in range(13):
        a = k / 13 * 2 * np.pi
        if k in (4, 9):
            continue
        S.put("standing_stone", -1640 + 27 * np.cos(a), 2820 + 27 * np.sin(a), float(np.arctan2(np.cos(a), np.sin(a))) + r.normal(0, 0.1), "moor", place="The Listeners", check=False)
    for name, x, z, zone in (("radio_mast", -3440, 52, "works"), ("fire_tower", -2700, -760, "board"), ("ruin_chapel", 3420, 2620, "old"), ("ruin_barn", 1540, 3260, "farm"), ("ruin_house", -3180, 1100, "old"),
                             ("ruin_cottage", -960, -1900, "moor"), ("ruin_barn", -3300, 2900, "farm"), ("windpump", -2050, 3300, "farm"), ("windpump", -3000, 2350, "farm"), ("ruin_cottage", 3080, -2560, "moor"),
                             ("boathouse", 102, -2260, "board"), ("fire_tower", 3420, 1560, "board"), ("ruin_house", 2020, 3420, "old"), ("cottage_b", -1180, -2960, "moor"), ("nissen", 3560, -420, "works")):
        for i in range(300):
            q = 5 * np.sqrt(i)
            px, pz = x + q * np.cos(i * 2.4), z + q * np.sin(i * 2.4)
            if S.put(name, px, pz, r.uniform(0, 6.28), zone, place="", relief=3.6, wet=6 if name != "boathouse" else 1.0):
                break
        else:
            log("no room for", name)


# --- Street life ---------------------------------------------------------------------------------------------------------

FURNISHED = ("street", "high_street", "main", "country", "yard", "lane")


def furniture():
    """Lamps, bins, poles, parked cars, bus stops, signs along the streets."""
    r = S.rng
    stops = 0
    for road in S.net["roads"]:
        kind = road["kind"]
        if kind not in FURNISHED:
            continue
        l = road["_s"][-1]
        foot = FOOT.get(kind, 0.0)
        inside = lambda q: any(np.hypot(q[0] - t["center"][0], q[1] - t["center"][1]) < t["radius"] for t in dp.SETTLEMENTS if t["kind"] in ("TOWN", "VILLAGE", "INDUSTRIAL"))
        # Lamps.
        step = {"high_street": 24.0, "street": 31.0, "yard": 36.0, "main": 34.0, "country": 46.0, "lane": 52.0}[kind]
        side = 1
        for s in np.arange(step * 0.4, l - 3, step):
            q, t, n = frame(road, s, side)
            if kind in ("main", "country", "lane") and not inside(q):
                continue
            off = road["half"] + (0.42 if foot else 0.9)
            p = q + n * off
            if sample(S.paved, [p[0]], [p[1]])[0] > -foot - 0.02 and S.occ[S._cells([p[0]], [p[1]])][0] != BUILT and sample(S.wet, [p[0]], [p[1]])[0] > 2:
                S.prop("lamp_old" if kind == "high_street" or road["name"] in ("Market Ring", "Crossing Street") else "lamp_street", p[0], p[1], float(np.arctan2(n[0], n[1])), ground="walk" if foot else "terrain")
            side = -side
        if kind in ("street", "high_street"):
            # Parked cars, one side only, clear of the junctions.
            side = 1 if r.random() < 0.5 else -1
            if road["name"] in ("Market Ring",):
                side = side_of(road, lambda q: q - np.array([0, 600.0]))
            s = 16.0
            while s < l - 16:
                if r.random() < (0.34 if kind == "street" else 0.42) and min(np.hypot(*(frame(road, s, side)[0] - np.array(n))) for n in S.net["nodes"]) > 15:
                    q, t, n = frame(road, s, side)
                    p = q + n * (road["half"] - 1.05)
                    yaw = float(np.arctan2(-t[0], -t[1])) + (np.pi if side < 0 else 0)
                    if sample(S.wet, [p[0]], [p[1]])[0] > 6:
                        S.prop(str(r.choice(["car", "car", "car", "car", "van", "pickup"])), p[0], p[1], yaw + r.normal(0, 0.015))
                    s += 6.2
                else:
                    s += 5.0
            for s in np.arange(22, l - 12, 46.0):
                q, t, n = frame(road, s + r.uniform(-8, 8), int(r.choice([-1, 1])))
                p = q + n * (road["half"] + foot - 0.35)
                S.prop(str(r.choice(["litter_bin", "bin_wheeled", "junction_box", "bench", "post_box", "bollard"], p=[0.26, 0.22, 0.16, 0.12, 0.10, 0.14])), p[0], p[1], float(np.arctan2(n[0], n[1])), ground="walk")
        if kind in ("high_street", "main") and stops < 16:
            for s in np.arange(60, l - 40, 420.0 if kind == "main" else 170.0):
                sd = int(r.choice([-1, 1]))
                q, t, n = frame(road, s, sd)
                if kind == "main" and r.random() < 0.35:
                    continue
                for k in range(20):
                    p = q + n * (road["half"] + foot + 1.3 + k * 0.1)
                    if S.put("bus_shelter", p[0], p[1], float(np.arctan2(n[0], n[1])), "works", place="", margin=0.1, relief=1.4, road=0.02):
                        b = q + n * (road["half"] + 0.5) + t * 3.4
                        S.prop("sign_bus", b[0], b[1], float(np.arctan2(n[0], n[1])), ground="walk" if foot else "terrain")
                        stops += 1
                        # Some with a bus waiting.
                        if stops % 4 == 1:
                            a = q + n * (road["half"] - 1.35) - t * 5.0
                            S.props = [o for o in S.props if o[0] not in ("car", "van", "pickup") or np.hypot(o[1] - a[0], o[2] - a[1]) > 9.5]
                            S.prop("bus", a[0], a[1], float(np.arctan2(-t[0], -t[1])) + (np.pi if sd < 0 else 0))
                        break
        # Telegraph poles on one side of country roads.
        if kind in ("lane", "country", "main"):
            sd = 1 if r.random() < 0.5 else -1
            run = []
            for s in np.arange(12, l - 6, 44.0):
                q, t, n = frame(road, s, sd)
                p = q + n * (road["half"] + 2.6)
                ok = sample(S.paved, [p[0]], [p[1]])[0] > 1.2 and S.occ[S._cells([p[0]], [p[1]])][0] not in (BUILT,) and sample(S.wet, [p[0]], [p[1]])[0] > 3
                if ok:
                    run.append(p)
                if (not ok or s + 44 > l - 6) and len(run) > 1:
                    S.lines.append(("pole", np.array(run)))
                    run = []
                elif not ok:
                    run = []
    log("bus stops:", stops)
    signs()


def signs():
    """Street names at the corners, finger posts at junctions outside."""
    skip = ("rail", "siding", "path", "highway", "slip")
    nodes = S.net["nodes"]
    graph = {i: [] for i in range(len(nodes))}
    for road in S.net["roads"]:
        if road["kind"] in ("rail", "siding", "path"):
            continue
        ks = sorted(road["nodes"])
        for i, j in zip(ks[:-1], ks[1:]):
            u, v = road["nodes"][i], road["nodes"][j]
            graph[u].append((v, (j - i) * 2.0))
            graph[v].append((u, (j - i) * 2.0))
    for u, v in S.net["links"]:
        d = float(np.hypot(nodes[u][0] - nodes[v][0], nodes[u][1] - nodes[v][1]))
        graph[u].append((v, d))
        graph[v].append((u, d))
    # Distance from every node to every place, by road.
    ways = []
    for _, x, z in dp.FINGER_SIGNS:
        start = min((i for i in graph if graph[i]), key=lambda i: np.hypot(nodes[i][0] - x, nodes[i][1] - z))
        dist, heap = {start: 0.0}, [(0.0, start)]
        while heap:
            d, i = heapq.heappop(heap)
            if d > dist[i]:
                continue
            for j, l in graph[i]:
                if d + l < dist.get(j, 1e9):
                    dist[j] = d + l
                    heapq.heappush(heap, (d + l, j))
        ways.append(dist)
    free = lambda q, foot: sample(S.paved, [q[0]], [q[1]])[0] > -foot - 0.05 and S.occ[S._cells([q[0]], [q[1]])][0] != BUILT
    plates = posts = 0
    for i in range(len(nodes)):
        near = [(road, k) for road in S.net["roads"] for k, v in road["nodes"].items() if v == i and road["kind"] not in skip]
        if len(near) < 2:
            continue
        for road, k in near:
            if road["kind"] not in ("street", "high_street"):
                continue
            end = road["_s"][-1]
            s = float(np.clip(k * 2.0 + (11 if k * 2.0 < end / 2 else -11), 2, end - 2))
            for sd in (1, -1):
                q, t, n = frame(road, s, sd)
                foot = FOOT[road["kind"]]
                at = q + n * (road["half"] + foot - 0.22)
                if free(at, foot):
                    S.prop("sign_street", at[0], at[1], float(np.arctan2(n[0], n[1])), variant=dp.STREET_SIGNS.index(road["name"]), ground="walk")
                    plates += 1
                    break
        if len(near) + sum(0 < k < len(r["p"]) - 1 for r, k in near) < 3 or not {r["kind"] for r, _ in near} & {"main", "country", "lane"}:
            continue
        # Every road leaving the junction, and the nearest places down that way.
        arms = []
        for road, k in near:
            ks = sorted(road["nodes"])
            for step in (-1, 1):
                j = ks.index(k) + step
                if not 0 <= j < len(ks):
                    continue
                other, l = road["nodes"][ks[j]], abs(ks[j] - k) * 2.0
                u, v = road["p"][k], road["p"][int(np.clip(k + step * 12, 0, len(road["p"]) - 1))]
                for place, dist in enumerate(ways):
                    if i in dist and other in dist and dist[i] > 420 and abs(dist[other] + l - dist[i]) < 1.0:
                        arms.append((dist[i], place, (v - u) / max(np.hypot(*(v - u)), 0.1), (id(road), step)))
        arms.sort(key=lambda a: a[0])
        first = [n_ for n_, a in enumerate(arms) if a[3] not in [b[3] for b in arms[:n_]]]
        arms = [arms[n_] for n_ in (first + [n_ for n_ in range(len(arms)) if n_ not in first])[:3]]
        done = False
        for road, k in near:
            for back in (9, -9, 15, -15):
                s = float(np.clip(k * 2.0 + back, 1, road["_s"][-1] - 1))
                for sd in (1, -1):
                    q, t, n = frame(road, s, sd)
                    foot = FOOT.get(road["kind"], 0.0)
                    at = q + n * (road["half"] + (0.45 if foot else 1.2))
                    if done or not arms or not free(at, foot):
                        continue
                    ground = "walk" if foot else "terrain"
                    S.prop("sign_road", at[0], at[1], 0.0, variant=0, ground=ground)
                    for level, (_, place, d, _) in enumerate(sorted(arms, key=lambda a: a[0])):
                        S.prop("sign_arm", at[0], at[1], float(np.arctan2(-d[1], d[0])), variant=place * 3 + level, ground=ground)
                    posts += 1
                    done = True
    log("name plates:", plates, "finger posts:", posts)


def power():
    """Pylon routes: dam, substations, works, town, south edge."""
    sub = [b for b in S.buildings if b["type"] == "substation"]
    near = lambda x, z: min(sub, key=lambda b: np.hypot(b["x"] - x, b["z"] - z))
    a, w, f = near(1500, -950), near(2500, 150), near(770, 930)
    ph = next((b for b in S.buildings if b["type"] == "powerhouse"), dict(x=520, z=-1950))
    routes = [[(ph["x"] + 40, ph["z"] - 10), (1080, -1560), (a["x"] - 10, a["z"] - 26)], [(a["x"] + 26, a["z"] + 4), (2030, -600), (2330, -190), (w["x"] - 30, w["z"] - 22)],
              [(a["x"] - 6, a["z"] + 28), (1330, -170), (960, 300), (840, 640), (f["x"] + 4, f["z"] - 24)], [(f["x"] + 6, f["z"] + 28), (840, 1500), (1240, 2200), (1090, 3100), (1200, 4090)]]
    r = S.rng
    for pts in routes:
        towers = []
        for p, q in zip(pts[:-1], pts[1:]):
            p, q = np.array(p, float), np.array(q, float)
            n = max(int(round(np.hypot(*(q - p)) / 235.0)), 1)
            for k in range(n):
                towers.append(p + (q - p) * k / n)
        towers.append(np.array(pts[-1], float))
        good = []
        for i, t in enumerate(towers):
            d = towers[min(i + 1, len(towers) - 1)] - towers[max(i - 1, 0)]
            d /= max(np.hypot(*d), 1e-6)
            for k in range(40):
                sh = (k + 1) // 2 * 4.0 * (1 if k % 2 else -1)
                p = t + d * sh
                if S.free(p[0], p[1], 0, 3.2, 3.2, relief=4.5, road=4, soft=3, wet=6, ignore=(PLOT,) if i in (0, len(towers) - 1) else ()):
                    S.claim(p[0], p[1], 0, 3.4, 3.4, BUILT)
                    good.append(p)
                    break
        if len(good) > 1:
            S.lines.append(("pylon", np.array(good)))


def railway():
    """Platform, buffer stops, signals and wagons."""
    rail = next(r for r in S.net["roads"] if r["kind"] == "rail")
    i = int(np.argmin(np.hypot(rail["p"][:, 0] - 262, rail["p"][:, 1] - 1110)))
    s = rail["_s"][i]
    for k in range(-2, 3):
        q, t, n = frame(rail, s + k * 12.0, side_of(rail, (0, -1), s))
        S.prop("platform", *(q + n * 3.5), float(np.arctan2(n[0], n[1])))
    r = S.rng
    for road in S.net["roads"]:
        if road["kind"] != "siding":
            continue
        p, l = road["p"], road["_s"][-1]
        s = 60.0
        while s < l - 60:
            if r.random() < 0.55:
                n = int(r.integers(2, 7))
                kind = str(r.choice(["wagon_open", "wagon_tank", "wagon_flat", "wagon_open"]))
                for _ in range(n):
                    if s > l - 50:
                        break
                    q, t, _ = frame(road, s, 1)
                    S.prop(kind, q[0], q[1], float(np.arctan2(-t[0], -t[1])), ground="rail")
                    s += 11.6
            s += r.uniform(14, 50)


# --- Ground ------------------------------------------------------------------------------------------------------------------

def level_pads():
    """Flatten the ground under buildings and yards; roads and water stay put."""
    h = S.h.copy()
    shore = smoothstep(2.0, 5.0, S.rail) * smoothstep(0.5, 3.0, S.wet)
    lock = smoothstep(0.2, 2.6, np.minimum(S.paved, S.soft)) * shore
    # Up to the pavement for houses whose street has risen to a bridge.
    close = smoothstep(0.0, 0.35, S.paved) * shore
    todo = [(x, z, yaw, hw, hd, None, blend) for x, z, yaw, hw, hd, _, blend in S.pads]
    for rec in S.buildings:
        b = cat.B[rec["type"]]
        if "afloat" in rec:
            continue
        todo.append((rec["x"], rec["z"], rec["yaw"], b["w"] / 2 + b["pad"], b["d"] / 2 + b["pad"], rec, 3.0 + b["pad"] * 2))
    for x, z, yaw, hw, hd, rec, blend in todo:
        R = np.hypot(hw, hd) + blend + 4
        r0, r1 = int((z - R + HALF) / CELL), int((z + R + HALF) / CELL) + 2
        c0, c1 = int((x - R + HALF) / CELL), int((x + R + HALF) / CELL) + 2
        r0, c0, r1, c1 = max(r0, 0), max(c0, 0), min(r1, N), min(c1, N)
        px = -HALF + np.arange(c0, c1) * CELL - x
        pz = (-HALF + np.arange(r0, r1) * CELL - z)[:, None]
        c, s = np.cos(yaw), np.sin(yaw)
        u, v = px * c - pz * s, px * s + pz * c
        win = h[r0:r1, c0:c1]
        inside = (np.abs(u) <= hw) & (np.abs(v) <= hd)
        fixed = lock
        if rec is None:
            # Yards keep a gentle fall.
            A = np.column_stack([u[inside], v[inside], np.ones(inside.sum())])
            k = np.linalg.lstsq(A, win[inside], rcond=None)[0]
            g = np.hypot(k[0], k[1])
            k[:2] *= min(1.0, 0.025 / max(g, 1e-6))
            target = k[0] * u + k[1] * v + k[2]
        else:
            front = sample(S.h, *[np.array([q]) for q in S.local(x, z, yaw, 0, -hd)])[0]
            level = 0.55 * float(np.mean(win[inside])) + 0.45 * front if inside.any() else front
            # Beside a bridge a house stands on the embankment, level with its street.
            line = S.local(x, z, yaw, np.linspace(-hw, hw, 7), np.full(7, -hd))
            up = sample(S.raised, *line) > 0.4
            if up.any():
                level = max(front, float(sample(S.h, *line)[up].max()))
                fixed = close
            rec["level"] = level if rec["level"] is None else rec["level"]
            target = np.full(win.shape, rec["level"])
        d = np.hypot(np.maximum(np.abs(u) - hw, 0), np.maximum(np.abs(v) - hd, 0))
        w = smoothstep(blend, 0.0, d) * fixed[r0:r1, c0:c1]
        win += (target - win) * w
    # Floors sit a step above the finished ground.
    for rec in S.buildings:
        b = cat.B[rec["type"]]
        px, pz = S.rect(rec["x"], rec["z"], rec["yaw"], b["w"] / 2, b["d"] / 2, 1.0)
        q = sample(h, px, pz)
        fx, fz = S.local(rec["x"], rec["z"], rec["yaw"], 0, -b["d"] / 2 - 0.4)
        near_walk = 0.12 if -3.1 < sample(S.paved, [fx], [fz])[0] < 0 else 0.0
        front = float(sample(h, [fx], [fz])[0]) + near_walk
        if "afloat" in rec:
            rec["y"] = rec["afloat"]
        elif b["group"] == "country":
            rec["y"] = float(np.percentile(q, 40))
        elif b["open"] or b["group"] in ("ruin", "yard", "landmark"):
            rec["y"] = float(np.percentile(q, 80)) + 0.02
        else:
            rec["y"] = max(float(np.percentile(q, 55)), front) + 0.14
    bank_up(h, close)
    return h


def settle():
    """From the land of the first plan to the finished one: signposts go with their junctions,
    drives begin at the road again."""
    old = {r["name"]: r for r in S.net["roads"]}
    S.look_at(plan=False)
    moved = []
    for name, r in S.roads.items():
        for end in (0, -1):
            a, b = old[name]["p"][end], r["p"][end]
            if np.hypot(*(b - a)) > 5.0:
                moved.append((a, b - a))
    for i, q in enumerate(S.props):
        for a, d in moved:
            if q[0].startswith("sign_") and np.hypot(q[1] - a[0], q[2] - a[1]) < 14:
                S.props[i] = (q[0], q[1] + float(d[0]), q[2] + float(d[1]), *q[3:])
                break
    line = np.vstack([r["p"][:, :2] for r in S.net["roads"] if r["kind"] not in ("rail", "siding", "path")])
    was = np.vstack([r["p"][:, :2] for r in old.values() if r["kind"] not in ("rail", "siding", "path")])
    for q in S.drives:
        for end in (0, -1):
            p = q["p"][end]
            d = np.hypot(*(line - p).T)
            if np.hypot(*(was - p).T).min() < 2.0 and d.min() > 2.0:
                log("  %s joined to the road again over %.1f m" % (q["name"], d.min()))
                q["p"] = resample(np.vstack([line[d.argmin()], q["p"]] if end == 0 else [q["p"], line[d.argmin()]]), 2.0)
    # Poles that would stand on a new road stand beside it.
    ways = [r for r in S.net["roads"] if r["kind"] not in ("rail", "siding", "highway")]
    at, half = np.vstack([r["p"][:, :2] for r in ways]), np.concatenate([np.full(len(r["p"]), r["half"]) for r in ways])
    turn = np.linspace(0, 2 * np.pi, 24, endpoint=False)
    rings = np.vstack([[(0.0, 0.0)]] + [np.column_stack([np.cos(turn), np.sin(turn)]) * r for r in np.arange(0.5, 12.0, 0.5)])

    def beside(q):
        """The nearest place that is not on a road."""
        near = np.hypot(*(at - q).T) < 24.0
        if not near.any():
            return q
        room = (np.hypot(*(at[near][None] - (q + rings)[:, None]).transpose(2, 0, 1)) - half[near][None]).min(1)
        return q + rings[np.argmax(room > 0.9)] if room[0] < 0.9 else q
    aside = 0
    for _, run in S.lines:
        for q in run:
            to = beside(q.copy())
            aside += bool((to != q).any())
            q[:] = to
    for i, q in enumerate(S.props):
        if q[0].startswith("sign_"):
            to = beside(np.array([q[1], q[2]], float))
            S.props[i] = (q[0], float(to[0]), float(to[1]), *q[3:])
    log("finished land: %d road ends moved, %d poles set aside" % (len(moved), aside))


def off_the_bridges():
    """What belongs to a street but was set down where it crosses a river would stand in the
    water below. It moves along the street to the nearer end of the bridge."""
    around = [(r, b) for r in S.net["roads"] for b in r["bridges"] if r["kind"] in FURNISHED and b["style"] in ("river", "stream", "dam")]
    for r, b in around:
        s = arclength(r["p"])
        near = 6.0 + r["half"] + FOOT.get(r["kind"], 0.0)
        for i, q in enumerate(S.props):
            at = np.array([q[1], q[2]], float)
            away = np.hypot(*(r["p"][:, :2] - at).T)
            k = int(away.argmin())
            if away[k] > near or abs(s[k] - b["at"]) > b["half"] + 2.0 or r["h"][k] - sample(S.h, [at[0]], [at[1]])[0] < 0.6:
                continue
            room = 9.0 if q[0] == "road_works" else 3.0
            t = np.gradient(r["p"][:, :2], axis=0)
            t /= np.maximum(np.hypot(*t.T), 1e-9)[:, None]
            out = float((at - r["p"][k, :2]) @ np.array([-t[k, 1], t[k, 0]]))
            others = np.array([(o[1], o[2]) for j, o in enumerate(S.props) if j != i])
            places = []
            for way in (-1, 1):
                for step in np.arange(room, room + 24.0, 1.0):
                    to = b["at"] + way * (b["half"] + step)
                    if not 4.0 < to < s[-1] - 4.0:
                        break
                    p, d = (np.array([np.interp(to, s, a[:, c]) for c in (0, 1)]) for a in (r["p"], t))
                    p = p + np.array([-d[1], d[0]]) * out
                    if np.hypot(*(others - p).T).min() > 2.5:
                        turn = np.arctan2(d[0], d[1]) - np.arctan2(t[k, 0], t[k, 1])
                        places.append((abs(to - s[k]), p, q[3] + float(turn)))
                        break
            name = "%s of %s" % (q[0], r["name"])
            if places:
                _, p, yaw = min(places, key=lambda c: c[0])
                S.props[i] = (q[0], float(p[0]), float(p[1]), yaw, *q[4:])
                log("  %s stands at (%.0f, %.0f) now, not below the bridge" % (name, *p))
            else:
                S.props[i] = None
                log("  %s would stand in the water, there is no room for it beside the bridge" % name)
        S.props = [q for q in S.props if q is not None]


def bank_up(h, free):
    """Walls begin half a metre under the floor; earth is banked up where the ground is lower,
    but not against the doors of a neighbour further down."""
    before = h.copy()
    todo = []
    for rec in S.buildings:
        if "afloat" in rec:
            continue
        for cx, cz, hw, hd, _ in cat.B[rec["type"]]["boxes"]:
            x, z = S.local(rec["x"], rec["z"], rec["yaw"], cx, cz)
            R = np.hypot(hw, hd) + 7
            r0, r1 = max(int((z - R + HALF) / CELL), 0), min(int((z + R + HALF) / CELL) + 2, N)
            c0, c1 = max(int((x - R + HALF) / CELL), 0), min(int((x + R + HALF) / CELL) + 2, N)
            px = -HALF + np.arange(c0, c1) * CELL - x
            pz = (-HALF + np.arange(r0, r1) * CELL - z)[:, None]
            c, s = np.cos(rec["yaw"]), np.sin(rec["yaw"])
            d = np.hypot(np.maximum(np.abs(px * c - pz * s) - hw, 0), np.maximum(np.abs(px * s + pz * c) - hd, 0))
            todo.append(((slice(r0, r1), slice(c0, c1)), d, rec["y"]))
    for q, d, y in todo:
        h[q] += np.maximum(y - 0.42 - 0.7 * np.maximum(d - 1.6, 0) - h[q], 0) * free[q]
    for q, d, y in todo:
        h[q] = np.minimum(h[q], np.maximum(before[q], y - 0.12 + 0.7 * np.maximum(d - 2.0, 0)))
    log("earth banked up against walls:", int((h - before > 0.02).sum()), "cells, at most %.2f m" % float((h - before).max()))


def paint():
    """Update the land classes for gardens, yards, plots and lanes."""
    land = S.land.copy()
    for x, z, yaw, hw, hd, zone in S.plots:
        stamp(land, x, z, yaw, hw, hd, GARDEN)
    for x, z, yaw, *_ in [(b["x"], b["z"], b["yaw"]) for b in S.buildings if b["type"] in ("ruin_house", "ruin_cottage", "ruin_barn", "ruin_chapel", "boarded_house")]:
        stamp(land, x, z, yaw, 9, 9, ROUGH)
    for x, z, yaw, hw, hd, _, _ in S.pads:
        stamp(land, x, z, yaw, hw + 14, hd + 10, GARDEN, (0, 1, 2, 3, 4, 5, 6))
    ragged = grid_noise(1 / 60, 3, seed=640) * 26
    works = (X > 2440 + ragged) & (X < 3104 + ragged) & (Z > 44 + ragged) & (Z < 535 + ragged * 0.3)
    land[works] = YARD
    gd = np.hypot(X, Z - 600)
    land[(gd < 62) & (S.paved > 0.0)] = GREEN
    greens.mow(land, GARDEN, MEADOW)
    for x, z, yaw, hw, hd, value, over in S.stamps:
        stamp(land, x, z, yaw, hw, hd, value, over)
    yards.paint(land)
    f = PolylineField(30.0)
    for i, d in enumerate(S.drives):
        f.add(d["p"], i, d["half"])
    S.soft = np.minimum(S.soft, f.dist)
    return land


def stamp(land, x, z, yaw, hw, hd, value, over=None):
    R = np.hypot(hw, hd) + 2
    r0, r1 = max(int((z - R + HALF) / CELL), 0), min(int((z + R + HALF) / CELL) + 2, N)
    c0, c1 = max(int((x - R + HALF) / CELL), 0), min(int((x + R + HALF) / CELL) + 2, N)
    px = -HALF + np.arange(c0, c1) * CELL - x
    pz = (-HALF + np.arange(r0, r1) * CELL - z)[:, None]
    c, s = np.cos(yaw), np.sin(yaw)
    m = (np.abs(px * c - pz * s) <= hw) & (np.abs(px * s + pz * c) <= hd)
    w = land[r0:r1, c0:c1]
    if over is not None:
        m &= np.isin(w, over)
    w[m] = value


def main():
    global S
    S = Site()
    S.lines = []
    # Places with people of their own, and rectangles that no wood may grow into: see s5_country.py.
    S.company, S.clear = [], []
    for r in S.net["roads"]:
        r["_s"] = arclength(r["p"])
    for name, x, z, r in dp.EMERGENCE:
        S.keep_circle(x, z, r + 2)
    for name, x, z, r, _ in dp.EVACUATION:
        S.keep_circle(x, z, 7)
    log("site ready")
    fennick()
    log("Fennick:", len(S.buildings))
    n = len(S.buildings)
    pell()
    log("Pell Crossing:", len(S.buildings) - n)
    n = len(S.buildings)
    works()
    dam()
    villages()
    log("villages and works:", len(S.buildings) - n)
    substations()
    n = len(S.buildings)
    spots = farms()
    ruins()
    roadside()
    finish_plots()
    infill()
    furniture()
    power()
    railway()
    greens.dress(S)
    country.dress(S, spots)
    yards.dress(S)
    settle()
    before = S.h
    S.h = raise_approaches(S.h, S.water, S.net)
    S.raised = S.h - before
    off_the_bridges()
    S.h = level_pads()
    S.land = paint()
    save("s5_height", S.h)
    save("s5_land", S.land)
    save("s5_soft", S.soft)
    save("s5_raised", S.raised.astype(np.float32))
    save("s5_occ", S.occ)
    by = {}
    for b in S.buildings:
        by.setdefault(b["place"] or "-", []).append(b["type"])
    log({k: len(v) for k, v in by.items() if len(v) > 9}, "total", len(S.buildings))
    log("props", len(S.props), "trees", len(S.trees), "fences", len(S.fences), "patches", len(S.patches), "plots", len(S.plots), "lines", len(S.lines), "drives", len(S.drives))
    pickle.dump(dict(buildings=S.buildings, props=S.props, trees=S.trees, fences=S.fences, patches=S.patches, plots=S.plots, lines=S.lines, drives=S.drives, farms=spots, pads=S.pads, paths=S.paths, tracks=S.tracks, company=S.company, clear=S.clear),
                open(cache_path("s5_places.pkl"), "wb"))


if __name__ == "__main__":
    main()
