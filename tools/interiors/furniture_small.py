"""Lamps, plants, clocks, pictures, and what people leave lying about."""
import numpy as np

from furniture import PIECES, cup, mirror, piece, plate, vase
from furniture_kitchen import full_cup

CIRCLE = np.arange(29) / 28 * 2 * np.pi
UPRIGHT = np.array([0, 0, 1.0])


# --- Lamps. Group 1 hangs from the ceiling and goes on with the switch at the door, group 2 stands about. --------

def shade(k, y0, y1, r0, r1, code, x=0.0, z=0.0, n=20):
    """Open cone of cloth, seen from outside and inside."""
    a = np.arange(n + 1) / n * 2 * np.pi
    P = np.array([[(x + np.sin(q) * r, y, z + np.cos(q) * r) for y, r in ((y0, r0), ((y0 + y1) / 2, (r0 + r1) / 2), (y1, r1))] for q in a])
    k.grid(P, code, both=True)


def ball(r, y=0.0, n=9, flat=1.0, cut=1.0):
    t = np.linspace(-np.pi / 2 * cut, np.pi / 2 * cut, n)
    return [(np.cos(q) * r, y + np.sin(q) * r * flat) for q in t]


@piece
def pendant(k, style="cone", drop=0.42, power=1.0):
    """Hangs from the origin."""
    y = -drop
    k.lathe([(0.0, -0.028), (0.035, -0.024), (0.045, 0.0)], 12, "WHITE")
    k.tube([(0, -0.02, 0), (0, y + 0.02, 0)], 0.0035, 5, "WHITE")
    if style == "cone":
        shade(k, y - 0.17, y + 0.03, 0.19, 0.075, "SHADE_A")
        k.lathe([(0.0, y - 0.075), (0.020, y - 0.068), (0.030, y - 0.045), (0.022, y - 0.02), (0.013, y)], 10, "BULB")
        k.lamp(1, 0, y - 0.07, 0, power, 0.12, 0.5, 1.0, 0.55)
    elif style == "globe":
        k.lathe(ball(0.13, y - 0.08), 18, "BULB")
        k.lathe([(0.05, y + 0.030), (0.045, y + 0.055), (0.0, y + 0.06)], 12, "BRASS")
        k.lamp(1, 0, y - 0.08, 0, power, 0.14, 0.9, 1.0, 1.0)
    elif style == "paper":
        k.lathe([(r * (1 + 0.02 * (-1) ** i), h) for i, (r, h) in enumerate(ball(0.20, y - 0.12, 12, 0.9, 0.86))], 20, "BULB")
        k.lamp(1, 0, y - 0.12, 0, power, 0.2, 0.9, 1.0, 1.0)
    elif style == "enamel":
        k.lathe([(0.17, y - 0.10), (0.165, y - 0.08), (0.06, y - 0.01), (0.035, y + 0.05), (0.0, y + 0.055)], 18, "GREEN")
        k.grid(np.array([[(np.sin(q) * r, h, np.cos(q) * r) for r, h in ((0.168, y - 0.10), (0.16, y - 0.084), (0.055, y - 0.018), (0.0, y))] for q in np.arange(19) / 18 * 2 * np.pi]), "WHITE", flip=True)
        k.lathe([(0.0, y - 0.095), (0.020, y - 0.088), (0.030, y - 0.065), (0.015, y - 0.02)], 10, "BULB")
        k.lamp(1, 0, y - 0.09, 0, power, 0.12, 0.06, 1.2, 0.8)
    elif style == "bulb":
        k.cyl(0, 0, 0.016, y - 0.005, y + 0.03, 8, "WHITE")
        k.lathe([(0.0, y - 0.088), (0.022, y - 0.080), (0.031, y - 0.055), (0.022, y - 0.02), (0.013, y - 0.004)], 12, "BULB")
        k.lamp(1, 0, y - 0.05, 0, power, 0.06, 1.0, 1.0, 1.0)
    elif style == "arms":
        # Three brass arms with small shades.
        k.lathe([(0.0, y - 0.14), (0.018, y - 0.12), (0.030, y - 0.08), (0.014, y - 0.04), (0.010, y + 0.02), (0.022, y + 0.04), (0.0, y + 0.05)], 12, "BRASS")
        for i in range(3):
            with k.at(0, y - 0.07, 0, i * 2.0944 + 0.4):
                k.tube([(0, 0, 0.02), (0, -0.045, 0.09), (0, -0.045, 0.17), (0, -0.005, 0.21)], 0.007, 6, "BRASS")
                k.lathe([(0.022, -0.005), (0.026, 0.0), (0.0, 0.004)], 10, "BRASS", 0, 0.21)
                k.lathe([(0.008, 0.0), (0.012, 0.02), (0.010, 0.055), (0.0, 0.07)], 8, "BULB", 0, 0.21)
                shade(k, 0.035, 0.115, 0.062, 0.036, "SHADE_A", 0.0, 0.21, 14)
        k.lamp(1, 0, y - 0.03, 0, power * 1.1, 0.2, 0.9, 0.9, 0.8)


