"""Furniture of living rooms, bedrooms and halls. Every function builds one piece into a Maker (see shapes.py for
how it stands); numbers are from what stood in houses around the year 2000. The seed only stirs small things."""
import numpy as np

from shapes import Maker

PIECES = {}


def piece(f):
    PIECES[f.__name__] = f
    return f


def build(name, seed=0, **kw):
    k = Maker(seed)
    PIECES[name](k, **kw)
    return k


# --- To sit on -----------------------------------------------------------------------------------------------

@piece
def sofa(k, w=1.95, seats=3, arms="roll", code="SOFA", cushions=2, throw=False, feet="WOOD_A"):
    d, seat, back, aw = 0.90, 0.43, 0.84, 0.20 if arms == "roll" else 0.16
    x = w / 2
    k.rbox(-x + 0.02, x - 0.02, 0.12, 0.27, 0.06, d - 0.05, code, 0.02, skip="b")
    if arms == "roll":
        # A frill down to the floor.
        for s in (-1, 1):
            k.box(s * x - 0.012 * (s > 0), s * x + 0.012 * (s < 0), 0.03, 0.14, 0.07, d - 0.04, code)
        n = 40
        q = np.linspace(-x + 0.01, x - 0.01, n + 1)
        P = np.array([[(a, y, d - 0.045 + 0.010 * np.sin(a * 60) * (1 if y < 0.1 else 0.2)) for y in (0.03, 0.15)] for a in q])
        k.grid(P, code, both=False)
    else:
        for sx in (-1, 1):
            for z in (0.12, d - 0.12):
                k.rbox(sx * (x - 0.08) - 0.03, sx * (x - 0.08) + 0.03, 0.0, 0.12, z - 0.03, z + 0.03, feet, 0.005, skip="t")
    # Back, leaning a little.
    with k.at(0, 0, 0.12, 0.0, -0.10):
        k.cushion(-x + aw * 0.5, x - aw * 0.5, 0.20, back - 0.02, -0.10, 0.10, code, 0.07, 0.015, 6, 0.6)
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x - aw)))
        if arms == "roll":
            k.rbox(a + 0.02, b - 0.02, 0.12, 0.53, 0.04, d - 0.06, code, 0.03, skip="b")
            ang = np.linspace(0, 2 * np.pi, 13)
            c = (a + b) / 2 + s * 0.012
            ring = lambda z, r: [(c + np.cos(q) * r * 1.15, 0.545 + np.sin(q) * r, z) for q in ang]
            P = np.array([ring(0.05, 0.10), ring(0.35, 0.098), ring(d - 0.06, 0.102), ring(d - 0.035, 0.094)]).transpose(1, 0, 2)
            k.grid(P, code, flip=False)
            k.face([p for p in ring(d - 0.035, 0.094)[:-1]], code)
        else:
            k.cushion(a, b, 0.12, 0.60, 0.03, d - 0.03, code, 0.035, 0.008, 4, 0.8, skip="b")
    inner = w - 2 * aw
    sw = inner / seats
    for i in range(seats):
        a = -inner / 2 + i * sw
        k.cushion(a + 0.004, a + sw - 0.004, 0.26, seat, 0.17, d - 0.015, code, 0.045, 0.022, 6, 0.35, lump=0.004, seed=i + 3)
        with k.at(a + sw / 2, seat - 0.01, 0.23, 0.0, -0.20):
            k.cushion(-sw / 2 + 0.008, sw / 2 - 0.008, 0.0, 0.44, -0.075, 0.075, code, 0.065, 0.035, 6, 0.3, lump=0.005, seed=i + 9)
        k.spot("sit", a + sw / 2, 0.0, d + 0.03)
    for i in range(cushions):
        s = -1 if i % 2 == 0 else 1
        with k.at(s * (inner / 2 - 0.20 - 0.09 * (i // 2)), seat + 0.02, 0.42, -s * 0.35, -0.42, s * 0.12):
            k.cushion(-0.20, 0.20, 0.0, 0.38, -0.05, 0.05, "CUSHION_A" if i % 2 == 0 else "CUSHION_B", 0.045, 0.045, 5, 0.1)
    if throw:
        with k.at(x - aw / 2, 0.0, 0.45, 0.0):
            k.blanket(-aw / 2 - 0.02, aw / 2 + 0.02, -0.20, 0.24, 0.635 if arms == "roll" else 0.60, "THROW", (0.26, 0.10, 0.0, 0.0), 0.012, 0.07, seed=4, both=True)
    k.solid(-x, x, 0.0, 0.60, 0.04, d - 0.03)
    k.solid(-x, x, 0.60, back, 0.0, 0.22)
    k.clear = 0.5


@piece
def armchair(k, arms="roll", code="SOFA_B", w=0.90, cushions=1, throw=False):
    sofa(k, w, 1, arms, code, cushions, throw)


@piece
def wingchair(k, code="SOFA_B"):
    """High back with ears, on turned feet: the good chair by the fire."""
    for sx in (-1, 1):
        k.turned(sx * 0.29, 0.66, 0.0, 0.18, 0.030, "WOOD_A", "vase")
        k.leg(sx * 0.27, 0.12, 0.0, 0.18, 0.045, "WOOD_A", 0.7, (0.0, -0.04))
    k.cushion(-0.34, 0.34, 0.16, 0.34, 0.08, 0.72, code, 0.03, 0.01, 4, 0.6)
    k.cushion(-0.27, 0.27, 0.33, 0.47, 0.18, 0.73, code, 0.045, 0.025, 6, 0.3, 0.003)
    with k.at(0, 0.30, 0.13, 0.0, -0.13):
        k.cushion(-0.31, 0.31, 0.0, 0.78, -0.07, 0.07, code, 0.06, 0.03, 6, 0.3)
        for s in (-1, 1):
            with k.at(s * 0.32, 0.30, 0.10, s * 0.10):
                k.cushion(-0.035, 0.035, 0.0, 0.46, -0.10, 0.16, code, 0.035, 0.012, 4, 0.6)
    for s in (-1, 1):
        a, b = sorted((s * 0.27, s * 0.38))
        k.cushion(a, b, 0.20, 0.62, 0.10, 0.70, code, 0.05, 0.012, 5, 0.6)
    with k.at(0, 1.02, 0.05, 0.0, -0.16):
        k.blanket(-0.17, 0.17, -0.05, 0.05, 0.03, "LINEN", (0, 0, 0.16, 0.24), 0.006, 0.08, 7, 0.0, 0.0, both=True)
    k.solid(-0.38, 0.38, 0.0, 0.62, 0.04, 0.72)
    k.solid(-0.36, 0.36, 0.62, 1.08, -0.02, 0.24)
    k.spot("sit", 0.0, 0.0, 0.81)
    k.clear = 0.5


@piece
def pouffe(k, code="SOFA_B"):
    k.cushion(-0.24, 0.24, 0.0, 0.36, -0.24, 0.24, code, 0.07, 0.02, 5, 0.5)
    k.solid(-0.24, 0.24, 0.0, 0.36, -0.24, 0.24)


@piece
def chair(k, style="ladder", code="WOOD_C", pad=None):
    """Kitchen chair. Its origin is under the back legs; whoever sits looks to +z."""
    w, seat, back, d = 0.21, 0.45, 0.90 if style != "spindle" else 0.88, 0.40
    for sx in (-1, 1):
        if style == "spindle":
            k.turned(sx * (w - 0.03), d - 0.04, 0.0, seat - 0.02, 0.022, code, "vase", 7)
            k.leg(sx * (w - 0.04), 0.05, 0.0, seat - 0.02, 0.036, code, 0.75, (sx * 0.02, -0.05))
        else:
            k.leg(sx * (w - 0.02), d - 0.02, 0.0, seat - 0.02, 0.040, code, 0.8)
            k.leg(sx * (w - 0.025), 0.02, 0.0, seat, 0.038, code, 0.8, (0.0, -0.05))
    for z in (0.10, d - 0.03):
        k.box(-w + 0.03, w - 0.03, 0.20, 0.225, z - 0.010, z + 0.010, code)
    for sx in (-1, 1):
        k.box(sx * (w - 0.025) - 0.010, sx * (w - 0.025) + 0.010, 0.155, 0.18, 0.03, d - 0.02, code)
    if pad:
        k.rbox(-w, w, seat - 0.05, seat - 0.02, -0.01, d, code, 0.006)
        k.cushion(-w + 0.01, w - 0.01, seat - 0.02, seat + 0.02, 0.0, d - 0.01, pad, 0.02, 0.012, 4)
    else:
        k.rbox(-w - 0.01, w + 0.01, seat - 0.035, seat, -0.015, d + 0.015, code, 0.010)
    with k.at(0, seat, 0.0, 0.0, -0.14):
        if style == "spindle":
            for i in range(6):
                k.turned((i - 2.5) * 0.062, 0.0, 0.0, back - seat - 0.03, 0.009, code, "pole", 5)
            k.rbox(-w - 0.01, w + 0.01, back - seat - 0.055, back - seat + 0.005, -0.014, 0.014, code, 0.008)
        else:
            for sx in (-1, 1):
                k.rbox(sx * (w - 0.022) - 0.016, sx * (w - 0.022) + 0.016, -0.02, back - seat, -0.015, 0.015, code, 0.006, skip="b")
            if style == "ladder":
                for i in range(3):
                    y = 0.12 + i * 0.115
                    P = np.array([[(x, yy, -0.012 - 0.025 * (1 - (x / w) ** 2)) for yy in (y, y + 0.062)] for x in np.linspace(-w + 0.03, w - 0.03, 6)])
                    k.grid(P, code, both=True)
            else:
                k.rbox(-w + 0.036, w - 0.036, 0.16, back - seat - 0.01, -0.010, 0.010, code, 0.006)
    k.solid(-w, w, 0.0, seat, -0.02, d)
    k.solid(-w, w, seat, back, -0.08, 0.02)
    k.spot("sit", 0.0, 0.0, d + 0.15)


@piece
def stool(k, code="WOOD_C", h=0.60, r=0.16):
    k.cyl(0, 0, r, h - 0.03, h, 14, code, top=True, bottom=True)
    for i in range(4):
        a = i * np.pi / 2 + 0.785
        c, s = np.cos(a), np.sin(a)
        k.leg(c * r * 0.65, s * r * 0.65, 0.0, h - 0.03, 0.034, code, 0.85, (c * 0.055, s * 0.055))
    k.box(-0.13, 0.13, 0.20, 0.22, -0.01, 0.01, code), k.box(-0.01, 0.01, 0.26, 0.28, -0.13, 0.13, code)
    k.solid(-r, r, 0.0, h, -r, r)


# --- Tables ----------------------------------------------------------------------------------------------------

@piece
def table(k, w=1.5, d=0.82, legs="turned", code="WOOD_A", h=0.75):
    """Dining table, free standing."""
    x, z = w / 2, d / 2
    n = max(int(round(d / 0.14)), 1) if legs == "turned" else 1
    for i in range(n):
        k.rbox(-x, x, h - 0.032, h, -z + d * i / n + 0.0005, -z + d * (i + 1) / n - 0.0005, code, 0.005)
    k.rbox(-x + 0.07, x - 0.07, h - 0.13, h - 0.032, z - 0.095, z - 0.072, code, 0.003, skip="t")
    k.rbox(-x + 0.07, x - 0.07, h - 0.13, h - 0.032, -z + 0.072, -z + 0.095, code, 0.003, skip="t")
    for s in (-1, 1):
        k.rbox(s * (x - 0.082) - 0.012, s * (x - 0.082) + 0.012, h - 0.13, h - 0.032, -z + 0.08, z - 0.08, code, 0.003, skip="t")
        for t in (-1, 1):
            if legs == "turned":
                k.turned(s * (x - 0.09), t * (z - 0.09), 0.0, h - 0.15, 0.042, code, "vase", 10)
                k.rbox(s * (x - 0.09) - 0.04, s * (x - 0.09) + 0.04, h - 0.17, h - 0.03, t * (z - 0.09) - 0.04, t * (z - 0.09) + 0.04, code, 0.004, skip="t")
            else:
                k.leg(s * (x - 0.06), t * (z - 0.06), 0.0, h - 0.03, 0.062, code, 0.72)
    k.top = h
    k.solid(-x, x, h - 0.14, h, -z, z)
    for s in (-1, 1):
        for t in (-1, 1):
            k.solid(s * (x - 0.09) - 0.05, s * (x - 0.09) + 0.05, 0, h - 0.14, t * (z - 0.09) - 0.05, t * (z - 0.09) + 0.05)
    # Nobody fits between the legs either.
    k.solid(-x + 0.1, x - 0.1, 0.0, h - 0.14, -z + 0.16, z - 0.16)


@piece
def round_table(k, r=0.5, code="WOOD_A", h=0.74, cloth=None):
    k.lathe([(0.0, h - 0.03), (r - 0.02, h - 0.03), (r, h - 0.022), (r, h - 0.008), (r - 0.012, h), (0.0, h)], 24, code)
    k.lathe([(0.16, 0.05), (0.05, 0.10), (0.042, 0.22), (0.06, 0.36), (0.045, 0.52), (0.07, h - 0.05), (0.16, h - 0.03)], 12, code)
    for i in range(3):
        with k.at(0, 0, 0, i * 2.094):
            k.sweep([(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02), (-0.02, -0.02)], [(0, 0.09, 0.05), (0, 0.07, 0.18), (0, 0.022, r * 0.72)], code)
    if cloth:
        a = np.linspace(0, 2 * np.pi, 49)
        rings = []
        for t, y in ((0.0, h + 0.003), (0.6, h + 0.003), (1.0, h + 0.003), (1.03, h - 0.02), (1.06, h - 0.24)):
            wave = 0.0 if y > h - 0.01 else 0.045 * min((h - y) / 0.2, 1)
            rings.append(np.column_stack([np.sin(a) * r * t * (1 + wave * np.sin(a * 11)), np.full(49, y), np.cos(a) * r * t * (1 + wave * np.sin(a * 11))]))
        P = np.array(rings).transpose(1, 0, 2)
        uv = np.dstack([P[..., 0] * (1 + (h - P[..., 1])), P[..., 2] * (1 + (h - P[..., 1]))])
        k.grid(P, cloth, uv, flip=True, both=False)
    k.top = h
    k.solid(-r * 0.86, r * 0.86, 0.0, h, -r * 0.86, r * 0.86)


@piece
def coffee_table(k, style="shelf", code="WOOD_A", w=1.05, d=0.55):
    h = 0.42
    x, z = w / 2, d / 2
    if style == "glass":
        k.rbox(-x, x, h - 0.012, h, -z, z, "DARKGLASS", 0.004)
        for s in (-1, 1):
            k.tube([(s * (x - 0.10), 0.01, -z + 0.06), (s * (x - 0.10), h - 0.02, -z + 0.06), (s * (x - 0.10), h - 0.02, z - 0.06), (s * (x - 0.10), 0.01, z - 0.06)], 0.013, 7, "CHROME")
    else:
        k.rbox(-x, x, h - 0.03, h, -z, z, code, 0.008)
        for s in (-1, 1):
            for t in (-1, 1):
                k.leg(s * (x - 0.05), t * (z - 0.05), 0.0, h - 0.03, 0.05, code, 0.85)
        k.box(-x + 0.05, x - 0.05, h - 0.10, h - 0.03, -z + 0.03, -z + 0.05, code), k.box(-x + 0.05, x - 0.05, h - 0.10, h - 0.03, z - 0.05, z - 0.03, code)
        for s in (-1, 1):
            k.box(s * (x - 0.04) - 0.01, s * (x - 0.04) + 0.01, h - 0.10, h - 0.03, -z + 0.05, z - 0.05, code)
        k.rbox(-x + 0.06, x - 0.06, 0.13, 0.148, -z + 0.05, z - 0.05, code, 0.003)
        for i in range(4):
            with k.at(-x + 0.22 + (i % 2) * 0.012, 0.149 + i * 0.006, 0.02 * (i % 3), 0.1 * (i - 1)):
                k.box(-0.10, 0.10, 0.0, 0.006, -0.14, 0.14, "PAPERW", skip="bt")
                k.flat(-0.10, 0.10, -0.14, 0.14, 0.0061, "PAPERS", 4 + i)
    k.top = h
    k.solid(-x, x, 0.0, h, -z, z)


@piece
def side_table(k, w=0.46, d=0.40, h=0.56, code="WOOD_A", drawer=True):
    x = w / 2
    k.rbox(-x, x, h - 0.022, h, 0.0, d, code, 0.006)
    for sx in (-1, 1):
        for z in (0.035, d - 0.035):
            k.leg(sx * (x - 0.035), z, 0.0, h - 0.02, 0.036, code, 0.6)
    k.rbox(-x + 0.03, x - 0.03, h - 0.15, h - 0.022, 0.02, d - 0.02, code, 0.003, skip="t")
    if drawer:
        k.rbox(-x + 0.055, x - 0.055, h - 0.135, h - 0.035, d - 0.03, d - 0.012, code, 0.004)
        k.lathe([(0.006, 0.0), (0.006, 0.012), (0.014, 0.018), (0.012, 0.028), (0.0, 0.030)], 8, "BRASS") if False else k.rbox(-0.012, 0.012, h - 0.097, h - 0.073, d - 0.012, d + 0.010, "BRASS", 0.005)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d)


@piece
def console(k, w=0.95, d=0.30, h=0.78, code="WOOD_A"):
    """Narrow table for the telephone and the keys."""
    side_table(k, w, d, h, code, False)
    for s in (-1, 1):
        k.rbox(s * 0.23 - 0.20, s * 0.23 + 0.20, h - 0.135, h - 0.035, d - 0.03, d - 0.012, code, 0.004)
        k.rbox(s * 0.23 - 0.012, s * 0.23 + 0.012, h - 0.097, h - 0.073, d - 0.012, d + 0.010, "BRASS", 0.005)


# --- Cabinets --------------------------------------------------------------------------------------------------------

def knob(k, x, y, z, code="BRASS", r=0.013):
    k.rbox(x - r, x + r, y - r, y + r, z, z + 0.022, code, r * 0.55, skip="k")


def pull(k, x, y, z, w=0.09, code="CHROME", upright=False):
    """Bent handle."""
    a = np.array([0, w / 2, 0]) if upright else np.array([w / 2, 0, 0])
    c = np.array([x, y, z])
    o = np.array([0, 0, 0.022])
    k.tube([c - a, c - a + o * 0.8, c - a * 0.7 + o, c + a * 0.7 + o, c + a + o * 0.8, c + a], 0.0045, 5, code)


def front(k, x0, x1, y0, y1, z, code, style="panel", handle=None, side=1, thick=0.018):
    """Door or drawer front of a cabinet; side: where the handle sits (-1 left, 1 right, 0 middle)."""
    k.rbox(x0 + 0.002, x1 - 0.002, y0 + 0.002, y1 - 0.002, z, z + thick, code, 0.004, skip="k")
    w, h = x1 - x0, y1 - y0
    if style == "panel" and w > 0.2 and h > 0.24:
        m = min(0.062, w * 0.2)
        a, b, c, d = x0 + m, x1 - m, y0 + m, y1 - m
        t = z + thick
        # A frame with a sunk field: four sloping strips and the field between them.
        s = 0.012
        for pts in ([(a, c, t), (b, c, t), (b - s, c + s, t - 0.007), (a + s, c + s, t - 0.007)], [(b, d, t), (a, d, t), (a + s, d - s, t - 0.007), (b - s, d - s, t - 0.007)],
                    [(a, d, t), (a, c, t), (a + s, c + s, t - 0.007), (a + s, d - s, t - 0.007)], [(b, c, t), (b, d, t), (b - s, d - s, t - 0.007), (b - s, c + s, t - 0.007)]):
            k.face([(p[0], p[1], p[2] + 0.0075) for p in pts], code, ao=0.75)
        k.rect(a + s, b - s, c + s, d - s, t + 0.0005, code, ao=0.92)
    if handle:
        hx = (x0 + x1) / 2 if side == 0 else (x1 - 0.035 if side > 0 else x0 + 0.035)
        hy = (y0 + y1) / 2 if side == 0 else (y1 - 0.09 if y0 < 0.9 else y0 + 0.09)
        if handle == "knob":
            knob(k, hx, hy, z + thick)
        else:
            pull(k, hx, hy, z + thick, 0.10, "CHROME" if handle == "bar" else "BRASS", side != 0)


@piece
def sideboard(k, w=1.35, h=0.84, d=0.45, code="WOOD_A", style="panel"):
    x = w / 2
    k.rbox(-x + 0.015, x - 0.015, 0.08, h - 0.025, 0.0, d - 0.02, code, 0.004, skip="kt")
    k.box(-x + 0.04, x - 0.04, 0.0, 0.08, 0.03, d - 0.06, code, skip="tb")
    k.rbox(-x, x, h - 0.025, h, 0.0, d + 0.012, code, 0.008)
    n = 3 if w > 1.1 else 2
    for i in range(n):
        a, b = -x + 0.03 + (w - 0.06) * i / n, -x + 0.03 + (w - 0.06) * (i + 1) / n
        front(k, a, b, h - 0.19, h - 0.04, d - 0.02, code, "plain", "knob", 0)
        front(k, a, b, 0.10, h - 0.20, d - 0.02, code, style, "knob", 1 if i % 2 == 0 else -1)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d, True)
    k.clear = 0.5


def books(k, x0, x1, y, z, h=0.24, depth=0.16, rng=None, lean=True):
    """A row of books as three or four blocks of unlike height; their spines come from the sheet."""
    rng = rng or k.rng
    x = x0
    row = int(rng.integers(4))
    at = rng.random()
    while x < x1 - 0.03:
        w = min(rng.uniform(0.10, 0.26), x1 - x)
        hh = h * rng.uniform(0.74, 1.0)
        dd = depth * rng.uniform(0.80, 1.0)
        v0 = (row + 1) / 4 - 0.004
        v1 = v0 - 0.242
        k.rect(x, x + w, y, y + hh, z + dd, "SPINES", uv=[(at, v0), (at + w, v0), (at + w, v1), (at, v1)])
        k.face([(x, y + hh, z + dd), (x + w, y + hh, z + dd), (x + w, y + hh, z + 0.01), (x, y + hh, z + 0.01)], "PAPERW", ao=0.7)
        for xx, sd in ((x, -1), (x + w, 1)):
            q = [(xx, y, z + 0.01), (xx, y, z + dd), (xx, y + hh, z + dd), (xx, y + hh, z + 0.01)]
            k.face(q if sd < 0 else q[::-1], "SPINES", uv=[(at + 0.01, v0), (at + 0.02, v0), (at + 0.02, v1), (at + 0.01, v1)], ao=0.8)
        at += w + 0.07
        row = (row + int(rng.integers(1, 4))) % 4
        x += w + (rng.uniform(0.0, 0.05) if rng.random() < 0.4 else 0.001)


def _odds(k, x0, x1, y, high):
    """What stands on a shelf without a row of books: a basket, boxes, a few volumes and a jug."""
    kind = int(k.rng.integers(4))
    if kind == 0:
        w = min(0.34, x1 - x0)
        x = x0 + k.rng.uniform(0.0, x1 - x0 - w)
        h = min(high * 0.72, 0.17)
        k.rbox(x, x + w, y, y + h, 0.05, 0.25, "WICKER", 0.012, skip="t")
        k.rect(x + 0.012, x + w - 0.012, y + h - 0.03, y + h, 0.062, "WICKER", ao=0.6)
        k.box(x + 0.012, x + w - 0.012, y + h - 0.036, y + h - 0.03, 0.062, 0.238, "PAPERW", skip="blrkf")
    elif kind == 1:
        x = x0 + 0.02
        for _ in range(int(k.rng.integers(1, 3))):
            w, h = k.rng.uniform(0.20, 0.28), min(high, k.rng.uniform(0.11, 0.20))
            if x + w > x1:
                break
            k.rbox(x, x + w, y, y + h, 0.03, 0.24, "CARD", 0.004)
            k.rbox(x - 0.004, x + w + 0.004, y + h - 0.035, y + h + 0.003, 0.026, 0.244, "CARD", 0.004)
            x += w + k.rng.uniform(0.04, 0.12)
    else:
        w = k.rng.uniform(0.16, 0.30)
        left = k.rng.random() < 0.5
        books(k, x0 if left else x1 - w, x0 + w if left else x1, y, 0.05, high, 0.18)
        vase(k, (x1 - 0.12) if left else (x0 + 0.12), y, 0.14, min(high * 0.7, 0.16), ("CHINA_A", "CHINA_B")[kind - 2])


@piece
def bookcase(k, w=0.90, h=1.85, d=0.28, code="WOOD_A", full=0.8, things=True):
    x = w / 2
    k.spot("stand", 0.05, 0.0, d + 0.42, np.pi)
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x - 0.022)))
        k.rbox(a, b, 0.0, h, 0.0, d, code, 0.003)
    k.rect(-x + 0.02, x - 0.02, 0.06, h, 0.008, code, ao=0.7, g="y")
    k.box(-x + 0.02, x - 0.02, 0.0, 0.07, 0.02, d - 0.02, code, skip="bk")
    n = int(round((h - 0.10) / 0.34))
    for i in range(n + 1):
        y = 0.07 + (h - 0.09) * i / n
        k.rbox(-x + 0.02, x - 0.02, y, y + 0.020, 0.0, d - 0.004, code, 0.003, skip="lrk")
    k.rbox(-x - 0.012, x + 0.012, h - 0.004, h + 0.022, 0.0, d + 0.012, code, 0.006)
    gap = (h - 0.09) / n
    for i in range(n):
        y = 0.09 + gap * i
        if k.rng.random() > full:
            if things:
                _odds(k, -x + 0.04, x - 0.04, y, min(gap - 0.05, 0.27))
            continue
        end = x - 0.03 - (k.rng.uniform(0.10, 0.45) if k.rng.random() < 0.6 else 0.0)
        books(k, -x + 0.03, end, y, 0.05, min(gap - 0.04, 0.27), 0.18)
        if things and x - end > 0.16:
            c = (end + x) / 2
            if i % 2:
                vase(k, c, y, 0.14, 0.11, "CHINA_A")
            else:
                k.rbox(c - 0.05, c + 0.05, y, y + 0.13, 0.12, 0.135, "WOOD_B", 0.003)
                k.picture(c - 0.04, c + 0.04, y + 0.012, y + 0.118, 0.1355, "PRINTS", int(k.rng.integers(16)))
    k.top = h + 0.022
    k.solid(-x, x, 0.0, h, 0.0, d, True)


