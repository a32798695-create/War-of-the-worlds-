"""Preview sheet: view.py out.png name[:level] ..."""
import sys

import numpy as np
from PIL import Image, ImageDraw

import mesh  # noqa: F401
import plants
import trees
from mesh import picture


def main():
    out, names = sys.argv[1], sys.argv[2:]
    tiles = []
    for item in names:
        name, _, lod = item.partition(":")
        lod = int(lod or 0)
        name, _, variant = name.partition("/")
        make = trees.TREES.get(name) or plants.PLANTS_ALL[name]
        p = make()[int(variant or 0)]
        h, s = p.height() * 1.04 + 0.05, p.spread() * 2.1
        k = max(h, s)
        img = picture(p.level(lod), 0.6, k, k, 420, 420, y0=-0.02 * k)
        im = Image.fromarray((img * 255).astype(np.uint8))
        ImageDraw.Draw(im).text((6, 4), "%s  %.1f m  %s" % (item, p.height(), p.triangles()), fill=(255, 255, 255))
        tiles.append(im)
    cols = min(4, len(tiles))
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 424, rows * 424))
    for i, t in enumerate(tiles):
        sheet.paste(t, (i % cols * 424, i // cols * 424))
    sheet.save(out)


if __name__ == "__main__":
    main()
