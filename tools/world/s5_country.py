"""Places that give every part of the valley a face of its own: the autumn fair below Fennick, wind farms,
the deserted airfield, a camp at Lake Isley, a sawmill, windmills, an observatory, the football ground and
the scrapyard at the works, barges, village squares, orchards, hops and the harvest on the fields.
Runs after the greens, with dice of its own, so that nothing else moves when a place is added."""
import numpy as np
from scipy.ndimage import distance_transform_edt

import catalogue as cat
import design_places as dp
from common import *
from places_lib import BUILT, FREE, KEEP, PLOT, frame
from s4_land import BROADLEAF, CONIFER, GARDEN, HAY, MEADOW, MIXED, MOOR, PLAIN, PLOUGH, ROUGH, STUBBLE, YARD

r = np.random.default_rng(90210)
Q = np.pi / 2
WOODS = (BROADLEAF, CONIFER, MIXED)


def put(S, name, x, z, yaw, variant=None, **kw):
    S.prop(name, x, z, yaw, variant=int(r.integers(0, 256)) if variant is None else variant, **kw)


def build(S, name, x, z, yaw, wall="board_grey", roof="tin", place="", **kw):
    style = dict(wall=wall, roof=roof, trim=int(r.integers(0, 8)), door=int(r.integers(0, 12)))
    kw.setdefault("relief", 3.0)
    return S.put(name, x, z, yaw, style=style, place=place, **kw)


def ground(S, x, z, yaw, hw, hd, kind, over=None):
    """Changes the land class of a rectangle once all places are known."""
    S.stamps.append((float(x), float(z), float(yaw), float(hw), float(hd), kind, over))


def level_spot(S, places, hw, hd, woods=None, low=None, step=6.0, reach=30.0, high=0.0, **kw):
    """The most level free spot near the wanted places, with its remaining fall."""
    best = (1e9, None)
    for x0, z0 in places:
        for dx in np.arange(-reach, reach + 0.1, step):
            for dz in np.arange(-reach, reach + 0.1, step):
                x, z = x0 + dx, z0 + dz
                px, pz = S.rect(x, z, 0, hw, hd, 3.0)
                q = sample(S.h, px, pz)
                fall = float(q.max() - q.min()) + 0.01 * np.hypot(dx, dz) - high * float(q.mean())
                if fall >= best[0] or (low is not None and q.min() < low):
                    continue
                if woods is not None and S.land[S_cell(z), S_cell(x)] not in woods:
                    continue
                if S.free(x, z, 0, hw, hd, relief=99.0, **kw):
                    best = (fall, (x, z))
    return best[1]


def S_cell(v):
    return int(np.clip((v + HALF) / CELL, 0, N - 1))


def near_tree(S, x, z, gap):
    t = np.array([q[:2] for q in S.trees])
    return bool((np.hypot(t[:, 0] - x, t[:, 1] - z) < gap).any())


# --- Who is about ---------------------------------------------------------------------------------------

def company(S, name, kind, x, z, radius, people):
    """A place with visitors or workers of its own. s8_tables.py turns it into a small settlement: its ways,
    where one stands and sits, and the doors one may vanish through."""
    c = dict(name=name, kind=kind, center=(float(x), float(z)), radius=float(radius), population=int(people), plaza=(float(x), float(z)), ways=[], spots=[], doors=[])
    S.company.append(c)
    return c


def way(c, *points, closed=False):
    """A footpath, with a point to turn off at least every seven metres."""
    p = [np.asarray(q, float) for q in points]
    p += p[:1] if closed else []
    line = [p[0]]
    for a, b in zip(p[:-1], p[1:]):
        n = max(int(np.ceil(np.hypot(*(b - a)) / 7.0)), 1)
        line += [a + (b - a) * (i + 1) / n for i in range(n)]
    c["ways"].append(np.array(line))


def post(c, kind, q, look=None, yaw=0.0, room=3):
    """Somewhere to stop, with the eyes on the point `look`."""
    if look is not None:
        yaw = np.arctan2(q[0] - look[0], q[1] - look[1])
    c["spots"].append((kind, float(q[0]), float(q[1]), float(yaw), int(room)))


def booth(c, at, yaw, room=3):
    """Somebody behind the counter of a fair_booth, and room for customers before it. `at` is the frame of the booth."""
    post(c, "stall", at(0.35, -0.45), yaw=yaw, room=1)
    post(c, "counter", at(0.0, -2.05), look=at(0.0, 0.0), room=room)


# --- The fair -------------------------------------------------------------------------------------------

