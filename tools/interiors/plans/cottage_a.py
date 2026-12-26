"""Stone cottage with two dormers: a room on either side of the hall, stairs in the middle, bedrooms under the roof."""
import numpy as np

import furnish
from plan import House


def slopes(z0, z1, eaves, rise, thick, flat):
    """Planes of a ceiling under a roof with its ridge along x."""
    s = rise / ((z1 - z0) / 2)
    drop = thick * np.sqrt(1 + s * s)
    return [(0.0, s, eaves - s * z0 - drop), (0.0, -s, eaves + s * z1 - drop), (0.0, 0.0, flat)]


def rooms(left, right, breast=False):
    """What both layouts have in common. left, right: kind of the room on that side; breast: a chimney on the right too."""
    h = House("cottage_a", levels=((0.0, 2.42), (2.75, 5.0)), splay=0.05)
    L, R, F, B = -4.42, 4.42, -2.92, 2.92
    look = dict(living=("PAPER_LIVING", "FLOOR_LIVING", "plain"), kitchen=("WALL_KITCHEN", "FLOOR_KITCHEN", "tile"))
    def room(kind):
        paper, floor, skirting = look[kind]
        return h.room(kind, kind, paper, floor, skirting=skirting)
    # --- Ground floor
    one = room(left)
    one.zone((L, -1.35, F, -0.78)).zone((L + 0.42, -1.35, -0.78, 0.78)).zone((L, -1.72, 0.78, B))
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle")
    hall.zone((-1.25, 0.0, F, 0.95)).zone((0.0, 0.85, F, -1.95))
    two = room(right)
    if breast:
        two.zone((0.95, R - 0.42, F, B)).zone((R - 0.42, R, F, -0.74)).zone((R - 0.42, R, 0.74, B))
    else:
        two.zone((0.95, R, F, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-1.62, 0.85, 1.05, B))
    # --- Under the roof
    h.storey = 1
    roof = slopes(-3.3, 3.3, 3.55, 3.05, 0.16, 5.0)
    knee = 2.72
    stair = h.room("stairs", "stairs", "PAPER_HALL", "FLOOR_HALL", space="middle")
    stair.zone((0.0, 0.85, -1.95, 0.75), y0=0.0, top=roof, floor=True, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "STAIR", space="middle")
    landing.zone((-1.25, 0.0, -knee, 2.3), top=roof).zone((0.0, 0.85, 0.75, 2.3), top=roof).zone((0.0, 0.85, -knee, -1.95), top=roof)
    slope = roof[0]
    dormer = lambda room, x: room.zone((x - 0.56, x + 0.56, -2.88, -knee), top=4.48).zone((x - 0.56, x + 0.56, -knee, (4.48 - slope[2]) / slope[1]), top=4.48)
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    zc = (4.48 - slope[2]) / slope[1]
    for a, b in ((L, -2.96), (-1.84, -1.35)):
        bed1.zone((a, b, -knee, zc), top=roof)
    dormer(bed1, -2.4)
    bed1.zone((L, -1.35, zc, -0.45), top=roof).zone((L + 0.34, -1.35, -0.45, 0.45), top=roof).zone((L, -1.35, 0.45, knee), top=roof)
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    for a, b in ((0.95, 1.34), (2.46, R)):
        bed2.zone((a, b, -knee, zc), top=roof)
    dormer(bed2, 1.9)
    bed2.zone((0.95, R, zc, -0.42), top=roof).zone((0.95, R - 0.34, -0.42, 0.42), top=roof).zone((0.95, R, 0.42, knee), top=roof)
    # --- Doors and stairs
    h.fit_openings({1: -1})
    h.stairs(stair, 0.85, -1.87, np.pi, 0.85, 0.22, 2.75 / 13, 13, left="wall", right="open")
    h.rail((0.0, -1.95), (0.0, 0.70), 1)
    h.rail((0.02, -1.95), (0.85, -1.95), 1, ends=(False, False))
    h.door(one, hall, -1.30, -0.30, "z", w=0.80, hinge=-1, style="plank")
    h.door(two, hall, 0.90, -2.42, "z", w=0.82, hinge=1, style="plank")
    h.door(bath, hall, -0.60, 1.0, "x", w=0.78, hinge=1, style="plank")
    h.door(bed1, landing, -1.30, 0.02, "z", w=0.80, hinge=1, style="plank")
    h.door(bed2, landing, 0.90, 1.28, "z", hinge=1, style="plank", w=0.78)
    return h, one, two, hall, bath, landing, bed1, bed2, L, R, F, B