@piece
def ceiling_light(k, style="dish", power=0.9):
    """Flat on a low ceiling."""
    if style == "dish":
        k.lathe([(0.0, -0.095), (0.09, -0.085), (0.145, -0.045), (0.155, -0.012)], 20, "BULB")
        k.lathe([(0.155, -0.014), (0.165, -0.010), (0.165, 0.0)], 20, "BRASS")
        k.lamp(1, 0, -0.10, 0, power, 0.12, 0.25, 1.0, 1.0)
    elif style == "tube":
        k.rbox(-0.61, 0.61, -0.035, 0.0, -0.035, 0.035, "WHITE", 0.006, skip="t")
        k.tube([(-0.57, -0.062, 0), (0.57, -0.062, 0)], 0.019, 8, "BULB")
        for s in (-1, 1):
            k.box(s * 0.59 - 0.018, s * 0.59 + 0.018, -0.08, -0.03, -0.02, 0.02, "WHITE")
            k.lamp(1, s * 0.3, -0.10, 0, power * 0.6, 0.1, 0.3, 1.0, 1.0)
    elif style == "spots":
        k.box(-0.40, 0.40, -0.022, 0.0, -0.02, 0.02, "WHITE", skip="t")
        for i in range(3):
            with k.at(-0.30 + i * 0.30, -0.06, 0, 0.5 * (i - 1), 0.35):
                k.lathe([(0.036, -0.07), (0.034, -0.01), (0.018, 0.03), (0.0, 0.032)], 12, "WHITE")
                k.cyl(0, 0, 0.030, -0.069, -0.067, 12, "BULB", top=False, bottom=True)
        k.lamp(1, 0, -0.13, 0, power, 0.2, 0.1, 1.0, 0.9)


@piece
def table_lamp(k, style="vase", power=0.38, h=0.46):
    feet = {"vase": ([(0.0, 0.0), (0.065, 0.0), (0.065, 0.012), (0.045, 0.02), (0.085, 0.10), (0.070, 0.18), (0.024, 0.24), (0.018, 0.27)], "CHINA_B"),
            "wood": ([(0.0, 0.0), (0.075, 0.0), (0.075, 0.015), (0.03, 0.03), (0.022, 0.08), (0.038, 0.13), (0.020, 0.19), (0.016, 0.27)], "WOOD_A"),
            "brass": ([(0.0, 0.0), (0.07, 0.0), (0.068, 0.018), (0.02, 0.03), (0.010, 0.06), (0.018, 0.10), (0.010, 0.13), (0.010, 0.27)], "BRASS"),
            "ball": (ball(0.082, 0.085, 8) + [(0.012, 0.19), (0.012, 0.27)], "POT")}
    k.lathe(feet[style][0], 16, feet[style][1])
    k.lathe([(0.010, 0.27), (0.012, 0.30), (0.026, 0.335), (0.020, 0.37), (0.0, 0.38)], 8, "BULB2")
    shade(k, h - 0.17, h, 0.145, 0.075, "SHADE_B", n=16)
    k.lamp(2, 0, 0.35, 0, power, 0.10, 0.9, 0.9, 0.42)
    k.use("lamp", 0.0, 0.26, 0.0)


@piece
def floor_lamp(k, style="wood", power=0.6):
    code = {"wood": "WOOD_A", "brass": "BRASS"}.get(style, "CHROME")
    k.lathe([(0.0, 0.0), (0.15, 0.0), (0.15, 0.018), (0.05, 0.035), (0.018, 0.05), (0.022, 0.40), (0.016, 0.44), (0.024, 0.50), (0.014, 0.56), (0.013, 1.36)], 14, code)
    k.lathe([(0.012, 1.36), (0.028, 1.41), (0.022, 1.45), (0.0, 1.46)], 8, "BULB2")
    shade(k, 1.31, 1.58, 0.21, 0.11, "SHADE_A", n=18)
    k.lamp(2, 0, 1.44, 0, power, 0.14, 1.0, 1.0, 0.45)
    k.use("lamp", 0.0, 1.15, 0.0)
    k.solid(-0.12, 0.12, 0.0, 1.5, -0.12, 0.12)


@piece
def wall_light(k, power=0.35, y=1.75):
    k.rbox(-0.03, 0.03, y - 0.07, y + 0.05, 0.0, 0.015, "BRASS", 0.005, skip="k")
    k.tube([(0, y - 0.03, 0.015), (0, y - 0.05, 0.07), (0, y - 0.01, 0.10)], 0.006, 6, "BRASS")
    k.lathe([(0.012, y - 0.01), (0.020, y + 0.03), (0.0, y + 0.06)], 8, "BULB2", 0, 0.10)
    shade(k, y - 0.005, y + 0.115, 0.075, 0.045, "SHADE_B", 0, 0.10, 12)
    k.lamp(2, 0, y + 0.04, 0.11, power, 0.08, 1.0, 0.9, 0.5)


