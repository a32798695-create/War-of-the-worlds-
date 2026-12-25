"""Bungalow with two bays: everything on one floor, once with the bedrooms on the right, once on the left."""
import furnish
from plan import House
from ways import Turned, bay


def rooms(layout, seed):
    h = House("bungalow_a", levels=((0.0, 2.48),), splay=0.05)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -5.92, 5.92, -3.22, 3.84
    left_bay, right_bay = bay(-3.4, -3.5, 2.7, 0.6, F), bay(4.6, -3.5, 2.7, 0.6, F)
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle", cove=True)
    if not alt:
        hall.zone((0.10, 1.45, F, -0.75)).zone((0.10, 3.15, -0.75, 0.35))
        living = h.room("living", "living", "PAPER_LIVING", "FLOOR_LIVING", cove=True)
        br = 0.36                                            # hearth at the outer wall between two windows
        living.zone((L, 0.0, F, 0.45)).zone(left_bay, top=2.36)
        fire = None
        kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile", space="down")
        kitchen.zone((L, -2.25, 0.55, B))
        dining = h.room("dining", "dining", "PAPER_BED2", "FLOOR_LIVING", space="down")
        dining.zone((-2.15, 1.15, 0.55, B)).zone((-2.25, -2.15, 1.3, 2.9), top=2.12)
        bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
        bath.zone((1.55, 3.15, F, -0.85))
        bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
        bed1.zone((3.25, R, F, 0.35)).zone(right_bay, top=2.36)
        bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
        bed2.zone((1.25, R, 0.45, B))
    else:
        hall.zone((0.10, 1.45, F, -0.75)).zone((-1.80, 1.45, -0.75, 1.38))
        living = h.room("living", "living", "PAPER_LIVING", "FLOOR_LIVING", cove=True)
        living.zone((1.55, R, F, 0.35)).zone(right_bay, top=2.36)
        fire = None
        bed1 = h.room("bed1", "bedroom", "PAPER_BED1", "FLOOR_BED")
        bed1.zone((L, -1.90, F, 0.35)).zone(left_bay, top=2.36)
        store = h.room("store", "store", "WALL_OTHER", "FLOOR_BED")
        store.zone((-1.80, 0.0, F, -0.85))
        kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
        kitchen.zone((L, -1.90, 0.45, B))
        bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
        bath.zone((-1.80, 0.0, 1.48, B))
        bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
        bed2.zone((0.10, R, 1.48, B)).zone((1.55, R, 0.45, 1.48))
    h.fit_openings({0: -1, 2: 1})
    if not alt:
        k.door(living, hall, 0.05, -1.55, "z", hinge=1, w=0.80, style="glazed")
        k.door(dining, hall, 0.62, 0.45, "x", hinge=1, w=0.80, style="glazed")
        k.door(living, kitchen, -4.2, 0.50, "x", hinge=-1, w=0.80)
        k.door(bath, hall, 2.35, -0.80, "x", hinge=1, w=0.76)
        k.door(bed1, hall, 3.20, -0.20, "z", hinge=1, w=0.76)
        k.door(bed2, hall, 2.45, 0.40, "x", hinge=1, w=0.76)
    else:
        k.door(living, hall, 1.50, -1.60, "z", hinge=-1, w=0.80, style="glazed")
        k.door(bed1, hall, -1.85, -0.20, "z", hinge=-1, w=0.76)
        k.door(store, hall, -0.95, -0.80, "x", hinge=1, w=0.72)
        k.door(kitchen, hall, -1.85, 0.90, "z", hinge=1, w=0.76, style="half")
        k.door(bath, hall, -0.80, 1.43, "x", hinge=1, w=0.76)
        k.door(bed2, hall, 0.75, 1.43, "x", hinge=1, w=0.76)
    seed *= 10
    furnish.living(h, living, seed + 1, fire=fire, arms=("roll", "square")[alt], lamp=("arms", "globe")[alt], eat=4 if alt else 0)
    furnish.kitchen(h, kitchen, seed + 2, table=4 if alt else 2, style=("panel", "flat")[alt], handle=("knob", "bar")[alt])
    if alt:
        furnish.store(h, store, seed + 3)
    else:
        furnish.dining(h, dining, seed + 3, n=6), h.curtain(dining, "CURTAIN_A", wide=0.16)
    furnish.bathroom(h, bath, seed + 4)
    furnish.hall(h, hall, seed + 5)
    furnish.bedroom(h, bed1, seed + 6, w=1.50, duvet=("DUVET_A", "DUVET_B")[alt]), furnish.bedroom(h, bed2, seed + 7, w=(1.35, 0.92)[alt], lamp="globe", duvet=("DUVET_B", "DUVET_A")[alt], work=alt)
    h.curtain(living, "CURTAIN_A", wide=0.12), h.curtain(kitchen, "CURTAIN_C", wide=0.12), h.curtain(bed1, "CURTAIN_B", wide=0.12), h.curtain(bed2, "CURTAIN_B", wide=0.16)
    return h.build()


ALL = [lambda: rooms(0, 91), lambda: rooms(1, 92)]