@piece
def dresser(k, w=1.25, code="WOOD_A"):
    """Cupboard below, plates on edge above."""
    sideboard(k, w, 0.84, 0.44, code)
    x, y0, h = w / 2 - 0.02, 0.84, 1.95
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x - 0.022)))
        k.rbox(a, b, y0, h, 0.0, 0.24, code, 0.003, skip="b")
    k.rect(-x + 0.02, x - 0.02, y0, h, 0.012, code, ao=0.8, g="y")
    for y in (1.18, 1.50):
        k.rbox(-x + 0.02, x - 0.02, y, y + 0.018, 0.0, 0.20, code, 0.003, skip="lrk")
        k.box(-x + 0.02, x - 0.02, y + 0.018, y + 0.034, 0.165, 0.175, code, skip="b")
    k.rbox(-x - 0.03, x + 0.03, h, h + 0.05, 0.0, 0.28, code, 0.012)
    for r, y in enumerate((1.198, 1.518)):
        n = int(w / 0.23)
        for i in range(n):
            c = -x + 0.13 + (2 * x - 0.26) * i / max(n - 1, 1)
            with k.at(c, y + 0.002, 0.105, 0.0, -0.22):
                plate(k, 0.105 if r else 0.09, "CHINA_A" if (i + r) % 3 else "CHINA_B")
    for i in range(5):
        c = -x + 0.15 + (2 * x - 0.3) * i / 4
        with k.at(c, 1.115, 0.17, 0.6 * (i % 2)):
            cup(k, "CHINA_B" if i % 2 else "CHINA_A", hang=True)
    k.top = 0.84
    k.solid(-x, x, 0.84, h, 0.0, 0.24, True)


