"""Draw the signs on the touch controls: resources/ui/signs.png, an atlas of 8 x 6
cells. Lightness is 1 for the pale stroke and 0 for its dark edge, alpha is the
coverage, so one picture reads on a bright sky and in the storm.

Every sign is a handful of strokes in a cell that spans -1..1 with y down. The
order of CELLS is the order in scripts/ui/ui_signs.gd.
"""
import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
CELL = 192
COLUMNS, ROWS = 8, 6
PEN = 0.034       # half the width of a stroke
EDGE = 0.075      # how far the dark edge reaches beyond it
EDGE_ALPHA = 0.46

axis = (np.arange(CELL) + 0.5) / CELL * 2.0 - 1.0
X, Y = np.meshgrid(axis, axis)
PIXEL = 2.0 / CELL


def line(a, b, pen=PEN):
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    t = np.clip(((X - ax) * dx + (Y - ay) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
    return np.hypot(X - ax - dx * t, Y - ay - dy * t) - pen


def path(points, pen=PEN, closed=False):
    points = list(points) + ([points[0]] if closed else [])
    return near(*[line(a, b, pen) for a, b in zip(points, points[1:])])


def circle(at, radius, pen=PEN):
    return np.abs(np.hypot(X - at[0], Y - at[1]) - radius) - pen


def dot(at, radius):
    return np.hypot(X - at[0], Y - at[1]) - radius


def arc(at, radius, start, end, pen=PEN):
    """Degrees, clockwise from the right as y points down."""
    steps = max(int(abs(end - start) / 6), 2)
    return path([(at[0] + math.cos(math.radians(a)) * radius, at[1] + math.sin(math.radians(a)) * radius)
                 for a in np.linspace(start, end, steps + 1)], pen)


def near(*fields):
    out = fields[0]
    for field in fields[1:]:
        out = np.minimum(out, field)
    return out


def turned(points, degrees, shift=(0.0, 0.0)):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(x * c - y * s + shift[0], x * s + y * c + shift[1]) for x, y in points]


def ink(field):
    """Distance to picture: pale stroke with a soft dark edge."""
    stroke = np.clip(0.5 - field / PIXEL, 0, 1)
    edge = np.clip(1.0 - np.maximum(field, 0) / EDGE, 0, 1) ** 1.6 * EDGE_ALPHA
    alpha = stroke + (1 - stroke) * edge
    return np.where(alpha > 1e-4, stroke / np.maximum(alpha, 1e-4), 0), alpha


def under(top, light, alpha):
    """Lay a flat field below a finished picture."""
    l, a = top
    whole = a + (1 - a) * alpha
    return np.where(whole > 1e-4, (l * a + light * (1 - a) * alpha) / np.maximum(whole, 1e-4), 0), whole


def ring(fill_light, fill_alpha):
    inside = np.clip(0.5 - dot((0, 0), 0.885) / PIXEL, 0, 1)
    return under(ink(circle((0, 0), 0.885, 0.017)), fill_light, inside * fill_alpha)


def disc():
    solid = np.clip(0.5 - dot((0, 0), 0.80) / PIXEL, 0, 1)
    edge = np.clip(1.0 - np.maximum(dot((0, 0), 0.80), 0) / 0.18, 0, 1) ** 1.6 * EDGE_ALPHA
    # A little lighter towards the rim, like a lens lying flat.
    glow = solid * (0.30 + 0.38 * np.clip(np.hypot(X, Y) / 0.8, 0, 1) ** 3)
    alpha = glow + (1 - solid) * edge
    return np.where(alpha > 1e-4, glow / np.maximum(alpha, 1e-4), 0), alpha


# --- Signs --------------------------------------------------------------------

def jump():
    # From the side like the runner: arms thrown up, both legs drawn in, well above the ground.
    return near(
        dot((0.17, -0.52), 0.105),
        path([(0.09, -0.35), (-0.05, -0.03)]),
        path([(-0.30, -0.12), (-0.20, -0.31), (0.09, -0.33), (0.29, -0.37), (0.38, -0.56)]),
        path([(-0.05, -0.03), (0.21, 0.04), (0.10, 0.27), (0.22, 0.30)]),
        path([(-0.05, -0.03), (0.02, 0.16), (-0.24, 0.24), (-0.30, 0.14)]),
        path([(-0.33, 0.60), (0.33, 0.60)]))


def crouch():
    return near(
        dot((0.20, -0.20), 0.105),
        path([(0.08, -0.06), (-0.20, 0.14)]),
        path([(-0.20, 0.14), (0.12, 0.17), (-0.02, 0.44), (0.12, 0.44)]),
        path([(0.04, -0.02), (0.14, 0.13), (0.34, 0.06)]),
        path([(-0.36, 0.58), (0.36, 0.58)]))


def stand():
    return near(
        dot((0.0, -0.49), 0.105),
        path([(0.0, -0.32), (0.0, 0.06)]),
        path([(-0.17, 0.02), (-0.13, -0.24), (0.13, -0.24), (0.17, 0.02)]),
        path([(-0.12, 0.44), (0.0, 0.06), (0.12, 0.44)]),
        path([(-0.36, 0.58), (0.36, 0.58)]))


def run():
    return near(
        dot((0.21, -0.47), 0.105),
        path([(0.11, -0.31), (-0.05, 0.04)]),
        path([(-0.33, -0.10), (-0.18, -0.27), (0.11, -0.29), (0.21, -0.08), (0.38, -0.15)]),
        path([(-0.05, 0.04), (0.20, 0.12), (0.14, 0.40), (0.25, 0.42)]),
        path([(-0.05, 0.04), (-0.17, 0.28), (-0.45, 0.31)]))


def use():
    return near(dot((0, 0), 0.13), arc((0, 0), 0.36, -80, 20), arc((0, 0), 0.36, 40, 140), arc((0, 0), 0.36, 160, 260))


def glasses():
    return near(
        circle((-0.26, 0.12), 0.215), circle((0.26, 0.12), 0.215),
        path([(-0.06, 0.03), (0.06, 0.03)]),
        path([(-0.42, -0.03), (-0.36, -0.34), (-0.18, -0.34), (-0.12, -0.04)]),
        path([(0.42, -0.03), (0.36, -0.34), (0.18, -0.34), (0.12, -0.04)]))


def lamp():
    body = turned([(-0.50, -0.085), (0.02, -0.085), (0.14, -0.18), (0.24, -0.18), (0.24, 0.18), (0.14, 0.18), (0.02, 0.085), (-0.50, 0.085)], -45, (-0.06, 0.06))
    rays = [line(*turned([(0.37, 0.0), (0.56, 0.0)], -45, (-0.06, 0.06))),
            line(*turned([(0.36, -0.13), (0.52, -0.23)], -45, (-0.06, 0.06))),
            line(*turned([(0.36, 0.13), (0.52, 0.23)], -45, (-0.06, 0.06)))]
    return near(path(body, closed=True), *rays)


def flare():
    rays = []
    for angle in (-150, -100, -50, 0, 50):
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        rays.append(line((0.15 + c * 0.15, -0.20 + s * 0.15), (0.15 + c * 0.33, -0.20 + s * 0.33)))
    return near(line((-0.32, 0.46), (0.03, -0.04), 0.062), *rays)


def shout():
    return near(
        circle((-0.25, -0.13), 0.165),
        arc((-0.25, 0.52), 0.31, 180, 360),
        *[arc((-0.08, -0.12), radius, -38, 38) for radius in (0.23, 0.39, 0.55)])


def drink():
    shape = [(-0.09, -0.50), (0.09, -0.50), (0.09, -0.31), (0.21, -0.13), (0.21, 0.47), (-0.21, 0.47), (-0.21, -0.13), (-0.09, -0.31)]
    return near(path(shape, closed=True), path([(-0.21, 0.08), (-0.10, 0.03), (0.0, 0.08), (0.10, 0.13), (0.21, 0.08)]))


def chart():
    shape = [(-0.47, -0.28), (-0.16, -0.41), (0.16, -0.28), (0.47, -0.41), (0.47, 0.28), (0.16, 0.41), (-0.16, 0.28), (-0.47, 0.41)]
    return near(path(shape, closed=True), line((-0.16, -0.41), (-0.16, 0.28)), line((0.16, -0.28), (0.16, 0.41)))


def pause():
    return near(line((-0.16, -0.28), (-0.16, 0.28), 0.055), line((0.16, -0.28), (0.16, 0.28), 0.055))


def back():
    return near(line((0.40, 0), (-0.38, 0)), path([(-0.10, -0.30), (-0.40, 0), (-0.10, 0.30)]))


def close():
    return near(line((-0.29, -0.29), (0.29, 0.29)), line((-0.29, 0.29), (0.29, -0.29)))


def shutter():
    shape = [(-0.47, -0.22), (-0.20, -0.22), (-0.12, -0.37), (0.12, -0.37), (0.20, -0.22), (0.47, -0.22), (0.47, 0.36), (-0.47, 0.36)]
    return near(path(shape, closed=True), circle((0, 0.06), 0.175))


def tilt():
    frame = turned([(-0.36, -0.23), (0.36, -0.23), (0.36, 0.23), (-0.36, 0.23)], -16)
    return near(path(frame, closed=True), arc((0, 0), 0.60, 22, 62), path([(0.43, 0.27), (0.565, 0.21), (0.64, 0.35)]))


def up():
    return near(path([(-0.34, 0.14), (0, -0.20), (0.34, 0.14)]))


def down():
    return near(path([(-0.34, -0.14), (0, 0.20), (0.34, -0.14)]))


def plus():
    return near(line((-0.33, 0), (0.33, 0)), line((0, -0.33), (0, 0.33)))


def minus():
    return line((-0.33, 0), (0.33, 0))


def here():
    ticks = [line((c * 0.34, s * 0.34), (c * 0.54, s * 0.54)) for c, s in ((1, 0), (-1, 0), (0, 1), (0, -1))]
    return near(circle((0, 0), 0.30), dot((0, 0), 0.085), *ticks)


def lock():
    return near(path([(-0.25, -0.04), (0.25, -0.04), (0.25, 0.38), (-0.25, 0.38)], closed=True),
                arc((0, -0.12), 0.17, 180, 360), line((-0.17, -0.12), (-0.17, -0.04)), line((0.17, -0.12), (0.17, -0.04)), line((0, 0.11), (0, 0.22)))


def pinch():
    out = []
    for side in (-1, 1):
        out.append(line((0.11 * side, -0.11 * side), (0.42 * side, -0.42 * side)))
        out.append(path([(0.42 * side, -0.17 * side), (0.42 * side, -0.42 * side), (0.17 * side, -0.42 * side)]))
    return near(*out)


def drag():
    out = [dot((0, 0), 0.12)]
    for side in (-1, 1):
        out.append(line((0.22 * side, 0), (0.54 * side, 0)))
        out.append(path([(0.38 * side, -0.16), (0.55 * side, 0), (0.38 * side, 0.16)]))
    return near(*out)


def quicker():
    return near(path([(-0.34, -0.26), (-0.06, 0), (-0.34, 0.26)]), path([(0.04, -0.26), (0.32, 0), (0.04, 0.26)]))


# --- At the wheel ---------------------------------------------------------------

def view():
    return near(arc((0, 0.42), 0.66, 219.5, 320.5), arc((0, -0.42), 0.66, 39.5, 140.5), circle((0, 0), 0.15), dot((0, 0), 0.05))


def car():
    body = [(-0.44, 0.22), (-0.57, 0.20), (-0.57, -0.01), (-0.40, -0.07), (-0.23, -0.31), (0.15, -0.31), (0.34, -0.07), (0.54, 0.0), (0.57, 0.20), (0.45, 0.22)]
    return near(path(body), circle((-0.30, 0.23), 0.125), circle((0.31, 0.23), 0.125), line((-0.17, 0.22), (0.18, 0.22)),
                line((-0.40, -0.07), (0.34, -0.07)), line((-0.03, -0.31), (-0.03, -0.07)))


def leave():
    return near(path([(0.02, -0.44), (-0.40, -0.44), (-0.40, 0.44), (0.02, 0.44)]), line((-0.13, 0), (0.50, 0)), path([(0.27, -0.23), (0.51, 0), (0.27, 0.23)]))


def turn(side):
    s = side
    return near(line((-0.28 * s, 0.44), (-0.28 * s, 0.13), 0.045), line((-0.05 * s, -0.10), (0.36 * s, -0.10), 0.045),
                path([(-0.28 * s, 0.13), (-0.262 * s, 0.042), (-0.213 * s, -0.033), (-0.138 * s, -0.082), (-0.05 * s, -0.10)], 0.045),
                path([(0.14 * s, -0.36), (0.41 * s, -0.10), (0.14 * s, 0.16)], 0.045))


def go():
    body = turned([(-0.18, -0.48), (0.18, -0.48), (0.20, 0.40), (-0.20, 0.40)], 7)
    ribs = [line(*turned([(-0.08, y), (0.08, y)], 7)) for y in (-0.27, -0.09, 0.09, 0.27)]
    return near(path(body, closed=True), *ribs)


def brake():
    ribs = [line((-0.24, y), (0.24, y)) for y in (-0.03, 0.12)]
    return near(path([(-0.42, -0.18), (0.42, -0.18), (0.42, 0.27), (-0.42, 0.27)], closed=True), path([(0.0, -0.18), (0.0, -0.38), (0.14, -0.54)], 0.05), *ribs)


def reverse():
    return near(path([(-0.18, 0.38), (-0.18, -0.38), (0.05, -0.38)], 0.048), arc((0.05, -0.18), 0.20, -90, 90, 0.048),
                line((0.05, 0.02), (-0.18, 0.02), 0.048), line((0.02, 0.02), (0.24, 0.38), 0.048))


def handbrake():
    return near(circle((0, 0), 0.315), arc((0, 0), 0.52, 135, 225), arc((0, 0), 0.52, -45, 45),
                path([(-0.075, 0.175), (-0.075, -0.175), (0.03, -0.175)]), arc((0.03, -0.08), 0.095, -90, 90), line((0.03, 0.015), (-0.075, 0.015)))


def headlights():
    return near(line((0.05, -0.32), (0.05, 0.32)), arc((0.05, 0), 0.32, -90, 90), *[line((-0.11, y), (-0.48, y + 0.09)) for y in (-0.25, -0.09, 0.07, 0.23)])


def klaxon():
    return near(path([(-0.34, -0.12), (0.06, -0.12), (0.30, -0.32), (0.30, 0.32), (0.06, 0.12), (-0.34, 0.12)], closed=True),
                line((-0.34, 0), (-0.52, 0), 0.05), arc((0.18, 0), 0.34, -34, 34))


def wheel():
    return near(circle((0, 0), 0.50, 0.045), circle((0, 0.02), 0.13), line((-0.47, -0.03), (-0.13, 0.0)), line((0.47, -0.03), (0.13, 0.0)), line((0, 0.15), (0, 0.47)))


# --- As a machine ---------------------------------------------------------------

def ray():
    burst = []
    for angle in (-110, -60, -10, 160, 210):
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        burst.append(line((0.27 + c * 0.13, 0.30 + s * 0.13), (0.27 + c * 0.28, 0.30 + s * 0.28)))
    return near(circle((-0.32, -0.34), 0.155), dot((-0.32, -0.34), 0.055), line((-0.19, -0.20), (0.26, 0.29), 0.055), *burst)


def crown():
    """The pipes of the horn, and how far they are heard."""
    pipes = [line((x, 0.42), (x, y), 0.058) for x, y in ((-0.38, 0.0), (-0.20, -0.20), (-0.02, -0.40))]
    return near(*pipes, *[arc((-0.02, -0.12), r, -42, 42) for r in (0.24, 0.41, 0.58)])


def signal():
    return near(path([(-0.56, 0.0), (-0.44, 0.0), (-0.34, -0.26), (-0.20, 0.30), (-0.06, -0.38), (0.06, 0.16), (0.12, 0.0), (0.18, 0.0)]),
                path([(0.32, -0.20), (0.52, 0), (0.32, 0.20)]))


def searchlight():
    return near(path([(-0.15, -0.50), (0.15, -0.50), (0.23, -0.25), (-0.23, -0.25)], closed=True),
                line((-0.24, -0.09), (-0.48, 0.42)), line((0.24, -0.09), (0.48, 0.42)), line((0, -0.07), (0, 0.10)), line((0, 0.24), (0, 0.42)))


def scan():
    return near(arc((0, 0), 0.52, -20, 285), circle((0, 0), 0.25, 0.022), line((0, 0), (0.33, -0.40), 0.045), dot((-0.24, 0.24), 0.075), dot((0, 0), 0.06))


def stomp():
    return near(line((0, -0.54), (0, -0.06), 0.055), path([(-0.13, -0.06), (0.13, -0.06), (0.27, 0.17), (-0.27, 0.17)], closed=True),
                path([(-0.56, 0.34), (-0.15, 0.34), (-0.02, 0.50), (0.09, 0.34), (0.56, 0.34)]), line((-0.40, 0.12), (-0.55, -0.02)), line((0.40, 0.12), (0.55, -0.02)))


def stride():
    return near(arc((0.10, -0.28), 0.21, 180, 360), line((-0.11, -0.28), (0.31, -0.28)),
                path([(0.0, -0.28), (-0.20, 0.03), (-0.12, 0.46)]), path([(0.12, -0.28), (0.27, 0.04), (0.18, 0.46)]), path([(0.24, -0.28), (0.46, -0.03), (0.55, 0.36)]),
                line((-0.56, -0.34), (-0.27, -0.34)), line((-0.50, -0.14), (-0.29, -0.14)))


def halt():
    return path([(-0.25, -0.25), (0.25, -0.25), (0.25, 0.25), (-0.25, 0.25)], 0.05, closed=True)


CELLS = [
    lambda: ring(0.0, 0.17), lambda: ring(1.0, 0.26), disc, lambda: ink(jump()), lambda: ink(crouch()), lambda: ink(stand()), lambda: ink(run()), lambda: ink(use()),
    lambda: ink(glasses()), lambda: ink(lamp()), lambda: ink(flare()), lambda: ink(shout()), lambda: ink(drink()), lambda: ink(chart()), lambda: ink(pause()), lambda: ink(back()),
    lambda: ink(close()), lambda: ink(shutter()), lambda: ink(tilt()), lambda: ink(up()), lambda: ink(down()), lambda: ink(plus()), lambda: ink(minus()), lambda: ink(here()),
    lambda: ink(lock()), lambda: ink(pinch()), lambda: ink(drag()), lambda: ink(quicker()),
    lambda: ink(view()), lambda: ink(car()), lambda: ink(leave()), lambda: ink(turn(-1)), lambda: ink(turn(1)), lambda: ink(go()), lambda: ink(brake()), lambda: ink(reverse()),
    lambda: ink(handbrake()), lambda: ink(headlights()), lambda: ink(klaxon()), lambda: ink(wheel()),
    lambda: ink(ray()), lambda: ink(crown()), lambda: ink(signal()), lambda: ink(searchlight()), lambda: ink(scan()), lambda: ink(stomp()), lambda: ink(stride()), lambda: ink(halt()),
]

light = np.ones((ROWS * CELL, COLUMNS * CELL))
alpha = np.zeros((ROWS * CELL, COLUMNS * CELL))
for i, make in enumerate(CELLS):
    row, column = divmod(i, COLUMNS)
    l, a = make()
    area = (slice(row * CELL, (row + 1) * CELL), slice(column * CELL, (column + 1) * CELL))
    light[area], alpha[area] = l, a
picture = np.stack([light, alpha], axis=-1)
Image.fromarray(np.uint8(np.round(np.clip(picture, 0, 1) * 255)), "LA").save(os.path.join(ROOT, "resources/ui/signs.png"), optimize=True)
print("signs.png", picture.shape, os.path.getsize(os.path.join(ROOT, "resources/ui/signs.png")) // 1024, "KB")