# --- On the walls --------------------------------------------------------------------------------------------------

def frame(k, w, h, y, code, wide=0.013, deep=0.022):
    x = w / 2
    k.sweep([(wide, 0.0), (wide, deep * 0.45), (0.0, deep), (-wide, deep * 0.8), (-wide, 0.0)], [(-x, y - h / 2, 0), (x, y - h / 2, 0), (x, y + h / 2, 0), (-x, y + h / 2, 0)], code, closed=True, up=UPRIGHT)


@piece
def picture(k, cell=0, w=0.40, h=0.30, y=1.55, code="WOOD_A", sheet="PRINTS", mount=0.035):
    """Landscapes, flowers, patterns: nobody's portrait."""
    x = w / 2
    frame(k, w, h, y, code)
    if mount:
        k.rect(-x, x, y - h / 2, y + h / 2, 0.005, "PAPERW")
    k.picture(-x + mount, x - mount, y - h / 2 + mount, y + h / 2 - mount, 0.006, sheet, cell, 2 if sheet == "PAINTINGS" else 4)


@piece
def wall_mirror(k, w=0.45, h=0.60, y=1.55, code="WOOD_A"):
    frame(k, w, h, y, code, 0.018, 0.028)
    mirror(k, -w / 2, w / 2, y - h / 2, y + h / 2, 0.012)


def dial(k, face, r, y, z):
    """Round piece of the sheet of faces."""
    c, s = face % 4, face // 4
    k.face([(np.cos(q) * r, y + np.sin(q) * r, z) for q in CIRCLE[:-1]], "FACES", uv=[((c + 0.5 + 0.485 * np.cos(q)) / 4, (s + 0.5 - 0.485 * np.sin(q)) / 4) for q in CIRCLE[:-1]])


def hands(k, r, y, z):
    """Hour and minute hand. All their corners lie on the pin, the way from there is in the UVs: the shader
    turns them to the hour it is (interior.gdshaderinc)."""
    for number, (long, wide, back) in enumerate(((0.52, 0.055, 0.12), (0.80, 0.035, 0.15)), 1):
        q = [(-wide * r, -back * r), (wide * r, -back * r), (wide * 0.5 * r, long * r), (-wide * 0.5 * r, long * r)]
        k._add(np.tile([0.0, y, z + 0.0015 * number], (4, 1)), np.tile([0.0, 0.0, 1.0], (4, 1)), np.array(q), np.array([(0, 1, 2), (0, 2, 3)]), "HANDS", par=float(number))


@piece
def wall_clock(k, face=1, r=0.13, y=1.95):
    with k.at(0, y, 0, 0.0, np.pi / 2):
        k.lathe([(r * 1.10, 0.0), (r * 1.12, 0.03), (r * 1.02, 0.042), (r * 0.97, 0.030)], 28, {1: "WHITE", 2: "WOOD_A"}.get(face, "BRASS"))
    dial(k, face, r, y, 0.030)
    hands(k, r, y, 0.032)
    k.use("clock", 0.0, y, 0.03)


@piece
def mantel_clock(k):
    k.rbox(-0.14, 0.14, 0.0, 0.03, -0.055, 0.055, "WOOD_A", 0.006)
    a = np.linspace(0, np.pi, 12)
    prof = [(0.10, 0.03), (0.10, 0.12)] + [(np.cos(q) * 0.10, 0.12 + np.sin(q) * 0.10) for q in a[1:-1]] + [(-0.10, 0.12), (-0.10, 0.03)]
    k.face([(p[0], p[1], 0.045) for p in prof], "WOOD_A")
    for p, q in zip(prof[:-1], prof[1:]):
        k.face([(p[0], p[1], 0.045), (p[0], p[1], -0.04), (q[0], q[1], -0.04), (q[0], q[1], 0.045)], "WOOD_A", g="x")
    dial(k, 2, 0.068, 0.125, 0.048)
    hands(k, 0.068, 0.125, 0.049)
    with k.at(0, 0.125, 0.045, 0.0, np.pi / 2):
        k.lathe([(0.078, 0.0), (0.076, 0.008), (0.067, 0.005)], 20, "BRASS")
    k.use("clock", 0.0, 0.12, 0.05)


@piece
def switch(k, y=1.18):
    """Light switch beside a door."""
    k.rbox(-0.043, 0.043, y - 0.043, y + 0.043, 0.0, 0.009, "WHITE", 0.004, skip="k")
    k.picture(-0.040, 0.040, y - 0.040, y + 0.040, 0.0093, "FACES", 7)
    k.use("switch", 0.0, y, 0.01)


@piece
def socket(k, y=0.32):
    k.rbox(-0.073, 0.073, y - 0.043, y + 0.043, 0.0, 0.009, "WHITE", 0.004, skip="k")
    k.picture(-0.070, 0.070, y - 0.040, y + 0.040, 0.0093, "FACES", 8, part=(0, 0.21, 1, 0.79))


