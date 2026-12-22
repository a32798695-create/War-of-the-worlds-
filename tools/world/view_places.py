"""Plan of what stands where: python view_places.py x0 z0 x1 z1 scale out.png"""
import pickle
import sys

import numpy as np
from PIL import Image, ImageDraw

import catalogue as cat
from common import *
from s4_land import PALETTE

x0, z0, x1, z1, s = (float(v) for v in sys.argv[1:6])
P = pickle.load(open(cache_path("s5_places.pkl"), "rb"))
net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
r0, c0, r1, c1 = (int((v + HALF) / CELL) for v in (z0, x0, z1, x1))
h = load("s5_height")[r0:r1, c0:c1]
img = PALETTE[load("s5_land")[r0:r1, c0:c1]] * (0.5 + 0.75 * hillshade(h, CELL)[..., None])
w = load("s3_water")[r0:r1, c0:c1]
img[w > h] = (0.2, 0.36, 0.5)
im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).resize((int((x1 - x0) * s), int((z1 - z0) * s)), Image.BILINEAR)
d = ImageDraw.Draw(im)
T = lambda x, z: ((x - x0) * s, (z - z0) * s)
for r in net["roads"] + P["drives"]:
    foot = {"high_street": 3.0, "street": 2.1}.get(r["kind"], 0)
    if foot:
        d.line([T(x, z) for x, z in r["p"]], fill=(178, 172, 162), width=int((r["half"] + foot) * 2 * s))
for r in net["roads"] + P["drives"]:
    d.line([T(x, z) for x, z in r["p"]], fill={"rail": (40, 34, 30), "siding": (60, 50, 44), "drive": (180, 164, 132), "gravel": (180, 164, 132), "track": (160, 140, 108)}.get(r["kind"], (92, 92, 96)), width=max(int(r["half"] * 2 * s), 1))


def quad(x, z, yaw, hw, hd):
    c, q = np.cos(yaw), np.sin(yaw)
    return [T(x + u * c + v * q, z - u * q + v * c) for u, v in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd))]


for k, x, z, yaw, hw, hd in P["patches"]:
    d.polygon(quad(x, z, yaw, hw, hd), fill={"bed": (96, 74, 50)}.get(k, (200, 194, 180)))
FC = {"hedge": (40, 84, 36), "hedge_low": (56, 104, 46), "panel": (140, 100, 60), "wall_stone": (130, 126, 118), "wall_brick": (150, 80, 60)}
for k, p in P["fences"]:
    d.line([T(x, z) for x, z in p], fill=FC.get(k, (210, 210, 200)), width=max(int(0.5 * s), 1))
GC = dict(home=(176, 92, 70), shop=(222, 164, 70), pub=(200, 120, 50), public=(120, 110, 190), church=(230, 226, 214), farm=(150, 110, 90), shelter=(70, 150, 150), yard=(130, 120, 110), industry=(110, 104, 112),
          ruin=(90, 70, 90), landmark=(255, 40, 40))
for b in P["buildings"]:
    q = cat.B[b["type"]]
    pts = quad(b["x"], b["z"], b["yaw"], q["w"] / 2, q["d"] / 2)
    d.polygon(pts, fill=GC[q["group"]], outline=(30, 26, 26))
    d.line(pts[:2], fill=(255, 255, 255), width=max(int(0.5 * s), 1))
for x, z, k, size in P["trees"]:
    a, c = T(x, z)
    r = 2.2 * size * s * (0.4 if k.startswith("shrub") else 1)
    d.ellipse((a - r, c - r, a + r, c + r), outline=(20, 60, 20))
for k, x, z, *_ in P["props"]:
    a, c = T(x, z)
    r = max(0.6 * s, 1)
    d.rectangle((a - r, c - r, a + r, c + r), fill=(250, 240, 80) if k.startswith("lamp") else (60, 90, 200) if k in ("car", "van", "pickup", "truck") else (240, 80, 200))
for k, p in P["lines"]:
    d.line([T(x, z) for x, z in p], fill=(255, 60, 30) if k == "pylon" else (60, 40, 30), width=1)
im.save(sys.argv[6])