def first():
    """The living room at the chimney, the kitchen at the garden door. Placed by hand."""
    h, living, kitchen, hall, bath, landing, bed1, bed2, L, R, F, B = rooms("living", "kitchen")
    # --- Living room: fire on the gable wall, sofa facing it
    fire = living.on("L", 0.0, "fireplace", gap=0.42, style="stove", w=1.26)
    fire.on("mantel_clock", 0.05, 0.09), fire.on("candlesticks", -0.42, 0.09), fire.on("photo", 0.44, 0.10, 0.2, cell=9), fire.on("ornament", 0.60, 0.08, 0.5, kind="bird")
    living.on("L", 0.0, "picture", gap=0.42, y=0.30, w=0.62, h=0.46, sheet="PAINTINGS", cell=0, mount=0)
    living.put("rug", -2.75, 0.05, np.pi / 2, w=1.35, l=1.95)
    living.on("B", -2.68, "sofa", gap=0.05, w=1.72, seats=2, throw=True)
    living.put("wingchair", -3.72, -1.42, 0.75), living.put("log_basket", -3.72, 1.02, 0.4), living.put("fire_irons", -3.80, 0.74)
    living.put("coffee_table", -2.72, 1.30, 0.0, w=0.92, d=0.48).on("magazines", 0.22, 0.02)
    s = living.on("R", -1.62, "bookcase", w=0.80, h=1.82)
    d = living.on("F", -3.0, "sideboard", w=1.25, h=0.76, d=0.42)
    d.on("radio", -0.38, 0.22, 0.15), d.on("plant", 0.42, 0.20, kind="geranium"), d.on("ornament", 0.10, 0.18, kind="ship")
    t = living.put("tv_stand", -4.10, 1.98, 1.05, w=0.80)
    t.on("television", 0.0, 0.02)
    living.on("F", -1.62, "side_table", gap=0.02, w=0.40, d=0.36).on("table_lamp", 0.0, 0.18, style="vase")
    living.on("R", 1.45, "picture", gap=0.37, w=0.34, h=0.42, cell=3), living.on("R", 1.95, "picture", gap=0.37, w=0.34, h=0.42, cell=8)
    living.hang(-2.85, -0.2, style="cone", drop=0.30), living.on("R", -0.80, "switch"), living.on("B", -4.05, "socket")
    h.beams(living, 4)
    # --- Hall
    hall.on("L", -1.75, "coats", w=0.80, n=3), hall.on("L", -1.70, "boots", gap=0.03), hall.put("doormat", -0.6, -2.55)
    c = hall.on("L", 0.52, "console", w=0.62, d=0.26, h=0.76)
    c.on("telephone", -0.12, 0.13), c.on("keys", 0.20, 0.13), hall.on("L", 0.52, "wall_mirror", w=0.40, h=0.52, y=0.05)
    hall.on("L", -1.12, "umbrella_stand", gap=0.15), hall.hang(-0.62, -1.0, "ceiling_light", style="dish"), hall.on("L", -0.84, "switch"), hall.on("F", 0.42, "meter_box")
    # --- Kitchen: a run under the front window, the range on the gable wall, a table to eat at
    kitchen.put("run", R, F, -np.pi / 2, units=(("corner", 0.6), ("doors", 0.45), ("cooker", 0.6), ("open_doors", 0.5)), right=True, left=False)
    kitchen.put("run", 1.65, F, 0.0, units=(("washer", 0.60), ("sink", 1.0), ("drawers", 0.56)), splash=None, right=False)
    kitchen.put("draining_rack", 3.05, F + 0.30, 0.0, 0.905), kitchen.put("toaster", R - 0.22, F + 1.30 - 0.52, -1.2, 0.90)
    kitchen.put("wall_units", R, F + 0.62, -np.pi / 2, units=(0.45,)), kitchen.put("hood", R, F + 1.36, -np.pi / 2), kitchen.put("shelf", R, F + 1.96, -np.pi / 2, w=0.58, seed=2)
    kitchen.on("R", 0.02, "fridge", gap=0.02, h=1.45)
    kitchen.on("L", 0.35, "dresser", w=1.15)
    tb = kitchen.put("table", 2.55, 1.05, 0.0, w=1.25, d=0.78)
    tb.on("fruit", 0.05, 0.02), tb.on("place_setting", -0.30, 0.16, food=True), tb.on("newspaper", 0.36, 0.16, 0.2), tb.on("teapot", -0.12, -0.12, 0.6)
    kitchen.put("chair", 2.22, 1.92, np.pi, style="ladder"), kitchen.put("chair", 2.92, 1.75, np.pi + 0.35, style="ladder"), kitchen.put("chair", 2.35, 0.14, 0.05, style="ladder")
    kitchen.on("R", 1.62, "wall_clock", face=1), kitchen.on("R", 1.62, "radiator", w=0.8), kitchen.on("B", 1.45, "calendar"), kitchen.on("B", 3.75, "broom"), kitchen.put("pet_basket", 3.85, 2.55, -2.2), kitchen.on("L", -1.35, "pinboard")
    kitchen.hang(2.55, 1.0, style="enamel", drop=0.62), kitchen.hang(2.6, -1.6, "ceiling_light", style="dish"), kitchen.on("L", -1.86, "switch"), kitchen.on("B", 1.95, "switch")
    # --- Bathroom under the landing
    bath.on("R", 1.99, "bath", l=1.70, w=0.70), bath.on("L", 1.62, "toilet"), bath.on("L", 2.38, "basin"), bath.on("L", 2.38, "wall_mirror", w=0.38, h=0.50, y=0.0)
    bath.put("bathmat", -0.35, 2.02, np.pi / 2), bath.on("F", -0.02, "towel_rail", w=0.45), bath.hang(-0.45, 1.95, "ceiling_light", style="dish")
    # --- Landing
    landing.on("L", -1.55, "chest", w=0.72, h=0.80, d=0.36, rows=3).on("plant", 0.18, 0.18, kind="spider"), landing.hang(-0.62, 0.0, style="cone", drop=0.32), landing.on("L", -0.36, "switch"), landing.on("L", 1.25, "picture", w=0.30, h=0.38, cell=5)
    # --- Bedrooms
    bed1.on("B", -3.05, "bed", gap=0.02, w=1.40, style="iron", duvet="DUVET_A")
    bed1.on("B", -4.08, "bedside").on("table_lamp", 0.02, 0.2, style="ball")
    bs = bed1.on("B", -2.00, "bedside")
    bs.on("alarm_clock", 0.06, 0.24), bs.on("open_book", -0.06, 0.16, 0.3)
    bed1.on("L", -1.35, "chest", w=0.86, h=0.92).on("photo", -0.2, 0.2, cell=2), bed1.on("R", -1.45, "wardrobe", w=1.0, h=1.88, d=0.54)
    bed1.put("rug", -2.5, -0.35, np.pi / 2, w=1.0, l=1.5, code="RUG_B"), bed1.put("chair", -2.4, -2.45, 0.2, style="spindle", code="WOOD_B"), bed1.put("clothes", -2.38, -2.22, 0.4, 0.46)
    bed1.on("L", -1.35, "wall_mirror", w=0.42, h=0.56, y=0.05), bed1.hang(-2.85, 0.0, style="cone", drop=0.28), bed1.on("R", 0.76, "switch"), bed1.put("slippers", -2.0, 0.7, 2.6)
    bed2.on("B", 2.42, "bed", gap=0.02, w=0.92, style="slat", duvet="DUVET_B", unmade=True)
    q = bed2.on("B", 3.14, "bedside")
    q.on("table_lamp", 0.0, 0.2, style="wood"), bed2.on("R", -1.35, "desk", w=1.10), bed2.put("chair", 3.55, -1.32, np.pi / 2, style="slat", code="WOOD_B")
    bed2.on("R", 1.30, "wardrobe", w=0.92, h=1.70, d=0.52), bed2.on("L", -1.5, "bookcase", w=0.70, h=1.30, full=0.95), bed2.put("rug", 2.35, -0.45, 0.0, w=1.1, l=1.5, code="RUG_B")
    bed2.on("L", 0.0, "picture", w=0.42, h=0.52, cell=4), bed2.hang(2.6, 0.0, style="paper", drop=0.25), bed2.on("L", 0.76, "switch"), bed2.put("suitcase", 3.9, -2.5, 0.0)
    # --- Curtains
    h.curtain(living, "CURTAIN_A"), h.curtain(kitchen, "CURTAIN_C", drop=None, wide=0.14), h.curtain(bed1, "CURTAIN_B", wide=0.0), h.curtain(bed2, "CURTAIN_B", wide=0.0), h.curtain(bath, "CURTAIN_C", wide=0.12)
    return h.build()