@piece
def thermostat(k, y=1.45):
    k.rbox(-0.042, 0.042, y - 0.042, y + 0.042, 0.0, 0.028, "WHITE", 0.006, skip="k")
    k.picture(-0.037, 0.037, y - 0.037, y + 0.037, 0.0284, "FACES", 10)


@piece
def meter_box(k, y=1.75):
    k.rbox(-0.17, 0.17, y - 0.02, y + 0.28, 0.0, 0.10, "WHITE", 0.006, skip="k")
    k.picture(-0.12, 0.02, y + 0.05, y + 0.19, 0.1004, "FACES", 15)
    k.tube([(0.09, y - 0.02, 0.04), (0.09, 0.10, 0.02)], 0.009, 5, "WHITE")


@piece
def calendar(k, y=1.55, cell=2):
    k.picture(-0.15, 0.15, y - 0.21, y + 0.21, 0.006, "PAPERS", cell)
    k.box(-0.15, 0.15, y - 0.21, y + 0.21, 0.0, 0.0058, "PAPERW", skip="kf")


@piece
def pinboard(k, y=1.50, w=0.62, h=0.46):
    k.picture(-w / 2 + 0.01, w / 2 - 0.01, y - h / 2 + 0.01, y + h / 2 - 0.01, 0.008, "PAPERS", 13)
    frame(k, w, h, y, "WOOD_C", 0.011, 0.018)


@piece
def plates_on_wall(k, y=1.6):
    for i, (x, yy, r) in enumerate(((-0.24, 0.0, 0.11), (0.03, 0.12, 0.13), (0.28, -0.03, 0.10), (0.05, -0.18, 0.09))):
        with k.at(x, y + yy - r, 0.0):
            plate(k, r, "CHINA_A" if i % 2 else "CHINA_B")


# --- Plants --------------------------------------------------------------------------------------------------------

def pot(k, r, h, code="TERRACOTTA", y=0.0):
    k.lathe([(0.0, y), (r * 0.72, y), (r * 0.96, y + h * 0.80), (r * 1.08, y + h * 0.80), (r * 1.10, y + h), (r * 0.98, y + h), (r * 0.94, y + h * 0.86), (0.0, y + h * 0.86)], 14, [code] * 6 + ["SOIL"])


@piece
def plant(k, kind="fern", scale=1.0, code="POT", seed=0):
    rng = np.random.default_rng(seed + 70)
    s = scale
    if kind == "fern":
        pot(k, 0.085 * s, 0.14 * s, code)
        for i in range(17):
            k.leafy(0, 0.12 * s, 0, rng.uniform(0.24, 0.36) * s, 0.055 * s, i * 2.4, rng.uniform(0.7, 1.35), "LEAF", rng.uniform(1.3, 2.0), 4, 0.15)
    elif kind == "rubber":
        pot(k, 0.13 * s, 0.24 * s, code)
        k.tube([(0, 0.2 * s, 0), (0.02 * s, 0.7 * s, 0.01), (0.0, 1.25 * s, 0.02)], [0.013 * s, 0.010 * s, 0.006 * s], 6, "SOIL")
        for i in range(15):
            k.leafy(0.01, (0.36 + i * 0.062) * s, 0.01, rng.uniform(0.20, 0.27) * s, 0.115 * s, i * 2.4, rng.uniform(0.5, 1.0), "LEAF2", rng.uniform(0.5, 1.0), 3, 0.18)
        k.solid(-0.14 * s, 0.14 * s, 0, 1.2 * s, -0.14 * s, 0.14 * s)
    elif kind == "spider":
        pot(k, 0.075 * s, 0.13 * s, code)
        for i in range(24):
            k.leafy(0, 0.12 * s, 0, rng.uniform(0.22, 0.34) * s, 0.018 * s, i * 2.4, rng.uniform(0.8, 1.4), "LEAF3", rng.uniform(1.5, 2.4), 4, 0.2)
    elif kind == "geranium":
        pot(k, 0.070 * s, 0.12 * s)
        for i in range(16):
            a, r, h = i * 2.4, rng.uniform(0.03, 0.10) * s, rng.uniform(0.16, 0.26) * s
            k.leafy(np.cos(a) * r, h, np.sin(a) * r, 0.065 * s, 0.075 * s, 1.57 - a, 0.35, "LEAF", 0.6, 2, 0.15)
        for i in range(3):
            a = i * 2.1
            c = np.array([np.cos(a) * 0.05, 0.31, np.sin(a) * 0.05]) * s
            k.tube([(c[0] * 0.4, 0.11 * s, c[2] * 0.4), tuple(c)], 0.0025, 3, "LEAF")
            for j in range(9):
                k.leafy(*c, 0.028 * s, 0.024 * s, j * 2.4, 0.1 + (j % 3) * 0.5, "BLOOM", 0.4, 2, 0.1)
    elif kind == "cactus":
        pot(k, 0.05 * s, 0.075 * s)
        a = np.arange(21) / 20 * 2 * np.pi
        P = np.array([[(np.sin(q) * r * (1 + 0.12 * (-1) ** i), y, np.cos(q) * r * (1 + 0.12 * (-1) ** i)) for r, y in ((0.026, 0.06), (0.036, 0.10), (0.034, 0.15), (0.018, 0.185), (0.0, 0.19))] for i, q in enumerate(a)]) * s
        k.grid(P, "LEAF2", uv=np.full((21, 5, 2), 0.3))
    elif kind == "ivy":
        pot(k, 0.065 * s, 0.11 * s, code)
        for v in range(9):
            a = v * 0.7 + rng.uniform(-0.2, 0.2)
            vine = [np.array([np.cos(a) * 0.03, 0.11, np.sin(a) * 0.03]) * s]
            for i in range(7):
                out = 0.024 * max(1 - i * 0.22, 0.08)
                vine.append(vine[-1] + np.array([np.cos(a) * out, 0.022 - i * 0.014, np.sin(a) * out]) * s)
                k.leafy(*vine[-1], 0.062 * s, 0.058 * s, 1.57 - a + (0.9 if i % 2 else -0.9), 0.0, "LEAF", 0.9, 2, 0.2)
            k.tube(vine, 0.0016, 3, "LEAF")


