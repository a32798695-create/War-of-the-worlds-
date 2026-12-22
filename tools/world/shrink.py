"""Brings the finished material pictures down to the size phones get (docs/ARCHITECTURE.md,
section 5): half the size the texture tools paint at. Colours are averaged in linear light,
normals as vectors. Run it after the scripts in tex/; pictures that are small already stay.

  shrink.py [name ...]
"""
import os
import sys

import numpy as np
from PIL import Image

from common import ROOT, log

# name -> width of the shipped picture, how to average, quality
SHIPPED = {
    "ground_albedo": (2048, "colour", 90), "ground_normal": (2048, "material", 90),
    "structure_albedo": (2048, "colour", 90), "structure_normal": (2048, "material", 90),
    "bark_albedo": (512, "colour", 90), "bark_normal": (512, "leaf", 90),
    "foliage_albedo": (1024, "cutout", 92), "foliage_normal": (1024, "leaf", 90),
    "signs": (1024, "colour", 92),
}


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055)


def half(a):
    h, w = a.shape[:2]
    return a.reshape(h // 2, 2, w // 2, 2, -1).mean((1, 3))


def shrink(a, how):
    if how == "colour":
        a[..., :3] = to_linear(a[..., :3])
        a = half(a)
        a[..., :3] = to_srgb(a[..., :3])
        return a
    if how == "cutout":
        # Holes must not bleed their colour into the leaves.
        a[..., :3] = to_linear(a[..., :3])
        cover = a[..., 3:4] + 1e-3
        out = half(np.dstack([a[..., :3] * cover, a[..., 3:4], cover]))
        return np.dstack([to_srgb(np.clip(out[..., :3] / out[..., 4:5], 0, 1)), out[..., 3:4]])
    # Two channels hold a normal; averaging and stretching keeps the relief lively.
    x, y = (3, 1) if how == "material" else (0, 1)
    out = half(a)
    n = out[..., [x, y]] * 2 - 1
    before = np.sqrt(np.mean((a[..., [x, y]] * 2 - 1) ** 2))
    after = np.sqrt(np.mean(n ** 2)) + 1e-6
    out[..., [x, y]] = np.clip(n * min(before / after, 1.35) * 0.5 + 0.5, 0, 1)
    return out


def main():
    for name in sys.argv[1:] or SHIPPED:
        width, how, quality = SHIPPED[name]
        path = os.path.join(ROOT, "textures/world", name + ".webp")
        image = Image.open(path)
        if image.width <= width:
            continue
        a = np.asarray(image, np.float32) / 255
        if a.ndim == 2:
            a = a[..., None]
        while a.shape[1] > width:
            a = shrink(a.copy(), how)
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8).squeeze()).save(path, quality=quality, method=5, exact=True, alpha_quality=92)
        log(name, "%d x %d" % (a.shape[1], a.shape[0]), "%.2f MB" % (os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
