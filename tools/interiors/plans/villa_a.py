"""Large brick villa: a hall one can turn round in, high rooms, a wing with a bay, five rooms upstairs."""
import numpy as np

import furnish
from plan import House
from ways import Turned, bay


def rooms(layout, seed):
    h = House("villa_a", levels=((0.0, 2.85), (3.12, 5.45)), splay=0.05)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B, W1, WF = -5.50, 5.50, -3.50, 5.02, -1.70, -5.00
    zs, going, rise, n = -1.62, 0.2235, 3.12 / 15, 15
    zt = zs + going * (n - 1)
    za = zs + 0.56
    S0, S1 = -1.10, -0.18                                    # the stairs along the wall to the wing
    H1 = 1.75
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle", cove=True)
    hall.zone((S0, H1, F, zs - 0.08)).zone((S1, H1, zs - 0.08, 1.05))
    wing = h.room("wing", "living", "PAPER_LIVING", "FLOOR_LIVING", cove=True)
    br = 0.38
    c = -1.70
    wing.zone((L + br, W1, WF, 0.30)).zone((L, L + br, WF, c - 0.75)).zone((L, L + br, c + 0.75, 0.30)).zone(bay(-3.6, -5.3, 2.9, 0.6, WF), top=2.60)
    right = h.room("right", "dining" if not alt else "study", "PAPER_BED2", "FLOOR_LIVING", cove=True)
    right.zone((H1 + 0.10, R, F, 0.70))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    garden = h.room("garden", "living" if not alt else "dining", "PAPER_BED1", "FLOOR_LIVING", cove=True)
    if alt:
        kitchen.zone((L, -1.25, 0.40, B))
        garden.zone((-1.15, R, 1.55 if False else 1.62, B)).zone((H1 + 0.10, R, 0.80, 1.62))
    else:
        kitchen.zone((1.45, R, 1.15, B)).zone((H1 + 0.10, R, 0.80, 1.15))
        garden.zone((L, 1.35, 1.62, B)).zone((L, -1.25, 0.40, 1.62))
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S0, S1, zs - 0.08, za), y0=0.0, top=2.85, storey=0).zone((S0, S1, za, zt), y0=0.0, top=5.45, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle", cove=True)
    zl = zt + 1.05
    landing.zone((S0, H1, F, za)).zone((S1, H1, za, zt)).zone((-1.30, H1, zt, zl))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED", cove=True)
    bed1.zone((L, W1, WF, 0.10))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((H1 + 0.10, R, F, 0.90))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-1.30, H1, zl + 0.10, B))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((L, -1.40, 0.20, B))
    bed4 = h.room("bed4", "study" if alt else "bedroom", "PAPER_HALL", "FLOOR_BED")
    bed4.zone((1.85, R, 1.00, B))
    h.fit_openings({0: 1, 4: 1})
    k.stairs(stairs, S0, S1, zs, going, rise, n, wall=-1)
    k.rail(S1, za + 0.05, S1, zt - 0.05), h.rail((S0, za + 0.05), (S1, za + 0.05), 1, ends=(False, False))
    k.door(wing, hall, (W1 + S0) / 2, -2.40, "z", hinge=-1, w=0.86)
    k.door(right, hall, H1 + 0.05, -1.60, "z", hinge=1, w=0.86)
    if alt:
        k.door(garden, hall, 0.75, 1.33, "x", hinge=1, w=0.86, style="glazed"), k.door(kitchen, garden, -1.20, 2.60, "z", hinge=-1, w=0.82, style="half"), k.door(wing, kitchen, -3.6, 0.35, "x", hinge=-1, w=0.84)
    else:
        k.door(garden, hall, 0.60, 1.33, "x", hinge=1, w=0.86, style="glazed"), k.door(kitchen, garden, 1.40, 2.40, "z", hinge=-1, w=0.82, style="half"), k.door(right, kitchen, 3.4, 0.75, "x", hinge=1, w=0.82)
        k.door(wing, garden, -3.6, 0.35, "x", hinge=-1, w=0.84)
    k.door(bed1, landing, (W1 + S0) / 2, -2.30, "z", hinge=-1, w=0.78)
    k.door(bath, landing, 0.20, zl + 0.05, "x", hinge=1, w=0.78)
    k.door(bed2, landing, H1 + 0.05, 0.10, "z", hinge=-1, w=0.78)
    k.door(bed3, landing, -1.35, zt + 0.505, "z", hinge=1, w=0.78)
    k.door(bed4, landing, 1.80, zt + 0.52, "z", hinge=1, w=0.78)
    seed *= 10
    fire = (L + br, c, np.pi / 2, 1.30)
    furnish.living(h, wing, seed + 1, fire=fire, tv=alt, lamp="arms", arms=("roll", "square")[alt])
    if alt:
        furnish.study(h, right, seed + 2), furnish.dining(h, garden, seed + 3, n=6, lamp="globe")
    else:
        furnish.dining(h, right, seed + 2, n=6, lamp="cone"), furnish.living(h, garden, seed + 3, tv=True, lamp="globe", arms="square")
    furnish.kitchen(h, kitchen, seed + 4, table=4, style=("panel", "flat")[alt], handle=("knob", "bar")[alt])
    furnish.hall(h, hall, seed + 5), furnish.landing(h, landing, seed + 6)
    furnish.bedroom(h, bed1, seed + 7, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 8, w=1.50, duvet=("DUVET_B", "DUVET_A")[alt], lamp="globe")
    furnish.bedroom(h, bed3, seed + 9, w=1.35, lamp="paper", work=True), furnish.study(h, bed4, seed + 10) if alt else furnish.bedroom(h, bed4, seed + 10, w=0.92, duvet="DUVET_B", lamp="paper")
    furnish.bathroom(h, bath, seed + 11)
    for r, c_, w in ((wing, "CURTAIN_A", 0.12), (right, "CURTAIN_A", 0.18), (garden, "CURTAIN_A", 0.18), (kitchen, "CURTAIN_C", 0.12), (bed1, "CURTAIN_B", 0.16), (bed2, "CURTAIN_B", 0.16), (bed4, "CURTAIN_B", 0.16)):
        h.curtain(r, c_, wide=w)
    return h.build()


ALL = [lambda: rooms(0, 101), lambda: rooms(1, 102)]