@piece
def flowers(k, h=0.20, n=7):
    vase(k, 0, 0, 0, h, "CHINA_B", None, n)


# --- What lies about ------------------------------------------------------------------------------------------------

@piece
def telephone(k, code="CREAM"):
    lo, hi = 0.022, 0.060
    k.face([(-0.09, lo, 0.10), (0.09, lo, 0.10), (0.08, hi, -0.07), (-0.08, hi, -0.07)], code)
    for q in ([(-0.09, 0, 0.10), (0.09, 0, 0.10), (0.09, lo, 0.10), (-0.09, lo, 0.10)], [(0.09, 0, 0.10), (0.08, 0, -0.07), (0.08, hi, -0.07), (0.09, lo, 0.10)], [(0.08, 0, -0.07), (-0.08, 0, -0.07), (-0.08, hi, -0.07), (0.08, hi, -0.07)],
              [(-0.08, 0, -0.07), (-0.09, 0, 0.10), (-0.09, lo, 0.10), (-0.08, hi, -0.07)]):
        k.face(q, code)
    with k.at(0.028, lo + 0.0015, 0.095, 0.0, -np.pi / 2 + np.arctan2(hi - lo, 0.17)):
        k.picture(-0.045, 0.045, 0.0, 0.11, 0.0, "FACES", 9)
    with k.at(-0.048, 0.075, 0.005, 0.0, 0.10):
        k.rbox(-0.022, 0.022, -0.010, 0.012, -0.10, 0.10, code, 0.008)
        for s in (-1, 1):
            k.rbox(-0.026, 0.026, -0.024, 0.006, s * 0.078 - 0.026, s * 0.078 + 0.026, code, 0.010)
    k.tube([(-0.05, 0.04, 0.11), (-0.09, 0.012, 0.15), (-0.13, 0.010, 0.08), (-0.10, 0.012, 0.0), (-0.07, 0.02, -0.05)], 0.004, 5, code)
    k.use("telephone", 0.0, 0.08, 0.0)


@piece
def radio(k, code="WOOD_A"):
    k.rbox(-0.145, 0.145, 0.006, 0.175, -0.045, 0.045, code, 0.008)
    k.picture(-0.137, 0.137, 0.013, 0.168, 0.0456, "FACES", 3, part=(0, 0.20, 1, 0.80))
    k.tube([(0.12, 0.175, -0.03), (0.02, 0.42, -0.03)], 0.0022, 4, "CHROME")
    k.tube([(-np.cos(q) * 0.10, 0.17 + 0.045 * np.sin(q), 0.0) for q in np.linspace(0, np.pi, 6)], 0.005, 5, "BLACK")
    k.use("radio", 0.0, 0.10, 0.045)


@piece
def hifi(k):
    k.rbox(-0.21, 0.21, 0.0, 0.10, -0.15, 0.13, "BLACK", 0.004)
    k.picture(-0.205, 0.205, 0.004, 0.096, 0.1304, "FACES", 4, part=(0, 0.50, 1, 1))
    for s in (-1, 1):
        k.rbox(s * 0.32 - 0.085, s * 0.32 + 0.085, 0.0, 0.29, -0.10, 0.10, "BLACK", 0.006)
        for y, r in ((0.11, 0.06), (0.23, 0.026)):
            with k.at(s * 0.32, y, 0.1004, 0.0, np.pi / 2):
                k.lathe([(r, 0.0), (r * 1.03, 0.004), (r * 0.35, -0.0003)], 16, "GREY")


