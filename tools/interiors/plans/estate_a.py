"""House of the seventies with a built-in garage (which stays locked): big windows, stairs beside the front door."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("estate_a", levels=((0.0, 2.42), (2.70, 4.95)), splay=0.05)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -4.34, 4.34, -3.54, 3.56
    H1, S = -1.72, -3.50
    zs, going, rise, n = -2.10, 0.2235, 2.70 / 13, 13
    zt = zs + going * (n - 1)
    za = zs + 0.56
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle")
    hall.zone((L, H1, F, zs - 0.08)).zone((S, H1, zs - 0.08, zt + 0.02))
    front = h.room("front", "study" if alt else "living", "PAPER_LIVING", "FLOOR_LIVING", space=None if alt else "down")
    front.zone((H1 + 0.10, 1.42, F, zt + 0.02))
    back = h.room("back", "living" if alt else "dining", "PAPER_BED2" if alt else "PAPER_LIVING", "FLOOR_LIVING", space=None if alt else "down")
    back.zone((L, -0.65, zt + 0.12, B))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    kitchen.zone((-0.55, R, zt + 0.12, B))
    if not alt:
        front.zone((-1.62, -0.75, zt + 0.02, zt + 0.12), top=2.12)
    h.storey = 1
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((L, S, zs - 0.08, za), y0=0.0, top=2.42, storey=0).zone((L, S, za, zt), y0=0.0, top=4.95, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "FLOOR_BED", space="middle")
    zl = 1.50
    landing.zone((S, H1, za + 0.10, zt)).zone((L, 2.60, zt, zl))
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((-1.60, 1.42, F, zt - 0.10)).zone((L, -1.60, F, za))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((1.52, R, F, zt - 0.10)) if alt else bed2.zone((1.52, R, F, zt - 0.10)).zone((2.70, R, zt - 0.10, 1.50))
    bed3 = h.room("bed3", "bedroom", "PAPER_LIVING", "FLOOR_BED")
    bed3.zone((L, -0.75, zl + 0.10, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-0.65, 1.35, zl + 0.10, B))
    bed4 = h.room("bed4", "study" if not alt else "bedroom", "PAPER_HALL", "FLOOR_BED")
    bed4.zone((1.45, R, zl + 0.10, B)) if not alt else bed4.zone((1.45, R, zl + 0.10, B)).zone((2.70, R, zt + 0.0, zl + 0.10))
    h.fit_openings({0: 1, 6: 1})
    k.stairs(stairs, L, S, zs, going, rise, n, wall=-1)
    k.rail(S, za + 0.12, S, zt - 0.05)
    k.door(front, hall, H1 + 0.05, -0.75, "z", hinge=-1, w=0.80, style="flush")
    k.door(back, hall, -2.60, zt + 0.07, "x", hinge=-1, w=0.80, style="flush")
    k.door(kitchen, back, -0.60, 1.95, "z", hinge=-1, w=0.80, style="half" if alt else "flush")
    k.door(bed1, landing, 0.60, zt - 0.05, "x", hinge=1, w=0.76, style="flush")
    k.door(bed2, landing, 2.08, zt - 0.05, "x", hinge=-1, w=0.76, style="flush")
    k.door(bed3, landing, -1.60, zl + 0.05, "x", hinge=1, w=0.76, style="flush")
    k.door(bath, landing, 0.30, zl + 0.05, "x", hinge=1, w=0.76, style="flush")
    k.door(bed4, landing, 2.05, zl + 0.05, "x", hinge=-1, w=0.76, style="flush")
    seed *= 10
    if alt:
        furnish.study(h, front, seed + 1), furnish.living(h, back, seed + 2, arms="square", lamp="arms")
    else:
        furnish.living(h, front, seed + 1, arms="square", lamp="paper"), furnish.dining(h, back, seed + 2, n=6, lamp="cone")
    furnish.kitchen(h, kitchen, seed + 3, table=4, style="flat", handle="bar")
    furnish.hall(h, hall, seed + 4), furnish.landing(h, landing, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, duvet="DUVET_B"), furnish.bedroom(h, bed2, seed + 7, w=1.35, lamp="paper")
    furnish.bedroom(h, bed3, seed + 8, w=0.92, duvet="DUVET_B", lamp="globe", work=not alt)
    furnish.bathroom(h, bath, seed + 9)
    furnish.bedroom(h, bed4, seed + 10, w=0.92, lamp="paper") if alt else furnish.study(h, bed4, seed + 10)
    h.curtain(front, "CURTAIN_A", wide=0.16), h.curtain(back, "CURTAIN_A", wide=0.16), h.curtain(kitchen, "CURTAIN_C", wide=0.12)
    for r in (bed1, bed2, bed3, bed4):
        h.curtain(r, "CURTAIN_B", wide=0.14)
    return h.build()


ALL = [lambda: rooms(0, 81), lambda: rooms(1, 82)]
