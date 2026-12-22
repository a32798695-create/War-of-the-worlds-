"""Lettering for shops, streets and works: 128 strips of 4:1 on one 2048 x 4096 px sheet.
0-31 shops, 32-63 houses and works, from 64 street names and finger posts (design_places).
Our own invented names, set in OFL typefaces (see docs/credits/world.md).

  python -I signs.py <font folder> <output.webp>"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from design_places import FINGER_SIGNS, STREET_SIGNS  # noqa: E402

FONTS = sys.argv[1]
W, H = 512, 128


def font(family, weight, size, style="normal"):
    hit = glob.glob(os.path.join(FONTS, f"*{family}*", "package", "files", f"{family}-latin-{weight}-{style}.woff"))
    return ImageFont.truetype(hit[0], size)


SLAB, SANS, CLASSIC, TALL, ROMAN, SCRIPT, BOOK = ("alfa-slab-one", 400), ("oswald", 600), ("playfair-display", 700), ("bebas-neue", 400), ("cinzel", 700), ("lobster-two", 700), ("libre-baskerville", 700)
DARK = {"green": "#16301f", "red": "#5d1414", "blue": "#152a47", "black": "#191919", "cream": "#e3d8b8", "white": "#ece9e0", "plum": "#3d1a33", "teal": "#1c4646", "ochre": "#b5842c", "grey": "#5b6166", "brown": "#3f2614", "sky": "#6c93a6", "pink": "#c98f8a", "sage": "#8a9c78"}
GOLD, PALE, INK = "#d9b45a", "#efe7d0", "#221d18"
SHOPS = [("HARGREAVE", "IRONMONGERS", "green", GOLD, CLASSIC), ("The Copper Kettle", "TEA ROOMS", "teal", PALE, SCRIPT), ("BRIDLE'S BAKERY", "", "cream", "#6a2a18", SLAB), ("FENNICK PROVISIONS", "", "blue", PALE, SANS),
         ("Tolliver", "OUTFITTERS", "black", GOLD, CLASSIC), ("MARROW & FINCH", "BUTCHERS", "red", PALE, SLAB), ("The Paper Lantern", "BOOKS", "plum", GOLD, SCRIPT), ("QUILL", "STATIONERS", "sage", INK, ROMAN),
         ("ODDMORE", "ANTIQUES", "brown", GOLD, CLASSIC), ("WEXLEY PHARMACY", "", "white", "#1d5a3a", SANS), ("CORROW CYCLES", "", "ochre", INK, TALL), ("Button & Thimble", "", "pink", "#3a1c1c", SCRIPT),
         ("Larkspur", "FLOWERS", "sage", PALE, SCRIPT), ("THE BRASS LAMP", "ELECTRICAL", "black", "#e8c25c", TALL), ("DUNNING'S", "FISH BAR", "sky", PALE, SLAB), ("ISLEY WOOLS", "", "plum", PALE, BOOK),
         ("PENHALLOW", "SHOES", "brown", PALE, ROMAN), ("Green Door Cafe", "", "green", PALE, SCRIPT), ("HALLORAN", "BARBER", "blue", "#d8d2c4", SLAB), ("VALLEY SAVINGS", "", "grey", PALE, ROMAN),
         ("POST OFFICE", "FENNICK", "red", GOLD, SANS), ("ROOK & RAVEN", "RECORDS", "black", "#c9c4b8", TALL), ("APPLEGARTH", "GREENGROCER", "green", PALE, BOOK), ("SABLE", "TAILORING", "grey", INK, CLASSIC),
         ("Tinderbox", "TOYS", "ochre", "#5a1712", SCRIPT), ("MORROW", "OPTICIANS", "white", "#24435f", SANS), ("The Old Dairy", "", "cream", "#2d4a63", SCRIPT), ("KESTREL TRAVEL", "", "teal", "#ecd9a8", TALL),
         ("PELL HARDWARE", "", "ochre", INK, SLAB), ("STITCH & SOLE", "REPAIRS", "brown", GOLD, BOOK), ("COBB'S LAUNDRY", "", "sky", "#1a2c3c", TALL), ("HARROW ESTATES", "", "white", "#4a1d1d", CLASSIC)]
REST = [("The Drowned Bell", "INN", "black", GOLD, SCRIPT), ("The Weaver's Rest", "", "green", GOLD, SCRIPT), ("THE PLOUGHMAN", "", "brown", GOLD, BOOK), ("THE MILLER'S ARMS", "", "blue", GOLD, BOOK),
        ("TOWN HALL", "", "cream", INK, ROMAN), ("FENNICK SCHOOL", "", "blue", PALE, BOOK), ("FIRE STATION", "", "red", PALE, SANS), ("SURGERY", "PLEASE RING", "white", "#1f4f77", SANS),
        ("CORROW HALT", "", "cream", "#2b1d16", SANS), ("KESSLER WORKS", "", "black", PALE, TALL), ("GANTON QUARRY", "KEEP OUT", "ochre", INK, TALL), ("DANGER", "HIGH VOLTAGE", "ochre", INK, TALL),
        ("ISLEY DAM", "NO SWIMMING", "white", "#6b1717", SANS), ("HOLLOWAY FUEL", "", "red", "#f1ead8", SANS), ("PETROL 41  DIESEL 38", "", "black", "#e6d9a4", TALL), ("BUS STOP", "", "blue", PALE, SANS),
        ("Fennick   1", "", "#1d4a34", PALE, SANS), ("Pell Crossing   2", "", "#1d4a34", PALE, SANS), ("Orin's Mill   2", "", "white", INK, SANS), ("Dunmoor   3", "", "white", INK, SANS),
        ("Low Tarrow   2", "", "white", INK, SANS), ("Isley Dam   3", "", "white", INK, SANS), ("Kessler Works   2", "", "white", INK, SANS), ("Corrow Halt", "", "white", INK, SANS),
        ("MARKET RING", "", "white", INK, SANS), ("HIGH STREET", "", "white", INK, SANS), ("CHAPEL RISE", "", "white", INK, SANS), ("MILL ROAD", "", "white", INK, SANS),
        ("CV 417 K", "", "white", INK, SANS), ("stripes", "", "ochre", INK, None), ("VALLEY HERALD", "STORM WARNING", "white", INK, SLAB), ("", "", "cream", INK, None)]


def fit(draw, text, fam, box_w, size, style="normal"):
    while size > 10:
        f = font(fam[0], fam[1], size, style)
        l, t, r, b = draw.textbbox((0, 0), text, font=f)
        if r - l <= box_w:
            return f, l, t, r - l, b - t
        size -= 2
    return f, l, t, r - l, b - t


PLATES = [(n.upper(), "", "white", INK, SANS) for n in STREET_SIGNS] + [(f[0], "", "white", INK, SANS) for f in FINGER_SIGNS]
sheet = Image.new("RGB", (W * 4, H * 32))
rng = np.random.default_rng(3)
for i, (title, sub, back, ink, fam) in enumerate(SHOPS + REST + PLATES):
    im = Image.new("RGB", (W * 2, H * 2), DARK.get(back, back))
    d = ImageDraw.Draw(im)
    if title == "stripes":
        for k in range(-8, 40):
            d.polygon([(k * 64, 0), (k * 64 + 32, 0), (k * 64 - 224, 256), (k * 64 - 256, 256)], fill=INK)
    elif title:
        if i < 48:
            d.rectangle((14, 14, W * 2 - 15, H * 2 - 15), outline=ink, width=3 if i % 3 else 6)
        else:
            d.rounded_rectangle((8, 8, W * 2 - 9, H * 2 - 9), 26, outline=ink, width=8)
        hb = 132 if sub else 168
        f, l, t, w, h = fit(d, title, fam, W * 2 - 110, hb)
        y = (H * 2 - h) / 2 - (34 if sub else 0)
        if i % 4 == 0 and i < 36:
            d.text((W - w / 2 - l + 5, y - t + 6), title, font=f, fill="#0c0a08")
        d.text((W - w / 2 - l, y - t), title, font=f, fill=ink)
        if sub:
            g, l, t, w2, h2 = fit(d, "  ".join(sub), SANS, W * 2 - 180, 46)
            d.text((W - w2 / 2 - l, H * 2 - 66 - t), "  ".join(sub), font=g, fill=ink)
    im = im.resize((W, H), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255
    # Sun, rain and dirt.
    n = np.asarray(Image.fromarray((rng.random((9, 33)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC), np.float32) / 255
    fine = rng.normal(0, 0.015, (H, W, 1))
    a = a * (0.86 + 0.16 * n[..., None]) + fine
    run = np.asarray(Image.fromarray((rng.random((2, 90)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC), np.float32) / 255
    a = a * (1 - 0.16 * np.clip(run - 0.6, 0, 1)[..., None] * 2)
    chip = np.asarray(Image.fromarray((rng.random((24, 96)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC), np.float32) / 255
    a = np.where((chip > 0.965)[..., None], np.array([0.50, 0.46, 0.40]), a)
    sheet.paste(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)), (i % 4 * W, i // 4 * H))
sheet.save(sys.argv[2], quality=88, method=5)
print("signs", len(SHOPS + REST + PLATES), os.path.getsize(sys.argv[2]) // 1024, "KB")