def plate(k, r, code):
    """Standing on edge, face to +z."""
    a = np.linspace(0, 2 * np.pi, 17)
    rings = [[(0, r, 0.010)] * 17]
    for t, z in ((0.60, 0.010), (0.68, 0.014), (1.0, 0.026)):
        rings.append([(np.cos(q) * r * t, r + np.sin(q) * r * t, z) for q in a])
    P = np.array(rings).transpose(1, 0, 2)
    k.grid(P, code, flip=True)
    back = np.array([[(np.cos(q) * r * t, r + np.sin(q) * r * t, z) for q in a] for t, z in ((0.0, 0.004), (0.6, 0.004), (1.0, 0.023))]).transpose(1, 0, 2)
    k.grid(back, code)


def cup(k, code, hang=False, h=0.085, r=0.040):
    y = -h if hang else 0.0
    k.lathe([(0.0, y + 0.002), (r * 0.82, y), (r, y + h * 0.35), (r, y + h), (r * 0.90, y + h), (r * 0.86, y + 0.012), (0.0, y + 0.010)], 12, code)
    t = np.linspace(-1.35, 1.35, 6)
    k.tube([(r * 0.95 + 0.026 * np.cos(q), y + h * 0.52 + 0.030 * np.sin(q), 0.0) for q in t], 0.0055, 5, code)


