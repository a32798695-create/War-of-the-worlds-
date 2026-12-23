"""Every building and structure: footprint, height, entrances, what blocks the way.

Model fronts face -Z. Footprints are centred on the origin: x in [-w/2, w/2],
z in [-d/2, d/2]. Placement (s5_places.py) and the model kit (kit/) both read this
table, so a model always matches the plot it stands on.

doors: (x, z, nx, nz) at the threshold with the outward normal. boxes: solid parts
(cx, cz, half w, half d, top) used for collision, sight lines and avoidance.
open: people can walk in."""

import math

FRONT, BACK, LEFT, RIGHT = (0, -1), (0, 1), (-1, 0), (1, 0)
B = {}


def add(name, w, d, h, group, doors=((0, FRONT),), boxes=None, people=0, open_=False, setback=(3, 7), pad=1.5):
    """doors: (offset along the wall, side) pairs; a tuple of 4 numbers is taken as is."""
    out = []
    for door in doors:
        if len(door) == 4:
            out.append(tuple(float(v) for v in door))
            continue
        o, n = door
        out.append((o if n[0] == 0 else n[0] * w / 2, o if n[1] == 0 else n[1] * d / 2, float(n[0]), float(n[1])))
    B[name] = dict(name=name, w=w, d=d, h=h, group=group, doors=out, boxes=boxes if boxes is not None else [(0, 0, w / 2, d / 2, h)], people=people,
                   open=open_, setback=setback, pad=pad)


# --- Homes ----------------------------------------------------------------------------------
add("cottage_a", 9.6, 6.6, 7.4, "home", ((-0.6, FRONT), (2.6, BACK)), people=3)
add("cottage_b", 11.4, 6.2, 6.3, "home", ((1.4, FRONT), (-3.0, BACK)), people=3)
add("cottage_c", 8.0, 8.4, 7.6, "home", ((-2.0, FRONT),), people=3)
add("terrace_a", 5.2, 9.0, 8.6, "home", ((-1.55, FRONT), (1.3, BACK)), people=4, setback=(0.2, 0.2))
add("terrace_b", 5.6, 9.4, 8.9, "home", ((1.75, FRONT), (-1.5, BACK)), people=4, setback=(2.6, 3.2))
add("semi_a", 13.6, 8.6, 8.8, "home", ((-1.6, FRONT), (1.6, FRONT), (-4.6, BACK)), people=7, setback=(4.5, 7))
add("semi_b", 12.6, 8.0, 8.9, "home", ((-5.2, FRONT), (5.2, FRONT)), people=7, setback=(4, 7))
add("villa_a", 11.6, 10.6, 9.6, "home", ((0.6, FRONT), (3.4, BACK)), people=5, setback=(6, 10))
add("villa_b", 11.0, 9.2, 9.2, "home", ((-1.2, FRONT),), people=5, setback=(6, 10))
add("bungalow_a", 12.4, 8.2, 5.6, "home", ((0.8, FRONT), (-3.6, BACK)), people=3, setback=(6, 9))
add("bungalow_b", 13.2, 9.4, 5.9, "home", ((-1.0, FRONT),), people=3, setback=(6, 9))
add("estate_a", 9.2, 7.6, 8.1, "home", ((-2.6, FRONT), (2.4, BACK)), people=4, setback=(5, 8))
add("estate_b", 8.0, 8.8, 8.3, "home", ((2.4, FRONT),), people=4, setback=(5, 8))
add("clapboard_a", 10.2, 8.6, 8.4, "home", ((-1.7, FRONT), (3.0, BACK)), people=4, setback=(5, 9))
add("clapboard_b", 7.8, 10.2, 8.8, "home", ((2.2, FRONT),), people=4, setback=(5, 9))
add("farmhouse_a", 13.6, 7.6, 8.9, "farm", ((0.0, FRONT), (4.4, BACK)), people=5)
add("farmhouse_b", 12.2, 9.0, 8.4, "farm", ((-2.0, FRONT), (3.4, BACK)), people=5)
add("flats_a", 19.0, 10.6, 11.6, "home", ((-4.6, FRONT), (4.6, FRONT)), people=26, setback=(5, 8))

