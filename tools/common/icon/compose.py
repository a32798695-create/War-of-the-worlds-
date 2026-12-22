"""Compose the app icon from a render of the machine without background.

  python compose.py view.png out_folder

Writes the layers Android wants (foreground, background, one-colour), the plain
launcher icon and a 1024 px icon for everything else.
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
view, out = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(26)


def noise(cells, seed):
    small = np.random.default_rng(seed).random((cells, cells * 2)).astype(np.float32)
    return np.asarray(Image.fromarray(small).resize((SIZE, SIZE), Image.BICUBIC))


def backdrop():
    """A sulphur-yellow break in a dark sky, over dark ground."""
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    clouds = noise(4, 1) * 0.5 + noise(9, 2) * 0.3 + noise(20, 3) * 0.2 - 0.5
    d = np.hypot((x - 0.5) * 0.95, (y - 0.44) * 1.15) + clouds * 0.16
    stops = np.array([0.0, 0.16, 0.34, 0.52, 0.80])
    colours = np.array([[255, 226, 138], [236, 184, 84], [132, 106, 66], [46, 50, 58], [12, 15, 20]], np.float32)
    rgb = np.stack([np.interp(d, stops, colours[:, i]) for i in range(3)], -1)
    ground = np.clip((y - 0.80 + clouds * 0.02) / 0.012, 0, 1)[..., None]
    rgb = rgb * (1 - ground) + np.array([9, 10, 12], np.float32) * ground
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


def machine(scale, lift):
    """The render, darkened towards a silhouette, larger than the frame."""
    im = Image.open(view).convert("RGBA")
    w = int(SIZE * scale)
    im = im.resize((w, w), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32)
    a[..., :3] = a[..., :3] * np.array([0.50, 0.47, 0.44])
    im = Image.fromarray(a.astype(np.uint8), "RGBA")
    layer = Image.new("RGBA", (SIZE, SIZE))
    layer.alpha_composite(im.crop(((w - SIZE) // 2, lift, (w + SIZE) // 2, lift + SIZE)))
    return layer


def lamp(layer, at, radius):
    """The one cold light under the body."""
    glow = Image.new("RGBA", (SIZE, SIZE))
    d = ImageDraw.Draw(glow)
    for share, alpha in ((1.0, 46), (0.62, 90), (0.36, 190)):
        r = radius * share
        d.ellipse([at[0] - r, at[1] - r, at[0] + r, at[1] + r], fill=(70, 170, 255, alpha))
    glow = glow.filter(ImageFilter.GaussianBlur(radius * 0.18))
    d = ImageDraw.Draw(glow)
    r = radius * 0.2
    d.ellipse([at[0] - r, at[1] - r, at[0] + r, at[1] + r], fill=(226, 246, 255, 255))
    layer.alpha_composite(glow)
    return layer


sky = backdrop()
front = lamp(machine(1.62, int(sys.argv[3]) if len(sys.argv) > 3 else 120), (512, int(sys.argv[4]) if len(sys.argv) > 4 else 700), 120)
whole = sky.convert("RGBA")
whole.alpha_composite(front)
whole.convert("RGB").save(f"{out}/icon_1024.png")

# Android shows the middle two thirds of its layers and moves them a little.
pad = int(SIZE * 1.5)
wide = sky.resize((pad, pad), Image.LANCZOS)
wide.resize((432, 432), Image.LANCZOS).save(f"{out}/android_background_432.png")
layer = Image.new("RGBA", (pad, pad))
layer.alpha_composite(front, ((pad - SIZE) // 2, (pad - SIZE) // 2))
layer.resize((432, 432), Image.LANCZOS).save(f"{out}/android_foreground_432.png")
alpha = layer.getchannel("A").resize((432, 432), Image.LANCZOS)
mono = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
mono.putalpha(alpha)
mono.save(f"{out}/android_monochrome_432.png")

mask = Image.new("L", (SIZE, SIZE))
ImageDraw.Draw(mask).rounded_rectangle([0, 0, SIZE, SIZE], SIZE * 0.22, fill=255)
rounded = whole.copy()
rounded.putalpha(mask)
rounded.resize((192, 192), Image.LANCZOS).save(f"{out}/android_launcher_192.png")
rounded.resize((256, 256), Image.LANCZOS).save(f"{out}/icon.png")