def fair(S):
    """On the meadow between the town, the railway halt and the highway, open towards South Road."""
    x, z, yaw = 14.0, 1318.0, Q
    at = lambda u, v: S.local(x, z, yaw, u, v)
    ground(S, x, z, yaw, 50, 68, GARDEN)
    S.clear.append((x, z, yaw, 38, 56))
    c = company(S, "Harvest Fair", "HAMLET", x, z, 100, 130)
    inside = lambda u, v, turn: lambda a, b: S.local(*at(u, v), yaw + turn, a, b)
    for s in (-1, 1):
        build(S, "fair_booth", *at(s * 5.4, -55), yaw)
        booth(c, inside(s * 5.4, -55, 0.0), yaw, room=2)
        for v in np.arange(-46, -10, 6.2):
            build(S, "fair_booth", *at(s * 6.6, v), yaw + s * Q)
            booth(c, inside(s * 6.6, v, s * Q), yaw + s * Q)
        for v in np.arange(-47, -8, 12.2):
            put(S, "light_string", *at(s * 3.9, v + 6.1), yaw + Q, 0)
        for v in (-40, -20):
            put(S, "litter_bin", *at(s * 4.2, v), yaw)
        S.fence("railing", [at(s * 8, -56), at(s * 24, -56)])
    build(S, "carousel", *at(0, 8), yaw)
    build(S, "big_wheel", *at(0, 40), yaw)
    build(S, "helter_skelter", *at(20, 14), yaw)
    build(S, "dodgems", *at(-23, 16), yaw - Q)
    build(S, "big_top", *at(25, -26), yaw + Q)
    for u, v in ((-17, -44), (-17, -36), (-17, -28), (-25, -46), (-25, -38)):
        put(S, "stall", *at(u, v), yaw + r.choice([Q, -Q]))
    for u, v in ((-24, -22), (-29, -26), (-20, -14), (-28, -14), (12, 26), (-11, 27), (15, 0)):
        put(S, "picnic_table", *at(u, v), r.uniform(0, 3.1))
    for u, v in ((-8, -2), (9, -3), (-9.5, 12), (10.5, 18), (-31, -20)):
        put(S, "bale_square", *at(u, v), yaw + r.normal(0, 0.4))
    # Living vans and lorries of the showmen at the far end.
    for u in (-42, -34, -26, -18, 18, 26, 34, 42):
        if build(S, "caravan", *at(u, 57 + r.uniform(-1, 1)), yaw + r.normal(0, 0.08)) and r.random() < 0.6:
            put(S, "awning", *S.local(*at(u, 57), yaw, -1.1, 0), yaw + Q)
        c["doors"].append(at(u - 1.95, 56.9))
    for u, v, t in ((-40, 38, 0.0), (-36, 38, 0.05), (38, 36, 0.0), (43, 36, 0.04)):
        put(S, "truck", *at(u, v), yaw + t)
    for u, v in ((-32, 40), (32, 42), (13, 50)):
        put(S, str(r.choice(["cable_drums", "crates", "pallet_stack"])), *at(u, v), yaw)
    # Visitors' cars in two rows on the grass.
    for row, u in enumerate((60, 71)):
        for k, v in enumerate(np.arange(-46, 30, 3.1)):
            if r.random() < 0.74 and S.free(*at(u, v), yaw, 2.6, 1.4, relief=3.0):
                put(S, str(r.choice(["car", "car", "car", "van", "pickup"])), *at(u, v), yaw + Q + (np.pi if r.random() < 0.3 else 0) + r.normal(0, 0.04))
    ground(S, *at(65, -8), yaw, 12, 44, GARDEN)
    S.claim(x, z, yaw, 48, 66, PLOT, only_free=True)
    S.claim(*at(65, -8), yaw, 10, 42, PLOT, only_free=True)
    road = np.array([-83.0, 1318.0])
    S.paths += [np.array([road, at(0, -50), at(0, -20), at(-9, -2), at(-9, 18), at(0, 30)], float), np.array([at(0, -20), at(9, -2), at(10, 20), at(0, 30)], float), np.array([at(0, -16), at(-14, -20), at(-22, -30)], float), np.array([road + (4, -30), at(48, -60), at(65.5, -48), at(65.5, 26)], float)]
    # Up and down between the booths, round the carousel, and a look into the tent.
    c["plaza"] = tuple(map(float, at(0, -6)))
    way(c, road, at(0, -62), at(0, -51))
    gaps = np.arange(-49.1, -9, 6.2)
    for s in (-1, 1):
        way(c, at(0, -51), *[at(s * 2.3, v) for v in gaps], at(0, -7.5))
        # Behind the booths, where those who serve go in and out.
        way(c, at(s * 2.3, gaps[0]), at(s * 9.4, gaps[0]), at(s * 9.4, gaps[2]), at(s * 9.4, gaps[4]), at(s * 9.4, gaps[-1]), at(s * 2.3, gaps[-1]))
    for v in gaps[1::2]:
        way(c, at(-2.3, v), at(2.3, v))
    circle = [at(8.7 * np.sin(a), 8 - 8.7 * np.cos(a)) for a in np.arange(12) * np.pi / 6]
    way(c, *circle, closed=True)
    way(c, at(0, -7.5), circle[0])
    way(c, circle[6], at(0, 26), at(0, 33.8))
    way(c, at(0, 26), at(-11, 33), at(-12.5, 47), at(-12.5, 52), at(12.5, 52), at(12.5, 47), at(11, 33), at(0, 26))
    way(c, at(-12.5, 52), at(-43, 52.5))
    way(c, at(12.5, 52), at(41, 52.5))
    way(c, circle[9], at(-14.3, 8), at(-14.3, 24), at(-11, 33))
    way(c, circle[3], at(14.6, 11.5), at(14.6, 20), at(11, 33))
    way(c, at(2.3, gaps[4]), at(9.4, gaps[4]), at(15.2, -26), at(18.6, -26))
    way(c, at(18.6, -26), at(19.8, -29.9), at(26.7, -31.4), at(26.85, -26), at(26.7, -20.6), at(19.8, -22.1), closed=True)
    way(c, at(-2.3, gaps[2]), at(-9.4, gaps[2]), at(-11.6, gaps[2]), at(-12.4, -48), at(-21, -50), at(-21, -32), at(-21.4, -25.5), at(-11.6, -24), at(-11.6, gaps[2]))
    way(c, at(-21.4, -25.5), at(-24.2, -18), at(-15.5, -9.5), at(0, -7.5))
    way(c, at(0, -62), at(28, -62), at(48, -60), at(65.5, -48), at(65.5, 26))
    way(c, at(65.5, -6), at(33, -5), at(15.5, -5.5), at(0, -7.5))
    for k in range(5):
        a = (2 * k + 0.5) * np.pi / 6
        post(c, "viewpoint", at(7.1 * np.sin(a), 8 - 7.1 * np.cos(a)), look=at(0, 8))
    for u, v, to, room in ((-3.1, 33.4, (-3.1, 40), 3), (3.1, 33.4, (3.1, 40), 3), (-8.5, 28, (0, 40), 3), (8.5, 28, (0, 40), 3), (15.7, 13.4, (20, 14), 3), (-15.4, 10.5, (-23, 11), 3), (-15.4, 16, (-23, 16), 3), (-15.4, 21.5, (-23, 21), 3)):
        post(c, "viewpoint", at(u, v), look=at(*to), room=room)
    for u in (-30.6, -29.4, -26.6, -25.4, -22.6, -21.4):
        # The front row in the tent; the others are up on boards.
        post(c, "bench", at(27.4, u), yaw=yaw + Q, room=2)
    for u, v in ((0.6, -10.5), (11.5, -9), (-11.4, -17), (-12, 1), (12.6, 26), (0, 22.4), (-20.5, -20.5), (-30, 50), (30, 50), (55, -56), (0, -58.6)):
        post(c, "plaza", at(u, v), room=5)


