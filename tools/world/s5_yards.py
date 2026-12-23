"""Ground that people work on, or have left: the yard of Kessler Works, the floor of Ganton Quarry,
the gardens of Sorrel End that nobody mows. Also moves street furniture off the rounded corners of
junctions. Runs after everything else has its place and rolls its own dice, so nothing else moves."""
import numpy as np

import catalogue as cat
import s7_meshes as paving
from common import *
from places_lib import BUILT, FREE, KEEP, PLOT, sample
from s4_land import GARDEN, PLAIN, QUARRY, ROUGH, X, Z, offset

r = np.random.default_rng(4711)
Q = np.pi / 2
# Half the length and width that each thing takes up, with a little room around it.
ROOM = {"container": (1.4, 3.2), "container_pair": (2.7, 3.3), "container_stack": (3.95, 3.3), "semi_box": (1.5, 5.3), "semi_flat": (1.5, 5.3), "forklift": (0.8, 2.0), "skip": (1.1, 2.1), "pallet_stack": (0.9, 0.8),
        "crates": (1.2, 0.8), "barrels": (1.0, 1.1), "cable_drums": (1.8, 1.1), "beam_row": (5.4, 4.1), "pipe_row": (4.4, 3.3), "coil_row": (4.7, 0.9), "billet_row": (7.2, 2.0), "scrap_heap": (3.8, 3.1), "coal_heap": (5.0, 5.2),
        "gravel_heap": (4.7, 5.4), "spoil_heap": (8.6, 6.4), "stone_blocks": (2.9, 1.2), "truck": (1.4, 4.0), "tractor": (1.2, 2.1), "car": (1.1, 2.4), "van": (1.2, 2.7), "pickup": (1.1, 2.7), "car_wreck": (1.1, 2.4), "steel_coils": (2.2, 0.9)}
# Things that stand at a kerb and can be moved a step.
AT_KERB = {"sign_arm", "lamp_street", "lamp_old", "bin_wheeled", "sign_road", "post_box", "notice_board", "phone_box", "bench", "bollard", "junction_box", "flower_tub", "hydrant", "bin_litter"}


def stand(S, name, x, z, yaw=0.0, road=0.6, relief=1.8, **kw):
    """One thing, if there is room for it."""
    hw, hd = ROOM[name]
    if not S.free(x, z, yaw, hw, hd, road=road, relief=relief, **kw):
        return False
    S.claim(x, z, yaw, hw, hd, PLOT)
    S.prop(name, x, z, yaw + r.normal(0, 0.012), variant=int(r.integers(0, 256)))
    return True


def way(S, points, half=2.0):
    """A way that wheels have worn into the ground, two ruts; nothing is put on it later."""
    p = smooth(resample(np.array(points, float), 1.0))
    S.tracks += [(offset(p[::4], side * (half - 0.85)), 0.95) for side in (-1, 1)]
    for a, b in zip(p[:-1], p[1:]):
        S.claim(*a, float(np.arctan2(*(b - a))), half + 0.4, 0.7, PLOT, only_free=True)


def smooth(p, turns=6):
    """Lorries cut corners."""
    q = p.copy()
    for _ in range(turns * 4):
        q[1:-1] = 0.5 * q[1:-1] + 0.25 * (q[:-2] + q[2:])
    return q


def pad(S, x, z, hw, hd, blend=8.0):
    S.pads.append((float(x), float(z), 0.0, float(hw), float(hd), None, blend))


# --- The works ------------------------------------------------------------------------------------------

