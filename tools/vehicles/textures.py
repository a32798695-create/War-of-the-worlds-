"""Pictures for the inside of the cars.

  textures/vehicles/cabin_tiles.png      four surfaces that repeat, side by side in a 2 x 2 sheet:
                                         grained plastic, seat cloth, plain cloth, carpet.
                                         Colour is a factor (128 = 1), alpha is height.
  textures/vehicles/cabin_controls.png   what stands on the dashboard: two sets of dials, radio and
                                         heater, vents, loudspeaker, switches. Alpha glows at night.

  /opt/art/bin/python tools/vehicles/textures.py
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools", "world"))
import imports

OUT = "textures/vehicles/"
SIDE = 256
rng = np.random.default_rng(2003)


# --- Surfaces that repeat ------------------------------------------------------------------------------

def noise(cells, side=SIDE, octaves=1):
    """Smooth noise that repeats, 0..1."""
    out, weight = np.zeros((side, side)), 0.0
    for o in range(octaves):
        n = cells << o
        g = rng.random((n, n))
        t = np.arange(side) / side * n
        i, f = t.astype(int), t % 1.0
        f = f * f * (3 - 2 * f)
        a, b = g[i][:, i], g[i][:, (i + 1) % n]
        c, d = g[(i + 1) % n][:, i], g[(i + 1) % n][:, (i + 1) % n]
        out += ((a * (1 - f) + b * f) * (1 - f)[:, None] + (c * (1 - f) + d * f) * f[:, None]) * 0.5 ** o
        weight += 0.5 ** o
    return out / weight


def cells(count, side=SIDE):
    """Distance to the border between irregular cells, which repeat: the grain of plastic."""
    p = rng.random((count, 2)) * side
    y, x = np.mgrid[0:side, 0:side]
    near = np.full((2, side, side), 1e9)
    for q in p:
        dx, dy = np.abs(x - q[0]), np.abs(y - q[1])
        d = np.hypot(np.minimum(dx, side - dx), np.minimum(dy, side - dy))
        near[1] = np.where(d < near[0], near[0], np.minimum(near[1], d))
        near[0] = np.minimum(near[0], d)
    return near[1] - near[0]


def tile(factor, height):
    f = np.asarray(factor, float)
    if f.ndim == 2:
        f = np.repeat(f[:, :, None], 3, 2)
    return np.dstack([np.clip(f * 128, 0, 255), np.clip(height * 255, 0, 255)]).astype(np.uint8)


def plastic():
    grain = np.clip(cells(1500) / 2.6, 0, 1)
    wide = noise(4, octaves=3)
    return tile(0.90 + 0.12 * grain + 0.10 * (wide - 0.5), 0.35 + 0.65 * grain)


def seat_cloth():
    """A woven cloth with small flecks in rows, as cars had it."""
    y, x = np.mgrid[0:SIDE, 0:SIDE]
    weave = 0.5 + 0.25 * np.sin(x * np.pi / 2) + 0.25 * np.sin(y * np.pi / 2 + (x // 2 % 2) * np.pi)
    f = np.repeat((0.80 + 0.22 * weave + 0.10 * (noise(32) - 0.5))[:, :, None], 3, 2)
    for cy in range(8):
        for cx in range(8):
            mx, my = cx * 32 + 16 * (cy % 2) + 8, cy * 32 + 16
            dx = (x - mx + SIDE / 2) % SIDE - SIDE / 2
            dy = (y - my + SIDE / 2) % SIDE - SIDE / 2
            on = (np.abs(dx + dy * 0.6) < 5.0) & (np.abs(dy) < 3.5)
            tone = [(1.75, 0.62, 0.55), (0.75, 0.95, 1.75), (1.5, 1.45, 1.3)][(cx + cy * 2) % 3]
            f[on] = np.array(tone) * (0.75 + 0.3 * weave[on][:, None])
    return tile(f, 0.3 + 0.5 * weave)


def plain_cloth():
    y, x = np.mgrid[0:SIDE, 0:SIDE]
    rib = 0.5 + 0.5 * np.cos(x * 2 * np.pi / 8)
    thread = 0.5 + 0.5 * np.sin(y * np.pi / 2 + (x // 8) * 1.7)
    return tile(0.82 + 0.18 * rib + 0.08 * thread + 0.12 * (noise(8, octaves=3) - 0.5), 0.2 + 0.7 * rib)


def carpet():
    fine = rng.random((SIDE, SIDE))
    blur = np.asarray(Image.fromarray((np.tile(fine, (3, 3)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), float)[SIDE:2 * SIDE, SIDE:2 * SIDE] / 255
    tuft = np.clip((blur - 0.5) * 3.2 + 0.5, 0, 1)
    return tile(0.62 + 0.55 * tuft + 0.35 * (noise(6, octaves=3) - 0.5), tuft)


# --- Dials and switches ----------------------------------------------------------------------------------

UP = 3                      # drawn this many times larger, then shrunk


class Board:
    """A picture of the dashboard and beside it how much of it is lit from behind at night."""

    def __init__(self, w, h):
        self.face = Image.new("RGB", (w * UP, h * UP), (14, 14, 15))
        self.glow = Image.new("L", (w * UP, h * UP), 0)
        self.f, self.g = ImageDraw.Draw(self.face), ImageDraw.Draw(self.glow)

    def font(self, size, bold=True):
        return ImageFont.truetype(os.path.join(ROOT, "resources/ui/fonts/barlow-condensed-latin-%d-normal.woff2" % (600 if bold else 500)), size * UP)

    def text(self, x, y, s, size, colour=(226, 226, 220), glow=210):
        f = self.font(size)
        self.f.text((x * UP, y * UP), s, font=f, fill=colour, anchor="mm")
        self.g.text((x * UP, y * UP), s, font=f, fill=glow, anchor="mm")

    def line(self, a, b, width, colour=(226, 226, 220), glow=210):
        q = [(a[0] * UP, a[1] * UP), (b[0] * UP, b[1] * UP)]
        self.f.line(q, fill=colour, width=max(int(width * UP), 1))
        if glow:
            self.g.line(q, fill=glow, width=max(int(width * UP), 1))

    def box(self, x0, y0, x1, y1, colour, r=0, glow=0, outline=None):
        q = [x0 * UP, y0 * UP, x1 * UP, y1 * UP]
        self.f.rounded_rectangle(q, r * UP, fill=colour, outline=outline, width=UP)
        self.g.rounded_rectangle(q, r * UP, fill=glow)

    def disc(self, x, y, r, colour, glow=0, outline=None, width=1.0):
        q = [(x - r) * UP, (y - r) * UP, (x + r) * UP, (y + r) * UP]
        self.f.ellipse(q, fill=colour, outline=outline, width=int(width * UP))
        self.g.ellipse(q, fill=glow)

    def shrunk(self):
        w, h = self.face.width // UP, self.face.height // UP
        out = self.face.resize((w, h), Image.LANCZOS)
        out.putalpha(self.glow.resize((w, h), Image.LANCZOS))
        return out


# Dials turn from SWEEP to the left of straight up to SWEEP to the right (the same in car_cabin.gdshader).
SWEEP = 125.0


def dial(b, x, y, r, top, step, labels, unit, red=None, small=0):
    """top: value at the right end; step between marks; labels: every how many marks a number."""
    b.disc(x, y, r + 3, (30, 30, 32))
    b.disc(x, y, r, (10, 10, 11), outline=(70, 70, 72), width=0.8)
    count = int(round(top / step))
    for i in range(count + 1):
        a = np.radians(-SWEEP + 2 * SWEEP * i / count)
        d = np.array([np.sin(a), -np.cos(a)])
        long = i % labels == 0
        c = np.array([x, y])
        tone = (225, 60, 40) if red is not None and i * step >= red else (226, 226, 220)
        b.line(c + d * (r * (0.80 if long else 0.87)), c + d * r * 0.95, 1.7 if long else 0.9, tone)
        if long:
            value = i * step
            b.text(*(c + d * r * 0.63), "%g" % value, small or r * 0.21)
    b.text(x, y + r * 0.42, unit, r * 0.13, (170, 170, 165), 150)
    b.disc(x, y, r * 0.11, (24, 24, 25))


def sign(b, x, y, s, colour):
    """Warning lamps: dark until they are needed (the shader does not light them)."""
    dim = tuple(int(c * 0.28) for c in colour)
    if s == "oil":
        b.f.polygon([((x + a) * UP, (y + c) * UP) for a, c in ((-7, 0), (-3, -4), (3, -4), (8, -7), (5, 3), (-5, 3))], fill=dim)
    elif s == "cell":
        b.box(x - 7, y - 4, x + 7, y + 4, dim, 1)
        b.box(x - 5, y - 6, x - 3, y - 4, dim)
        b.box(x + 3, y - 6, x + 5, y - 4, dim)
    elif s == "brake":
        b.disc(x, y, 6, (12, 12, 13), 0, dim, 1.4)
        b.text(x, y, "!", 9, dim, 0)
    elif s == "beam":
        b.f.pieslice([(x - 2) * UP, (y - 5) * UP, (x + 8) * UP, (y + 5) * UP], -90, 90, fill=dim)
        for i in (-3, 0, 3):
            b.line((x - 8, y + i), (x - 1, y + i), 1.2, dim, 0)


def cluster_cars():
    b = Board(640, 256)
    b.box(6, 6, 634, 250, (13, 13, 14), 40)
    dial(b, 196, 134, 104, 200, 10, 2, "km/h", small=20)
    dial(b, 432, 134, 104, 7, 0.5, 2, "x 1000 / min", red=6, small=24)
    for x, a, c, unit in ((60, "0", "1", "fuel"), (572, "50", "130", "water")):
        b.disc(x, 88, 40, (10, 10, 11), outline=(60, 60, 62), width=0.7)
        for i in range(5):
            t = np.radians(-60 + 30 * i)
            d = np.array([np.sin(t), -np.cos(t)])
            p = np.array([x, 98])
            b.line(p + d * 32, p + d * 40, 1.5, (225, 60, 40) if (i == 0 and unit == "fuel") or (i == 4 and unit == "water") else (226, 226, 220))
        b.text(x - 26, 100, a, 13)
        b.text(x + 26, 100, c, 13)
        b.text(x, 116, unit, 12, (170, 170, 165), 150)
    for i, (s, c) in enumerate((("oil", (255, 70, 40)), ("cell", (255, 70, 40)), ("brake", (255, 70, 40)), ("beam", (70, 130, 255)))):
        sign(b, 278 + i * 24, 232, s, c)
    b.box(166, 196, 226, 211, (20, 20, 20), 1, 0, (60, 60, 60))
    b.text(196, 203.5, "148 205", 13, (200, 200, 190), 120)
    return b


def cluster_works():
    """One large dial and three small ones, for pickup, van and the utility car."""
    b = Board(640, 256)
    b.box(6, 6, 634, 250, (16, 16, 16), 14)
    dial(b, 320, 134, 108, 160, 10, 2, "km/h", small=22)
    for x, a, c, unit in ((96, "0", "1", "fuel"), (544, "50", "130", "water")):
        b.disc(x, 118, 66, (10, 10, 11), outline=(60, 60, 62), width=0.8)
        for i in range(9):
            t = np.radians(-60 + 15 * i)
            d = np.array([np.sin(t), -np.cos(t)])
            p = np.array([x, 134])
            b.line(p + d * (44 if i % 2 else 40), p + d * 54, 1.6 if i % 2 == 0 else 0.9)
        b.text(x - 40, 134, a, 17)
        b.text(x + 40, 134, c, 17)
        b.text(x, 156, unit, 15, (170, 170, 165), 150)
    for i, (s, c) in enumerate((("oil", (255, 70, 40)), ("cell", (255, 70, 40)), ("brake", (255, 70, 40)), ("beam", (70, 130, 255)))):
        sign(b, 186 + i * 22 + (190 if i > 1 else 0), 226, s, c)
    return b


def knob(b, x, y, r, marks=None):
    b.disc(x, y, r + 3, (24, 24, 25))
    for i in range(11):
        t = np.radians(-130 + 26 * i)
        d = np.array([np.sin(t), -np.cos(t)])
        p = np.array([x, y])
        tone = (225, 225, 220) if marks is None else (90 + int(16.5 * i), 105, 255 - int(16.5 * i))
        b.line(p + d * (r + 6), p + d * (r + 10), 1.4, tone, 190)
    b.disc(x, y, r, (38, 38, 40), 0, (66, 66, 68), 0.8)
    b.disc(x, y, r * 0.72, (30, 30, 31))
    b.box(x - 1.6, y - r * 0.95, x + 1.6, y - r * 0.2, (230, 230, 225), 0, 230)


def vent(b, x0, y0, x1, y1, blades=6):
    b.box(x0, y0, x1, y1, (5, 5, 5), 7, 0, (44, 44, 46))
    h = (y1 - y0 - 10) / blades
    for i in range(blades):
        y = y0 + 5 + h * (i + 0.5)
        b.box(x0 + 6, y - h * 0.32, x1 - 6, y + h * 0.05, (52, 52, 54), 1)
        b.box(x0 + 6, y + h * 0.05, x1 - 6, y + h * 0.22, (20, 20, 21), 1)
    b.box((x0 + x1) / 2 - 4, y0 + (y1 - y0) * 0.42, (x0 + x1) / 2 + 4, y0 + (y1 - y0) * 0.62, (64, 64, 66), 2)


def stack():
    """Middle of the dashboard from above: vents, radio, heater, a tray."""
    b = Board(256, 384)
    b.box(0, 0, 256, 384, (20, 20, 21))
    vent(b, 8, 8, 124, 84)
    vent(b, 132, 8, 248, 84)
    b.box(8, 96, 248, 172, (12, 12, 13), 5, 0, (50, 50, 52))
    b.box(66, 104, 190, 132, (20, 26, 20), 2, 0)
    b.text(128, 118, "FM 98.4", 22, (110, 190, 110), 235)
    knob(b, 34, 134, 17)
    knob(b, 222, 134, 17)
    for i in range(6):
        b.box(64 + i * 21.5, 142, 82 + i * 21.5, 160, (42, 42, 44), 2, 0, (66, 66, 68))
        b.text(73 + i * 21.5, 151, str(i + 1), 12, (205, 205, 200), 200)
    for i, m in enumerate((None, True, None)):
        knob(b, 48 + i * 80, 226, 24, m)
    for i in range(5):
        b.box(16 + i * 46, 268, 56 + i * 46, 292, (40, 40, 42), 3, 0, (62, 62, 64))
    b.f.polygon([(p[0] * UP, p[1] * UP) for p in ((82, 287), (90, 273), (98, 287))], outline=(230, 60, 50), width=5)
    for i in (0, 2, 3, 4):
        b.box(30 + i * 46, 278, 42 + i * 46, 281, (200, 200, 195), 0, 170)
    b.box(20, 304, 236, 372, (28, 28, 29), 6, 0, (54, 54, 56))
    b.box(96, 308, 160, 314, (46, 46, 48), 3)
    return b


def loudspeaker():
    b = Board(128, 128)
    b.box(0, 0, 128, 128, (26, 26, 27))
    b.disc(64, 64, 60, (34, 34, 35), 0, (50, 50, 52), 1.2)
    for i in range(-9, 10):
        for j in range(-9, 10):
            x, y = 64 + i * 6 + (j % 2) * 3, 64 + j * 5.4
            if (x - 64) ** 2 + (y - 64) ** 2 < 52 ** 2:
                b.disc(x, y, 1.7, (7, 7, 7))
    return b


def side_vent():
    b = Board(128, 128)
    b.box(0, 0, 128, 128, (20, 20, 21))
    vent(b, 6, 14, 122, 114, 7)
    return b


def switches():
    b = Board(128, 64)
    b.box(0, 0, 128, 64, (22, 22, 23), 6, 0, (46, 46, 48))
    for i in range(3):
        b.box(10 + i * 38, 14, 40 + i * 38, 50, (44, 44, 46), 4, 0, (70, 70, 72))
        b.box(20 + i * 38, 30, 30 + i * 38, 33, (210, 210, 205), 0, 190)
    return b


def gears():
    b = Board(64, 64)
    b.box(0, 0, 64, 64, (24, 24, 25))
    for x, a, c in ((17, "1", "2"), (32, "3", "4"), (47, "5", "R")):
        b.text(x, 13, a, 13)
        b.text(x, 51, c, 13)
        b.line((x, 21), (x, 43), 1.4)
    b.line((17, 32), (47, 32), 1.4)
    return b


# Where each piece lies: x, y in the sheet of 1024 x 512 (CONTROLS in cabin.py has the same).
PLACES = {"cars": (0, 0), "works": (0, 256), "stack": (640, 0), "side_vent": (896, 0), "speaker": (896, 128), "switches": (896, 256), "gears": (896, 320)}


def main():
    os.makedirs(os.path.join(ROOT, OUT), exist_ok=True)
    tiles = Image.new("RGBA", (SIDE * 2, SIDE * 2))
    for i, t in enumerate((plastic(), seat_cloth(), plain_cloth(), carpet())):
        tiles.paste(Image.fromarray(t, "RGBA"), (i % 2 * SIDE, i // 2 * SIDE))
    tiles.save(os.path.join(ROOT, OUT + "cabin_tiles.png"))
    sheet = Image.new("RGBA", (1024, 512), (16, 16, 17, 0))
    for name, make in (("cars", cluster_cars), ("works", cluster_works), ("stack", stack), ("side_vent", side_vent), ("speaker", loudspeaker), ("switches", switches), ("gears", gears)):
        sheet.paste(make().shrunk(), PLACES[name])
    sheet.save(os.path.join(ROOT, OUT + "cabin_controls.png"))
    imports.write(OUT + "cabin_tiles.png", (imports.ARRAY, dict(h=2, v=2)), "--force" in sys.argv)
    imports.write(OUT + "cabin_controls.png", (imports.TEXTURE, dict(border="false")), "--force" in sys.argv)


if __name__ == "__main__":
    main()