def vase(k, x, y, z, h, code, r=None, flowers=0):
    r = r or h * 0.32
    k.lathe([(0.0, y + 0.001), (r * 0.62, y), (r, y + h * 0.38), (r * 0.78, y + h * 0.68), (r * 0.40, y + h * 0.88), (r * 0.52, y + h), (r * 0.44, y + h), (r * 0.30, y + h * 0.88)], 12, code, x, z)
    for i in range(flowers):
        a, l = i * 2.4 + 0.4, h * (0.75 + 0.35 * ((i * 7) % 5) / 5)
        dx, dz = np.cos(a) * l * 0.42, np.sin(a) * l * 0.42
        k.tube([(x, y + h * 0.95, z), (x + dx * 0.4, y + h + l * 0.55, z + dz * 0.4), (x + dx, y + h + l * 0.95, z + dz)], 0.0022, 3, "LEAF")
        c = np.array([x + dx, y + h + l * 0.95, z + dz])
        for j in range(6):
            k.leafy(*c, 0.036, 0.026, a + j * 1.047, 0.35, "BLOOM" if i % 3 else "BLOOM2", 0.5, 2, 0.1)
        k.leafy(x + dx * 0.4, y + h + l * 0.5, z + dz * 0.4, 0.07, 0.022, a + 0.8, 0.6, "LEAF")


