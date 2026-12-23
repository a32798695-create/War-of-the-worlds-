"""The map in the player's hand: textures/world/valley_map.webp, 2048 px for the whole
valley, north up. Dark like the rest of the interface (scenes/ui/materials/map.gdshader);
names of towns and sites are written over it by the interface, only waters and hills are
named here.

  s11_map.py <folder with the unpacked Libre Baskerville package>"""
import glob
import os
import pickle
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import binary_dilation, binary_erosion, gaussian_filter

import catalogue as cat
import design as d
from common import *
from s4_land import (BROADLEAF, CONIFER, GARDEN, GREEN, HAY, MAIZE, MARSH, MEADOW, MIXED, MOOR, PLAIN, PLOUGH, QUARRY, ROCK, ROUGH, SAND, SCREE, STUBBLE, WHEAT, YARD)

SIZE = 4096
PAPER = np.array([0.925, 0.902, 0.851])
TINT = {MEADOW: (0.155, 0.185, 0.130), HAY: (0.170, 0.195, 0.130), ROUGH: (0.140, 0.165, 0.120), STUBBLE: (0.215, 0.195, 0.130), PLOUGH: (0.180, 0.145, 0.115), WHEAT: (0.150, 0.195, 0.125),
        MAIZE: (0.200, 0.185, 0.105), BROADLEAF: (0.085, 0.130, 0.090), MIXED: (0.075, 0.120, 0.095), CONIFER: (0.060, 0.105, 0.095), MARSH: (0.115, 0.165, 0.155), PLAIN: (0.185, 0.180, 0.125),
        MOOR: (0.165, 0.140, 0.140), ROCK: (0.200, 0.200, 0.200), SCREE: (0.215, 0.210, 0.200), GARDEN: (0.165, 0.175, 0.130), YARD: (0.190, 0.180, 0.170), QUARRY: (0.235, 0.220, 0.195), SAND: (0.24, 0.22, 0.16), GREEN: (0.150, 0.200, 0.125)}
# Kind -> width and colour of the line, width of its dark casing (pixels of 2 m).
ROADS = {"highway": (7.0, (0.93, 0.62, 0.26), 11.0), "slip": (3.4, (0.93, 0.62, 0.26), 6.4), "main": (5.0, (0.90, 0.78, 0.50), 8.4), "high_street": (5.4, (0.90, 0.78, 0.50), 8.6), "country": (4.0, (0.84, 0.80, 0.68), 7.0),
         "street": (3.8, (0.78, 0.76, 0.70), 6.6), "lane": (2.8, (0.70, 0.68, 0.60), 5.2), "yard": (3.0, (0.55, 0.52, 0.47), 0.0), "gravel": (2.2, (0.60, 0.54, 0.42), 0.0), "track": (1.8, (0.54, 0.48, 0.37), 0.0), "path": (1.4, (0.62, 0.58, 0.46), 0.0)}


def px(p):
    p = np.asarray(p, float)
    return [tuple(q) for q in (p[:, :2] + HALF) / CELL]


