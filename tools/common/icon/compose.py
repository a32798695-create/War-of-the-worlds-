"""Compose the app icon from two pictures of the machine.

  python compose.py scene.png cutout.png out_folder

`scene` is a square picture taken in the game: the machine over the green, the ray
gathered under it. `cutout` is the machine alone without background, for the
one-colour icon. Writes the layers Android wants (foreground, background,
one-colour), the plain launcher icon and a 1024 px icon for everything else.
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

SIZE = 1024
scene, cutout, out = sys.argv[1:4]
# The part of the picture that is shown, as shares of its width: middle and half width.
MIDDLE, HALF = (0.5, 0.47), 0.43
# Android shows the middle two thirds of its layers and moves them a little.
WIDE = 1.5


def framed(picture, share):
    """A square round the middle, `share` times as wide as the icon shows. Where the
    picture ends it goes on mirrored and blurred: nobody sees more than a hint of that."""
    a = np.asarray(picture)
    pad = a.shape[0] // 2
    big = Image.fromarray(np.pad(a, ((pad, pad), (pad, pad), (0, 0)), mode="reflect"))
    soft = big.filter(ImageFilter.GaussianBlur(a.shape[0] * 0.02))
    soft.paste(picture, (pad, pad))
    x, y = (pad + c * a.shape[0] for c in MIDDLE)
    r = HALF * share * a.shape[0]
    return soft.crop((int(x - r), int(y - r), int(x + r), int(y + r)))


picture = ImageEnhance.Contrast(Image.open(scene).convert("RGB")).enhance(1.12)
whole = framed(picture, 1.0).resize((SIZE, SIZE), Image.LANCZOS)
whole.save(f"{out}/icon_1024.png")
framed(picture, WIDE).resize((432, 432), Image.LANCZOS).save(f"{out}/android_background_432.png")
# Everything is in the background; Android wants a foreground all the same.
Image.new("RGBA", (432, 432), (255, 255, 255, 0)).save(f"{out}/android_foreground_432.png")

pad = int(SIZE * WIDE)
w = int(SIZE * 1.62)
body = Image.open(cutout).convert("RGBA").resize((w, w), Image.LANCZOS).crop(((w - SIZE) // 2, 120, (w + SIZE) // 2, 120 + SIZE))
layer = Image.new("RGBA", (pad, pad))
layer.alpha_composite(body, ((pad - SIZE) // 2, (pad - SIZE) // 2))
mono = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
mono.putalpha(layer.getchannel("A").resize((432, 432), Image.LANCZOS))
mono.save(f"{out}/android_monochrome_432.png")

mask = Image.new("L", (SIZE, SIZE))
ImageDraw.Draw(mask).rounded_rectangle([0, 0, SIZE, SIZE], SIZE * 0.22, fill=255)
rounded = whole.convert("RGBA")
rounded.putalpha(mask)
rounded.resize((192, 192), Image.LANCZOS).save(f"{out}/android_launcher_192.png")
rounded.resize((256, 256), Image.LANCZOS).save(f"{out}/icon.png")
