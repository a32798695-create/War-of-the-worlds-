"""Street plan of an area with names and a 100 m grid: python view_plan.py x0 z0 x1 z1 scale out.png"""
import pickle
import sys

from PIL import Image, ImageDraw

from common import *

x0, z0, x1, z1, s = (float(v) for v in sys.argv[1:6])
net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
im = Image.new("RGB", (int((x1 - x0) * s), int((z1 - z0) * s)), (235, 232, 220))
d = ImageDraw.Draw(im)
for g in range(int(x0 // 100 * 100), int(x1) + 1, 100):
    d.line([((g - x0) * s, 0), ((g - x0) * s, im.height)], fill=(205, 205, 195))
    d.text(((g - x0) * s + 2, 2), str(g), fill=(120, 0, 0))
for g in range(int(z0 // 100 * 100), int(z1) + 1, 100):
    d.line([(0, (g - z0) * s), (im.width, (g - z0) * s)], fill=(205, 205, 195))
    d.text((2, (g - z0) * s + 2), str(g), fill=(120, 0, 0))
for r in net["roads"]:
    p = r["p"]
    d.line([((x - x0) * s, (z - z0) * s) for x, z in p], fill=(150, 150, 155) if r["kind"] not in ("rail", "siding") else (40, 30, 30), width=max(1, int(r["half"] * 2 * s)))
for r in net["roads"]:
    p = r["p"]
    m = [i for i, (x, z) in enumerate(p) if x0 < x < x1 and z0 < z < z1]
    if m:
        i = m[len(m) // 2]
        d.text(((p[i][0] - x0) * s + 4, (p[i][1] - z0) * s - 5), r["name"], fill=(0, 0, 160))
im.save(sys.argv[6])
