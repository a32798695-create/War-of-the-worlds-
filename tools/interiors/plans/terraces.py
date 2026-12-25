"""The two kinds of terraced house: a hall with steep stairs along one party wall, two rooms one behind the other,
the kitchen in the wing at the back; upstairs two bedrooms and a bathroom. Written with the hall on the left."""
import numpy as np

import furnish
from plan import House
from ways import Turned, bay


def terrace(model, m, half, depth, door, wing, bath_x, layout, seed):
    """half: inner half width; depth: of the kit; door: its place on the hall side; wing: inner side of the kitchen;
    bath_x: where the bathroom ends."""
    h = House(model, levels=((0.0, 2.52), (2.80, 5.10)), splay=0.05)
    k = Turned(h, m)
    z0, zb = -depth / 2, depth / 2 - 2.5
    F, B, R = z0 + 0.30, zb - 0.26, half
    H0, H1 = -half, -half + 1.65                            # the hall, stairs along H0
    S = H0 + 0.80
    rise, going, n = 2.80 / 13, 0.2235, 13
    zs = F + 0.92
    zt = zs + going * (n - 1)
    zg = F + (B - F) * 0.52                                  # between the front and the back room
    open_plan = layout % 2 == 1
    # --- Ground floor
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle", cove=True)
    k.zone(hall, H0, H1, F, zs - 0.08), k.zone(hall, S, H1, zs - 0.08, zt + 0.02)
    front = h.room("front", "living", "PAPER_LIVING", "FLOOR_LIVING", space="down" if open_plan else None)
    c, br = (F + zg) / 2, 0.36
    k.zone(front, H1 + 0.10, R - br, F, zg - 0.05), k.zone(front, R - br, R, F, c - 0.68), k.zone(front, R - br, R, c + 0.68, zg - 0.05)
    if model == "terrace_b":
        front.zone([(m * x, z) for x, z in bay(0.95, z0, 2.35, 0.62, F)], top=2.42)
    back = h.room("back", "living" if not open_plan else "dining", "PAPER_LIVING" if open_plan else "PAPER_BED2", "FLOOR_LIVING", space="down" if open_plan else None)
    c2 = (zg + B) / 2
    k.zone(back, H1 + 0.10, R - br, zg + 0.05, B), k.zone(back, R - br, R, zg + 0.05, c2 - 0.62), k.zone(back, R - br, R, c2 + 0.62, B), k.zone(back, H0, H1 + 0.10, zt + 0.12, B)
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    k.zone(kitchen, wing, R, zb - 0.03, depth / 2 - 0.24, top=2.42)
    if open_plan:
        k.zone(front, 0.55, 2.05, zg - 0.05, zg + 0.05, top=2.12)
    # --- Upstairs
    h.storey = 1
    za = zs + 0.57                                           # as far as heads on the stairs allow
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    k.zone(stairs, H0, S, zs - 0.08, za + 0.10, y0=0.0, top=2.52, storey=0), k.zone(stairs, H0, S, za + 0.10, zt, y0=0.0, top=5.10, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "STAIR", space="middle")
    zl = zt + 0.92
    k.zone(landing, S, H1, za + 0.10, zt), k.zone(landing, H0, bath_x, zt, zl)
    zm = F + (B - F) * 0.51
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    k.zone(bed1, H1 + 0.10, R, F, zm - 0.05), k.zone(bed1, H0, H1 + 0.10, F, za)
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    k.zone(bed2, max(bath_x, H1) + 0.10, R, zm + 0.05, B)
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    k.zone(bath, H0, bath_x, zl + 0.10, B)
    # --- Doors and stairs
    h.fit_openings({0: m, 1: m} if model == "terrace_a" else {0: m})
    k.stairs(stairs, H0, S, zs, going, rise, n, wall=-1)
    k.rail(S, za + 0.12, S, zt - 0.05, 1)
    k.door(front, hall, H1 + 0.05, zg - 0.60, "z", hinge=1, w=0.80)
    k.door(back, hall, (S + H1) / 2, zt + 0.07, "x", hinge=1, w=0.76)
    if open_plan:
        k.door(back, kitchen, wing + 0.55, zb - 0.145, "x", hinge=-1, w=0.80, style="half")
    else:
        k.passage(back, kitchen, wing + 0.85, zb - 0.145, "x", w=1.30, h=2.10)
    k.door(bed1, landing, (S + H1) / 2, za + 0.05, "x", hinge=-1, w=0.74)
    k.door(bed2, landing, max(bath_x, H1) + 0.05, zt + 0.46, "z", hinge=-1, w=0.76) if bath_x >= H1 else k.door(bed2, landing, H1 + 0.05, zt - 0.45, "z", hinge=-1, w=0.76)
    k.door(bath, landing, H0 + 0.75, zl + 0.05, "x", hinge=-1, w=0.76)
    # --- What stands in them
    fire = lambda c, w: k.spot(R - br, c, -np.pi / 2, w)
    seed *= 10
    furnish.living(h, front, seed + 1, fire=fire(c, 1.25), tv=open_plan, lamp=("cone", "globe")[layout % 2], arms=("roll", "square")[layout % 2])
    if open_plan:
        furnish.dining(h, back, seed + 2, fire=fire(c2, 1.10), lamp="cone")
    else:
        furnish.living(h, back, seed + 2, fire=fire(c2, 1.10), tv=True, lamp="cone")
    furnish.kitchen(h, kitchen, seed + 3, style=("panel", "flat")[layout % 2], handle=("knob", "bar")[layout % 2], table=2)
    furnish.hall(h, hall, seed + 4)
    furnish.landing(h, landing, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, lamp="cone")
    furnish.bedroom(h, bed2, seed + 7, w=0.92 if layout % 2 == 0 else 1.35, duvet="DUVET_B", lamp="paper", work=layout % 2 == 0)
    furnish.bathroom(h, bath, seed + 8, bath=model == "terrace_b")
    h.curtain(front, "CURTAIN_A", wide=0.16), h.curtain(kitchen, "CURTAIN_C", wide=0.12), h.curtain(bed1, "CURTAIN_B", wide=0.16), h.curtain(bed2, "CURTAIN_B", wide=0.16), h.curtain(bath, "CURTAIN_C", wide=0.12)
    return h.build()