@piece
def tv_stand(k, w=0.90, code="WOOD_A"):
    x, d, h = w / 2, 0.45, 0.50
    k.rbox(-x, x, h - 0.022, h, 0.0, d, code, 0.005)
    k.rbox(-x + 0.01, x - 0.01, 0.05, 0.072, 0.0, d - 0.02, code, 0.003)
    k.rbox(-x + 0.02, x - 0.02, 0.27, 0.285, 0.0, d - 0.03, code, 0.003)
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x - 0.02)))
        k.rbox(a, b, 0.0, h - 0.022, 0.0, d - 0.005, code, 0.003)
    k.rect(-x + 0.02, x - 0.02, 0.07, h - 0.02, 0.01, code, ao=0.6)
    # Recorder and a row of cassettes.
    k.rbox(-x + 0.05, -x + 0.43, 0.287, 0.375, 0.10, d - 0.05, "BLACK", 0.004)
    k.picture(-x + 0.055, -x + 0.425, 0.292, 0.370, d - 0.0495, "FACES", 4, part=(0, 0, 1, 0.42))
    books(k, x - 0.40, x - 0.04, 0.287, 0.16, 0.165, 0.17)
    books(k, -x + 0.05, x - 0.20, 0.074, 0.14, 0.175, 0.17)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d)


@piece
def television(k, w=0.62):
    """A tube set, deep and heavy. Stands on something; the picture is drawn apart."""
    h, d = w * 0.80, 0.44
    x = w / 2
    k.rbox(-x, x, 0.0, h, d - 0.10, d, "BLACK", 0.012, skip="k")
    # The box behind it gets narrower.
    f, b = [(-x + 0.01, 0.01), (x - 0.01, 0.01), (x - 0.01, h - 0.01), (-x + 0.01, h - 0.01)], [(-x * 0.62, 0.06), (x * 0.62, 0.06), (x * 0.62, h * 0.80), (-x * 0.62, h * 0.80)]
    for i in range(4):
        j = (i + 1) % 4
        k.face([(*f[j], d - 0.10), (*f[i], d - 0.10), (*b[i], 0.04), (*b[j], 0.04)], "BLACK")
    k.face([(*b[1], 0.04), (*b[0], 0.04), (*b[3], 0.04), (*b[2], 0.04)], "BLACK")
    m, low = 0.045, 0.075
    sw, sh = w - 2 * m, h - m - low
    # Bulging tube.
    u, v = np.linspace(-1, 1, 7), np.linspace(-1, 1, 6)
    P = np.array([[(a * sw / 2, low + (c + 1) / 2 * sh, d + 0.003 + 0.014 * (1 - a * a) * (1 - c * c * 0.8)) for c in v] for a in u])
    k.grid(P, "SCREEN")
    k.screen(-sw / 2, sw / 2, low, low + sh, d + 0.018)
    for i in range(5):
        k.box(x - 0.20 + i * 0.03, x - 0.185 + i * 0.03, 0.025, 0.040, d, d + 0.004, "GREY", skip="k")
    k.use("tv", 0.0, h * 0.5, d)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.04, d)


@piece
def wardrobe(k, w=1.05, h=1.95, d=0.56, code="WOOD_B", style="panel", mirror=False):
    x = w / 2
    k.rbox(-x + 0.01, x - 0.01, 0.07, h - 0.05, 0.0, d - 0.02, code, 0.004, skip="kb")
    k.box(-x + 0.02, x - 0.02, 0.0, 0.07, 0.02, d - 0.05, code, skip="tb")
    k.rbox(-x - 0.015, x + 0.015, h - 0.06, h, 0.0, d + 0.02, code, 0.014)
    n = 2
    for i in range(n):
        a, b = -x + 0.02 + (w - 0.04) * i / n, -x + 0.02 + (w - 0.04) * (i + 1) / n
        front(k, a, b, 0.32 if style == "drawer" else 0.09, h - 0.07, d - 0.02, code, "panel", "knob", 1 if i == 0 else -1)
    if style == "drawer":
        front(k, -x + 0.02, x - 0.02, 0.09, 0.31, d - 0.02, code, "plain", "knob", -1)
        front(k, -x + 0.02, x - 0.02, 0.09, 0.31, d - 0.02, code, "plain", "knob", 1)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d, True)
    k.clear = 0.5


@piece
def chest(k, w=0.85, h=0.95, d=0.46, code="WOOD_B", rows=4, split=True):
    x = w / 2
    k.rbox(-x + 0.012, x - 0.012, 0.09, h - 0.025, 0.0, d - 0.02, code, 0.004, skip="kt")
    k.rbox(-x, x, h - 0.026, h, 0.0, d + 0.012, code, 0.008)
    for sx in (-1, 1):
        for z in (0.05, d - 0.06):
            k.turned(sx * (x - 0.06), z, 0.0, 0.095, 0.032, code, "bun", 8)
    y = h - 0.035
    for r in range(rows):
        hh = (h - 0.14) * (0.8 + 0.4 * r / max(rows - 1, 1)) / rows
        n = 2 if split and r == 0 else 1
        for i in range(n):
            a, b = -x + 0.03 + (w - 0.06) * i / n, -x + 0.03 + (w - 0.06) * (i + 1) / n
            front(k, a, b, y - hh + 0.005, y - 0.005, d - 0.02, code, "plain")
            for kx in ((a + b) / 2,) if n == 2 else (a + 0.18, b - 0.18):
                knob(k, kx, y - hh / 2, d - 0.002)
        y -= hh
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d, True)


@piece
def dressing_table(k, w=1.05, code="WOOD_B"):
    x, d, h = w / 2, 0.42, 0.74
    k.rbox(-x, x, h - 0.024, h, 0.0, d, code, 0.007)
    for s in (-1, 1):
        a, b = sorted((s * (x - 0.01), s * (x - 0.31)))
        k.rbox(a, b, 0.09, h - 0.024, 0.02, d - 0.02, code, 0.003, skip="t")
        for i in range(3):
            front(k, a + 0.01, b - 0.01, 0.11 + i * 0.195, 0.295 + i * 0.195, d - 0.02, code, "plain", "knob", 0)
        for z in (0.06, d - 0.06):
            k.leg((a + b) / 2 + s * 0.10, z, 0.0, 0.09, 0.04, code), k.leg((a + b) / 2 - s * 0.10, z, 0.0, 0.09, 0.04, code)
    k.box(-x + 0.31, x - 0.31, h - 0.10, h - 0.024, d - 0.05, d - 0.03, code)
    for s in (-1, 1):
        k.rbox(s * 0.27 - 0.012, s * 0.27 + 0.012, h, h + 0.40, 0.05, 0.075, code, 0.004)
    with k.at(0, h + 0.30, 0.07, 0.0, -0.10):
        k.sweep([(-0.012, -0.018), (0.012, -0.018), (0.012, 0.018), (-0.012, 0.018), (-0.012, -0.018)], [(-0.24, -0.24, 0), (0.24, -0.24, 0), (0.24, 0.24, 0), (-0.24, 0.24, 0)], code, closed=True, up=np.array([0, 0, 1.0]))
        mirror(k, -0.23, 0.23, -0.23, 0.23, 0.006)
    # Pots, a brush, a string of beads in a dish.
    for i, (px, pz, r, hh, c) in enumerate(((-0.36, 0.26, 0.030, 0.045, "CHINA_A"), (-0.28, 0.20, 0.022, 0.075, "JAR"), (0.33, 0.24, 0.035, 0.03, "CHINA_B"), (0.42, 0.16, 0.018, 0.10, "AMBER"), (-0.42, 0.14, 0.020, 0.09, "WHITE"))):
        k.cyl(px, pz, r, h, h + hh, 9, c)
        k.cyl(px, pz, r * 0.8, h + hh, h + hh + 0.012, 9, "BRASS")
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d)
    k.clear = 0.5


def mirror(k, x0, x1, y0, y1, z):
    """Silvered glass: drawn with the panes."""
    k.screens.append(("mirror", [list(k._place(*p)) for p in ((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z))]))
    k.rect(x0, x1, y0, y1, z - 0.003, "GREY")


# --- Beds -----------------------------------------------------------------------------------------------------------------