# --- Shops, inns, public buildings ----------------------------------------------------------------
add("shop_a", 6.6, 11.0, 9.4, "shop", ((-1.9, FRONT),), people=2, setback=(0, 0))
add("shop_b", 7.6, 11.0, 10.6, "shop", ((0.0, FRONT),), people=2, setback=(0, 0))
add("shop_c", 11.0, 11.0, 9.8, "shop", ((-2.8, FRONT), (3.6, FRONT)), people=3, setback=(0, 0))
add("shop_d", 8.2, 10.0, 8.2, "shop", ((2.2, FRONT),), people=2, setback=(0, 0))
add("shop_e", 10.0, 12.0, 12.4, "shop", ((0.0, FRONT),), people=4, setback=(0, 0))
add("shop_f", 18.0, 14.0, 8.4, "shop", ((0.0, FRONT),), people=6, setback=(0, 1))
add("shop_g", 9.4, 9.4, 9.9, "shop", ((-3.2, FRONT),), people=3, setback=(0, 0))
add("pub_a", 14.0, 10.0, 8.6, "pub", ((-1.4, FRONT), (4.6, FRONT)), people=8, setback=(1, 2))
add("pub_b", 17.0, 11.0, 10.4, "pub", ((-4.4, FRONT), (3.8, FRONT)), people=10, setback=(0, 1))
add("town_hall", 24.0, 16.0, 21.5, "public", ((0.0, FRONT),), people=12, setback=(3, 4))
add("church", 16.0, 38.0, 35.0, "church", ((0.0, FRONT), (8.0, -7.0, 1.0, 0.0)), boxes=[(0, -14.6, 4.3, 4.4, 25.0), (0, 4.4, 8.0, 14.6, 13.0)], people=4)
add("chapel", 8.6, 16.0, 9.6, "church", ((0.0, FRONT),), people=2)
add("school", 34.0, 15.0, 9.8, "public", ((-6.0, FRONT), (9.0, FRONT)), people=20)
add("fire_station", 17.0, 13.0, 11.0, "public", ((5.6, FRONT),), people=8)
add("surgery", 14.6, 10.0, 6.2, "public", ((1.0, FRONT),), people=6)
add("workshop", 14.0, 10.0, 5.8, "shelter", ((0.0, FRONT),), boxes=[(0, 4.8, 7.0, 0.2, 5.0), (-6.85, 0, 0.15, 5.0, 5.0), (6.85, 0, 0.15, 5.0, 5.0)], people=3, open_=True)
add("filling_station", 26.0, 17.0, 5.6, "shop", ((-3.0, 0.6, 0.0, -1.0),), boxes=[(0, 4.6, 7.0, 3.6, 4.0)], people=3, open_=True)
add("rail_halt", 13.0, 6.4, 6.4, "public", ((0.0, FRONT), (0.0, BACK)), people=4)
add("bus_shelter", 4.2, 1.7, 2.6, "shelter", (), boxes=[(0, 0.75, 2.1, 0.06, 2.5)], open_=True)
add("boathouse", 7.0, 12.0, 6.0, "shelter", ((0.0, FRONT),), boxes=[(-3.35, 0, 0.12, 6.0, 4.0), (3.35, 0, 0.12, 6.0, 4.0)], open_=True)

