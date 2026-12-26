"""Cottage with its gable to the street: a broad entrance, rooms under the slopes upstairs."""
import numpy as np

import furnish
from plan import House
from ways import Turned, gable


def rooms(layout, seed):
    h = House("cottage_c", levels=((0.0, 2.40), (2.65, 4.85)), splay=0.07)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -3.74, 3.74, -3.92, 3.94
    S, E = -1.85, -1.00                                      # the stairs climb beside the wall in the middle
    zs, going, rise, n = F + 1.30, 0.2235, 2.65 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    roof = gable(-4.0, 4.0, 3.9, 3.35, 0.20, 4.85)
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_KITCHEN", space="middle")
    zh = 0.55 if alt else zt + 0.98
    hall.zone((L, E, F, zs - 0.08)).zone((L, S, zs - 0.08, zt + 0.02)).zone((L if not alt else -2.85, E, zt + 0.02, zh) if not alt else (L, E, zt + 0.02, zh))
    front = h.room("front", "kitchen" if alt else "living", "WALL_KITCHEN" if alt else "PAPER_LIVING", "FLOOR_KITCHEN" if alt else "FLOOR_LIVING", skirting="tile" if alt else "plain")
    back = h.room("back", "living" if alt else "kitchen", "PAPER_LIVING" if alt else "WALL_KITCHEN", "FLOOR_LIVING" if alt else "FLOOR_KITCHEN", skirting="plain" if alt else "tile")
    if alt:
        front.zone((E + 0.10, R, F, zh))
        br = 0.36                                            # hearth in the middle of the back wall
        back.zone((L, R, zh + 0.10, B - br)).zone((L, -0.70, B - br, B)).zone((0.70, R, B - br, B))
        fire = (0.0, B - br, np.pi, 1.30)
    else:
        front.zone((E + 0.10, R, F, 1.00))
        back.zone((L, 0.35, zh + 0.10, B))
        dining = h.room("dining", "dining", "PAPER_BED2", "FLOOR_LIVING")
        dining.zone((0.45, R, zh + 0.10, B)) if zh > 1.0 else dining.zone((0.45, R, 1.10, B))
        fire = None
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S, E, zs - 0.08, za), y0=0.0, top=2.40, storey=0).zone((S, E, za, zt), y0=0.0, top=4.85, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    zl = 1.85
    landing.zone((-2.85, S, za + 0.55, zt), top=roof).zone((-2.85, E, zt, zl), top=roof)
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", skirting=None)
    bath.zone((-3.30, E, F, za - 0.10), top=roof).zone((-3.30, S, za - 0.10, za + 0.45), top=roof)
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((E + 0.10, 3.30, F, 0.88), top=roof)
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((E + 0.10, 3.30, 0.98, B), top=roof)
    store = h.room("store", "study" if alt else "store", "PAPER_LIVING" if alt else "WALL_OTHER", "FLOOR_BED")
    store.zone((-3.30, E, zl + 0.10, B), top=roof)
    h.fit_openings({0: 1})
    k.stairs(stairs, S, E, zs, going, rise, n, wall=1)
    k.rail(S, za + 0.60, S, zt - 0.05), h.rail((S, za + 0.05), (E, za + 0.05), 1, ends=(False, False)) if False else None
    k.door(front, hall, E + 0.05, zs - 0.60, "z", hinge=-1, w=0.80, style="plank")
    if alt:
        k.door(back, hall, -2.75, zh + 0.05, "x", hinge=-1, w=0.80, style="plank")
        k.door(back, front, 1.60, zh + 0.05, "x", hinge=1, w=0.80, style="plank")
    else:
        k.door(back, hall, -1.60, zh + 0.05, "x", hinge=-1, w=0.80, style="plank")
        k.door(dining, back, 0.40, 2.20, "z", hinge=1, w=0.80, style="plank")
        k.door(dining, front, 2.40, 1.05, "x", hinge=1, w=0.80, style="plank")
    k.door(bath, landing, -2.35, za + 0.50, "x", hinge=-1, w=0.76, h=1.90, style="plank")
    k.door(bed1, landing, E + 0.05, 0.42, "z", hinge=-1, w=0.76, style="plank")
    k.door(bed2, landing, E + 0.05, 1.44, "z", hinge=1, w=0.76, style="plank")
    k.door(store, landing, -1.55, zl + 0.05, "x", hinge=1, w=0.74, style="plank")
    seed *= 10
    if alt:
        furnish.kitchen(h, front, seed + 1, table=4, style="flat", handle="bar"), furnish.living(h, back, seed + 2, fire=fire, arms="square", lamp="globe")
    else:
        furnish.living(h, front, seed + 1, lamp="cone"), furnish.kitchen(h, back, seed + 2, table=0, style="panel"), furnish.dining(h, dining, seed + 3, n=4)
    furnish.hall(h, hall, seed + 4), furnish.landing(h, landing, seed + 5)
    furnish.bathroom(h, bath, seed + 6, bath=False)
    furnish.bedroom(h, bed1, seed + 7, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 8, w=(1.35, 0.92)[alt], duvet=("DUVET_B", "DUVET_A")[alt], lamp="paper", work=alt)
    (furnish.study if alt else furnish.store)(h, store, seed + 9)
    h.curtain(front, "CURTAIN_C" if alt else "CURTAIN_A", wide=0.14), h.curtain(back, "CURTAIN_A" if alt else "CURTAIN_C", wide=0.14)
    h.curtain(bed1, "CURTAIN_B", wide=0.14), h.curtain(bed2, "CURTAIN_B", wide=0.14), h.curtain(bath, "CURTAIN_C", wide=0.10)
    return h.build()


ALL = [lambda: rooms(0, 71), lambda: rooms(1, 72)]