@piece
def bed(k, w=1.40, style="slat", code="WOOD_B", duvet="DUVET_A", unmade=False, over=True, blanket=True):
    """Head at the wall."""
    l, x, top = 1.98, w / 2, 0.52
    if style == "slat":
        for s in (-1, 1):
            k.rbox(s * (x + 0.012) - 0.032, s * (x + 0.012) + 0.032, 0.0, 0.98, 0.0, 0.055, code, 0.008, skip="b")
            k.rbox(s * (x + 0.012) - 0.032, s * (x + 0.012) + 0.032, 0.0, 0.56, l + 0.02, l + 0.075, code, 0.008, skip="b")
        k.rbox(-x, x, 0.88, 0.96, 0.010, 0.045, code, 0.008), k.rbox(-x, x, 0.50, 0.57, 0.012, 0.043, code, 0.005)
        for i in range(int(w / 0.12)):
            c = -x + 0.07 + (w - 0.14) * i / (int(w / 0.12) - 1)
            k.box(c - 0.018, c + 0.018, 0.57, 0.88, 0.020, 0.036, code, skip="tb")
        k.rbox(-x, x, 0.24, 0.50, l + 0.030, l + 0.062, code, 0.006)
    elif style == "iron":
        for z, h in ((0.03, 1.05), (l + 0.05, 0.72)):
            for s in (-1, 1):
                k.tube([(s * x, 0.0, z), (s * x, h, z)], 0.016, 7, "IRON"), k.lathe([(0.0, h), (0.022, h + 0.012), (0.028, h + 0.03), (0.018, h + 0.05), (0.0, h + 0.056)], 8, "BRASS", s * x, z)
            k.tube([(-x, h - 0.06, z), (-x * 0.5, h + 0.03, z), (0, h + 0.06, z), (x * 0.5, h + 0.03, z), (x, h - 0.06, z)], 0.012, 6, "IRON")
            k.tube([(-x, 0.42, z), (x, 0.42, z)], 0.011, 6, "IRON")
            for i in range(9):
                c = -x + w * (i + 1) / 10
                k.tube([(c, 0.42, z), (c, h - 0.02 + 0.06 * (1 - (c / x) ** 2), z)], 0.006, 4, "IRON", smooth=False)
    elif style == "padded":
        k.cushion(-x - 0.03, x + 0.03, 0.20, 1.02, 0.0, 0.10, "CURTAIN_B", 0.04, 0.015, 6, 0.5)
    elif style == "divan":
        k.rbox(-x - 0.02, x + 0.02, 0.10, 0.92, 0.0, 0.035, code, 0.010)
    # Base and mattress.
    k.rbox(-x + 0.01, x - 0.01, 0.10 if style == "divan" else 0.20, 0.32, 0.06, l, "SHEET" if style == "divan" else code, 0.010, skip="t")
    if style == "divan":
        for sx in (-1, 1):
            for z in (0.15, l - 0.12):
                k.cyl(sx * (x - 0.10), z, 0.025, 0.0, 0.10, 8, "BLACK", top=False)
    k.cushion(-x + 0.012, x - 0.012, 0.31, top, 0.07, l - 0.01, "SHEET", 0.05, 0.010, 5, 0.3, skip="b")
    n = 2 if w > 1.1 else 1
    for i in range(n):
        c = (i - (n - 1) / 2) * w * 0.48
        with k.at(c, top + 0.045, 0.27, 0.06 * (1 - 2 * i), -0.30):
            k.cushion(-0.33, 0.33, -0.06, 0.07, -0.20, 0.20, "SHEET" if not i else duvet, 0.055, 0.035, 6, 0.15, 0.006, i + 2)
    if unmade:
        k.blanket(-x * 0.55, x, 0.95, l - 0.02, top + 0.005, duvet, (0.10, 0.34, 0.0, 0.12), 0.07, 0.11, 5, 0.030, 0.06)
        with k.at(-x * 0.2, top + 0.03, 0.72, 0.5):
            k.cushion(-0.45, 0.45, 0.0, 0.16, -0.22, 0.22, duvet, 0.07, 0.03, 7, 0.4, 0.028, 5)
    else:
        k.blanket(-x, x, 0.52, l - 0.02, top + 0.005, duvet, (0.34, 0.34, 0.0, 0.16), 0.045, 0.13, 3, 0.012, 0.045)
        # Sheet turned back at the head.
        k.blanket(-x + 0.01, x - 0.01, 0.50, 0.70, top + 0.038, "SHEET", (0.22, 0.22, 0.0, 0.0), 0.018, 0.13, 3, 0.006, 0.02)
        if blanket:
            k.blanket(-x, x, l - 0.62, l - 0.10, top + 0.046, "BLANKET", (0.30, 0.30, 0.0, 0.0), 0.016, 0.12, 8, 0.010, 0.05)
    k.solid(-x, x, 0.0, top + 0.06, 0.0, l + 0.05)
    k.solid(-x, x, top, 0.95, 0.0, 0.08)
    k.spot("hide", x + 0.42, 0.0, l * 0.55, np.pi)
    k.spot("sit", x + 0.22, 0.0, l * 0.62, np.pi / 2)


@piece
def bedside(k, code="WOOD_B", h=0.52):
    x, d = 0.21, 0.38
    k.rbox(-x + 0.008, x - 0.008, 0.07, h - 0.02, 0.0, d - 0.018, code, 0.004, skip="kt")
    k.rbox(-x, x, h - 0.022, h, 0.0, d + 0.006, code, 0.006)
    for sx in (-1, 1):
        for z in (0.04, d - 0.05):
            k.leg(sx * (x - 0.035), z, 0.0, 0.075, 0.036, code)
    front(k, -x + 0.016, x - 0.016, h - 0.18, h - 0.032, d - 0.018, code, "plain", "knob", 0)
    front(k, -x + 0.016, x - 0.016, 0.085, h - 0.19, d - 0.018, code, "panel", "knob", 1)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d)


@piece
def desk(k, w=1.15, code="WOOD_B", computer=True):
    x, d, h = w / 2, 0.58, 0.74
    k.rbox(-x, x, h - 0.025, h, 0.0, d, code, 0.006)
    k.rbox(x - 0.38, x - 0.02, 0.04, h - 0.025, 0.02, d - 0.03, code, 0.004, skip="t")
    for i in range(3):
        front(k, x - 0.37, x - 0.03, 0.06 + i * 0.215, 0.265 + i * 0.215, d - 0.03, code, "plain", "knob", 0)
    k.rbox(-x + 0.02, -x + 0.045, 0.0, h - 0.025, 0.02, d - 0.03, code, 0.004)
    k.rect(-x + 0.04, x - 0.38, 0.30, h - 0.03, 0.04, code, ao=0.7)
    if computer:
        # Beige, with a tube.
        with k.at(-0.12, h, 0.10, 0.12):
            k.rbox(-0.20, 0.20, 0.0, 0.10, 0.0, 0.38, "CREAM", 0.006)
            k.rbox(-0.18, 0.18, 0.13, 0.44, 0.20, 0.38, "CREAM", 0.014)
            k.box(-0.13, 0.13, 0.16, 0.40, 0.02, 0.20, "CREAM", skip="f"), k.cyl(0.0, 0.20, 0.09, 0.10, 0.135, 10, "CREAM", top=False)
            k.box(-0.14, 0.14, 0.175, 0.405, 0.379, 0.381, "SCREEN", skip="k")
            k.box(-0.17, -0.03, 0.045, 0.060, 0.38, 0.382, "GREY", skip="k")
        k.rbox(-0.32, 0.12, h, h + 0.022, 0.42, 0.56, "CREAM", 0.004)
        k.flat(-0.31, 0.11, 0.425, 0.555, h + 0.0225, "FACES", 14)
        k.cushion(0.20, 0.26, h, h + 0.032, 0.42, 0.53, "CREAM", 0.014, 0.004, 3)
    with k.at(x - 0.22, h, 0.24, 0.3):
        k.flat(-0.105, 0.105, -0.15, 0.15, 0.002, "PAPERS", 1)
    k.top = h
    k.solid(-x, x, 0.0, h, 0.0, d)
    k.clear = 0.5


