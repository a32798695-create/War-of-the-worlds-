"""Quick picture of kit models without the game: flat colours of the material layers, sun from
the front left, baked occlusion left out.

  look.py out.jpg <group> [name[:level] ...]     levels 0 to 3; all models when none is named"""
import importlib
import os
import sys

import numpy as np
from numba import njit
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
from kernel import CODE, Kit, bake

SIZE, TILE = 1200, 400
LOOK = (3, 1, 0, 4, 90)


@njit(cache=True)
def fill(px, py, pz, col, img, zb):
    for t in range(len(px)):
        x0, x1, x2 = px[t]
        y0, y1, y2 = py[t]
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-9:
            continue
        lo_x, hi_x = max(int(min(x0, x1, x2)), 0), min(int(max(x0, x1, x2)) + 1, img.shape[1] - 1)
        lo_y, hi_y = max(int(min(y0, y1, y2)), 0), min(int(max(y0, y1, y2)) + 1, img.shape[0] - 1)
        for y in range(lo_y, hi_y + 1):
            for x in range(lo_x, hi_x + 1):
                a = ((x1 - x) * (y2 - y) - (x2 - x) * (y1 - y)) / area
                b = ((x2 - x) * (y0 - y) - (x0 - x) * (y2 - y)) / area
                c = 1 - a - b
                if a < 0 or b < 0 or c < 0:
                    continue
                z = a * pz[t, 0] + b * pz[t, 1] + c * pz[t, 2]
                if z < zb[y, x]:
                    zb[y, x] = z
                    img[y, x] = col[t]


def shot(build, name, lod, turn=0.65):
    from s12_far import colours, layer_means
    k = Kit(lod, __import__("zlib").crc32(name.encode()))
    build(k)
    P, N, UV, U2, C, I = k.arrays()
    code = np.round(U2[I[:, 0], 0]).astype(int) % 64
    tint = C[I][:, :, :3].mean(1)
    base = colours(code, tint, LOOK, layer_means())
    base[code == CODE["LAMP"]] = (0.9, 0.8, 0.5)
    ca, sa = np.cos(np.pi + turn), np.sin(np.pi + turn)
    R = np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]])
    e = 0.22
    R = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]]) @ R
    Q = P @ R.T
    lo, hi = Q.min(0), Q.max(0)
    s = (SIZE - 60) / max(hi[0] - lo[0], hi[1] - lo[1])
    X, Y = (Q[:, 0] - (lo[0] + hi[0]) / 2) * s + SIZE / 2, SIZE / 2 - (Q[:, 1] - (lo[1] + hi[1]) / 2) * s
    n = np.cross(Q[I[:, 1]] - Q[I[:, 0]], Q[I[:, 2]] - Q[I[:, 0]])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    front = n[:, 2] > 0
    see = np.isin(code, (CODE["MESH"], CODE["WIRE"]))
    keep = front & ~see
    sun = np.array([-0.45, 0.65, 0.62])
    lit = 0.30 + 0.28 * n[:, 1].clip(-1, 1) * 0.5 + 0.95 * np.clip(n @ sun, 0, 1)
    col = np.clip(base * lit[:, None] * 1.6, 0, 1) ** (1 / 2.2)
    img = np.full((SIZE, SIZE, 3), (0.50, 0.55, 0.60), np.float64)
    zb = np.full((SIZE, SIZE), 1e9)
    fill(X[I[keep]], Y[I[keep]], -Q[I[keep], 2], col[keep], img, zb)
    im = Image.fromarray((img * 255).astype(np.uint8)).resize((TILE, TILE), Image.LANCZOS)
    size = P.max(0) - P.min(0)
    ImageDraw.Draw(im).text((6, 4), "%s:%d  %d tris  %.1f x %.1f x %.1f" % (name, lod, len(I), size[0], P[:, 1].max(), size[2]), fill=(255, 255, 255))
    return im


def main():
    out, group = sys.argv[1:3]
    module = importlib.import_module(group)
    items = sys.argv[3:] or list(module.ALL)
    tiles = []
    for item in items:
        name, _, lod = item.partition(":")
        tiles.append(shot(module.ALL[name], name, int(lod or 0)))
    cols = min(5, len(tiles))
    sheet = Image.new("RGB", (cols * TILE, (len(tiles) + cols - 1) // cols * TILE))
    for i, t in enumerate(tiles):
        sheet.paste(t, (i % cols * TILE, i // cols * TILE))
    sheet.save(out, quality=88)


if __name__ == "__main__":
    main()