def main():
    P = pickle.load(open(cache_path("s5_places.pkl"), "rb"))
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    F = pickle.load(open(cache_path("s4_fields.pkl"), "rb"))
    h, land, forest, water = load("s6_height"), load("s6_land"), load("s6_forest"), load("s6_water")
    lut = np.zeros((20, 3), np.float32)
    for k, c in TINT.items():
        lut[k] = np.array(c) * 1.32
    img = np.stack([gaussian_filter(lut[land][..., k], 0.8) for k in range(3)], -1)
    # Light from the north-west over a softened relief.
    shade = np.zeros_like(h)
    for s, a in ((2.5, 0.5), (9.0, 1.0)):
        gz, gx = np.gradient(gaussian_filter(h, s), CELL)
        shade += a * (gx + gz) / np.sqrt(1 + gx * gx + gz * gz)
    img *= np.clip(1.0 + 0.62 * shade, 0.45, 1.9)[..., None]
    # Crowns: a jittered stipple that thins out toward the edge of a wood.
    rng = np.random.default_rng(12)
    dots = np.zeros(h.shape, np.float32)
    q = np.stack(np.meshgrid(np.arange(0, SIZE, 7), np.arange(0, SIZE, 7)), -1).reshape(-1, 2) + rng.integers(0, 6, (586 * 586, 2))
    q = q[(q < SIZE).all(1)]
    q = q[forest[q[:, 1], q[:, 0]] > 0.10 + 0.4 * rng.random(len(q))]
    dots[q[:, 1], q[:, 0]] = 1
    img += np.clip(gaussian_filter(dots, 1.1) * 7.5, 0, 1)[..., None] * np.array([0.080, 0.125, 0.075])
    img -= np.clip(gaussian_filter(np.roll(dots, (2, 1), (0, 1)), 1.0) * 5, 0, 1)[..., None] * 0.035
    # Contours every 20 m, stronger every 100 m.
    soft = gaussian_filter(h, 1.6)
    gz, gx = np.gradient(soft)
    g = np.hypot(gx, gz) + 1e-3
    for step, width, a in ((20.0, 0.7, 0.13), (100.0, 1.15, 0.24)):
        v = np.abs((soft / step + 0.5) % 1.0 - 0.5) * step / g
        img += (np.clip(width + 0.6 - v, 0, 1) * a * np.clip(1.15 - 0.25 * (g > 1.6), 0, 1))[..., None] * PAPER
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    draw = ImageDraw.Draw(im)
    rgb = lambda c: tuple(int(255 * v) for v in c)
    for a, b, p in F["borders"]:
        draw.line(px(p), fill=(62, 70, 52), width=1)
    # Water.
    wet = binary_erosion(binary_dilation((water > h + 0.05) & (water > -1000), iterations=1), iterations=1)
    a = np.asarray(im).astype(np.float32) / 255
    deep = np.clip((water - h) / 9, 0, 1) * wet
    bank = np.clip(gaussian_filter(wet.astype(np.float32), 0.8) * 1.3, 0, 1)[..., None]
    rim = (binary_dilation(wet, iterations=1) & ~binary_erosion(wet, iterations=1))[..., None]
    a = a * (1 - bank) + (np.array([0.155, 0.275, 0.345]) * (1.05 - 0.38 * deep[..., None])) * bank
    a = np.where(rim, a * 0.35 + np.array([0.36, 0.53, 0.62]) * 0.65, a)
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    draw = ImageDraw.Draw(im)
    # Power lines and rails, then roads from the smallest to the largest.
    for kind, p in [(x[0], x[1]) for x in P["lines"]]:
        if kind == "pylon":
            q = px(p)
            draw.line(q, fill=(120, 116, 128), width=1)
            for x, y in q:
                draw.rectangle([x - 2, y - 2, x + 2, y + 2], fill=(165, 160, 172))
    for r in net["roads"]:
        if r["kind"] in ("rail", "siding"):
            p = resample(np.asarray(r["p"])[:, :2], 18.0)
            q = px(p)
            draw.line(q, fill=(16, 18, 20), width=6)
            draw.line(q, fill=(196, 190, 178), width=2)
            t = np.gradient(p, axis=0)
            t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
            for (x, y), (u, v) in zip(q, t):
                draw.line([(x - v * 4, y + u * 4), (x + v * 4, y - u * 4)], fill=(196, 190, 178), width=1)
    order = [k for k in reversed(list(ROADS))]
    for casing in (True, False):
        for kind in order:
            w, c, dark = ROADS[kind]
            ways = [np.asarray(r["p"])[:, :2] for r in net["roads"] if r["kind"] == kind]
            if kind == "gravel":
                ways += [np.asarray(x["p"])[:, :2] for x in P["drives"]]
            if kind == "path":
                ways += [np.asarray(x)[:, :2] for x in P["paths"]]
            for p in ways:
                if casing and dark:
                    draw.line(px(p), fill=(14, 17, 19), width=int(round(dark)), joint="curve")
                elif not casing:
                    if kind in ("path", "track"):
                        q = resample(np.asarray(p, float), 9.0)
                        for i in range(0, len(q) - 1, 2):
                            draw.line(px(q[i:i + 2]), fill=rgb(c), width=int(round(w)))
                    else:
                        draw.line(px(p), fill=rgb(c), width=int(round(w)), joint="curve")
    # Houses.
    for b in P["buildings"]:
        g = cat.B[b["type"]]
        if min(g["w"], g["d"]) < 2.4:
            continue
        co, si, hw, hd = np.cos(b["yaw"]), np.sin(b["yaw"]), g["w"] / 2, g["d"] / 2
        ring = [(b["x"] + u * hw * co + v * hd * si, b["z"] - u * hw * si + v * hd * co) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        c = (128, 104, 88) if g.get("group") == "ruin" else (226, 190, 150) if b["type"] in ("church", "town_hall", "school") else (188, 172, 150)
        draw.polygon(px(ring), fill=c, outline=(20, 20, 20))
    names(im)
    im = im.resize((2048, 2048), Image.LANCZOS)
    out = os.path.join(ROOT, "textures/world/valley_map.webp")
    im.save(out, quality=88, method=5)
    log("valley_map.webp %.2f MB" % (os.path.getsize(out) / 1e6))


def names(im):
    """Waters and hills in italics, along their course."""
    files = glob.glob(os.path.join(sys.argv[1], "**", "libre-baskerville-latin-400-italic.woff*"), recursive=True)
    path = sorted(files, key=len)[0]

    def write(text, x, z, size, colour, angle=0.0):
        f = ImageFont.truetype(path, size)
        l, t, r, b = f.getbbox(text)
        layer = Image.new("RGBA", (r - l + 24, b - t + 24), (0, 0, 0, 0))
        g = ImageDraw.Draw(layer)
        g.text((12 - l, 12 - t), text, font=f, fill=(10, 13, 15, 210), stroke_width=4, stroke_fill=(10, 13, 15, 210))
        g.text((12 - l, 12 - t), text, font=f, fill=colour)
        layer = layer.rotate(angle, Image.BICUBIC, expand=True)
        im.paste(layer, (int((x + HALF) / CELL - layer.width / 2), int((z + HALF) / CELL - layer.height / 2)), layer)

    def along(text, p, share, size, colour, beside):
        q = resample(np.asarray(p, float)[:, :2], 40.0)
        i = int(np.clip(share * len(q), 3, len(q) - 4))
        t = q[i + 3] - q[i - 3]
        t = t if t[0] >= 0 else -t
        n = np.array([-t[1], t[0]]) / np.linalg.norm(t)
        write(text, *(q[i] + n * beside), size, colour, float(np.degrees(np.arctan2(-t[1], t[0]))))
    blue, sand = (150, 190, 208, 255), (206, 198, 180, 255)
    for share in (0.30, 0.72):
        along("River Corrow", d.RIVER, share, 40, blue, -58)
    for name, p in d.STREAMS.items():
        along(name, p, 0.5, 27, blue, -34)
    write("Lake Isley", *d.ISLEY[:, :2].mean(0), 46, blue)
    for x, z, r, e, a, name in d.PONDS:
        if name:
            write(name, x, z + r * 1.6 + 34, 27, blue)
    for name, x, z, size in (("Gaunt Fell", 600, -3560, 46), ("Skarn Pike", -1130, -3640, 42), ("Harl Ridge", -2560, -3420, 46), ("Kestrel Edge", 2230, -3390, 42), ("Withen Hills", -3480, -900, 42), ("The Empty Plain", -2700, 3250, 46), ("Moor Edge", 3080, -1300, 32)):
        write(name, x, z, size, sand)


if __name__ == "__main__":
    main()