# --- Fires ---------------------------------------------------------------------------------------------------------------------

@piece
def fireplace(k, style="stove", w=1.25):
    """Stands before the flat face of a chimney breast; the opening is a black box, so nothing has to be cut."""
    x = w / 2
    k.spot("stand", 0.12, 0.0, 1.02, np.pi)
    if style == "stove":
        # Brick opening under a beam, an iron stove inside.
        k.rbox(-x - 0.06, x + 0.06, 0.0, 0.045, 0.0, 0.50, "HEARTH", 0.008, skip="b")
        for s in (-1, 1):
            a, b = sorted((s * x, s * (x - 0.24)))
            k.rbox(a, b, 0.045, 1.08, 0.0, 0.13, "FIREPLACE", 0.006, skip="b")
        k.rbox(-x - 0.08, x + 0.08, 1.08, 1.28, 0.0, 0.17, "BEAMS", 0.014)
        k.box(-x + 0.24, x - 0.24, 0.045, 1.08, 0.001, 0.012, "SOOT", skip="blrtk")
        for s in (-1, 1):
            q = [(s * (x - 0.24), 0.045, 0.0), (s * (x - 0.24), 0.045, 0.13), (s * (x - 0.24), 1.08, 0.13), (s * (x - 0.24), 1.08, 0.0)]
            k.face(q[::-1] if s > 0 else q, "FIREPLACE", ao=0.6)
        stove(k, 0.0, 0.045, 0.02)
        k.top = 1.28
    else:
        k.rbox(-x - 0.05, x + 0.05, 0.0, 0.04, 0.0, 0.42, "HEARTH", 0.008, skip="b")
        code = "FIREPLACE" if style == "tiled" else ("JOINERY" if style == "mantel" else "WOOD_A")
        for s in (-1, 1):
            a, b = sorted((s * x, s * (x - 0.18)))
            k.rbox(a, b, 0.04, 1.02, 0.0, 0.10, code, 0.008, skip="b")
            if style != "tiled":
                k.rbox(a - 0.012, b + 0.012, 0.04, 0.18, 0.0, 0.115, code, 0.006, skip="b")
                k.rbox(a + 0.035, b - 0.035, 0.24, 0.90, 0.10, 0.108, code, 0.004, skip="k")
        k.rbox(-x, x, 1.02, 1.16, 0.0, 0.10, code, 0.008)
        k.rbox(-x - 0.07, x + 0.07, 1.16, 1.20, 0.0, 0.20, code, 0.010)
        # Tiles round a small cast-iron opening.
        k.rect(-x + 0.18, x - 0.18, 0.04, 1.02, 0.025, "FIREPLACE" if style == "tiled" else "TILE_BATH")
        k.rbox(-0.29, 0.29, 0.04, 0.78, 0.0, 0.055, "IRON", 0.010, skip="b")
        a = np.linspace(0, np.pi, 11)
        arch = [(-0.19, 0.07), (0.19, 0.07)] + [(np.cos(q) * 0.19, 0.46 + np.sin(q) * 0.19) for q in a]
        k.face([(p[0], p[1], 0.0555) for p in arch], "SOOT")
        # Basket with coal, or logs laid ready.
        for i in range(7):
            k.box(-0.17 + i * 0.054, -0.162 + i * 0.054, 0.09, 0.23, 0.10, 0.108, "IRON")
        for y in (0.09, 0.225):
            k.box(-0.18, 0.18, y, y + 0.012, 0.098, 0.112, "IRON")
        k.cushion(-0.165, 0.165, 0.10, 0.25, 0.03, 0.10, "COAL", 0.03, 0.02, 5, 0.6, 0.02)
        k.top = 1.20
    k.solid(-x - 0.06, x + 0.06, 0.0, k.top, 0.0, 0.17, True)
    k.solid(-x + 0.2, x - 0.2, 0.0, 0.70, 0.17, 0.46)
    k.use("fire", 0.0, 0.40, 0.30)


def stove(k, x, y, z):
    """Small iron stove with a glass door and a pipe."""
    with k.at(x, y, z):
        for sx in (-1, 1):
            for zz in (0.06, 0.32):
                k.leg(sx * 0.20, zz, 0.0, 0.10, 0.035, "IRON", 0.7, (sx * 0.02, 0.0))
        k.rbox(-0.25, 0.25, 0.10, 0.58, 0.0, 0.38, "IRON", 0.014)
        k.rbox(-0.27, 0.27, 0.58, 0.61, -0.01, 0.40, "IRON", 0.008)
        k.rbox(-0.20, 0.20, 0.17, 0.53, 0.38, 0.398, "IRON", 0.008, skip="k")
        k.rect(-0.145, 0.145, 0.24, 0.46, 0.3985, "DARKGLASS")
        k.tube([(0.225, 0.30, 0.41), (0.225, 0.40, 0.41)], 0.009, 6, "BRASS")
        k.rbox(-0.18, 0.18, 0.115, 0.15, 0.38, 0.40, "IRON", 0.004)
        k.tube([(0.0, 0.60, 0.14), (0.0, 1.05, 0.14)], 0.062, 10, "IRON")
        k.lathe([(0.075, 0.61), (0.078, 0.63), (0.063, 0.64)], 10, "IRON", 0.0, 0.14)


@piece
def log_basket(k):
    k.lathe([(0.17, 0.0), (0.20, 0.10), (0.225, 0.30), (0.215, 0.31), (0.19, 0.10), (0.0, 0.03)], 14, "WICKER")
    for s in (-1, 1):
        t = np.linspace(0, np.pi, 7)
        k.tube([(s * 0.215, 0.30 + 0.09 * np.sin(q), 0.07 * np.cos(q)) for q in t], 0.010, 5, "WICKER")
    for i, (x, z, y, yaw, r) in enumerate(((-0.07, 0.03, 0.20, 0.2, 0.055), (0.08, -0.02, 0.20, -0.3, 0.050), (0.0, 0.0, 0.30, 1.2, 0.055), (0.02, 0.09, 0.27, 0.5, 0.040))):
        with k.at(x, y, z, yaw):
            k.tube([(0, 0, -0.17), (0, 0, 0.17)], r, 8, "LOG")
            for sz in (-1, 1):
                pts = [(np.cos(q) * r, np.sin(q) * r, sz * 0.17) for q in np.arange(8) / 8 * 2 * np.pi]
                k.face(pts if sz > 0 else pts[::-1], "ENDGRAIN")
    k.solid(-0.21, 0.21, 0.0, 0.34, -0.21, 0.21)


@piece
def fire_irons(k):
    k.cyl(0, 0, 0.085, 0.0, 0.015, 12, "IRON"), k.tube([(0, 0.01, 0), (0, 0.62, 0)], 0.007, 6, "IRON")
    k.lathe([(0.0, 0.60), (0.018, 0.615), (0.018, 0.63), (0.0, 0.65)], 8, "BRASS")
    for i in range(3):
        a = i * 2.094
        x, z = np.cos(a) * 0.05, np.sin(a) * 0.05
        k.tube([(x, 0.05, z), (x, 0.56, z)], 0.005, 5, "IRON"), k.lathe([(0.0, 0.54), (0.010, 0.55), (0.010, 0.59), (0.0, 0.60)], 6, "BRASS", x, z)
    k.box(0.02, 0.08, 0.03, 0.12, -0.006, 0.006, "IRON")
    k.solid(-0.08, 0.08, 0.0, 0.6, -0.08, 0.08)