def second(seed=610):
    """Lived in the other way round: a kitchen to eat in at the chimney, the living room at the garden door."""
    h, kitchen, living, hall, bath, landing, bed1, bed2, L, R, F, B = rooms("kitchen", "living", True)
    furnish.kitchen(h, kitchen, seed + 1, table=4, style="flat", handle="bar", chairs="spindle", lamp="globe")
    furnish.living(h, living, seed + 2, fire=(R - 0.42, 0.0, -np.pi / 2, 1.22), lamp="globe", arms="square", fire_style="tiled", coffee="glass")
    h.beams(kitchen, 4), h.beams(living, 4)
    furnish.hall(h, hall, seed + 3), furnish.landing(h, landing, seed + 4)
    furnish.bathroom(h, bath, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, style="padded", duvet="DUVET_B", lamp="globe")
    furnish.bedroom(h, bed2, seed + 7, w=1.35, style="slat", duvet="DUVET_A", lamp="paper", work=True)
    h.curtain(living, "CURTAIN_A"), h.curtain(kitchen, "CURTAIN_C", wide=0.14), h.curtain(bed1, "CURTAIN_B", wide=0.0), h.curtain(bed2, "CURTAIN_B", wide=0.0), h.curtain(bath, "CURTAIN_C", wide=0.12)
    return h.build()


ALL = [second, first]
