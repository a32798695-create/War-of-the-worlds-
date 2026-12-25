"""House of the seventies with its gable to the street: stairs at the outer wall, a large landing, four small rooms up."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("estate_b", levels=((0.0, 2.42), (2.70, 4.90)), splay=0.05)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -3.74, 3.74, -4.14, 4.16
    H0, S = 1.45, 2.90
    zs, going, rise, n = -3.02, 0.2235, 2.70 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle")
    hall.zone((H0, R, F, zs - 0.08)).zone((H0, S, zs - 0.08, zt + 0.02))
    living = h.room("living", "living", "PAPER_LIVING", "FLOOR_LIVING", space="down" if alt else None)
    living.zone((L, H0 - 0.10, F, 0.10))
    dining = h.room("dining", "dining", "PAPER_LIVING" if alt else "PAPER_BED2", "FLOOR_LIVING", space="down")
    dining.zone((L, 0.05, 0.20, B))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile", space=None if alt else "down")
    kitchen.zone((0.15, R, 0.20, B)).zone((H0, R, zt + 0.12, 0.20))
    if alt:
        dining.zone((-2.90, -1.10, 0.10, 0.20), top=2.12)
    else:
        kitchen.zone((0.05, 0.15, 1.3, 2.9), top=2.12)
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S, R, zs - 0.08, za), y0=0.0, top=2.42, storey=0).zone((S, R, za, zt), y0=0.0, top=4.90, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    zl = 0.80
    landing.zone((0.65, S, za + 0.10, zt)).zone((-0.80, R, zt, zl)).zone((-0.80, 0.65, -1.15, zt))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((L, 0.55, F, -1.25))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, -0.05, zl + 0.10, B))
    bed3 = h.room("bed3", "bedroom" if not alt else "study", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((0.65, R, F, za))
    bed4 = h.room("bed4", "bedroom", "PAPER_HALL", "FLOOR_BED")
    bed4.zone((0.05, R, zl + 0.10, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((L, -0.90, -1.15, zl))
    h.fit_openings({0: -1, 5: 1})
    k.stairs(stairs, S, R, zs, going, rise, n, wall=1)
    k.rail(S, za + 0.12, S, zt - 0.05)
    k.door(living, hall, H0 - 0.05, -1.35, "z", hinge=1, w=0.80, style="flush")
    k.door(kitchen, hall, 2.10, zt + 0.07, "x", hinge=1, w=0.80, style="flush")
    if alt:
        k.door(dining, kitchen, 0.10, 1.85, "z", hinge=1, w=0.80, style="half")
    else:
        k.door(dining, living, -1.60, 0.15, "x", hinge=-1, w=0.80, style="glazed")
    k.door(bed1, landing, 0.60, -1.85, "z", hinge=1, w=0.76, style="flush")
    k.door(bed3, landing, 1.75, za + 0.05, "x", hinge=1, w=0.76, style="flush")
    k.door(bath, landing, -0.85, -0.55, "z", hinge=-1, w=0.76, style="flush")
    k.door(bed2, landing, -0.42, zl + 0.05, "x", hinge=-1, w=0.72, style="flush")
    k.door(bed4, landing, 1.90, zl + 0.05, "x", hinge=1, w=0.76, style="flush")
    seed *= 10
    furnish.living(h, living, seed + 1, arms=("square", "roll")[alt], lamp=("paper", "arms")[alt])
    furnish.dining(h, dining, seed + 2, n=(4, 6)[alt], lamp="cone")
    furnish.kitchen(h, kitchen, seed + 3, table=0 if not alt else 2, style=("flat", "panel")[alt], handle=("bar", "knob")[alt])
    furnish.hall(h, hall, seed + 4), furnish.landing(h, landing, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 7, w=1.35, lamp="globe", duvet="DUVET_B")
    furnish.study(h, bed3, seed + 8) if alt else furnish.bedroom(h, bed3, seed + 8, w=0.92, lamp="paper")
    furnish.bedroom(h, bed4, seed + 9, w=0.92, lamp="paper", work=True)
    furnish.bathroom(h, bath, seed + 10)
    h.curtain(living, "CURTAIN_A", wide=0.16), h.curtain(dining, "CURTAIN_A", wide=0.16), h.curtain(kitchen, "CURTAIN_C", wide=0.12)
    for r in (bed1, bed2, bed3, bed4):
        h.curtain(r, "CURTAIN_B", wide=0.14)
    return h.build()


ALL = [lambda: rooms(0, 85), lambda: rooms(1, 86)]
