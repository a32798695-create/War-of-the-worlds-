"""The two kinds of semi-detached house: two homes under one roof, and no two of them alike. Each half is written
with its hall on the left; the other half is its mirror picture with other rooms."""
import numpy as np

import furnish
from plan import House
from ways import Turned, bay


def half(h, m, which, q, alt, seed):
    """One of the two homes. q: measures of the kit; alt: kitchen for everybody at the back, or a long living room."""
    k = Turned(h, m)
    name = lambda n: n if which == 0 else "next_" + n
    middle, down = "middle%d" % which, "down%d" % which
    H0, H1, R, F, B, top, up, high = q["H0"], q["H1"], q["R"], q["F"], q["B"], q["top"], q["up"], q["high"]
    S = H0 + 0.82
    rise, going, n = up / 13, 0.2235, 13
    zs = F + q["porch"]
    zt = zs + going * (n - 1)
    za = zs + 0.57
    zg = zt + 0.02 if q["bay"] else zt + 0.07
    papers = ("PAPER_LIVING", "PAPER_BED1", "PAPER_BED2") if alt else ("PAPER_BED1", "PAPER_LIVING", "PAPER_HALL")
    h.storey = 0
    hall = h.room(name("hall"), "hall", "PAPER_HALL" if alt else "PAPER_BED2", "FLOOR_HALL", space=middle, cove=q["bay"])
    k.zone(hall, H0, H1, F, zs - 0.08), k.zone(hall, S, H1, zs - 0.08, zt + 0.02)
    front = h.room(name("front"), "living", papers[0], "FLOOR_LIVING", cove=q["bay"])
    fire = None
    c = (F + zg) / 2
    if q["bay"]:                                             # the fire stands at the wall to the back room
        cx, br, fx = q["bay_x"], 0.34, 4.45 if alt else 5.42
        k.zone(front, H1 + 0.10, R, F, zg - 0.05 - br), k.zone(front, H1 + 0.10, fx - 0.72, zg - 0.05 - br, zg - 0.05), k.zone(front, fx + 0.72, R, zg - 0.05 - br, zg - 0.05)
        front.zone([(x, z) for x, z in bay(m * cx, q["wall"], 2.9, 0.7, F)], top=2.40)
        fire = k.spot(fx, zg - 0.05 - br, np.pi, 1.30)
    elif alt:
        br = 0.34
        k.zone(front, H1 + 0.10, R - br, F, zg - 0.05), k.zone(front, R - br, R, F, c - 0.68), k.zone(front, R - br, R, c + 0.68, zg - 0.05)
        fire = k.spot(R - br, c, -np.pi / 2, 1.25)
    else:
        k.zone(front, H1 + 0.10, R, F, zg - 0.05)
    kitchen = h.room(name("kitchen"), "kitchen", "WALL_KITCHEN", "FLOOR_KITCHEN", skirting="tile")
    kx = q["split"]
    if alt:
        k.zone(kitchen, H0, R, zt + 0.12, B)
    else:                                                    # the living room goes through to the garden
        k.zone(kitchen, H0, kx - 0.05, zt + 0.12, B), k.zone(front, kx + 0.05, R, zg + 0.05, B)
        k.zone(front, *q["gap"], zg - 0.05, zg + 0.05, top=2.12)
    # --- Upstairs
    h.storey = 1
    stairs = h.room(name("stairs"), "stairs", hall.paper, "STAIR", space=middle)
    k.zone(stairs, H0, S, zs - 0.08, za + 0.10, y0=0.0, top=top, storey=0), k.zone(stairs, H0, S, za + 0.10, zt, y0=0.0, top=high, storey=0)
    landing = h.room(name("landing"), "hall", hall.paper, "STAIR", space=middle)
    bx, zl, zm = q["bath"], zt + 1.02, q["zm"]
    k.zone(landing, S, H1, za + 0.10, zt), k.zone(landing, H0, bx, zt, zl)
    bed1 = h.room(name("bed1"), "bedroom", papers[1], "FLOOR_BED")
    k.zone(bed1, H1 + 0.10, R, F, zm - 0.05), k.zone(bed1, H0, H1 + 0.10, F, za)
    if q["bay"]:
        bed1.zone([(x, z) for x, z in bay(m * cx, q["wall"], 2.9, 0.7, F)], top=high - 0.10)
    bed2 = h.room(name("bed2"), "bedroom", papers[2], "FLOOR_BED")
    k.zone(bed2, bx + 0.10, R, zm + 0.05, B)
    bath = h.room(name("bath"), "bathroom", "WALL_BATH", "FLOOR_BATH", low=("TILE_BATH", 1.25), skirting=None)
    k.zone(bath, H0, bx, zl + 0.10, B)

    def fit():
        k.stairs(stairs, H0, S, zs, going, rise, n, wall=-1)
        k.rail(S, za + 0.12, S, zt - 0.05, 1)
        k.door(front, hall, H1 + 0.05, (za + zt) / 2 + 0.42, "z", hinge=1, w=0.80, style="glazed" if alt else None)
        k.door(kitchen, hall, (S + H1) / 2, zt + 0.07, "x", hinge=1, w=0.76)
        k.door(bed1, landing, (S + H1) / 2, za + 0.05, "x", hinge=-1, w=0.74)
        k.door(bed2, landing, bx + 0.05, zt + 0.52, "z", hinge=-1, w=0.76)
        k.door(bath, landing, H0 + 0.95, zl + 0.05, "x", hinge=-1, w=0.76)

    def fill():
        s = seed * 10 + which * 100
        furnish.living(h, front, s + 1, fire=fire, tv=True, eat=0 if alt else 4, lamp=("cone", "globe")[alt], arms=("roll", "square")[alt])
        furnish.kitchen(h, kitchen, s + 3, style=("flat", "panel")[alt], handle=("bar", "knob")[alt], table=4 if alt else 2)
        furnish.hall(h, hall, s + 4), furnish.landing(h, landing, s + 5)
        furnish.bedroom(h, bed1, s + 6, w=1.50, lamp=("paper", "cone")[alt], duvet=("DUVET_B", "DUVET_A")[alt])
        furnish.bedroom(h, bed2, s + 7, w=1.35 if alt else 0.92, duvet=("DUVET_A", "DUVET_B")[alt], lamp=("globe", "paper")[alt], work=not alt)
        furnish.bathroom(h, bath, s + 8)
        h.curtain(front, "CURTAIN_A", wide=0.16), h.curtain(kitchen, "CURTAIN_C", wide=0.12), h.curtain(bed1, "CURTAIN_B", wide=0.16), h.curtain(bed2, "CURTAIN_B", wide=0.16)
    return fit, fill


def semi(model, q, layout, seed, hinges, first):
    """first: -1 when the hall of the left home lies on its outer side."""
    h = House(model, levels=((0.0, q["top"]), (q["up"], q["high"])), splay=0.05)
    flip = layout % 2 == 1
    homes_ = [half(h, 1 if first < 0 else -1, 0, q, not flip, seed), half(h, -1 if first < 0 else 1, 1, q, flip, seed + 1)]
    h.storey = 0
    h.fit_openings(hinges)
    for fit, _ in homes_:
        fit()
    for _, fill in homes_:
        fill()
    return h.build()