# --- Farm buildings ------------------------------------------------------------------------------------
add("barn_a", 12.4, 22.0, 10.2, "shelter", ((0.0, FRONT),), boxes=[(-6.1, 0, 0.15, 11, 5.4), (6.1, 0, 0.15, 11, 5.4), (0, 10.9, 6.2, 0.15, 8), (-4.4, -10.9, 1.8, 0.15, 8), (4.4, -10.9, 1.8, 0.15, 8)], open_=True)
add("barn_b", 9.0, 18.0, 8.4, "farm", ((0.0, LEFT),))
add("dutch_barn", 12.0, 20.0, 8.6, "shelter", (), boxes=[(0.0, 5.6, 5.4, 4.0, 5.0)], open_=True)
add("cowshed", 8.4, 28.0, 5.4, "farm", ((0.0, FRONT),))
add("stable", 14.0, 5.2, 4.6, "farm", ((-2.0, FRONT), (3.2, FRONT)))
add("silo_a", 5.6, 5.6, 14.5, "farm", ())
add("silo_b", 4.4, 4.4, 10.4, "farm", ())
add("shed_a", 2.6, 3.2, 2.6, "yard", ())
add("shed_b", 3.6, 2.6, 2.5, "yard", ())
add("garage_a", 3.4, 6.2, 3.3, "yard", ())
add("greenhouse_a", 2.6, 4.0, 2.5, "yard", ())
add("greenhouse_b", 8.0, 24.0, 4.4, "farm", ())
add("outhouse", 3.4, 5.4, 3.6, "yard", ())
add("nissen", 9.0, 18.0, 4.7, "shelter", ((0.0, FRONT),), boxes=[(-4.4, 0, 0.2, 9.0, 2.5), (4.4, 0, 0.2, 9.0, 2.5), (0, 8.9, 4.4, 0.12, 4.4)], open_=True)

# --- Industry ----------------------------------------------------------------------------------------------
add("hall_a", 40.0, 60.0, 17.0, "industry", ((-8.0, FRONT), (12.0, FRONT)), people=20, pad=3)
add("hall_b", 26.0, 64.0, 19.0, "industry", ((0.0, FRONT),), people=16, pad=3)
add("furnace_house", 22.0, 30.0, 31.0, "industry", ((-6.0, FRONT),), people=8, pad=3)
add("warehouse_a", 18.0, 36.0, 9.6, "industry", ((-4.0, FRONT),), people=4, pad=2)
add("warehouse_b", 24.0, 40.0, 11.4, "industry", ((5.0, FRONT),), people=5, pad=2)
add("mill_a", 15.0, 32.0, 16.4, "industry", ((-3.0, FRONT),), people=5, pad=2)
add("works_office", 28.0, 11.0, 11.4, "industry", ((0.0, FRONT),), people=18, pad=2)
add("gatehouse", 5.6, 4.0, 3.9, "industry", ((0.0, FRONT),), people=2)
add("boiler_house", 14.0, 20.0, 13.0, "industry", ((3.0, FRONT),), people=3, pad=2)
add("chimney_a", 7.6, 7.6, 62.0, "industry", ())
add("chimney_b", 5.2, 5.2, 41.0, "industry", ())
add("tank_a", 18.4, 18.4, 11.4, "industry", ())
add("tank_b", 9.4, 9.4, 14.6, "industry", ())
add("gasholder", 34.0, 34.0, 21.0, "industry", ())
add("water_tower", 9.0, 9.0, 27.0, "industry", (), boxes=[(-3.1, -3.1, 0.3, 0.3, 20), (3.1, -3.1, 0.3, 0.3, 20), (-3.1, 3.1, 0.3, 0.3, 20), (3.1, 3.1, 0.3, 0.3, 20)])
add("pipe_rack", 3.2, 24.0, 7.4, "industry", (), boxes=[(-1.3, -11, 0.2, 0.2, 6), (1.3, -11, 0.2, 0.2, 6), (-1.3, 0, 0.2, 0.2, 6), (1.3, 0, 0.2, 0.2, 6), (-1.3, 11, 0.2, 0.2, 6), (1.3, 11, 0.2, 0.2, 6)])
add("conveyor", 4.0, 34.0, 15.0, "industry", (), boxes=[(0, 15.0, 1.8, 1.8, 14.0), (0, 1.0, 1.2, 0.6, 7.0)])
add("gantry_crane", 27.0, 9.0, 15.4, "industry", (), boxes=[(-12.6, 0, 0.6, 4.2, 12), (12.6, 0, 0.6, 4.2, 12)])
add("crusher", 14.0, 16.0, 17.0, "industry", ((4.0, FRONT),), people=2, pad=2)
add("hopper", 8.0, 8.0, 11.6, "industry", (), boxes=[(-3.2, -3.2, 0.4, 0.4, 5), (3.2, -3.2, 0.4, 0.4, 5), (-3.2, 3.2, 0.4, 0.4, 5), (3.2, 3.2, 0.4, 0.4, 5)])
add("powerhouse", 38.0, 14.0, 13.6, "industry", ((-10.0, FRONT), (12.0, FRONT)), people=4, pad=2)
add("substation", 30.0, 22.0, 9.0, "industry", (), boxes=[(-7, 2, 2.2, 1.8, 4.6), (1, 2, 2.2, 1.8, 4.6), (10, 6, 3.4, 2.4, 3.6)])
add("signal_box", 6.4, 4.4, 7.4, "industry", ((2.0, BACK),), people=1)