@piece
def alarm_clock(k):
    k.rbox(-0.07, 0.07, 0.0, 0.065, -0.04, 0.035, "BLACK", 0.008)
    k.picture(-0.062, 0.062, 0.008, 0.058, 0.0354, "FACES", 12, part=(0, 0.28, 1, 0.70))


@piece
def newspaper(k, cell=0):
    k.box(-0.15, 0.15, 0.0, 0.008, -0.105, 0.105, "PAPERW", skip="bt")
    k.flat(-0.15, 0.15, -0.105, 0.105, 0.0082, "PAPERS", cell, 4, (0, 0, 1, 0.7))


@piece
def magazines(k, n=4, seed=0):
    rng = np.random.default_rng(seed + 80)
    for i in range(n):
        with k.at(rng.uniform(-0.02, 0.02), i * 0.007, rng.uniform(-0.02, 0.02), rng.uniform(-0.35, 0.35)):
            k.box(-0.105, 0.105, 0.0, 0.0066, -0.145, 0.145, "PAPERW", skip="bt")
            k.flat(-0.105, 0.105, -0.145, 0.145, 0.0067, "PAPERS", int(rng.integers(4, 7)))


@piece
def open_book(k):
    n = 5
    for s in (-1, 1):
        xs = np.linspace(0, 0.115, n) if s > 0 else np.linspace(-0.115, 0, n)
        P = np.array([[(x, 0.004 + 0.018 * np.sin(np.pi * min(abs(x) / 0.115, 1) ** 0.6), z) for z in (0.09, -0.09)] for x in xs])
        u = np.linspace(0.5, 0.99, n) if s > 0 else np.linspace(0.01, 0.5, n)
        k.grid(P, "PAPERS", np.array([[((3 + a) / 4, (3 + b) / 4) for b in (0.92, 0.08)] for a in u]))
    k.box(-0.12, 0.12, 0.0, 0.004, -0.095, 0.095, "RED", skip="b")


@piece
def mug(k, code="CHINA_A", full=True):
    full_cup(k, code) if full else cup(k, code)


@piece
def tray(k, code="WOOD_C"):
    k.rbox(-0.20, 0.20, 0.0, 0.010, -0.14, 0.14, code, 0.003)
    k.sweep([(0.006, 0.0), (0.006, 0.030), (-0.006, 0.030), (-0.006, 0.0)], [(-0.20, 0.006, -0.14), (-0.20, 0.006, 0.14), (0.20, 0.006, 0.14), (0.20, 0.006, -0.14)], code, closed=True)
    with k.at(-0.07, 0.010, -0.02, 2.6):
        PIECES["teapot"](k)
    for i, (x, z) in enumerate(((0.10, -0.05), (0.12, 0.07))):
        with k.at(x, 0.010, z, 1.0 + i):
            cup(k, "CHINA_A", h=0.06, r=0.042)


@piece
def candlesticks(k, n=2):
    for i in range(n):
        x = (i - (n - 1) / 2) * 0.12
        k.lathe([(0.0, 0.0), (0.042, 0.0), (0.040, 0.010), (0.012, 0.020), (0.018, 0.06), (0.009, 0.09), (0.014, 0.13), (0.020, 0.14), (0.0, 0.142)], 12, "BRASS", x)
        k.cyl(x, 0, 0.010, 0.14, 0.24 + 0.03 * i, 8, "WAX")
        k.tube([(x, 0.24 + 0.03 * i, 0), (x + 0.001, 0.25 + 0.03 * i, 0)], 0.0012, 3, "BLACK")


@piece
def photo(k, cell=0, w=0.13, h=0.17, code="WOOD_B"):
    """Small frame that leans back on its foot: landscapes and flowers, nobody."""
    with k.at(0, 0, 0, 0.0, -0.20):
        k.rbox(-w / 2, w / 2, 0.0, h, -0.008, 0.006, code, 0.004)
        k.picture(-w / 2 + 0.014, w / 2 - 0.014, 0.014, h - 0.014, 0.0064, "PRINTS", cell)
    k.beam((0, h * 0.62, -h * 0.13), (0, 0.0, -h * 0.42), 0.03, 0.003, "CARD")


