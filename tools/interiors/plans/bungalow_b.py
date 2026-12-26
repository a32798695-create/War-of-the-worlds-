"""Long bungalow with a wing to the street and doors to the garden."""
import furnish
from plan import House
from ways import Turned


def rooms(layout, seed):
    h = House("bungalow_b", levels=((0.0, 2.45),), splay=0.05)
    k = Turned(h)
    alt = layout % 2 == 1
    L, R, F, B = -6.32, 6.32, -2.22, 4.46
    W0, W1, WF = -5.97, -1.68, -4.42
    hall = h.room("hall", "hall", "PAPER_HALL", "FLOOR_HALL", space="middle")
    hall.zone((-1.58, -0.10, F, 0.95)).zone((-1.95, 0.25, 0.95, 1.95))
    wing = h.room("wing", "living" if alt else "bedroom", "PAPER_LIVING" if alt else "PAPER_BED1", "FLOOR_LIVING" if alt else "FLOOR_BED")
    wing.zone((W0, W1, WF, F)).zone((L, W1, F, 0.10))
    bed2 = h.room("bed2", "bedroom", "PAPER_BED2", "FLOOR_BED")
    bed2.zone((L, -2.05, 0.20, B))
    bath = h.room("bath", "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    bath.zone((-1.95, 0.25, 2.05, B))
    kitchen = h.room("kitchen", "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    if alt:
        kitchen.zone((0.0, R, F, 0.45)).zone((0.0, 3.80, 0.45, 0.85))
        garden = h.room("garden", "bedroom", "PAPER_BED1", "FLOOR_BED")
        garden.zone((0.35, 3.80, 0.95, B))
        study = h.room("study", "study", "PAPER_HALL", "FLOOR_LIVING")
        study.zone((3.90, R, 0.55, B))
    else:
        kitchen.zone((0.0, 2.55, F, 0.85))
        garden = h.room("garden", "living", "PAPER_LIVING", "FLOOR_LIVING")
        garden.zone((2.65, R, F, B)).zone((0.35, 2.65, 0.95, B))
    h.fit_openings({0: 1})
    k.door(wing, hall, W1 + 0.05, -0.65, "z", hinge=1, w=0.80, style="glazed" if alt else "four")
    k.door(bed2, hall, -2.00, 1.45, "z", hinge=1, w=0.76)
    k.door(bath, hall, -0.85, 2.00, "x", hinge=-1, w=0.76)
    k.door(kitchen, hall, -0.05, -0.95, "z", hinge=-1, w=0.78, style="half")
    k.door(garden, hall, 0.30, 1.45, "z", hinge=1, w=0.80, style="four" if alt else "glazed")
    if alt:
        k.door(study, kitchen, 5.0, 0.50, "x", hinge=1, w=0.78)
    else:
        k.door(garden, kitchen, 2.60, 0.20, "z", hinge=1, w=0.80, style="glazed")
    seed *= 10
    if alt:
        furnish.living(h, wing, seed + 1, arms="square", lamp="globe"), furnish.bedroom(h, garden, seed + 2, w=1.50, lamp="cone"), furnish.study(h, study, seed + 3), h.curtain(study, "CURTAIN_A", wide=0.16)
        furnish.kitchen(h, kitchen, seed + 4, table=6 if False else 4, style="flat", handle="bar")
    else:
        furnish.bedroom(h, wing, seed + 1, w=1.50, lamp="cone"), furnish.living(h, garden, seed + 2, eat=4, lamp="arms")
        furnish.kitchen(h, kitchen, seed + 4, table=0, style="panel", handle="knob")
    furnish.bedroom(h, bed2, seed + 5, w=1.35, duvet="DUVET_B", lamp="paper", work=not alt)
    furnish.bathroom(h, bath, seed + 6)
    furnish.hall(h, hall, seed + 7)
    h.curtain(wing, "CURTAIN_A" if alt else "CURTAIN_B", wide=0.18), h.curtain(garden, "CURTAIN_B" if alt else "CURTAIN_A", wide=0.18), h.curtain(kitchen, "CURTAIN_C", wide=0.14), h.curtain(bed2, "CURTAIN_B", wide=0.16)
    return h.build()


ALL = [lambda: rooms(0, 95), lambda: rooms(1, 96)]