# --- Forsaken ------------------------------------------------------------------------------------------------
add("ruin_house", 9.6, 7.8, 7.0, "ruin", ((-1.0, FRONT),), boxes=[(-4.7, 0, 0.2, 3.9, 5), (4.7, 0, 0.2, 3.9, 6), (0, 3.8, 4.8, 0.2, 4), (-3.4, -3.8, 1.4, 0.2, 3), (2.4, -3.8, 2.4, 0.2, 3.4)], open_=True)
add("ruin_cottage", 9.6, 6.6, 5.4, "ruin", ((-0.6, FRONT),), boxes=[(-4.7, 0, 0.2, 3.3, 4.6), (4.7, 0, 0.2, 3.3, 5.2), (0, 3.2, 4.8, 0.2, 2.2), (-3.0, -3.2, 1.8, 0.2, 2.4), (2.6, -3.2, 2.2, 0.2, 2.0)], open_=True)
add("ruin_barn", 9.6, 17.0, 7.6, "ruin", ((0.0, FRONT),), boxes=[(-4.7, 0, 0.2, 8.5, 4), (4.7, 0, 0.2, 8.5, 4), (0, 8.4, 4.8, 0.2, 7)], open_=True)
add("boarded_house", 9.6, 7.8, 8.4, "ruin", ((-1.0, FRONT),))
add("ruin_chapel", 9.0, 18.0, 10.4, "ruin", ((0.0, FRONT),), boxes=[(-4.3, 0, 0.35, 9.0, 5), (4.3, 1.5, 0.35, 7.5, 4), (0, 8.8, 4.5, 0.35, 10), (-3.2, -8.8, 1.3, 0.35, 8), (3.2, -8.8, 1.3, 0.35, 6)], open_=True)
add("castle_keep", 15.0, 15.0, 17.0, "ruin", ((0.0, FRONT),), boxes=[(-6.4, 0, 1.1, 7.5, 15), (6.4, 0, 1.1, 7.5, 9), (0, 6.4, 7.5, 1.1, 16), (-4.6, -6.4, 2.9, 1.1, 12), (4.6, -6.4, 2.9, 1.1, 8)], open_=True)
add("castle_wall", 16.0, 3.0, 6.0, "ruin", (), boxes=[(0, 0, 8.0, 1.1, 4.6)])
add("standing_stone", 1.8, 1.2, 3.2, "ruin", ())
add("radio_mast", 6.0, 6.0, 64.0, "landmark", (), boxes=[(0, 0, 0.6, 0.6, 60)])
add("fire_tower", 5.0, 5.0, 19.0, "landmark", (), boxes=[(0, 0, 1.8, 1.8, 18)])
add("windpump", 3.6, 3.6, 13.0, "farm", (), boxes=[(0, 0, 0.7, 0.7, 12)])
add("monument", 3.4, 3.4, 6.4, "landmark", ())
add("bandstand", 7.0, 7.0, 5.6, "shelter", (), boxes=[], open_=True)
add("well", 2.2, 2.2, 2.8, "landmark", ())