@piece
def ornament(k, kind="jug", code="CHINA_B"):
    if kind == "jug":
        vase(k, 0, 0, 0, 0.17, code, 0.055)
        k.tube([(0.045 + 0.035 * np.cos(q), 0.105 + 0.045 * np.sin(q), 0) for q in np.linspace(-1.2, 1.2, 6)], 0.006, 5, code)
    elif kind == "bird":
        k.tube([(0, 0.035 + 0.012 * np.sin(q * 3), -0.06 + q * 0.12) for q in np.linspace(0, 1, 8)], [0.004, 0.012, 0.020, 0.026, 0.027, 0.022, 0.012, 0.006], 10, code)
        k.lathe([(0.0, 0.055), (0.015, 0.062), (0.018, 0.076), (0.010, 0.090), (0.0, 0.092)], 10, code, 0.0, 0.055)
        k.lathe([(0.0, 0.0), (0.03, 0.0), (0.028, 0.008), (0.006, 0.014), (0.006, 0.03)], 10, code)
    elif kind == "ship":
        k.rbox(-0.10, 0.10, 0.0, 0.016, -0.03, 0.03, "WOOD_A", 0.004)
        k.tube([(-0.075, 0.040, 0), (0, 0.030, 0), (0.09, 0.045, 0)], [0.006, 0.016, 0.004], 8, "WOOD_B")
        k.tube([(0, 0.03, 0), (0, 0.19, 0)], 0.002, 4, "WOOD_A")
        for sail in ([(-0.055, 0.06), (-0.003, 0.055), (-0.003, 0.18)], [(0.003, 0.055), (0.07, 0.06), (0.003, 0.16)]):
            k.face([(x, y, 0.001) for x, y in sail], "PAPERW")
            k.face([(x, y, -0.001) for x, y in sail[::-1]], "PAPERW")
    elif kind == "bowl":
        k.lathe([(0.0, 0.004), (0.035, 0.0), (0.04, 0.012), (0.085, 0.04), (0.10, 0.065), (0.094, 0.065), (0.075, 0.042), (0.0, 0.018)], 16, code)
    elif kind == "box":
        k.rbox(-0.07, 0.07, 0.0, 0.055, -0.05, 0.05, "WOOD_A", 0.005)
        k.rbox(-0.074, 0.074, 0.055, 0.075, -0.054, 0.054, "WOOD_A", 0.007)
        k.rbox(-0.01, 0.01, 0.045, 0.065, 0.05, 0.056, "BRASS", 0.002)


@piece
def knitting(k):
    k.lathe([(0.0, 0.0), (0.11, 0.0), (0.15, 0.10), (0.155, 0.16), (0.145, 0.16), (0.10, 0.02)], 14, "WICKER")
    for x, z, y, r, c in ((-0.05, 0.03, 0.14, 0.055, "RED"), (0.06, 0.02, 0.14, 0.052, "THROW"), (0.0, -0.06, 0.15, 0.050, "BLUE")):
        k.lathe(ball(r, y, 7), 10, c, x, z)
    for s in (-1, 1):
        k.tube([(s * 0.02, 0.12, 0.0), (s * 0.12, 0.34, 0.05)], 0.003, 4, "STEEL")


@piece
def pet_basket(k):
    P = np.array([[(np.sin(q) * r * 0.36, y * (0.55 + 0.45 * abs(np.cos(q / 2)) if y > 0.07 else 1), np.cos(q) * r * 0.28) for r, y in ((0.90, 0.0), (1.0, 0.10), (1.02, 0.19), (0.94, 0.19), (0.88, 0.06))] for q in np.arange(25) / 24 * 2 * np.pi])
    k.grid(P, "WICKER")
    k.cushion(-0.25, 0.25, 0.02, 0.10, -0.17, 0.17, "THROW", 0.06, 0.02, 6, 0.1, 0.008)
    k.solid(-0.36, 0.36, 0.0, 0.2, -0.28, 0.28)


@piece
def boxes(k, seed=0):
    """Cardboard boxes, for lofts and spare rooms."""
    rng = np.random.default_rng(seed + 90)
    for x, y, w, h, d in ((-0.25, 0.0, 0.44, 0.32, 0.36), (0.24, 0.0, 0.40, 0.27, 0.34), (-0.22, 0.32, 0.34, 0.24, 0.29)):
        with k.at(x, y, 0.22, rng.uniform(-0.14, 0.14)):
            k.rbox(-w / 2, w / 2, 0.0, h, -d / 2, d / 2, "CARD", 0.004, skip="b")
            k.box(-0.025, 0.025, h * 0.72, h + 0.001, -d / 2 - 0.001, d / 2 + 0.001, "TWINE", skip="b")
    k.solid(-0.48, 0.45, 0.0, 0.5, 0.0, 0.42)


@piece
def suitcase(k, code="LEATHER"):
    k.rbox(-0.31, 0.31, 0.0, 0.44, 0.02, 0.19, code, 0.02)
    for s in (-1, 1):
        k.box(s * 0.18 - 0.016, s * 0.18 + 0.016, 0.0, 0.442, 0.017, 0.193, "BOOT2")
    k.tube([(-np.cos(q) * 0.06, 0.44 + 0.035 * np.sin(q), 0.105) for q in np.linspace(0, np.pi, 6)], 0.008, 5, "BLACK")
    k.solid(-0.31, 0.31, 0.0, 0.46, 0.02, 0.19)


@piece
def ironing_board(k):
    """Folded, leaning on the wall."""
    with k.at(0, 0, 0.16, 0.0, -0.10):
        a = [(-0.17, 0.02), (0.17, 0.02), (0.17, 1.05), (0.10, 1.32), (0.0, 1.38), (-0.10, 1.32), (-0.17, 1.05)]
        k.face([(x, y, 0.02) for x, y in a], "CURTAIN_C")
        k.face([(x, y, 0.0) for x, y in a[::-1]], "STEEL")
        for p, q in zip(a, a[1:] + a[:1]):
            k.face([(p[0], p[1], 0.02), (p[0], p[1], 0.0), (q[0], q[1], 0.0), (q[0], q[1], 0.02)], "CURTAIN_C")
    k.solid(-0.17, 0.17, 0.0, 1.36, 0.0, 0.18)


