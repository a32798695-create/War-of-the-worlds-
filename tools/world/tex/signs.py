"""Lettering for shops, streets and works: 128 strips of 4:1 on one 2048 x 4096 px sheet.
0-31 shops, 32-63 houses and works, from 64 street names and finger posts (design_places);
60, 114 and 115 hold four number plates each, 116-127 four painted wall advertisements, one
per column and three strips high. Our own invented names, set in OFL typefaces (see
docs/credits/world.md).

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
        ("", "", "white", INK, SANS), ("stripes", "", "ochre", INK, None), ("VALLEY HERALD", "STORM WARNING", "white", INK, SLAB), ("", "", "cream", INK, None)]


def fit(draw, text, fam, box_w, size, style="normal"):
    while size > 10:
        f = font(fam[0], fam[1], size, style)
        l, t, r, b = draw.textbbox((0, 0), text, font=f)
        if r - l <= box_w:
            return f, l, t, r - l, b - t
        size -= 2
    return f, l, t, r - l, b - t


PLATES = [(n.upper(), "", "white", INK, SANS) for n in STREET_SIGNS] + [(f[0], "", "white", INK, SANS) for f in FINGER_SIGNS]
NUMBERS = ["CV 417 K", "HL 082 B", "FN 236 T", "OM 905 C", "KW 351 D", "LT 648 A", "PC 129 M", "DM 770 R", "BR 514 E", "TG 063 H", "WX 892 S", "GQ 346 P"]
NUMBER_STRIPS = (60, 114, 115)
# Name of the firm, goods, a line below, ground, letters, second colour, picture.
ADVERTS = [("HARGREAVE'S", "LAMP OIL", "burns clean till morning", "#1d3a2b", "#efe4c4", "#d9a441", "lamp"), ("BRIDLE'S", "BREAD", "fresh from the oven at five", "#d8b36a", "#6e1d14", "#3c2411", "sheaf"),
           ("WEXLEY'S", "COUGH DROPS", "three a day, all winter", "#7a1c18", "#f0e6cf", "#e3b45c", "oval"), ("KESSLER", "PUMPS & CHAINS", "made in the valley", "#1c3350", "#ece5d2", "#c2502e", "gear")]


def advert(name, goods, line, back, ink, second, picture):
    """A wall advertisement of 4:3 as sign painters did them."""
    w, h = W * 2, H * 6
    im = Image.new("RGB", (w, h), back)
    d = ImageDraw.Draw(im)
    d.rectangle((26, 26, w - 27, h - 27), outline=ink, width=10)
    d.rectangle((48, 48, w - 49, h - 49), outline=second, width=4)
    cx, cy = w // 2, 392
    if picture == "lamp":
        for x in (150, w - 150):
            d.polygon([(x - 46, cy + 86), (x + 46, cy + 86), (x + 30, cy + 40), (x - 30, cy + 40)], fill=second)
            d.ellipse((x - 40, cy - 60, x + 40, cy + 50), fill=ink)
            d.ellipse((x - 14, cy - 34, x + 14, cy + 30), fill=second)
            d.rectangle((x - 18, cy - 104, x + 18, cy - 54), fill=ink)
    elif picture == "sheaf":
        for x in (156, w - 156):
            for i in range(-5, 6):
                a = i * 0.13
                tx, ty = x + np.sin(a) * 130, cy + 60 - np.cos(a) * 140
                d.line((x, cy + 96, tx, ty), fill=second, width=5)
                d.ellipse((tx - 11, ty - 34, tx + 11, ty + 22), fill=ink)
            d.rectangle((x - 34, cy + 26, x + 34, cy + 40), fill=second)
    elif picture == "oval":
        d.ellipse((96, 262, w - 96, 530), fill=second)
        d.ellipse((112, 276, w - 112, 516), fill=back)
    else:
        for x in (140, w - 140):
            for i in range(12):
                a = i * np.pi / 6
                d.line((x, cy, x + np.cos(a) * 70, cy + np.sin(a) * 70), fill=second, width=20)
            d.ellipse((x - 54, cy - 54, x + 54, cy + 54), fill=second)
            d.ellipse((x - 22, cy - 22, x + 22, cy + 22), fill=back)
    f, l, t, a, b = fit(d, name, SLAB, w - 170, 190)
    d.text((cx - a / 2 - l + 7, 96 - t + 8), name, font=f, fill="#120d09")
    d.text((cx - a / 2 - l, 96 - t), name, font=f, fill=ink)
    f, l, t, a, b = fit(d, goods, SANS, w - (240 if picture == "oval" else 470), 176)
    d.text((cx - a / 2 - l, cy - b / 2 - t), goods, font=f, fill=second if picture != "sheaf" else ink)
    f, l, t, a, b = fit(d, line, SCRIPT, w - 200, 104)
    d.text((cx - a / 2 - l, 622 - b / 2 - t), line, font=f, fill=ink)
    return im.resize((W, H * 3), Image.LANCZOS)


def number_plate(text, old):
    im = Image.new("RGB", (W, H), "#141516" if old else "#e9e6da")
    d = ImageDraw.Draw(im)
    ink = "#c9ccca" if old else "#17181a"
    d.rounded_rectangle((6, 6, W - 7, H - 7), 16, outline=ink, width=5)
    f, l, t, a, b = fit(d, text, SANS, W - 60, 104)
    # Centred by the digits: a Q reaches below the line.
    t, b = d.textbbox((0, 0), "0", font=f)[1::2]
    d.text((W / 2 - a / 2 - l, H / 2 - (t + b) / 2), text, font=f, fill=ink)
    return im.resize((W // 2, H // 2), Image.LANCZOS)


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
for i, text in enumerate(NUMBERS):
    strip, q = NUMBER_STRIPS[i // 4], i % 4
    sheet.paste(number_plate(text, i % 5 == 4), (strip % 4 * W + q % 2 * (W // 2), strip // 4 * H + q // 2 * (H // 2)))
for i, ad in enumerate(ADVERTS):
    sheet.paste(advert(*ad), (i * W, 29 * H))
sheet.save(sys.argv[2], quality=88, method=5)
print("signs", len(SHOPS + REST + PLATES), os.path.getsize(sys.argv[2]) // 1024, "KB")