# --- Wind -------------------------------------------------------------------------------------------------

def turbines(S):
    n = 0
    for x, z in ((1598, 1300), (1738, 1196), (1470, 1200), (-3480, -450), (-3610, -760), (-3640, -1080), (-3420, -1420), (-3010, -1330)):
        spot = level_spot(S, [(x, z)], 5, 5, reach=48, step=8, soft=6.0)
        if spot is None:
            continue
        rec = build(S, "turbine", *spot, 1.32 + r.normal(0, 0.05), relief=9.0)
        if rec:
            n += 1
            ground(S, *spot, 0.4, 13, 13, ROUGH, WOODS)
            S.claim(*spot, 0, 12, 12, PLOT, only_free=True)
    log("  turbines:", n)


def windmills(S):
    for spot, wall, turn in (((2848, 2510), "render_white", 2.1), ((206, -768), "brick_red", 3.6)):
        p = level_spot(S, [spot], 9, 9, reach=36)
        if p is None:
            continue
        build(S, "windmill", *p, turn, wall, "slate", relief=4.0)
        at = lambda u, v: S.local(*p, turn, u, v)
        ground(S, *p, turn, 15, 15, MEADOW)
        build(S, "shed_b", *at(9.5, 5.0), turn + Q, wall, "slate", relief=4.0)
        S.fence("wall_field", [at(-3, -14), at(-15, -14), at(-15, 14), at(15, 14), at(15, -14), at(0, -14)])
        for u, v in ((-9, -8), (-10.5, -5), (7, -9)):
            put(S, str(r.choice(["crates", "barrels", "pallet_stack"])), *at(u, v), turn)
        S.claim(*p, turn, 15, 15, PLOT, only_free=True)


# --- The plain ----------------------------------------------------------------------------------------------

def airfield(S):
    """Runway, sheds and tower, left alone for forty years."""
    x, z, yaw = -2880.0, 3110.0, 0.347
    at = lambda u, v: S.local(x, z, yaw, u, v)
    ground(S, x, z, yaw, 214, 11, YARD)
    ground(S, *at(120, -38), yaw, 6, 28, YARD)
    ground(S, *at(116, -66), yaw, 46, 13, YARD)
    for i, u in enumerate(np.arange(-198, 200, 22.0)):
        for s in (-1, 1):
            if r.random() < 0.88:
                S.patch("concrete", *at(u, s * 4.6), yaw, 10.85 if r.random() < 0.8 else 7.5, 4.45)
    for v in (-22, -36, -50):
        S.patch("concrete", *at(120, v), yaw, 4.8, 6.8)
    for u in (84, 105, 126, 147):
        S.patch("concrete", *at(u, -66), yaw, 10.3, 9.5)
    build(S, "hangar", *at(98, -94), yaw + np.pi, place="Plain Airfield")
    build(S, "hangar", *at(134, -94), yaw + np.pi, place="Plain Airfield")
    build(S, "control_tower", *at(62, -72), yaw + np.pi, "render_grey", "tin", place="Plain Airfield")
    build(S, "lost_plane", *at(-64, 26), yaw + 0.7, relief=3.0)
    put(S, "windsock", *at(40, -24), 0)
    put(S, "windsock", *at(-190, 20), 0)
    for name, u, v, t in (("car_wreck", 78, -84, 0.6), ("car_wreck", 152, -78, 2.2), ("truck", 118, -80, 0.1), ("container", 74, -92, 0.0), ("container", 77.2, -92, 0.03), ("barrels", 82, -77, 0), ("barrels", 113, -83, 1), ("crates", 111, -86, 0.4), ("pallet_stack", 150, -90, 0.3), ("cable_drums", 66, -82, 0), ("tractor", 140, -72, 1.2)):
        put(S, name, *at(u, v), yaw + t)
    S.fence("mesh_fence", [at(112, -118), at(30, -118), at(30, -60)])
    S.fence("mesh_fence", [at(126, -118), at(168, -118), at(168, -48)])
    lane = catmull(np.array([(-2603, 3040), at(178, -140), at(119, -130), at(119, -100), at(116, -76)], float), 2.0)
    S.drives.append(dict(name="Airfield Lane", kind="drive", p=lane, half=1.9))
    c = company(S, "Plain Airfield", "HAMLET", *at(70, -45), 120, 6)
    way(c, at(116, -76), at(110, -70), at(66, -64))
    way(c, at(110, -70), at(146, -70))
    way(c, at(116, -76), at(120, -50), at(120, -1), at(40, 0), at(-58, 1), at(-60, 15))
    post(c, "viewpoint", at(-59.5, 16.5), look=at(-64, 26))
    post(c, "plaza", at(108, -66), room=4)
    for u in (101, 131):
        post(c, "work", at(u, -80.5), look=at(u, -94), room=2)
    c["doors"].append(at(62, -72 + 4.6))
    S.claim(*at(98, -84), yaw, 78, 38, PLOT, only_free=True)
    S.claim(x, z, yaw, 214, 14, PLOT, only_free=True)


# --- Lake Isley ----------------------------------------------------------------------------------------------

def shore(S, x, z, toward):
    """First point of open water from (x, z) in a direction, None if there is none within 120 m."""
    d = np.asarray(toward, float) / np.hypot(*toward)
    for s in np.arange(0, 120, 0.5):
        p = np.array([x, z]) + d * s
        level = S.water[S_cell(p[1]), S_cell(p[0])]
        if level > -1000 and sample(S.wet, [p[0]], [p[1]])[0] < 0.5 and S.height(*p) < level - 0.1:
            return p, float(level)
    return None


