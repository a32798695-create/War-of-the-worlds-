"""Stone farmhouse with a wing to the yard: a long kitchen in the wing, the good room at the gable."""
import numpy as np

import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("farmhouse_b", levels=((0.0, 2.42), (2.70, 4.65)), splay=0.09)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -5.76, 5.76, -1.56, 4.16
    W0, W1, WF = 1.24, 5.56, -4.16
    br = 0.42
    # The front door leads into a hall between the good room and the kitchen; the stairs climb to the back.
    H0, H1 = -2.80, -0.30
    zs, going, rise, n = -0.55, 0.2235, 2.70 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    S0, S1 = -1.18, H1
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_KITCHEN", space="middle")
    hall.zone((H0, H1, F, zs - 0.08)).zone((H0, S0, zs - 0.08, zt + 0.10))
    good = h.room("good", "living", "PAPER_LIVING", "FLOOR_LIVING")
    c = 1.30
    back = h.room("back", "store", "WALL_OTHER", "FLOOR_KITCHEN", skirting="tile")
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    good.zone((L + br, H0 - 0.10, F, B)).zone((L, L + br, F, c - 0.82)).zone((L, L + br, c + 0.82, B))
    back.zone((H0, 1.40, zt + 0.20, B)) if False else back.zone((H0, H1, zt + 0.20, B))
    if alt:
        kitchen.zone((H1 + 0.10, R, 0.90, B))
        wing = h.room("wing", "dining", "PAPER_BED2", "FLOOR_LIVING")
        wing.zone((W0, W1, WF, F)).zone((H1 + 0.10, R, F, 0.80))
    else:
        kitchen.zone((W0, W1, WF, F)).zone((H1 + 0.10, R, F, 0.80))
        wing = h.room("wing", "living", "PAPER_BED2", "FLOOR_LIVING")
        wing.zone((H1 + 0.10, R, 0.90, B))
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S0, S1, zs - 0.08, za), y0=0.0, top=2.42, storey=0).zone((S0, S1, za, zt), y0=0.0, top=4.65, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    landing.zone((-2.10, S0, za - 0.95, zt)).zone((S0, H1, za - 0.95, za)).zone((-2.10, 0.35, zt, zt + 0.95))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((L, -2.20, F, 1.35)).zone((-2.20, H1, F, za - 1.05)) if False else bed1.zone((L, -2.20, F, 1.55))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, -2.20, 1.65, B))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((W0, W1, WF, F)).zone((-0.20, R, F, 1.40))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((0.45, 3.30, 1.50, B))
    h.fit_openings({0: 1, 4: 1})
    k.stairs(stairs, S0, S1, zs, going, rise, n, wall=1)
    k.rail(S0, za + 0.05, S0, zt - 0.05), h.rail((S0, za + 0.05), (S1, za + 0.05), 1, ends=(False, False))
    k.door(good, hall, H0 - 0.05, -0.55, "z", hinge=1, w=0.84, style="plank")
    k.door(back, hall, -2.10, zt + 0.15, "x", hinge=-1, w=0.80, style="plank")
    front_right = wing if alt else kitchen
    k.door(front_right, hall, H1 + 0.05, F + 0.48, "z", hinge=-1, w=0.78, style="plank")
    k.door(kitchen, wing, 2.4, 0.85, "x", hinge=1, w=0.82, style="plank")
    k.door(back, kitchen if alt else wing, H1 + 0.05, 3.20, "z", hinge=1, w=0.80, style="plank")
    k.door(bed1, landing, -2.15, 0.10, "z", hinge=1, w=0.78, style="plank")
    k.door(bed2, landing, -2.15, zt + 0.47, "z", hinge=1, w=0.78, style="plank")
    k.door(bed3, landing, H1 + 0.05, -0.45, "z", hinge=1, w=0.76, style="plank")
    k.door(bath, landing, 0.40, zt + 0.47, "z", hinge=1, w=0.78, style="plank")
    h.beams(good, 5), h.beams(kitchen, 4)
    seed *= 10
    furnish.living(h, good, seed + 1, fire=(L + br, c, np.pi / 2, 1.45), arms=("roll", "square")[alt], lamp="cone")
    furnish.kitchen(h, kitchen, seed + 2, table=4, style="panel", handle=("knob", "bar")[alt])
    if alt:
        furnish.dining(h, wing, seed + 3, n=6)
    else:
        furnish.living(h, wing, seed + 3, tv=True, arms="square", lamp="paper")
    furnish.store(h, back, seed + 4, washer=True)
    furnish.hall(h, hall, seed + 5), furnish.landing(h, landing, seed + 6)
    furnish.bedroom(h, bed1, seed + 7, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 8, w=0.92, duvet="DUVET_B", lamp="paper", work=True)
    furnish.bedroom(h, bed3, seed + 9, w=1.50, lamp="globe", duvet=("DUVET_B", "DUVET_A")[alt])
    furnish.bathroom(h, bath, seed + 10)
    for r, c_, w in ((good, "CURTAIN_A", 0.16), (kitchen, "CURTAIN_C", 0.12), (wing, "CURTAIN_A", 0.14), (bed1, "CURTAIN_B", 0.14), (bed2, "CURTAIN_B", 0.14), (bed3, "CURTAIN_B", 0.14)):
        h.curtain(r, c_, wide=w)
    return h.build()


ALL = [lambda: rooms(0, 115), lambda: rooms(1, 116)]