@piece
def broom(k):
    k.tube([(0.0, 0.12, 0.14), (0.0, 1.35, 0.03)], 0.012, 7, "WOOD_C")
    k.rbox(-0.15, 0.15, 0.08, 0.12, 0.12, 0.17, "WOOD_C", 0.006)
    k.box(-0.15, 0.15, 0.0, 0.08, 0.115, 0.178, "BRISTLE", skip="t")


@piece
def bucket(k, code="BLUE"):
    k.lathe([(0.0, 0.004), (0.10, 0.0), (0.135, 0.26), (0.142, 0.265), (0.128, 0.255), (0.095, 0.012), (0.0, 0.012)], 16, code)
    k.tube([(-np.cos(q) * 0.137, 0.25 - 0.10 * np.sin(q), 0.05 * np.sin(q) + 0.07) for q in np.linspace(0, np.pi, 8)], 0.003, 4, "STEEL")


@piece
def cushion_floor(k, code="CUSHION_A"):
    k.cushion(-0.24, 0.24, 0.0, 0.13, -0.24, 0.24, code, 0.05, 0.04, 6, 0.2, 0.004)


@piece
def scales(k):
    k.rbox(-0.14, 0.14, 0.012, 0.045, -0.13, 0.13, "WHITE", 0.012)
    k.flat(-0.075, 0.075, -0.11, 0.0, 0.0455, "FACES", 13, 4, (0.0, 0.0, 1.0, 0.7))


@piece
def waste_basket(k, code="WICKER"):
    k.lathe([(0.0, 0.004), (0.10, 0.0), (0.135, 0.28), (0.128, 0.28), (0.095, 0.01), (0.0, 0.01)], 14, code)
    for i in range(3):
        x, z, y = np.cos(i * 2.1) * 0.05, np.sin(i * 2.1) * 0.05, 0.13 + 0.03 * i
        k.cushion(x - 0.035, x + 0.035, y, y + 0.07, z - 0.035, z + 0.035, "PAPERW", 0.02, 0.0, 3, 0.3, 0.012, i)


@piece
def clothes(k, code="COAT_B", seed=0):
    """A jumper thrown over something flat."""
    k.cushion(-0.22, 0.22, 0.0, 0.05, -0.16, 0.16, code, 0.025, 0.010, 7, 0.5, 0.018, seed)
    k.tube([(0.18, 0.025, 0.05), (0.30, 0.03, 0.12), (0.34, 0.02, 0.26)], [0.045, 0.040, 0.034], 8, code)


@piece
def slippers(k, code="COAT_A"):
    for s in (0, 1):
        with k.at(s * 0.12 - 0.06, 0.0, 0.02 * s, 0.12 - 0.3 * s):
            k.cushion(-0.045, 0.045, 0.0, 0.022, -0.13, 0.13, code, 0.02, 0.0, 4)
            k.cushion(-0.045, 0.045, 0.012, 0.065, 0.0, 0.128, code, 0.03, 0.004, 4)


@piece
def keys(k):
    k.lathe([(0.0, 0.004), (0.05, 0.0), (0.07, 0.022), (0.064, 0.022), (0.045, 0.006), (0.0, 0.006)], 12, "CHINA_A")
    for i in range(3):
        with k.at(0.01 * i, 0.012 + 0.003 * i, 0.0, 0.7 * i):
            k.box(-0.004, 0.004, 0.0, 0.002, -0.03, 0.03, "STEEL")
            k.cyl(0, -0.034, 0.010, 0.0, 0.002, 8, "BRASS")


@piece
def post(k):
    """Letters, not opened yet."""
    for i in range(3):
        with k.at(0.02 * i, 0.002 * i, 0.012 * i, 0.3 * i - 0.2):
            k.flat(-0.08, 0.08, -0.045, 0.045, 0.002, "PAPERS", 3, 4, (0, 0.2, 1, 0.8))


@piece
def bottles(k, n=3, seed=0):
    rng = np.random.default_rng(seed + 95)
    for i in range(n):
        x, z = (i - (n - 1) / 2) * 0.085, rng.uniform(-0.02, 0.02)
        k.lathe([(0.0, 0.0), (0.036, 0.0), (0.037, 0.17), (0.013, 0.215), (0.013, 0.275), (0.015, 0.28), (0.0, 0.282)], 12, ["BOTTLE", "AMBER", "JAR"][(i + seed) % 3], x, z)
        k.box(x - 0.028, x + 0.028, 0.05, 0.13, z + 0.030, z + 0.0372, "PAPERW", skip="k")
