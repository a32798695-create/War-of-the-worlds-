"""Draw the road network over the relief: python view_net.py x0 z0 x1 z1 out.png [step]"""
import pickle
import sys

import numpy as np

from common import *
from view import picture

COL = {"highway": (255, 120, 40), "slip": (255, 170, 90), "rail": (30, 30, 30), "siding": (80, 80, 80), "main": (255, 70, 60),
       "country": (255, 210, 60), "high_street": (255, 60, 160), "street": (250, 250, 250), "lane": (200, 160, 255), "yard": (120, 230, 255),
       "gravel": (190, 150, 90), "track": (150, 110, 60), "path": (120, 255, 120)}

if __name__ == "__main__":
    net = pickle.load(open(cache_path("s3_network.pkl"), "rb"))
    h, w = load("s3_height"), load("s3_water")
    box = tuple(map(float, sys.argv[1:5]))
    im, dr, P = picture(h, w, box, step=int(sys.argv[6]) if len(sys.argv) > 6 else 0)
    s = 1400 / (box[2] - box[0])
    for r in net["roads"]:
        dr.line([P(*q) for q in r["p"]], fill=COL[r["kind"]], width=max(1, int(r["half"] * 2 * s)))
        for b in r["bridges"]:
            i0, i1 = int(max((b["at"] - b["half"]) / 2, 0)), int((b["at"] + b["half"]) / 2)
            dr.line([P(*q) for q in r["p"][i0:i1 + 1]], fill=(20, 60, 220), width=max(3, int(r["half"] * 2 * s) + 4))
    for i, n in enumerate(net["nodes"]):
        x, y = P(*n)
        if 0 < x < 1400 and s > 0.4:
            dr.ellipse([x - 3, y - 3, x + 3, y + 3], outline=(255, 0, 0))
    im.save(sys.argv[5])