@piece
def radiator(k, w=0.90, h=0.60):
    x = w / 2
    n = int(w / 0.045)
    xs = np.linspace(-x, x, n * 2 + 1)
    # Pressed steel in waves.
    prof = np.array([0.075 if i % 2 else 0.095 for i in range(len(xs))])
    P = np.array([[(a, y, z) for y, z in ((0.12, 0.060), (0.15, p), (h + 0.07, p), (h + 0.10, 0.060))] for a, p in zip(xs, prof)])
    k.grid(P, "WHITE")
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x + 0.004)))
        k.box(a, b, 0.12, h + 0.10, 0.03, 0.085, "WHITE")
    k.box(-x, x, h + 0.09, h + 0.104, 0.03, 0.088, "WHITE")
    for s in (-1, 1):
        k.tube([(s * (x + 0.035), 0.0, 0.055), (s * (x + 0.035), 0.16, 0.055), (s * (x - 0.01), 0.16, 0.055)], 0.0085, 6, "COPPER" if False else "WHITE")
    k.cyl(x + 0.035, 0.055, 0.020, 0.16, 0.235, 10, "WHITE")
    k.solid(-x, x, 0.0, h + 0.1, 0.0, 0.11)


# --- Hall --------------------------------------------------------------------------------------------------------------------------

@piece
def coats(k, w=0.90, n=3, hats=True, seed=0):
    """Board with hooks and what hangs there; hangs at 1.72 m."""
    x = w / 2
    k.rbox(-x, x, 1.68, 1.78, 0.0, 0.020, "WOOD_A", 0.005)
    hooks = 5
    for i in range(hooks):
        c = -x + 0.09 + (w - 0.18) * i / (hooks - 1)
        k.tube([(c, 1.70, 0.02), (c, 1.695, 0.055), (c, 1.735, 0.075)], 0.006, 5, "BRASS"), k.tube([(c, 1.75, 0.02), (c, 1.755, 0.060), (c, 1.79, 0.085)], 0.006, 5, "BRASS")
    rng = np.random.default_rng(seed + 40)
    for j in range(n):
        i = [0, 2, 4, 1, 3][j]
        c = -x + 0.09 + (w - 0.18) * i / (hooks - 1)
        coat(k, c, 1.73, 0.055, ["COAT_A", "COAT_B", "COAT_C"][j % 3], rng.uniform(0.80, 1.10), rng)
    if hats:
        with k.at(x - 0.09 - (w - 0.18) / 4, 1.735, 0.10, 0.2, -1.1):
            k.lathe([(0.15, 0.0), (0.145, 0.006), (0.095, 0.008), (0.090, 0.07), (0.06, 0.10), (0.0, 0.105)], 14, "TWINE")
    k.solid(-x, x, 0.9, 1.8, 0.0, 0.22)


def coat(k, x, y, z, code, length, rng):
    """Hangs from its loop: shoulders fall together, the hem falls in folds."""
    n, m = 14, 8
    P = np.zeros((n + 1, m + 1, 3))
    ph = rng.random(3) * 6.28
    for j in range(m + 1):
        t = j / m                                 # from the loop down
        half = 0.05 + 0.17 * min(t / 0.22, 1.0) ** 0.7 + 0.03 * t
        deep = 0.04 + 0.055 * min(t / 0.2, 1.0)
        for i in range(n + 1):
            a = np.pi * (i / n)
            fold = 1 + 0.16 * t * np.sin(a * 7 + ph[0]) + 0.06 * np.sin(a * 13 + ph[1])
            P[i, m - j] = (x - np.cos(a) * half * (1 + 0.05 * np.sin(a * 5 + ph[2]) * t), y - t * length, z + np.sin(a) * deep * fold)
    k.grid(P, code)
    # Front edge with buttons, collar, two sleeves.
    for i in range(4):
        yy = y - 0.30 - i * 0.14
        k.rbox(x + 0.010, x + 0.028, yy, yy + 0.018, z + 0.095, z + 0.112, "BLACK", 0.004)
    k.cushion(x - 0.075, x + 0.075, y - 0.075, y + 0.005, z, z + 0.075, code, 0.03, 0.01, 4)
    for s in (-1, 1):
        k.tube([(x + s * 0.17, y - 0.13, z + 0.045), (x + s * 0.215, y - 0.34, z + 0.055), (x + s * 0.205, y - 0.62, z + 0.075)], [0.058, 0.052, 0.045], 8, code)


@piece
def boots(k, n=3, seed=0):
    """Shoes and rubber boots kicked off beside the door."""
    rng = np.random.default_rng(seed + 50)
    for i in range(n):
        for s in (0, 1):
            with k.at(-0.20 * (n - 1) / 1.6 + i * 0.25 + s * 0.095, 0.0, 0.16 + rng.uniform(-0.03, 0.03), rng.uniform(-0.25, 0.25)):
                tall = i == 0
                code = "BOOT" if tall else ("BOOT2" if i % 2 else "COAT_B")
                k.cushion(-0.045, 0.045, 0.012, 0.085 if tall else 0.07, -0.13, 0.13, code, 0.035, 0.006, 4)
                k.rbox(-0.047, 0.047, 0.0, 0.016, -0.133, 0.134, "RUBBER", 0.006)
                h = 0.34 if tall else 0.10
                k.lathe([(0.046, 0.05), (0.050, h * 0.6), (0.056, h), (0.047, h), (0.040, h * 0.6), (0.0, 0.08)], 10, code, 0.0, -0.075)
    k.solid(-0.35, 0.35, 0.0, 0.25, 0.0, 0.30)


@piece
def umbrella_stand(k):
    k.lathe([(0.0, 0.004), (0.10, 0.0), (0.115, 0.05), (0.105, 0.30), (0.12, 0.48), (0.108, 0.48), (0.095, 0.30), (0.10, 0.05)], 14, "POT")
    for i, (a, c) in enumerate(((0.3, "COAT_B"), (2.2, "GREEN"), (4.4, "WOOD_A"))):
        x, z = np.cos(a) * 0.05, np.sin(a) * 0.05
        if i < 2:
            k.tube([(x * 0.3, 0.03, z * 0.3), (x, 0.32, z), (x * 1.5, 0.60, z * 1.5)], [0.012, 0.032, 0.014], 8, c), k.tube([(x * 1.5, 0.60, z * 1.5), (x * 1.9, 0.82, z * 1.9), (x * 1.9 + 0.03, 0.86, z * 1.9), (x * 1.9 + 0.06, 0.82, z * 1.9)], 0.009, 6, "WOOD_A")
        else:
            k.tube([(x * 0.3, 0.03, z * 0.3), (x * 1.9, 0.86, z * 1.9)], 0.011, 6, c), k.lathe([(0.0, 0.85), (0.02, 0.86), (0.024, 0.885), (0.0, 0.905)], 8, c, x * 1.9, z * 1.9)
    k.solid(-0.11, 0.11, 0.0, 0.7, -0.11, 0.11)


@piece
def rug(k, w=1.4, l=2.0, code="RUG_A"):
    """Lies free; a corner that has been tripped over."""
    n, m = 10, 12
    P, U = np.zeros((n + 1, m + 1, 3)), np.zeros((n + 1, m + 1, 2))
    for i in range(n + 1):
        for j in range(m + 1):
            u, v = i / n, j / m
            lift = 0.022 * max(0.0, (u + v) - 1.78) / 0.22
            P[i, j] = ((u - 0.5) * w, 0.011 + lift + 0.0025 * np.sin(u * 9 + v * 4) * np.sin(v * 7), -(v - 0.5) * l)
            U[i, j] = (u, 1 - v)
    k.grid(P, code, U)
    e = 0.011
    for (a, b) in (((-w / 2, l / 2), (w / 2, l / 2)), ((w / 2, l / 2), (w / 2, -l / 2)), ((w / 2, -l / 2), (-w / 2, -l / 2)), ((-w / 2, -l / 2), (-w / 2, l / 2))):
        k.face([(a[0], 0, a[1]), (b[0], 0, b[1]), (b[0], e, b[1]), (a[0], e, a[1])], code, uv=[(0.02, 0.98), (0.98, 0.98), (0.98, 0.97), (0.02, 0.97)])


@piece
def doormat(k, w=0.70, d=0.42):
    k.rbox(-w / 2, w / 2, 0.0, 0.018, -d / 2, d / 2, "DOORMAT", 0.006, skip="b")