def clear(S):
    """Takes away what stage 5 strewed over the yard."""
    keep = []
    for i, p in enumerate(S.props):
        if S.strewn[0] <= i < S.strewn[1]:
            size = 3.4 if p[0] in ("container", "scrap_heap", "coal_heap", "pipe_stack", "beam_stack") else 1.6
            S.claim(p[1], p[2], p[3], size, size, FREE)
        else:
            keep.append(p)
    S.props[:] = [p for p in keep if p[0] != "van" or np.hypot(p[1] - 2660, p[2] - 262) > 1]
    for p in S.props:
        if p[0] in ("truck", "tractor") and 2440 < p[1] < 3110 and 40 < p[2] < 420:
            S.claim(p[1], p[2], p[3], *ROOM[p[0]], PLOT)


def works(S):
    clear(S)
    # Ways from the gates to where things are loaded.
    way(S, [(2712, 233), (2711, 256), (2714, 280)])
    way(S, [(2772, 233), (2772, 268), (2776, 296), (2792, 322), (2793, 352)])
    way(S, [(2793, 352), (2740, 352), (2690, 351), (2628, 350)])
    way(S, [(2793, 352), (2798, 381), (2832, 387), (2853, 372), (2855, 320), (2861, 282), (2862, 234)])
    way(S, [(2818.5, 386), (2818.5, 292), (2838, 284), (2858, 288)])
    way(S, [(2798, 381), (2740, 381), (2652, 380), (2634, 372)], 1.8)
    way(S, [(2722, 56), (2720, 100), (2720, 194)])
    way(S, [(2822, 230), (2821, 200), (2822, 150), (2824, 56)])
    way(S, [(2905, 62), (2899, 110), (2890, 160), (2896, 230)])
    way(S, [(2650, 232), (2650, 200), (2652, 120), (2655, 54)])
    way(S, [(2534, 238), (2536, 262), (2560, 276), (2561, 330), (2622, 338)])
    way(S, [(2560, 234), (2557, 180), (2558, 120), (2612, 88)])
    way(S, [(2948, 236), (2966, 262), (2972, 312), (2996, 340)])
    way(S, [(2946, 160), (2972, 160), (2980, 206), (2960, 236)], 1.8)

    # Loading place: concrete before the warehouses, trailers backed up to every second gate.
    pad(S, 2722, 291, 50, 12)
    S.patch("concrete", 2712.4, 290.2, 0.0, 38.0, 11.6)
    S.patch("concrete", 2760.0, 300.4, 0.0, 9.2, 11.4)
    for name, x, z, yaw in (("semi_box", 2685, 295.6, 0.0), ("semi_box", 2721, 295.6, 0.015), ("semi_flat", 2764, 305.6, -0.01), ("forklift", 2696, 290.5, 2.5), ("forklift", 2734, 294.0, 0.6), ("truck", 2704.5, 285.0, 0.4)):
        stand(S, name, x, z, yaw)
    for x0 in (2690, 2726):
        for i, name in enumerate(("pallet_stack", "crates", "pallet_stack")):
            stand(S, name, x0 - 2.2 + i * 1.95, 300.1, 0.0)
    for i in range(7):
        stand(S, "pallet_stack" if i % 3 else "crates", 2700.6 + (i % 4) * 2.1, 299.0 - (i // 4) * 2.0, 0.0)
        stand(S, "pallet_stack", 2737.5 + (i % 4) * 2.0, 299.2 - (i // 4) * 1.9, Q)
    # Trailers that wait for a lorry, side by side.
    for i, name in enumerate(("semi_box", "semi_flat", "semi_box", "semi_box", "semi_flat", "semi_box")):
        x, z = 2723.5 + i * 5.4, 256.0
        if stand(S, name, x, z, 0.34) and name == "semi_flat":
            S.prop("container" if i < 3 else "beam_stack", x, z, 0.34, variant=int(r.integers(0, 256)), lift=1.29)

    # Containers under the travelling cranes, a lane left open below the hooks.
    pad(S, 2816, 337, 16, 40)
    for i, z in enumerate(np.arange(300.6, 373.0, 6.8)):
        kind = ("container_stack", "container_pair", "container_stack", "container_stack", "", "container_pair", "container_stack", "container_stack", "container_pair", "", "container_stack")[i % 11]
        if kind:
            x = 2809.4 if kind == "container_stack" else 2810.6
            hw, hd = ROOM[kind]
            S.claim(x, z, 0.0, hw, hd, BUILT)
            S.prop(kind, x, z, np.pi * (i % 2), variant=int(r.integers(0, 256)))
        if i % 4 != 1:
            S.claim(2825.7, z, 0.0, 1.4, 3.2, BUILT)
            v = int(r.integers(0, 256))
            S.prop("container", 2825.7, z, np.pi * (i % 3 == 0), variant=v)
            if i % 4 == 2:
                S.prop("container", 2825.72, z + 0.05, 0.0, variant=(v + 90) % 256, lift=2.59)
    # A flat trailer under the hook takes one on.
    S.prop("semi_flat", 2818.6, 335.0, 0.0, variant=77)
    S.prop("container", 2818.6, 333.2, 0.0, variant=20, lift=1.29)
    S.claim(2818.6, 335.0, 0.0, 1.5, 5.3, PLOT)
    for x, z, name, yaw in ((2838, 302, "container_pair", 0), (2838, 309, "container_stack", 0), (2838, 330, "container_pair", np.pi), (2839, 344, "container", 0.0), (2843, 344, "container", np.pi), (2838, 360, "container_stack", 0)):
        stand(S, name, x, z, yaw)

    # Stock yard: rows with an aisle for the lorries.
    for i, x in enumerate(np.arange(2660, 2788, 11.6)):
        if i % 4 != 3:
            stand(S, "beam_row" if i % 3 else "pipe_row", x, 364.5)
        if i % 5 != 2:
            stand(S, ("pipe_row", "beam_row", "pipe_row", "beam_row")[i % 4], x, 395.5)
    for x in (2664, 2684, 2708, 2744, 2766):
        stand(S, "coil_row" if int(x) % 8 else "billet_row", x, 373.4)
    for x in (2648, 2656):
        for z in np.arange(262, 338, 9.5):
            stand(S, str(r.choice(["steel_coils", "cable_drums", "steel_coils", "crates"])), x, z, Q)
    for x, z in ((2898, 296), (2909, 296), (2920, 296), (2898, 304), (2909, 304), (2898, 344), (2909, 344), (2920, 344), (2898, 354), (2920, 354)):
        stand(S, "pipe_row" if z < 320 else "beam_row", x, z)
    for z in np.arange(366, 398, 6.4):
        for x in (2891, 2897):
            stand(S, "cable_drums", x, z, r.uniform(-0.3, 0.3))

    # Coal beside the boilers, scrap between the halls, what is left over along the fence.
    for x, z in ((2834, 98), (2846, 97), (2858, 99), (2868, 176), (2878, 186), (2838, 152)):
        stand(S, "coal_heap", x, z, r.uniform(0, 6.28), relief=3.0)
    stand(S, "tractor", 2838, 108, 2.2)
    for x, z in ((2712.5, 90), (2713, 98), (2726.5, 92), (2912, 150), (2921, 157), (2910, 164), (2922, 170), (2913, 178), (2668, 96), (2677, 92)):
        stand(S, "scrap_heap", x, z, r.uniform(0, 6.28), relief=3.0)
    for x, z in ((2926, 184), (2926, 190), (2905, 188), (2727, 142), (2727, 194), (2662, 208), (2590, 190), (2856, 210)):
        stand(S, "skip", x, z, r.choice([0.0, Q]))
    for i in range(5):
        stand(S, "car_wreck", 2908 + i * 3.1, 200 + (i % 2) * 5.5, r.uniform(-0.3, 0.3))
    for x, z, yaw in ((2641, 110, 0.0), (2641, 118, 0.0), (2641, 126, np.pi), (2642, 176, 0.0), (2690, 72, Q), (2697, 72, Q), (2740, 70, Q), (2784, 72, Q), (2791, 72, Q), (2520, 196, 0.0), (2516, 196, 0.0), (2470, 330, Q), (2470, 334, Q), (2990, 262, Q), (3040, 252, 0.0),
                      (3044, 252, 0.0), (2478, 112, 0.0), (2482, 112, 0.0)):
        stand(S, "container_pair" if x % 3 == 0 else "container", x, z, yaw)
    for x, z in ((2470, 372), (2481, 372), (2492, 372), (2470, 392), (2492, 392), (2520, 392), (3030, 372), (3042, 372), (3030, 388), (3060, 300), (3060, 312)):
        stand(S, str(r.choice(["pipe_row", "beam_row"])), x, z)
    for x, z in ((3022, 352), (3034, 348), (2966, 380), (2978, 388)):
        stand(S, "gravel_heap", x, z, r.uniform(0, 6.28), relief=3.0)

    # Cars of those who work here, in marked rows opposite the office.
    S.patch("tarmac", 2514.0, 254.0, 0.0, 17.0, 9.0)
    pad(S, 2514, 254, 18, 10)
    for i in range(12):
        for z, yaw in ((249.4, 0.0), (258.6, np.pi)):
            if r.random() < 0.7:
                stand(S, str(r.choice(["car", "car", "car", "van", "pickup"])), 2499.6 + i * 2.65, z, yaw + r.normal(0, 0.02))

    # Along the walls things pile up.
    for b in S.buildings:
        if b["place"] != "Kessler Works" or cat.B[b["type"]]["group"] != "industry" or b["type"] in ("pipe_rack", "gantry_crane", "conveyor", "chimney_a", "chimney_b"):
            continue
        c = cat.B[b["type"]]
        for side in (-1, 1):
            for v in np.arange(-c["d"] / 2 + 3, c["d"] / 2 - 2, 5.5):
                if r.random() < 0.55:
                    name = str(r.choice(["pallet_stack", "crates", "barrels", "cable_drums", "skip", "steel_coils", "barrels", "pallet_stack"]))
                    u = side * (c["w"] / 2 + ROOM[name][0 if name == "skip" else 1] + 0.9)
                    x, z = S.local(b["x"], b["z"], b["yaw"], u, v + r.uniform(-1, 1))
                    stand(S, name, float(x), float(z), b["yaw"] + (0.0 if name == "skip" else Q))


# --- The quarry -----------------------------------------------------------------------------------------

def quarry(S):
    way(S, [(-2331, -1716), (-2338, -1742), (-2354, -1772), (-2354, -1794)])
    way(S, [(-2336, -1736), (-2368, -1750), (-2388, -1758)], 1.8)
    way(S, [(-2331, -1716), (-2306, -1742), (-2284, -1760), (-2274, -1770)])
    way(S, [(-2306, -1742), (-2312, -1784), (-2322, -1808)], 1.8)
    for x, z, yaw in ((-2330, -1824, 0.1), (-2300, -1820, -0.4), (-2399, -1772, 1.5), (-2368, -1817, 0.2), (-2284, -1812, -0.6), (-2398, -1748, 1.4)):
        stand(S, "spoil_heap", x, z, yaw, relief=5.0)
    for x, z, yaw in ((-2362, -1724, 0.4), (-2369, -1731, 0.5), (-2359, -1717, 0.35), (-2376, -1738, 0.6), (-2352, -1712, 0.3)):
        stand(S, "stone_blocks", x, z, yaw, relief=2.5)
    if S.put("digger", -2349, -1802, 2.7, style=dict(wall="board_grey", roof="tin", trim=0, door=0), place="Ganton Quarry", relief=3.0):
        stand(S, "truck", -2360.5, -1797, 2.6, relief=2.5)
    for x, z, name, yaw in ((-2296, -1652, "skip", 0.4), (-2281, -1657, "barrels", 0.0), (-2277, -1662, "pallet_stack", 0.5), (-2256, -1694, "container", 0.35), (-2246, -1692, "container_pair", 0.3), (-2310, -1690, "truck", 0.6)):
        stand(S, name, x, z, yaw, relief=2.5)


# --- Sorrel End -----------------------------------------------------------------------------------------

def sorrel(S):
    """Thorns and young trees where the gardens were, thickest beside the ruins."""
    for b in [b for b in S.buildings if b["place"] == "Sorrel End" and b["type"] != "well"]:
        c = cat.B[b["type"]]
        for _ in range(15):
            a = r.uniform(0, 2 * np.pi)
            d = np.hypot(c["w"], c["d"]) / 2 + abs(r.normal(0.8, 3.0))
            x, z = b["x"] + d * np.cos(a), b["z"] + d * np.sin(a)
            S.tree(x, z, str(r.choice(["bramble", "bramble", "shrub_wild", "shrub_wild", "hawthorn", "sapling"])), r.uniform(0.7, 1.15), 1.2)
    for _ in range(90):
        a, d = r.uniform(0, 2 * np.pi), 92 * np.sqrt(r.random())
        S.tree(-2440 + d * np.cos(a), 2590 + d * np.sin(a), str(r.choice(["bramble", "shrub_wild", "sapling", "birch", "hawthorn"], p=[0.3, 0.3, 0.2, 0.08, 0.12])), r.uniform(0.6, 1.1), 1.2)


# --- Everywhere -----------------------------------------------------------------------------------------

def kerbside(S):
    """Junctions have rounded corners that the plain distance to a road does not know: signs, lamps and
    bins that ended up on the carriageway step back behind the kerb."""
    D, W, _ = paving.joined(S.net)
    moved = dropped = 0
    props = []
    for p in S.props:
        x, z = p[1], p[2]
        if p[0] in AT_KERB and sample(D, [x], [z])[0] < 0.25:
            for _ in range(24):
                e = 1.0
                g = np.array([sample(D, [x + e], [z])[0] - sample(D, [x - e], [z])[0], sample(D, [x], [z + e])[0] - sample(D, [x], [z - e])[0]])
                g /= max(np.hypot(*g), 1e-6)
                x, z = x + 0.25 * g[0], z + 0.25 * g[1]
                if sample(D, [x], [z])[0] > 0.45:
                    break
            row, col = S._cells([x], [z])
            if S.occ[row[0], col[0]] == BUILT or sample(D, [x], [z])[0] < 0.25:
                dropped += 1
                continue
            moved += 1
            p = (p[0], float(x), float(z), *p[3:])
        props.append(p)
    S.props[:] = props
    n = len(S.trees)
    S.trees[:] = [t for t in S.trees if sample(D, [t[0]], [t[1]])[0] > 0.3]
    log("street furniture moved behind the kerb", moved, "dropped", dropped, "shrubs taken off the road", n - len(S.trees))


def paint(land):
    """Land classes, once everything else is painted."""
    n = grid_noise(1 / 34, 3, seed=651)
    d = np.hypot((X + 2330) / 1.28, Z + 1774)
    lawn = land == GARDEN
    near = np.hypot(X + 2320, Z + 1740) < 165
    bare = near & lawn & ((d < 106 + 16 * n) | (np.hypot(X + 2294, (Z + 1688) / 1.2) < 34 + 16 * n))
    land[near & lawn] = ROUGH
    land[bare] = QUARRY
    s = np.hypot(X + 2440, Z - 2590)
    wild = lawn & (s < 135)
    land[wild] = np.where(s[wild] + 34 * n[wild] > 78, PLAIN, ROUGH)


def dress(S):
    S.tracks = []
    n = len(S.props)
    works(S)
    quarry(S)
    sorrel(S)
    kerbside(S)
    log("yards: props", len(S.props) - n + S.strewn[1] - S.strewn[0], "worn ways", len(S.tracks))
