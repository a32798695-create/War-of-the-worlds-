"""Timber house behind a veranda: hall in the middle, the large rooms on the right, four rooms up."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("clapboard_a", levels=((0.0, 2.60), (2.85, 5.10)), splay=0.04)
    k = Turned(h)
    L, R, F, B = -4.88, 4.88, -2.2, 4.08
    wide = layout % 2 == 1
    S, zs, going, rise, n = -1.35, -1.08, 0.2285, 2.85 / 13, 13
    zt = zs + going * (n - 1)
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_LIVING", space="middle")
    hall.zone((-2.30, -0.50, F, zs - 0.08)).zone((-2.30, S, zs - 0.08, 2.60)).zone((S, -0.50, zt + 0.04, 2.60))
    living = h.room("living", "living", "PAPER_LIVING", "FLOOR_LIVING", space="right" if wide else None)
    living.zone((-0.40, R, F, 0.95))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", space="right" if wide else None, skirting="tile")
    kitchen.zone((-0.40, R, 1.05, B))
    if wide:
        living.zone((0.9, 3.1, 0.95, 1.05), top=2.15)
    side = h.room("side", "dining" if not wide else "study", "PAPER_BED2", "FLOOR_LIVING")
    side.zone((L, -2.40, F, 1.00))
    wash = h.room("wash", "bathroom" if wide else "utility", "WALL_BATH" if wide else "WALL_OTHER", "FLOOR_BATH", skirting="tile")
    wash.zone((L, -2.40, 1.10, B))
    h.storey = 1
    za = zs + 0.56
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((S, -0.50, zs - 0.08, za), y0=0.0, top=2.60, storey=0).zone((S, -0.50, za, zt), y0=0.0, top=5.10, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    landing.zone((-2.30, -0.68, F, za)).zone((-2.30, S, za, zt)).zone((-2.30, -0.50, zt, 2.60))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((-0.40, R, 0.50, B))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, -2.40, F, 1.72))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((-0.58, R, F, za - 0.10)).zone((-0.40, R, za - 0.10, 0.40))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((L, -2.40, 1.82, B))
    closet = h.room("closet", "store", "WALL_OTHER", "FLOOR_BED")
    closet.zone((-2.30, -0.50, 2.70, B))
    h.fit_openings({0: -1})
    k.stairs(stairs, S, -0.50, zs, going, rise, n, wall=1)
    k.rail(S, za + 0.05, S, zt - 0.05), h.rail((S, za + 0.05), (-0.68, za + 0.05), 1, ends=(False, False))
    k.door(living, hall, -0.45, -1.68, "z", hinge=-1, w=0.80, style="glazed")
    k.door(kitchen, hall, -0.45, 2.15, "z", hinge=1, w=0.78)
    k.door(side, hall, -2.35, -0.10, "z", hinge=1, w=0.80)
    k.door(wash, hall, -2.35, 1.85, "z", hinge=1, w=0.76)
    k.door(bed1, landing, -0.45, 2.12, "z", hinge=1, w=0.78)
    k.door(bed2, landing, -2.35, -1.25, "z", hinge=1, w=0.78)
    k.door(bed3, landing, -0.63, -1.35, "z", hinge=-1, w=0.78)
    k.door(bath, landing, -2.35, 2.20, "z", hinge=1, w=0.76)
    k.door(closet, landing, -1.40, 2.65, "x", hinge=1, w=0.76)
    seed *= 10
    furnish.living(h, living, seed + 1, eat=4 if wide else 0, lamp=("cone", "arms")[wide], arms=("roll", "square")[wide])
    furnish.kitchen(h, kitchen, seed + 2, table=0 if wide else 4, style=("panel", "flat")[wide], handle=("knob", "bar")[wide])
    (furnish.study if wide else furnish.dining)(h, side, seed + 3)
    if wide:
        furnish.bathroom(h, wash, seed + 4, bath=False)
    else:
        furnish.store(h, wash, seed + 4, washer=True)
    furnish.hall(h, hall, seed + 5)
    furnish.landing(h, landing, seed + 6)
    furnish.bedroom(h, bed1, seed + 7, w=1.50)
    furnish.bedroom(h, bed2, seed + 8, w=0.92, duvet="DUVET_B", lamp="paper", work=True)
    furnish.bedroom(h, bed3, seed + 9, w=1.35, lamp="globe", duvet="DUVET_B" if wide else "DUVET_A")
    furnish.bathroom(h, bath, seed + 10)
    furnish.store(h, closet, seed + 11)
    h.curtain(living, "CURTAIN_A", wide=0.16), h.curtain(kitchen, "CURTAIN_C", wide=0.12), h.curtain(side, "CURTAIN_A", wide=0.16), h.curtain(bed1, "CURTAIN_B", wide=0.16), h.curtain(bed2, "CURTAIN_B", wide=0.16), h.curtain(bed3, "CURTAIN_B", wide=0.16), h.curtain(bath, "CURTAIN_C", wide=0.12)
    return h.build()


ALL = [lambda: rooms(0, 41), lambda: rooms(1, 42)]
