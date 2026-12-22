"""Quick look at build products.

  python view.py height water x0 z0 x1 z1 out.png [grid step]"""
import sys

import numpy as np
from PIL import Image, ImageDraw

from common import *


def tint(h):
    stops = [(45, (60, 95, 80)), (62, (95, 128, 78)), (80, (128, 146, 84)), (110, (150, 150, 92)), (160, (140, 128, 86)),
             (230, (122, 108, 84)), (320, (140, 130, 118)), (420, (190, 186, 180)), (480, (240, 240, 240))]
    xs = [s[0] for s in stops]
    return np.stack([np.interp(h, xs, [s[1][k] for s in stops]) for k in range(3)], -1) / 255.0


def relief(h, cell, ve=1.6, contour=10.0):
    s = hillshade(h, cell, ve=ve)
    s2 = hillshade(h, cell, az=250, alt=55, ve=ve)
    c = tint(h) * (0.35 + 0.75 * s[..., None] + 0.2 * s2[..., None])
    k = np.floor(h / contour)
    edge = np.zeros(h.shape, bool)
    edge[1:, :] |= k[1:, :] != k[:-1, :]
    edge[:, 1:] |= k[:, 1:] != k[:, :-1]
    c[edge] *= 0.86
    return np.clip(c, 0, 1)


def picture(h, water, box, width=1400, step=0, ve=2.0, contour=10.0):
    x0, z0, x1, z1 = box
    i = lambda v: int(round((v + HALF) / CELL))
    sl = (slice(i(z0), i(z1)), slice(i(x0), i(x1)))
    a = h[sl].astype(np.float32)
    c = relief(a, CELL, ve, contour)
    if water is not None:
        dep = np.clip(water[sl] - a, 0, 4)
        m = dep > 0
        c[m] = (np.stack([0.25 - 0.04 * dep, 0.45 - 0.06 * dep, 0.70 - 0.07 * dep], -1))[m]
    im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8))
    m = width / im.size[0]
    im = im.resize((width, int(im.size[1] * m)), Image.LANCZOS if m < 1 else Image.BICUBIC)
    dr = ImageDraw.Draw(im)
    s = width / (x1 - x0)
    P = lambda x, z: ((x - x0) * s, (z - z0) * s)
    if step:
        for x in range(int(np.ceil(x0 / step) * step), int(x1), step):
            dr.line([P(x, z0), P(x, z1)], fill=(255, 255, 255), width=1)
            dr.text(P(x + 4 / s, z0 + 4 / s), str(x), fill=(255, 255, 0))
            for z in range(int(np.ceil(z0 / step) * step), int(z1), step):
                dr.text(P(x + 2 / s, z + 2 / s), str(int(round(float(sample(h, x, z)[0])))), fill=(255, 60, 60))
        for z in range(int(np.ceil(z0 / step) * step), int(z1), step):
            dr.line([P(x0, z), P(x1, z)], fill=(255, 255, 255), width=1)
            dr.text(P(x0 + 4 / s, z + 12 / s), str(z), fill=(255, 255, 0))
    return im, dr, P


if __name__ == "__main__":
    h = load(sys.argv[1])
    w = load(sys.argv[2]) if sys.argv[2] != "-" else None
    box = tuple(map(float, sys.argv[3:7]))
    step = int(sys.argv[8]) if len(sys.argv) > 8 else 0
    im, _, _ = picture(h, w, box, step=step)
    im.save(sys.argv[7])