def pier(S, x, z, toward, boats=2, sails=0):
    """A jetty with boats beside it."""
    found = shore(S, x, z, toward)
    if found is None:
        return None
    p, level = found
    d = np.asarray(toward, float) / np.hypot(*toward)
    yaw = float(np.arctan2(-d[0], -d[1]))
    p = p - d * 1.6
    lift = lambda q, up: level + up - S.height(*q)
    put(S, "jetty", *p, yaw, 0, lift=lift(p, 0.5))
    for k in range(boats):
        q = S.local(*p, yaw, (-1) ** k * r.uniform(1.75, 2.1), -5.0 - 3.6 * (k // 2) - r.uniform(0, 1))
        put(S, "rowing_boat", *q, yaw + r.normal(0, 0.12) + (np.pi if r.random() < 0.4 else 0), lift=lift(q, 0.0))
    for k in range(sails):
        q = S.local(*p, yaw, r.uniform(-26, 26), -22.0 - 9 * k - r.uniform(0, 4))
        if S.water[S_cell(q[1]), S_cell(q[0])] > -1000 and S.height(*q) < level - 1.0:
            put(S, "sail_boat", *q, r.uniform(0, 6.2), lift=lift(q, 0.0))
    return p


def camp(S):
    """Caravans and tents between the shore road and the lake."""
    ground(S, 126, -2207, 0.10, 72, 30, GARDEN)
    c = company(S, "Isley Camp", "HAMLET", 122, -2210, 84, 26)
    n = 0
    for row, z0 in enumerate((-2187, -2205)):
        for x in np.arange(62, 190, 11.5):
            q = (x + r.uniform(-1.2, 1.2) + 5 * row, z0 + (x - 60) * -0.02 + r.uniform(-1, 1))
            yaw = 0.1 + r.normal(0, 0.08)
            if S.free(*q, yaw, 3.6, 4.4, relief=3.0) and build(S, "caravan", *q, yaw, relief=3.0):
                n += 1
                c["doors"].append(S.local(*q, yaw, -1.95, -0.1))
                if r.random() < 0.6:
                    put(S, "awning", *S.local(*q, yaw, -1.1, 0), yaw + Q)
                if r.random() < 0.5:
                    put(S, "car", *S.local(*q, yaw, 3.6, 0.4), yaw + r.normal(0, 0.1))
                    S.claim(*S.local(*q, yaw, 3.6, 0.4), yaw, 1.2, 2.4, PLOT)
    for _ in range(80):
        q = (r.uniform(56, 172), r.uniform(-2238, -2219))
        if n < 34 and S.free(*q, 0, 2.6, 2.8, relief=2.4):
            put(S, "tent", *q, r.uniform(0, 6.2))
            S.claim(*q, 0, 2.4, 2.6, PLOT)
            n += 1
    for q in ((84, -2215), (118, -2217), (150, -2216), (100, -2242), (72, -2230)):
        put(S, "picnic_table", *q, r.uniform(0, 3))
    for q in ((95, -2196), (140, -2196), (112, -2230)):
        put(S, "litter_bin", *q, 0)
    build(S, "shed_a", 52, -2196, 0.1, "board_white", "tin")
    put(S, "notice_board", 134, -2176, np.pi)
    for x, k in ((92, 3), (126, 4), (152, 2)):
        p = pier(S, x, -2236, (0.12, -1.0), k, 2)
        if p is not None:
            # On the bank beside the landing stage, with the lake before them.
            q = p + (3.2, 1.6)
            post(c, "viewpoint", q, look=q + (0.12, -1.0))
            way(c, q + (0, 1.6), (x + 1.0, -2214.5))
    S.paths += [np.array([(130, -2166), (128, -2196), (112, -2214), (94, -2244), (93, -2258)], float), np.array([(112, -2214), (140, -2212), (150, -2232)], float)]
    c["plaza"] = (112.0, -2214.0)
    way(c, (130, -2166), (128, -2196), (112, -2214), (94, -2244), (93, -2252))
    way(c, (60, -2195.5), (128, -2196), (186, -2198))
    way(c, (76, -2212), (112, -2214), (140, -2212), (168, -2213))
    for q in ((112, -2215.5), (133, -2179), (144, -2196.8), (76, -2196.2)):
        post(c, "plaza", q, room=4)
    S.claim(126, -2210, 0.1, 74, 34, PLOT, only_free=True)
    # A few quiet landing stages round the lake.
    for x, z, d in ((-120, -2330, (0.4, -1)), (-330, -2390, (0.5, -1)), (-600, -2560, (1, 0.05)), (-470, -2820, (1, 0.1)), (60, -2760, (-1, 0.2)), (250, -2560, (-1, 0))):
        pier(S, x, z, d, int(r.integers(1, 4)), int(r.integers(0, 3)))


# --- Work -------------------------------------------------------------------------------------------------------

def sawmill(S):
    best = None
    for name in ("Mill Road", "Forest Road", "Ganton Pass"):
        road = S.roads[name]
        for s in np.arange(100, road["_s"][-1] - 100, 18.0):
            for side in (-1, 1):
                gate, _, n = frame(road, s, side)
                c = gate + n * 38
                yaw = float(np.arctan2(n[0], n[1]))
                if np.abs(c).max() > HALF - 150 or S.land[S_cell(c[1]), S_cell(c[0])] not in WOODS or not S.free(*c, yaw, 25, 20, relief=6.0):
                    continue
                q = sample(S.h, *S.rect(*c, yaw, 25, 20, 4.0))
                # Not too far from the town, people should pass it.
                fall = q.max() - q.min() + 0.002 * np.hypot(c[0], c[1] - 600)
                if best is None or fall < best[0]:
                    best = (fall, c, yaw, gate)
    if best is None:
        log("  no room for the sawmill")
        return
    _, (x, z), yaw, gate = best
    at = lambda u, v: S.local(x, z, yaw, u, v)
    S.pads.append((float(x), float(z), yaw, 26.0, 21.0, None, 14.0))
    ground(S, x, z, yaw, 30, 25, ROUGH, WOODS)
    ground(S, x, z, yaw, 24, 19, YARD)
    S.patch("yard_dirt", x, z, yaw, 23.5, 18.5)
    build(S, "sawmill", *at(-8, 4), yaw, "board_dark", "tin", place="Forest Sawmill", relief=6)
    build(S, "shed_b", *at(17, 14), yaw + Q, "board_grey", "tin", relief=6)
    for u, v, t in ((14, -8, Q), (14, -1, Q), (14, 6, Q)):
        build(S, "log_deck", *at(u, v), yaw + t - Q, relief=6)
    for u, v in ((-18, -10), (-18, -4), (-18, 2), (-18, 8), (-13, -13)):
        build(S, "plank_stack", *at(u, v), yaw + r.normal(0, 0.05), relief=6)
    for name, u, v, t in (("truck", 2, -12, Q), ("tractor", 5, 4, 0.4), ("log_pile", 4, 13, 0.0), ("log_pile", -3, 18, 0.1), ("barrels", 6, 16, 0), ("trailer", 21, -14, 0.0)):
        put(S, name, *at(u, v), yaw + t)
    c = company(S, "Forest Sawmill", "INDUSTRIAL", x, z, 44, 7)
    way(c, at(0, -18), at(0, -4), at(0, 9), at(8.5, 11))
    way(c, at(0, -4), at(8.6, -4.5))
    way(c, at(0, -10.5), at(-8, -11), at(-13.6, -7), at(-14.4, 5))
    way(c, at(-8, -11), at(-8.9, -5.5))
    for q, to in (((8.9, -6.5), (14, -8)), ((8.9, 0.5), (14, -1)), ((-15.0, -1.0), (-18, -1)), ((-10.4, -5.0), (-8, -4)), ((-15.0, 5.0), (-18, 5))):
        post(c, "work", at(*q), look=at(*to), room=2)
    post(c, "plaza", at(1.5, -7.5), room=4)
    S.drives.append(dict(name="Sawmill Lane", kind="drive", p=resample(np.array([gate, at(0, -18), at(0, -4)], float), 2.0), half=2.0))
    S.claim(x, z, yaw, 27, 22, PLOT, only_free=True)
    log("  sawmill at %d %d" % (x, z))


def observatory(S):
    """A white dome beside the track over the mountains."""
    places = []
    for name in ("Skarn Track", "Ganton Pass"):
        road = S.roads[name]
        for s in np.arange(100, road["_s"][-1] - 60, 40.0):
            for side in (-1, 1):
                q, _, n = frame(road, s, side)
                c = q + n * 34
                if abs(c[0]) < HALF - 260 and abs(c[1]) < HALF - 260 and S.height(*c) > 325:
                    places.append(tuple(c))
    p = level_spot(S, places, 9, 9, reach=12, step=12, low=325.0, high=0.05)
    if p is None:
        log("  no summit for the observatory")
        return
    q = np.vstack([S.roads[n]["p"] for n in ("Skarn Track", "Ganton Pass")])
    gate = q[np.hypot(q[:, 0] - p[0], q[:, 1] - p[1]).argmin()]
    yaw = float(np.arctan2(p[0] - gate[0], p[1] - gate[1]))
    at = lambda u, v: S.local(*p, yaw, u, v)
    build(S, "observatory", *p, yaw, "render_white", "tin", place="Skarn Observatory", relief=6)
    build(S, "shed_a", *at(9.6, 4), yaw, "render_white", "tin", relief=6)
    put(S, "car", *at(-7.5, -5), yaw + 0.2)
    put(S, "bench", *at(6, -8), yaw)
    ground(S, *p, yaw, 12, 12, MOOR)
    S.drives.append(dict(name="Observatory Lane", kind="drive", p=resample(np.array([gate, at(0, -14), at(0, -6)], float), 2.0), half=1.7))
    c = company(S, "Skarn Observatory", "HAMLET", *p, 36, 4)
    way(c, gate, at(0, -14), at(0, -7.4))
    way(c, at(0, -10), at(6.5, -10), at(8.5, -3))
    way(c, at(0, -10), at(-9, -11))
    post(c, "viewpoint", at(-9.5, -12), look=(0, 0))
    post(c, "plaza", at(2.5, -11.5), room=3)
    S.claim(*p, yaw, 14, 14, PLOT, only_free=True)
    log("  observatory at %d %d, %d m up" % (*p, S.height(*p)))


def football(S):
    """Ground of the works' own club."""
    x, z, yaw = 3352.0, 432.0, 0.0
    at = lambda u, v: S.local(x, z, yaw, u, v)
    ground(S, x, z, yaw, 60, 42, GARDEN)
    S.patch("pitch", x, z, yaw, 51, 31.9)
    S.clear.append((x, z, yaw, 57, 46))
    c = company(S, "Kessler Football Ground", "HAMLET", x, z, 74, 16)
    for s in (-1, 1):
        put(S, "goal", *at(s * 48, 0), yaw + s * Q)
        for t in (-1, 1):
            put(S, "floodlight", *at(s * 54, t * 36), yaw + np.arctan2(s * 54, t * 36) + np.pi)
    build(S, "grandstand", *at(-13, -38.6), yaw + np.pi)
    build(S, "grandstand", *at(13, -38.6), yaw + np.pi)
    build(S, "shed_b", *at(33, -38), yaw + np.pi, "brick_red", "tin")
    for u in (-20, 0, 20):
        put(S, "bench", *at(u, 32.2), yaw)
    S.fence("railing", [at(-3, -33), at(-52, -33), at(-52, 33), at(52, 33), at(52, -33), at(3, -33)])
    S.paths += [np.array([at(-6, -72), at(0, -52), at(0, -34)], float)]
    for u in np.arange(-44, -14, 3.2):
        if r.random() < 0.6:
            put(S, "car", *at(u, -52), yaw + r.normal(0, 0.05))
    S.claim(x, z, yaw, 58, 44, PLOT, only_free=True)
    # Round the pitch between the line and the railing, and out to the track.
    way(c, at(-6, -72), at(0, -52), at(0, -36), at(0, -31.2))
    way(c, at(-51, -31.2), at(0, -31.2), at(51, -31.2), at(51, 30.8), at(0, 30.8), at(-51, 30.8), closed=True)
    way(c, at(0, -31.2), at(0, -6), at(-22, 2))
    for u, v in ((-22, -31.6), (18, -31.6), (-33, 31.4), (31, 31.4)):
        post(c, "viewpoint", at(u, v), look=at(u, 0))
    for u, v in ((-24, 2), (3, -5), (5, -48)):
        post(c, "plaza", at(u, v), room=5)


def scrapyard(S):
    road = S.roads["Slag Track"]
    places = []
    for s in np.arange(10, road["_s"][-1] - 10, 12.0):
        for side in (-1, 1):
            q, _, n = frame(road, s, side)
            places.append(tuple(q + n * 24))
    p = level_spot(S, places, 19, 15, reach=6, step=6)
    if p is None:
        log("  no room for the scrapyard")
        return
    q = road["p"]
    gate = q[np.hypot(q[:, 0] - p[0], q[:, 1] - p[1]).argmin()]
    yaw = float(np.arctan2(p[0] - gate[0], p[1] - gate[1]))
    at = lambda u, v: S.local(*p, yaw, u, v)
    S.pads.append((float(p[0]), float(p[1]), yaw, 18.0, 15.0, None, 9.0))
    ground(S, *p, yaw, 20, 17, YARD)
    S.patch("yard_dirt", *p, yaw, 18.5, 14.5)
    build(S, "scrap_crane", *at(1, 3), yaw + 0.5, relief=6)
    for u, v in ((-14, -8), (-14, -3), (-14, 2), (-14, 7), (-10.5, 9), (13, 8), (13, 3), (-7, 10)):
        build(S, "scrap_cars", *at(u, v), yaw + r.normal(0, 0.06), relief=6)
    for name, u, v, t in (("scrap_heap", 8, 9, 0.3), ("scrap_heap", -5, 4, 1.0), ("car_wreck", 7, -5, 0.8), ("car_wreck", -8, -8, 2.0), ("truck", 12, -7, 0.1), ("barrels", 16, -2, 0)):
        put(S, name, *at(u, v), yaw + t)
    build(S, "shed_b", *at(-13, -13), yaw + np.pi, "board_grey", "tin", relief=6)
    S.fence("panel", [at(-3, -16), at(-18, -16), at(-18, 13), at(18, 13), at(18, -16), at(3, -16)])
    c = company(S, "Kessler Scrapyard", "INDUSTRIAL", *p, 34, 5)
    way(c, gate, at(0, -14), at(0, -6.5), at(4.4, -4.4))
    way(c, at(0, -6.5), at(-5.6, -5), at(-10.8, -1), at(-10.8, 4))
    way(c, at(4.4, -4.4), at(9.8, -2), at(9.8, 3.4))
    for q, to in (((4.9, -3.6), (7, -5)), ((-6.2, -6.2), (-8, -8)), ((-11.3, 1.8), (-14, 2)), ((10.2, 2.6), (13, 3))):
        post(c, "work", at(*q), look=at(*to), room=2)
    post(c, "plaza", at(1.8, -9.5), room=4)
    S.drives.append(dict(name="Scrapyard Lane", kind="drive", p=resample(np.array([gate, at(0, -14), at(0, -6)], float), 2.0), half=2.0))
    S.claim(*p, yaw, 20, 17, PLOT, only_free=True)
    log("  scrapyard at %d %d" % p)


def barges(S):
    """Moored along the quays of Fennick and Pell Crossing."""
    n = 0
    for x0, z0, x1, z1 in ((420, 640, 480, 860), (980, -800, 1280, -640)):
        c0, r0, c1, r1 = S_cell(x0 - 60), S_cell(z0 - 60), S_cell(x1 + 60), S_cell(z1 + 60)
        w = S.water[r0:r1, c0:c1]
        deep = (w > -1000) & (S.h[r0:r1, c0:c1] < w - 0.55)
        d = distance_transform_edt(w > -1000) * CELL
        gz, gx = np.gradient(d)
        rr, cc = np.nonzero(deep & (d >= 3.4) & (d < 8.0))
        placed = []
        for k in r.permutation(len(rr)):
            x, z = (cc[k] + c0) * CELL - HALF, (rr[k] + r0) * CELL - HALF
            if not (x0 < x < x1 and z0 < z < z1) or any(np.hypot(x - a, z - b) < 34 for a, b in placed):
                continue
            g = np.array([gx[rr[k], cc[k]], gz[rr[k], cc[k]]])
            if np.hypot(*g) < 0.5:
                continue
            g /= np.hypot(*g)
            yaw = float(np.arctan2(g[1], -g[0]))
            # The whole hull needs water below it and no bridge above.
            hull = S.rect(x, z, yaw, 2.2, 7.8, 1.0)
            i, j = ((hull[1] + HALF) / CELL).astype(int), ((hull[0] + HALF) / CELL).astype(int)
            if (S.water[i, j] < -1000).any() or min(np.hypot(road["p"][:, 0] - x, road["p"][:, 1] - z).min() for road in S.net["roads"] if road["kind"] != "path") < 16:
                continue
            rec = build(S, "barge", x, z, yaw, check=False)
            rec["afloat"] = float(w[rr[k], cc[k]])
            placed.append((x, z))
            if len(placed) >= 4:
                break
        n += len(placed)
    log("  barges:", n)


# --- Villages -----------------------------------------------------------------------------------------------------

def squares(S):
    """Furniture of the streets: what stands in front of inns, shops and halls."""
    count = 0
    for b in list(S.buildings):
        kind = b["type"]
        c = cat.B[kind]
        at = lambda u, v: S.local(b["x"], b["z"], b["yaw"], u, v)
        front = -c["d"] / 2
        door = c["doors"][0][0] if c["doors"] else 0.0
        clear = lambda q, room: sample(S.paved, [q[0]], [q[1]])[0] > -2.9 and sample(S.paved, [q[0]], [q[1]])[0] < 9.0 and S.occ[S._cells([q[0]], [q[1]])][0] != BUILT and all(np.hypot(p[1] - q[0], p[2] - q[1]) > room for p in nearby)
        nearby = [p for p in S.props if abs(p[1] - b["x"]) < 24 and abs(p[2] - b["z"]) < 24]
        want = []
        if kind.startswith("pub"):
            want = [("cafe_table", u, front - 1.35, 0.0) for u in (-c["w"] * 0.42, -c["w"] * 0.22, c["w"] * 0.12, c["w"] * 0.42)] + [("flower_tub", door - 1.3, front - 0.5, 0.0), ("flower_tub", door + 1.3, front - 0.5, 0.0)]
        elif c["group"] == "shop" and r.random() < 0.5:
            want = [("flower_tub", door + 1.25, front - 0.45, 0.0)]
            if r.random() < 0.25:
                want.append(("cafe_table", door - 2.4, front - 1.2, 0.0))
        elif c["group"] == "public":
            want = [("flower_tub", door - 1.6, front - 0.8, 0.0), ("flower_tub", door + 1.6, front - 0.8, 0.0)]
            if kind != "rail_halt":
                want.append(("notice_board", door + 4.2, front - 1.2, np.pi))
        elif c["group"] == "home" and r.random() < 0.05:
            want = [("pumpkins", door + 1.2, front - 0.5, 0.0)]
        for name, u, v, t in want:
            q = at(u, v)
            if clear(q, 0.9):
                put(S, name, *q, b["yaw"] + t, ground="walk")
                nearby.append((name, q[0], q[1]))
                count += 1
    # Phone boxes, pumps and a cross where the villages meet.
    for town in dp.SETTLEMENTS:
        if town["kind"] not in ("TOWN", "VILLAGE"):
            continue
        roads = [q for q in S.net["roads"] if q["kind"] in ("street", "high_street", "main", "country", "lane")]
        wanted = ["phone_box", "notice_board", "village_pump", "phone_box"] + (["market_cross"] if town["kind"] == "VILLAGE" else ["phone_box", "phone_box", "phone_box"])
        spots = []
        for road in roads:
            near = np.hypot(road["p"][:, 0] - town["center"][0], road["p"][:, 1] - town["center"][1])
            for i in np.nonzero(near < min(town["radius"], 260))[0][::5]:
                for side in (-1, 1):
                    q, t, n = frame(road, road["_s"][i], side)
                    p = q + n * (road["half"] + (2.0 if road["kind"] in ("street", "high_street") else 2.6))
                    if S.occ[S._cells([p[0]], [p[1]])][0] == FREE and sample(S.paved, [p[0]], [p[1]])[0] > -2.6 and sample(S.wet, [p[0]], [p[1]])[0] > 6:
                        spots.append((near[i] * r.uniform(0.6, 1.6), p, float(np.arctan2(n[0], n[1]))))
        spots.sort(key=lambda q: q[0])
        used = []
        for name in wanted:
            for _, p, yaw in spots:
                room = 2.6 if name == "market_cross" else 1.3
                if any(np.hypot(*(p - q)) < 34 for q in used) or min((np.hypot(o[1] - p[0], o[2] - p[1]) for o in S.props if abs(o[1] - p[0]) < 9 and abs(o[2] - p[1]) < 9), default=9) < room + 0.6 or near_tree(S, *p, room + 1.0):
                    continue
                if name == "market_cross":
                    q = p + np.array([np.sin(yaw), np.cos(yaw)]) * 1.6
                    if not build(S, name, *q, yaw):
                        continue
                    p = q
                else:
                    put(S, name, *p, yaw, ground="walk")
                    S.claim(*p, yaw, 0.6, 0.6, PLOT)
                used.append(p)
                count += 1
                break
    log("  in front of houses and on squares:", count)


def road_works(S):
    """The digger that dug up Tarrow Road the week before."""
    for name, f, side in (("Tarrow Road", 0.38, 1), ("Dunmoor Road", 0.45, -1), ("Kessler Road", 0.5, 1)):
        road = S.roads[name]
        q, t, n = frame(road, road["_s"][-1] * f, side)
        yaw = float(np.arctan2(t[0], t[1]))
        put(S, "road_works", *(q + n * (road["half"] - 1.6)), yaw, 0)
        c = q + n * (road["half"] + 3.4) + t * 7
        if S.free(*c, yaw, 1.6, 3.6, soft=-1, relief=4):
            build(S, "digger", *c, yaw + 0.35, soft=-1, relief=4, check=False)
        put(S, "gravel_heap" if False else "pipe_stack", *(q + n * (road["half"] + 3.2) - t * 8), yaw)


# --- Harvest --------------------------------------------------------------------------------------------------------

def orchard(S, x, z, yaw, rows, cols, kinds=("apple",)):
    at = lambda u, v: S.local(x, z, yaw, u, v)
    hw, hd = cols * 5.2 / 2 + 3, rows * 6.4 / 2 + 3
    if not S.free(x, z, yaw, hw, hd, relief=14.0):
        return False
    ground(S, x, z, yaw, hw, hd, GARDEN)
    for i in range(rows):
        for j in range(cols):
            if r.random() < 0.95:
                q = at((j - (cols - 1) / 2) * 5.2 + r.normal(0, 0.2), (i - (rows - 1) / 2) * 6.4 + r.normal(0, 0.2))
                S.trees.append((float(q[0]), float(q[1]), str(r.choice(kinds)), float(r.uniform(0.75, 1.0))))
    for _ in range(max(rows * cols // 22, 2)):
        put(S, "orchard_set", *at((r.integers(0, cols) - (cols - 1) / 2) * 5.2 + 2.4, (r.integers(0, rows) - (rows - 1) / 2) * 6.4 + 2.0), yaw + r.choice([0, np.pi]) + r.normal(0, 0.3))
    S.fence("hedge_field" if r.random() < 0.5 else "post_rail", [at(-2, -hd), at(-hw, -hd), at(-hw, hd), at(hw, hd), at(hw, -hd), at(2, -hd)])
    S.claim(x, z, yaw, hw, hd, PLOT)
    return True


def hops(S, x, z, yaw, rows, cols):
    at = lambda u, v: S.local(x, z, yaw, u, v)
    hw, hd = cols * 4.0 / 2 + 2, rows * 3.4 / 2 + 2
    if not S.free(x, z, yaw, hw, hd, relief=10.0):
        return False
    ground(S, x, z, yaw, hw, hd, PLOUGH)
    for i in range(rows):
        for j in range(cols):
            put(S, "hop_row", *at((j - (cols - 1) / 2) * 4.0, (i - (rows - 1) / 2) * 3.4), yaw)
    S.claim(x, z, yaw, hw, hd, PLOT)
    return True


def find_field(S, kinds, near, reach, hw, hd, tries=60, relief=7.0):
    """A free piece of open land with the wanted crop, beside something."""
    for _ in range(tries):
        a, d = r.uniform(0, 2 * np.pi), r.uniform(reach[0], reach[1])
        x, z = near[0] + d * np.cos(a), near[1] + d * np.sin(a)
        if abs(x) > HALF - 90 or abs(z) > HALF - 90 or S.land[S_cell(z), S_cell(x)] not in kinds:
            continue
        yaw = field_yaw(S, x, z)
        if S.free(x, z, yaw, hw, hd, relief=relief):
            return x, z, yaw
    return None


def field_yaw(S, x, z):
    """Along the nearest road, as the ploughs go."""
    best, yaw = 1e9, 0.0
    for road in S.net["roads"]:
        p = road["p"]
        d = np.hypot(p[:, 0] - x, p[:, 1] - z)
        i = int(d.argmin())
        if d[i] < best:
            t = p[min(i + 2, len(p) - 1)] - p[max(i - 2, 0)]
            best, yaw = d[i], float(np.arctan2(-t[1], t[0]))
    return yaw


def harvest(S, farms):
    count = dict(bales=0, stooks=0, hay=0, orchards=0, hops=0, tunnels=0)
    open_land = (STUBBLE, HAY, MEADOW, PLOUGH, ROUGH)
    for i, (fx, fz, fyaw, name) in enumerate(farms):
        here = (float(fx), float(fz))
        # Bales lie in the lanes of the baler, some already stacked.
        for _ in range(3):
            f = find_field(S, (STUBBLE,), here, (70, 420), 20, 16)
            if f is None:
                break
            x, z, yaw = f
            for u in np.arange(-34, 35, 17.0):
                for v in np.arange(-26, 27, 13.0):
                    q = S.local(x, z, yaw, u + r.uniform(-4, 4) + 3 * v / 13, v + r.normal(0, 0.5))
                    if r.random() < 0.72 and S.land[S_cell(q[1]), S_cell(q[0])] == STUBBLE and S.free(*q, yaw, 1.2, 1.2, relief=2.0):
                        put(S, "bale_round", *q, yaw + r.normal(0, 0.12))
                        S.claim(*q, yaw, 1.0, 1.0, PLOT)
                        count["bales"] += 1
        if i % 3 == 0:
            f = find_field(S, (STUBBLE, HAY), here, (90, 460), 18, 12)
            if f:
                x, z, yaw = f
                for u in np.arange(-30, 31, 7.5):
                    for v in np.arange(-15, 16, 7.5):
                        q = S.local(x, z, yaw, u + r.normal(0, 0.4), v + r.normal(0, 0.4))
                        if S.free(*q, yaw, 1.2, 1.2, relief=2.0):
                            put(S, "stooks", *q, yaw + r.normal(0, 0.1))
                            S.claim(*q, yaw, 1.0, 1.0, PLOT)
                            count["stooks"] += 1
        if i % 2 == 0:
            f = find_field(S, (HAY, MEADOW, ROUGH), here, (60, 300), 9, 7)
            if f:
                x, z, yaw = f
                for u in (-7, 0.5, 7.4):
                    if build(S, "haycock", *S.local(x, z, yaw, u, r.uniform(-3, 3)), r.uniform(0, 6)):
                        count["hay"] += 1
        if i % 4 == 1:
            f = find_field(S, open_land, here, (56, 220), 17, 21)
            if f and orchard(S, *f, 6, 6):
                count["orchards"] += 1
        if i % 4 == 2:
            f = find_field(S, open_land, here, (50, 200), 10, 12, relief=3.0)
            if f:
                x, z, yaw = f
                for u in (-6.6, 0.0, 6.6):
                    count["tunnels"] += build(S, "polytunnel", *S.local(x, z, yaw, u, 0), yaw) is not None
                for k in range(5):
                    put(S, "pumpkins", *S.local(x, z, yaw, r.uniform(-9, 9), 11.5 + k * 1.1), yaw)
                S.claim(x, z, yaw, 10, 17, PLOT, only_free=True)
        if i % 3 == 2:
            f = find_field(S, (HAY, MEADOW, ROUGH), here, (45, 160), 3, 2)
            if f:
                put(S, "beehives", f[0], f[1], f[2])
                S.claim(*f, 3, 2, PLOT)
    # Orchard Lane earns its name, hops grow in the shelter of Low Tarrow.
    road = S.roads["Orchard Lane"]
    for s in np.arange(120, road["_s"][-1] - 80, 74.0):
        q, t, n = frame(road, s, 1 if int(s / 74) % 2 else -1)
        yaw = float(np.arctan2(n[0], n[1]))
        count["orchards"] += bool(orchard(S, *(q + n * 38), yaw, 8, 10, ("apple", "apple", "ornamental")))
    for place, reach in (((2303, 2379), (150, 460)), ((2303, 2379), (150, 460)), ((-1440, -286), (120, 420)), ((1500, 60), (60, 400))):
        f = find_field(S, open_land, place, reach, 24, 19, 160)
        if f:
            count["hops"] += bool(hops(S, *f, 10, 10))
    log("  harvest:", count)


def visitors(S):
    """People at places that are built elsewhere."""
    k = next((b for b in S.buildings if b["type"] == "castle_keep"), None)
    if k is None:
        return
    at = lambda u, v: S.local(k["x"], k["z"], k["yaw"], u, v)
    c = company(S, "Skarrow Keep", "HAMLET", k["x"], k["z"], 46, 9)
    way(c, at(0, -14), at(0, -8), at(0, -1), at(2.5, 2.5))
    way(c, at(0, -14), at(13, -13), at(14, 0), at(13, 13), at(0, 14), at(-13, 13), at(-14, 0), at(-13, -13), closed=True)
    post(c, "viewpoint", at(-1.0, -13.4), look=at(0, 0), room=3)
    post(c, "viewpoint", at(14.6, 3), look=at(40, 6), room=2)
    post(c, "viewpoint", at(-0.8, 14.6), look=at(-0.8, 40), room=3)
    post(c, "plaza", at(-1, 1), room=4)


def dress(S, farms):
    state = S.rng.bit_generator.state
    S.stamps = []
    fair(S)
    turbines(S)
    windmills(S)
    airfield(S)
    camp(S)
    sawmill(S)
    observatory(S)
    football(S)
    scrapyard(S)
    barges(S)
    squares(S)
    road_works(S)
    harvest(S, farms)
    visitors(S)
    log("  company:", {c["name"]: (c["population"], len(c["ways"]), len(c["spots"]), len(c["doors"])) for c in S.company})
    S.rng.bit_generator.state = state
