"""Long farmhouse with a hearth at each end: hall and stairs in the middle."""
import numpy as np

import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("farmhouse_a", levels=((0.0, 2.55), (2.82, 5.05)), splay=0.08)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -6.46, 6.46, -3.48, 3.48
    H0, H1 = -1.25, 1.25
    zs, going, rise, n = -1.60, 0.2235, 2.82 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    S0, S1 = H0, -0.35                                       # the stairs climb along the left wall of the hall
    br = 0.42
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_KITCHEN", space="middle")
    hall.zone((H0, H1, F, zs - 0.08)).zone((S1, H1, zs - 0.08, B)) if False else hall.zone((H0, H1, F, zs - 0.08)).zone((S1, H1, zs - 0.08, zt + 0.10))
    great = h.room("great", "living", "PAPER_LIVING", "FLOOR_LIVING")
    if alt:
        great.zone((L + br, H0 - 0.10, F, B)).zone((L, L + br, F, -0.85)).zone((L, L + br, 0.85, B))
    else:
        great.zone((L + br, H0 - 0.10, F, 0.70)).zone((L, L + br, F, -0.85)).zone((L, L + br, 0.80 if False else 0.65, 0.70)) if False else great.zone((L + br, H0 - 0.10, F, 0.75)).zone((L, L + br, F, -0.80))
        side = h.room("side", "study", "PAPER_BED2", "FLOOR_LIVING")
        side.zone((L, H0 - 0.10, 0.85, B)).zone((H0 - 0.10, 0.0, zt + 0.20, B))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    if alt:
        kitchen.zone((H1 + 0.10, R, -0.10, B)).zone((0.10 if not alt else H0, H1 + 0.10, zt + 0.20, B))
        right = h.room("right", "dining", "PAPER_BED2", "FLOOR_LIVING")
        right.zone((H1 + 0.10, R, F, -0.20))
    else:
        kitchen.zone((H1 + 0.10, R - br, F, B)).zone((R - br, R, F, -0.85)).zone((R - br, R, 0.85, B)).zone((0.10, H1 + 0.10, zt + 0.20, B))
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S0, S1, zs - 0.08, za), y0=0.0, top=2.55, storey=0).zone((S0, S1, za, zt), y0=0.0, top=5.05, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    landing.zone((H0, H1, F, za)).zone((S1, H1, za, zt)).zone((H0, H1, zt, zt + 1.0))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((L, H0 - 0.10, F, 0.30))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, H0 - 0.10, 0.40, B))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((H1 + 0.10, R, F, 0.30))
    bed4 = h.room("bed4", "study" if alt else "bedroom", "PAPER_HALL", "FLOOR_BED")
    bed4.zone((H1 + 0.10, R, 0.40, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((H0, H1, zt + 1.10, B))
    h.fit_openings({0: 1, 10: 1})
    k.stairs(stairs, S0, S1, zs, going, rise, n, wall=-1)
    k.rail(S1, za + 0.05, S1, zt - 0.05), h.rail((S0, za + 0.05), (S1, za + 0.05), 1, ends=(False, False))
    if alt:
        k.door(great, hall, H0 - 0.05, -2.45, "z", hinge=-1, w=0.84, style="plank")
        k.door(right, hall, H1 + 0.05, -2.10, "z", hinge=-1, w=0.84, style="plank")
        k.door(kitchen, hall, 0.45, zt + 0.15, "x", hinge=1, w=0.82, style="plank")
        k.door(right, kitchen, 4.2, -0.15, "x", hinge=1, w=0.82, style="plank")
    else:
        k.door(great, hall, H0 - 0.05, -2.45, "z", hinge=-1, w=0.84, style="plank")
        k.door(kitchen, hall, H1 + 0.05, -2.10, "z", hinge=-1, w=0.84, style="plank")
        k.door(side, great, -3.4, 0.80, "x", hinge=1, w=0.82, style="plank")
        k.door(side, kitchen, 0.05, 2.45, "z", hinge=1, w=0.80, style="plank")
    k.door(bed1, landing, H0 - 0.05, -2.20, "z", hinge=-1, w=0.78, style="plank")
    k.door(bed3, landing, H1 + 0.05, -1.60, "z", hinge=-1, w=0.78, style="plank")
    k.door(bed2, landing, H0 - 0.05, zt + 0.50, "z", hinge=1, w=0.78, style="plank")
    k.door(bed4, landing, H1 + 0.05, zt + 0.50, "z", hinge=1, w=0.78, style="plank")
    k.door(bath, landing, 0.35, zt + 1.05, "x", hinge=1, w=0.78, style="plank")
    for r, c in ((great, 5 if alt else 4), (kitchen, 4)):
        h.beams(r, c)
    seed *= 10
    furnish.living(h, great, seed + 1, fire=(L + br, 0.0 if alt else -0.03, np.pi / 2, 1.45 if alt else 1.30), eat=0, arms=("roll", "square")[alt], lamp="cone")
    furnish.kitchen(h, kitchen, seed + 2, table=4, style="panel", handle=("knob", "bar")[alt])
    if alt:
        furnish.dining(h, right, seed + 3, n=6), h.curtain(right, "CURTAIN_A", wide=0.16)
    else:
        furnish.study(h, side, seed + 3), h.curtain(side, "CURTAIN_A", wide=0.16)
    furnish.hall(h, hall, seed + 4), furnish.landing(h, landing, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 7, w=0.92, duvet="DUVET_B", lamp="paper", work=True)
    furnish.bedroom(h, bed3, seed + 8, w=1.35, lamp="globe", duvet=("DUVET_B", "DUVET_A")[alt])
    furnish.study(h, bed4, seed + 9) if alt else furnish.bedroom(h, bed4, seed + 9, w=0.92, lamp="paper")
    furnish.bathroom(h, bath, seed + 10)
    for r, c, w in ((great, "CURTAIN_A", 0.16), (kitchen, "CURTAIN_C", 0.12), (bed1, "CURTAIN_B", 0.16), (bed3, "CURTAIN_B", 0.16), (bed2, "CURTAIN_B", 0.16)):
        h.curtain(r, c, wide=w)
    return h.build()


ALL = [lambda: rooms(0, 111), lambda: rooms(1, 112)]
