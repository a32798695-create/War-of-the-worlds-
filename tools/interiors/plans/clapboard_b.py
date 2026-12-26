"""Tall timber house with its gable to the street: hall and stairs on the right, two large rooms downstairs."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("clapboard_b", levels=((0.0, 2.60), (2.85, 5.05)), splay=0.04)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -3.66, 3.66, -3.16, 4.86
    S0, S1 = 1.42, 2.27                                      # the stairs along the wall to the living room
    zs, going, rise, n = -1.95, 0.2285, 2.85 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_LIVING", space="middle")
    hall.zone((S0, R, F, zs - 0.08)).zone((S1, R, zs - 0.08, zt + 0.04)).zone((S0, R, zt + 0.04, 0.95))
    front = h.room("front", "kitchen" if alt else "living", "WALL_KITCHEN" if alt else "PAPER_LIVING", "FLOOR_KITCHEN" if alt else "FLOOR_LIVING", skirting="tile" if alt else "plain", space="down")
    front.zone((L, S0 - 0.10, F, 0.62))
    back = h.room("back", "living" if alt else "dining", "PAPER_LIVING" if alt else "PAPER_BED2", "FLOOR_LIVING", space="down")
    if alt:
        back.zone((L, R, 1.05, B)).zone((L, S0 - 0.10, 0.72, 1.05))
    else:
        back.zone((L, -0.45, 0.72, B))
        front.zone((-3.0, -1.0, 0.62, 0.72), top=2.12)
        kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
        kitchen.zone((-0.35, R, 1.05, B)).zone((-0.35, S0 - 0.10, 0.72, 1.05))
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S0, S1, zs - 0.08, za), y0=0.0, top=2.60, storey=0).zone((S0, S1, za, zt), y0=0.0, top=5.05, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    landing.zone((S1, R, za, zt)).zone((0.0, R, zt, 1.85))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((L, 1.12, F, za)).zone((L, S0 - 0.10, za, 0.69))
    small = h.room("small", "study" if alt else "bathroom", "PAPER_LIVING" if alt else "WALL_BATH", "FLOOR_BED" if alt else "FLOOR_BATH", low=None if alt else ("TILE_BATH", 1.25), skirting="plain" if alt else None)
    small.zone((1.22, R, F, za - 0.10))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, -0.10, 0.79, B))
    last = h.room("last", "bathroom" if alt else "bedroom", "WALL_BATH" if alt else "PAPER_LIVING", "FLOOR_BATH" if alt else "FLOOR_BED", low=("TILE_BATH", 1.25) if alt else None, skirting=None if alt else "plain")
    last.zone((0.0, R, 1.95, B))
    h.fit_openings({0: 1, 7: 1})
    k.stairs(stairs, S0, S1, zs, going, rise, n, wall=-1)
    k.rail(S1, za + 0.05, S1, zt - 0.05), h.rail((S0, za + 0.05), (S1, za + 0.05), 1, ends=(False, False))
    k.door(front, hall, S0 - 0.05, zs - 0.62, "z", hinge=-1, w=0.80, style="glazed")
    if alt:
        k.door(back, hall, 2.95, 1.00, "x", hinge=1, w=0.80, style="glazed"), k.door(back, front, 0.30, 0.67, "x", hinge=1, w=0.80, style="half")
    else:
        k.door(kitchen, hall, 2.95, 1.00, "x", hinge=1, w=0.78), k.door(back, kitchen, -0.40, 1.60, "z", hinge=-1, w=0.80, style="glazed")
    k.door(small, landing, 2.95, za - 0.05, "x", hinge=1, w=0.76)
    k.door(bed1, landing, 0.55, 0.74, "x", hinge=-1, w=0.78)
    k.door(bed2, landing, -0.05, 1.35, "z", hinge=1, w=0.78)
    k.door(last, landing, 2.10, 1.90, "x", hinge=1, w=0.78)
    seed *= 10
    if alt:
        furnish.kitchen(h, front, seed + 1, table=4, style="flat", handle="bar"), furnish.living(h, back, seed + 2, arms="square", lamp="globe")
        furnish.study(h, small, seed + 4), furnish.bathroom(h, last, seed + 5)
    else:
        furnish.living(h, front, seed + 1, lamp="arms"), furnish.dining(h, back, seed + 2, n=6), furnish.kitchen(h, kitchen, seed + 3, table=2, style="panel")
        furnish.bathroom(h, small, seed + 4), furnish.bedroom(h, last, seed + 5, w=0.92, duvet="DUVET_B", lamp="paper", work=True)
        h.curtain(kitchen, "CURTAIN_C", wide=0.12), h.curtain(last, "CURTAIN_B", wide=0.14)
    furnish.hall(h, hall, seed + 6), furnish.landing(h, landing, seed + 7)
    furnish.bedroom(h, bed1, seed + 8, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 9, w=1.35, duvet=("DUVET_B", "DUVET_A")[alt], lamp="globe")
    h.curtain(front, "CURTAIN_C" if alt else "CURTAIN_A", wide=0.14), h.curtain(back, "CURTAIN_A", wide=0.14), h.curtain(bed1, "CURTAIN_B", wide=0.14), h.curtain(bed2, "CURTAIN_B", wide=0.14)
    return h.build()


ALL = [lambda: rooms(0, 75), lambda: rooms(1, 76)]
