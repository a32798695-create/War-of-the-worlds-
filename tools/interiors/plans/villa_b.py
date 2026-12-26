"""Brick villa with a gabled wing: a wide hall, two rooms at the front, kitchen and garden room at the back."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("villa_b", levels=((0.0, 2.65), (2.90, 5.20)), splay=0.05)
    k = Turned(h)
    L, R, F, B = -5.2, 5.2, -3.1, 4.3
    alt = layout % 2 == 1
    S, zs, going, rise, n = -0.90, -1.90, 0.217, 2.90 / 14, 14
    zt = zs + going * (n - 1)
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle", cove=True)
    hall.zone((-2.10, 0.0, F, zs - 0.08)).zone((-2.10, S, zs - 0.08, zt + 0.12))
    front = h.room("front", "living", "PAPER_LIVING", "FLOOR_LIVING", cove=True)
    front.zone((0.90, 5.05, -4.3, F)).zone((0.10, R, F, -0.30))
    side = h.room("side", "study" if alt else "dining", "PAPER_BED2", "FLOOR_LIVING")
    side.zone((L, -2.20, F, -0.35))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile", space="back" if alt else None)
    kitchen.zone((L, -2.20, -0.25, 1.10)).zone((L, -0.75, 1.10, B))
    garden = h.room("garden", "dining" if alt else "living", "PAPER_BED1", "FLOOR_LIVING", space="back" if alt else None)
    garden.zone((0.10, R, -0.20, 1.10)).zone((-0.65, R, 1.10, B))
    if alt:
        garden.zone((-0.75, -0.65, 1.6, 3.4), top=2.15)
    h.storey = 1
    za = zs + 0.56
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S, 0.0, zs - 0.08, za), y0=0.0, top=2.65, storey=0).zone((S, 0.0, za, zt), y0=0.0, top=5.20, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "STAIR", space="middle")
    landing.zone((-2.10, 0.0, F, za)).zone((-2.10, S, za, zt)).zone((-2.10, 0.70, zt, 1.95))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((0.90, 5.05, -4.3, F)).zone((0.10, R, F, -0.10))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((0.80, R, 0.0, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-1.30, 0.70, 2.05, B))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((L, -2.20, F, -0.15))
    bed4 = h.room("bed4", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed4.zone((L, -2.20, -0.05, B)).zone((-2.20, -1.40, 2.05, B))
    h.fit_openings({0: -1})
    k.stairs(stairs, S, 0.0, zs, going, rise, n, wall=1)
    k.rail(S, za + 0.05, S, zt - 0.05), h.rail((S, za + 0.05), (0.0, za + 0.05), 1, ends=(False, False))
    k.door(front, hall, 0.05, -2.52, "z", hinge=-1, w=0.84)
    k.door(side, hall, -2.15, -1.20, "z", hinge=1, w=0.82)
    k.door(kitchen, hall, -2.15, 0.35, "z", hinge=1, w=0.80)
    k.door(garden, hall, -1.40, 1.0, "x", hinge=1, w=0.8) if False else None
    k.door(garden, front, 1.4, -0.25, "x", hinge=-1, w=0.84, style="glazed")
    if not alt:
        k.door(garden, kitchen, -0.70, 1.95, "z", hinge=-1, w=0.80, style="half")
    k.door(bed1, landing, 0.05, -2.40, "z", hinge=-1, w=0.80)
    k.door(bed2, landing, 0.75, 1.42, "z", hinge=1, w=0.80)
    k.door(bath, landing, -0.30, 2.0, "x", hinge=1, w=0.76)
    k.door(bed3, landing, -2.15, -0.95, "z", hinge=-1, w=0.78)
    k.door(bed4, landing, -2.15, 0.65, "z", hinge=1, w=0.78)
    seed *= 10
    furnish.living(h, front, seed + 1, tv=alt, lamp="arms", arms=("roll", "square")[alt])
    if alt:
        furnish.dining(h, garden, seed + 2, n=6), furnish.study(h, side, seed + 3)
    else:
        furnish.living(h, garden, seed + 2, tv=True, lamp="cone"), furnish.dining(h, side, seed + 3, n=6, lamp="globe")
    furnish.kitchen(h, kitchen, seed + 4, table=0 if alt else 4, style=("panel", "flat")[alt], handle=("knob", "bar")[alt])
    furnish.hall(h, hall, seed + 5), furnish.landing(h, landing, seed + 6)
    furnish.bedroom(h, bed1, seed + 7, w=1.50), furnish.bedroom(h, bed2, seed + 8, w=1.35, duvet="DUVET_B")
    furnish.bedroom(h, bed3, seed + 9, w=0.92, duvet="DUVET_B", lamp="paper", work=True), furnish.bedroom(h, bed4, seed + 10, w=1.35, lamp="globe")
    furnish.bathroom(h, bath, seed + 11)
    for r, c, w in ((front, "CURTAIN_A", 0.2), (side, "CURTAIN_A", 0.2), (garden, "CURTAIN_A", 0.2), (kitchen, "CURTAIN_C", 0.14), (bed1, "CURTAIN_B", 0.18), (bed2, "CURTAIN_B", 0.18), (bed3, "CURTAIN_B", 0.18), (bed4, "CURTAIN_B", 0.18), (bath, "CURTAIN_C", 0.12)):
        h.curtain(r, c, wide=w)
    return h.build()


ALL = [lambda: rooms(0, 51), lambda: rooms(1, 52)]
