"""Long low cottage: kitchen at the garden door, two rooms down, bathroom behind the hall; bedrooms in the gables."""
import furnish
from plan import House
from ways import Turned, slopes


def rooms(layout, seed):
    h = House("cottage_b", levels=((0.0, 2.28), (2.50, 4.50)), splay=0.05)
    k = Turned(h)
    L, R, F, B = -5.4, 5.4, -2.8, 2.8
    swap = layout % 2 == 1
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile", space="down" if swap else None)
    kitchen.zone((L, -2.35, F, B))
    middle = h.room("middle", "dining" if swap else "living", "PAPER_BED2" if swap else "PAPER_LIVING", "FLOOR_LIVING", space="down" if swap else None)
    middle.zone((-2.25, -0.25, F, -0.66)).zone((-1.80, -0.25, -0.66, 0.66)).zone((-2.25, -0.25, 0.66, B)).zone((-0.25, 0.52, F, 1.35))
    if swap:
        middle.zone((-2.35, -2.25, 1.05, 2.35), top=2.02)
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle")
    zs, going, rise, n = -2.05, 0.2165, 2.50 / 12, 12
    zt = zs + going * (n - 1)
    hall.zone((0.62, 2.35, F, zs - 0.04)).zone((0.62, 1.53, zs - 0.04, 1.35)).zone((1.53, 2.35, zt + 0.04, 1.35))
    right = h.room("right", "living" if swap else "dining", "PAPER_LIVING" if swap else "PAPER_BED2", "FLOOR_LIVING")
    right.zone((2.45, R, F, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-0.15, 2.35, 1.45, B))
    # --- Under the roof
    h.storey = 1
    roof = slopes(-3.1, 3.1, 2.72, 3.05, 0.16, 4.50)
    knee = 2.26
    za = zs + 0.62
    stairs = h.room("stairs", "stairs", "PAPER_HALL", "STAIR", space="middle")
    stairs.zone((1.53, 2.35, zs - 0.04, za + 0.10), y0=0.0, top=2.28, storey=0).zone((1.53, 2.35, za + 0.10, zt), y0=0.0, top=roof, storey=0)
    landing = h.room("landing", "hall", "PAPER_HALL", "STAIR", space="middle")
    landing.zone((0.62, 1.53, za + 0.10, zt), top=roof).zone((0.62, 2.35, zt, 1.50), top=roof).zone((-2.20, 0.62, -0.15, 1.50), top=roof)
    bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
    bed1.zone((L, -2.30, -knee, knee), top=roof)
    box = h.room("box", "study" if swap else "store", "WALL_OTHER", "FLOOR_BED")
    box.zone((-2.20, 0.52, -knee, -0.25), top=roof)
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((2.45, R, -knee, knee), top=roof)
    h.fit_openings({2: -1})
    k.stairs(stairs, 1.53, 2.35, zs, going, rise, n, wall=1)
    k.rail(1.53, za + 0.12, 1.53, zt - 0.05)
    k.door(middle, hall, 0.57, -0.75, "z", hinge=1, w=0.80, style="plank")
    k.door(right, hall, 2.40, 0.95, "z", hinge=1, w=0.78, style="plank")
    k.door(bath, hall, 1.06, 1.40, "x", hinge=-1, w=0.76, style="plank")
    if not swap:
        k.door(kitchen, middle, -2.30, 1.70, "z", hinge=1, w=0.80, style="plank")
    k.door(bed1, landing, -2.25, 0.40, "z", hinge=-1, w=0.76, h=1.90, style="plank")
    k.door(box, landing, -0.2, -0.20, "x", hinge=-1, w=0.76, h=1.90, style="plank")
    k.door(bed2, landing, 2.40, 0.74, "z", hinge=-1, w=0.76, h=1.86, style="plank")
    fire = (-1.80, 0.0, 1.5708, 1.25)
    seed *= 10
    if swap:
        furnish.dining(h, middle, seed + 1, fire=fire, lamp="cone")
        furnish.living(h, right, seed + 2, lamp="cone", arms="square")
    else:
        furnish.living(h, middle, seed + 1, fire=fire, lamp="cone", fire_style="stove")
        furnish.dining(h, right, seed + 2, lamp="cone")
    h.beams(middle, 3), h.beams(right, 4)
    furnish.kitchen(h, kitchen, seed + 3, table=4 if not swap else 0, chairs="ladder", style="flat" if swap else "panel")
    furnish.hall(h, hall, seed + 4)
    furnish.bathroom(h, bath, seed + 5)
    furnish.landing(h, landing, seed + 6)
    furnish.bedroom(h, bed1, seed + 7, w=1.50)
    (furnish.study if swap else furnish.store)(h, box, seed + 8)
    furnish.bedroom(h, bed2, seed + 9, w=0.92, duvet="DUVET_B", lamp="paper", work=not swap)
    h.curtain(middle, "CURTAIN_A"), h.curtain(right, "CURTAIN_A"), h.curtain(kitchen, "CURTAIN_C", wide=0.14), h.curtain(bed1, "CURTAIN_B", wide=0.14), h.curtain(bed2, "CURTAIN_B", wide=0.14), h.curtain(bath, "CURTAIN_C", wide=0.10)
    return h.build()


ALL = [lambda: rooms(0, 31), lambda: rooms(1, 32)]