# --- Country: the fair, the airfield, the lake, the woods ----------------------------------------------------
_posts = lambda x, z, n, top: [(s * x, z * (2 * i / (n - 1) - 1), 0.15, 0.15, top) for s in (-1, 1) for i in range(n)]
_ring = lambda rx, rz, n, top, gap=(): [(rx * math.sin(a), rz * math.cos(a), 0.9, 0.9, top) for i in range(n) for a in [(i + 0.5) / n * 2 * math.pi] if i not in gap]
add("big_wheel", 16.6, 7.4, 32.6, "country", (), boxes=[(0, 0, 4.6, 3.2, 1.6), (-7.6, -3.2, 0.3, 0.3, 9), (7.6, -3.2, 0.3, 0.3, 9), (-7.6, 3.2, 0.3, 0.3, 9), (7.6, 3.2, 0.3, 0.3, 9)])
add("carousel", 10.8, 10.8, 7.0, "country", (), boxes=[(0, 0, 3.6, 3.6, 6.0)])
add("big_top", 22.0, 16.0, 11.0, "shelter", ((0.0, FRONT),), boxes=_ring(10.6, 7.6, 14, 3.4, (6, 7)), open_=True)
add("helter_skelter", 6.0, 6.0, 14.4, "country", (), boxes=[(0, 0, 2.2, 2.2, 14)])
add("fair_booth", 4.4, 3.0, 3.2, "country", (), boxes=[(0, 0, 2.1, 1.4, 2.8)])
add("dodgems", 18.6, 12.6, 4.8, "shelter", (), boxes=_posts(8.8, 5.8, 3, 4.2), open_=True)
add("windmill", 7.6, 7.6, 22.0, "country", ((0.0, FRONT),), boxes=[(0, 0, 3.0, 3.0, 14)], people=1)
add("turbine", 5.4, 5.4, 64.0, "country", (), boxes=[(0, 0, 1.9, 1.9, 60)])
add("sawmill", 10.4, 24.4, 6.6, "shelter", ((0.0, FRONT),), boxes=[(4.9, 6.0, 0.15, 6.0, 4.6), (-4.9, 6.0, 0.15, 6.0, 4.6), (0, -1.75, 1.1, 7.8, 1.4)], people=3, open_=True)
add("hangar", 26.4, 30.4, 8.6, "shelter", ((0.0, FRONT),), boxes=[(-12.4, 0, 0.7, 15, 5), (12.4, 0, 0.7, 15, 5), (0, 14.9, 12, 0.2, 8), (-10.6, -14.6, 2.4, 0.2, 5), (10.6, -14.6, 2.4, 0.2, 5)], open_=True)
add("control_tower", 9.4, 8.4, 8.6, "ruin", ((2.2, FRONT),), boxes=[(0, 0, 4.2, 4.2, 8.4)])
add("lost_plane", 21.0, 17.0, 5.0, "country", (), boxes=[(0, 0, 1.2, 8.0, 3.2), (5.6, -0.4, 4.6, 1.2, 2.2), (-5.6, -0.4, 4.6, 1.2, 1.9)])
add("observatory", 9.2, 9.2, 9.2, "country", ((0.0, FRONT),), boxes=[(0, 0, 4.0, 4.0, 9)], people=2)
add("caravan", 2.3, 5.2, 2.6, "country", (), people=0)
add("grandstand", 22.4, 6.8, 6.4, "country", ())
add("barge", 4.0, 15.0, 3.9, "country", (), boxes=[(0, 0, 1.8, 7.0, 2.0)])
add("polytunnel", 5.2, 18.2, 2.7, "country", ())
add("market_cross", 3.4, 3.4, 5.6, "country", ())
add("log_deck", 11.6, 4.8, 3.2, "country", ())
add("plank_stack", 4.6, 4.4, 2.1, "country", ())
add("digger", 2.7, 7.0, 4.1, "country", (), boxes=[(0, 0.3, 1.3, 1.8, 2.8)])
add("scrap_crane", 3.3, 5.0, 13.2, "country", (), boxes=[(0, 0.4, 1.6, 2.4, 3.4)])
add("scrap_cars", 2.0, 4.2, 2.6, "country", ())
add("haycock", 3.6, 3.6, 4.4, "country", ())

NAMES = list(B)
INDEX = {n: i for i, n in enumerate(NAMES)}

# Finishes a building can wear; the index is what the game's structure shader receives.
WALL_NAMES = ["brick_red", "brick_buff", "brick_dark", "stone", "stone_dark", "render_white", "render_cream", "render_ochre", "render_grey", "render_rose", "board_white", "board_sage", "board_blue",
              "board_grey", "board_dark", "roughcast"]
ROOF_NAMES = ["slate", "clay", "clay_dark", "tile_brown", "tin"]
