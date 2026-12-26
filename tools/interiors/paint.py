"""Pictures for everything indoors: wallpaper, floors, cloth, wood, tiles, book spines, paintings, papers.

Two sheets come out of it. In `interior_albedo` red, green and blue are not colours but shares of the three
colours a finish brings along (finishes.py), so one flowered paper hangs in many houses in many colours. A
picture with colours of its own uses the same rule with plain red, green and blue as its finish.
`interior_relief` holds roughness, slope down, depth and slope across, as the pictures of the world do.

  /opt/art/bin/python tools/interiors/paint.py [name ...]     paint some layers (all without a name)
  /opt/art/bin/python tools/interiors/paint.py --sheet        look at them (scratch picture)
  /opt/art/bin/python tools/interiors/paint.py --pack         write textures/interiors"""
import colorsys
import os
import sys
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "world", "tex"))
from raster import down, height_ao, srgb, tile_noise, tile_worley, to_srgb

OUT = os.path.join(HERE, "_cache", "paint")
SS, PX = 1024, 512
# Layers in the order of the sheets, with the metres one picture covers.
ALBEDO = [("plain", 1.0), ("stripe", 0.53), ("sprig", 0.53), ("damask", 0.53), ("rosepaper", 0.53), ("geo", 0.60), ("ragged", 1.2), ("boards", 1.6),
          ("parquet", 0.9), ("oak", 1.0), ("pine", 1.0), ("check", 0.6), ("vinyl", 0.4), ("quarry", 0.6), ("tiles", 0.6), ("pile", 0.5),
          ("axminster", 0.9), ("rug", 1.0), ("kilim", 1.0), ("weave", 0.25), ("chintz", 0.64), ("tartan", 0.32), ("ticking", 0.20), ("leaves", 0.7),
          ("patchwork", 0.8), ("knit", 0.3), ("books", 1.0), ("paintings", 1.0), ("prints", 1.0), ("papers", 1.0), ("faces", 1.0), ("brick", 1.0),
          ("flags", 2.4), ("wicker", 0.24), ("leather", 0.5), ("speckle", 0.5), ("bark", 0.4), ("leaf", 1.0), ("beam", 1.5), ("coal", 0.5)]
RELIEF = [("smooth", 1.0), ("paper", 0.5), ("chip", 0.4), ("boards", 1.6), ("parquet", 0.9), ("grain", 1.0), ("tiles", 0.6), ("lino", 0.6),
          ("pile", 0.5), ("weave", 0.25), ("cord", 0.2), ("knit", 0.3), ("wrinkle", 0.8), ("brick", 1.0), ("flags", 2.4), ("wicker", 0.24),
          ("leather", 0.5), ("artex", 0.8), ("books", 1.0), ("beam", 1.5)]
SIZE = dict(ALBEDO)
RSIZE = dict(RELIEF)
Y, X = np.mgrid[0:SS, 0:SS].astype(np.float32) / SS


def S(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t)
    if t.ndim == 2 and (np.ndim(a) != 2 or np.ndim(b) != 2):
        t = t[..., None]
    return a * (1 - t) + b * t


def C(h):
    return srgb(h).astype(np.float32)


def noise(cells, octaves=4, gain=0.5, seed=1):
    return tile_noise(SS, cells, octaves, gain, seed)


def grain(cells, squeeze, seed, octaves=4):
    """Noise drawn out along v, still tileable."""
    n = noise(cells, octaves, 0.55, seed)
    c = np.arange(SS)
    return n[:, (c * squeeze) % SS]


def bend(a, dx, dy):
    """Shift a tiling picture by fields of offsets (parts of the tile)."""
    x = ((X + dx) % 1.0 * SS).astype(int) % SS
    y = ((Y + dy) % 1.0 * SS).astype(int) % SS
    return a[y, x]


def abc(a, b=None, c=None, shade=1.0):
    """Shares of the three colours; what b and c leave over belongs to a."""
    zero = np.zeros((SS, SS), np.float32)
    b = zero if b is None else np.clip(np.broadcast_to(b, zero.shape), 0, 1)
    c = zero if c is None else np.clip(np.broadcast_to(c, zero.shape), 0, 1)
    b = b * (1 - c)
    out = np.dstack([np.clip(1 - b - c, 0, 1) * (1.0 if a is None else a), b, c])
    return out * np.asarray(shade, np.float32)[..., None] if np.ndim(shade) else out * shade


class Ink:
    """Shapes on a tile that wraps round, drawn at twice the size. Coordinates 0..1."""

    def __init__(self, px=SS * 2):
        self.px = px
        self.im = Image.new("F", (px, px), 0.0)
        self.dr = ImageDraw.Draw(self.im)

    def poly(self, pts, value=1.0):
        p = np.asarray(pts, float)
        lo, hi = p.min(0), p.max(0)
        for ox in range(int(np.floor(lo[0])), int(np.floor(hi[0])) + 1):
            for oy in range(int(np.floor(lo[1])), int(np.floor(hi[1])) + 1):
                self.dr.polygon([((x - ox) * self.px, (y - oy) * self.px) for x, y in p], fill=value)

    def line(self, pts, width, value=1.0):
        p = np.asarray(pts, float)
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                self.dr.line([((x + ox) * self.px, (y + oy) * self.px) for x, y in p], fill=value, width=max(int(width * self.px), 1), joint="curve")

    def get(self, soft=0.0):
        a = np.asarray(self.im, np.float32)
        k = self.px // SS
        a = a.reshape(SS, k, SS, k).mean((1, 3))
        if soft:
            a = wrap_blur(a, soft)
        return a


def wrap_blur(a, r):
    """Gauss of r pixels over the edges of the tile."""
    f = np.fft.rfftfreq(SS)[None, :] ** 2 + np.fft.fftfreq(SS)[:, None] ** 2
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * np.pi ** 2 * r * r * f), s=a.shape).astype(np.float32)


def outline(cx, cy, length, width, turn, kind="leaf", n=18, curl=0.0):
    """A leaf or petal from its foot."""
    t = np.linspace(0, 1, n)
    w = np.sin(np.pi * t ** (0.8 if kind == "leaf" else 1.5)) ** (0.9 if kind == "leaf" else 0.6) * width / 2
    side = curl * np.sin(np.pi * t) * length * 0.25
    p = np.vstack([np.column_stack([t * length, side + w]), np.column_stack([t * length, side - w])[::-1]])
    c, s = np.cos(turn), np.sin(turn)
    return p @ np.array([[c, s], [-s, c]]) + (cx, cy)


def flower(ink_c, ink_s, cx, cy, r, petals, turn, rng, rings=2, seed_in=None):
    """Petals in rings, each a touch different in shade. ink_c: where, ink_s: how light."""
    for ring in range(rings):
        rr = r * (1.0 - 0.42 * ring)
        for i in range(petals):
            a = turn + (i + 0.5 * ring) * 2 * np.pi / petals + rng.normal(0, 0.05)
            p = outline(cx, cy, rr, rr * 2.4 / petals * 1.45, a, "petal")
            ink_c.poly(p)
            ink_s.poly(p, 0.72 + 0.25 * rng.random() + 0.10 * ring)
            ink_s.line([(cx, cy), (cx + np.cos(a) * rr * 0.7, cy + np.sin(a) * rr * 0.7)], r * 0.035, 0.55)
    if seed_in is not None:
        q = np.linspace(0, 2 * np.pi, 16, endpoint=False)
        seed_in.poly(np.column_stack([cx + np.cos(q) * r * 0.2, cy + np.sin(q) * r * 0.2]))


def rose(ink_c, ink_s, cx, cy, r, turn, rng):
    """An open rose: petals that get smaller and lighter towards the heart."""
    q = np.linspace(0, 2 * np.pi, 26, endpoint=False)
    n = 17
    for i in range(n):
        t = i / (n - 1)
        a = turn + i * 2.4
        d = r * 0.62 * (1 - t) ** 0.8
        s = r * (0.62 - 0.40 * t)
        wob = 1 + 0.09 * np.sin(3 * q + rng.random() * 6) + 0.05 * np.sin(5 * q + rng.random() * 6)
        x, y = cx + np.cos(a) * d, cy + np.sin(a) * d
        ring = np.column_stack([x + np.cos(q) * s * wob, y + np.sin(q) * s * 0.86 * wob])
        ink_c.poly(ring)
        ink_s.poly(ring, 0.42 + 0.20 * t)
        ring = np.column_stack([x - np.cos(a) * s * 0.10 + np.cos(q) * s * 0.86 * wob, y - np.sin(a) * s * 0.10 + np.sin(q) * s * 0.74 * wob])
        ink_s.poly(ring, 0.66 + 0.30 * rng.random() * (1 - 0.3 * t))


def spray(ink_b, ink_bs, cx, cy, size, turn, rng, leaves=5, curl=0.6):
    """A bent twig with leaves in pairs."""
    t = np.linspace(0, 1, 12)
    a = turn + curl * t
    x = cx + np.cumsum(np.cos(a)) * size / 12
    y = cy + np.cumsum(np.sin(a)) * size / 12
    ink_b.line(np.column_stack([x, y]), size * 0.022)
    ink_bs.line(np.column_stack([x, y]), size * 0.022, 0.6)
    for i in range(leaves):
        k = int((i + 1) / (leaves + 0.5) * 11)
        for sd in (-1, 1):
            l = size * (0.36 - 0.03 * i) * rng.uniform(0.85, 1.1)
            at = a[k] + sd * 0.85
            p = outline(x[k], y[k], l, l * 0.42, at, "leaf", curl=-sd * 0.4)
            ink_b.poly(p)
            ink_bs.poly(p, rng.uniform(0.66, 1.0))
            ink_bs.line([(x[k], y[k]), (x[k] + np.cos(at) * l * 0.9, y[k] + np.sin(at) * l * 0.9)], l * 0.04, 0.55)


# --- Writing -------------------------------------------------------------------------------------------------

def put_albedo(name, a):
    os.makedirs(OUT, exist_ok=True)
    a = down(np.broadcast_to(a, (SS, SS, 3)).astype(np.float32))
    Image.fromarray((np.clip(to_srgb(np.clip(a, 0, 1)), 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_a.png"))


def put_relief(name, height, rough, gain=1.0, radius=0.012, depth=1.0):
    """height in metres; rough 0..1; depth: how dark the hollows are drawn."""
    os.makedirs(OUT, exist_ok=True)
    px = SS / RSIZE[name]
    height = np.broadcast_to(height, (SS, SS)).astype(np.float32)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * px / 2
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * px / 2
    n = np.dstack([-gx * gain, -gy * gain, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    ao = 1 - depth * (1 - height_ao(height, px, radius, 8, 6))
    n, ao, r = down(n.astype(np.float32)), down(ao.astype(np.float32)), down(np.broadcast_to(rough, (SS, SS)).astype(np.float32))
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    q = np.dstack([r, n[..., 1] * 0.5 + 0.5, ao, n[..., 0] * 0.5 + 0.5])
    Image.fromarray((np.clip(q, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_n.png"))


def aged(seed, amount=0.05):
    """Faint clouds of age on paper and paint."""
    return 1 + amount * noise(3, 4, 0.55, seed) + amount * 0.4 * noise(70, 3, 0.6, seed + 1)


# --- Paper and paint --------------------------------------------------------------------------------------------

def a_plain():
    put_albedo("plain", abc(None, shade=0.97 * aged(1, 0.035)))


def a_stripe():
    x = X * 8 % 1.0
    wide = S(0.0, 0.012, x - 0.02) * S(0.0, 0.012, 0.52 - x)
    thin = S(0.0, 0.010, x - 0.62) * S(0.0, 0.010, 0.66 - x) + S(0.0, 0.010, x - 0.86) * S(0.0, 0.010, 0.90 - x)
    satin = 1 + 0.02 * np.sin(Y * 2 * np.pi * 96)
    put_albedo("stripe", abc(None, wide * 0.9 * satin, thin, 0.97 * aged(11, 0.05)))


def a_sprig():
    rng = np.random.default_rng(12)
    b, bs, c, cs = Ink(), Ink(), Ink(), Ink()
    for i in range(4):
        for j in range(4):
            x, y = (i + 0.5 * (j % 2)) / 4 + 0.06, (j + 0.5) / 4
            a = rng.uniform(-0.4, 0.4) - np.pi / 2
            spray(b, bs, x, y + 0.05, 0.12, a, rng, 3, rng.choice([-0.7, 0.7]))
            flower(c, cs, x + 0.012, y - 0.045, 0.032, 5, rng.random() * 6, rng, 2)
            flower(c, cs, x - 0.035, y - 0.005, 0.019, 5, rng.random() * 6, rng, 1)
            b.poly(outline(x + 0.03, y + 0.11, 0.03, 0.012, 0.5)), bs.poly(outline(x + 0.03, y + 0.11, 0.03, 0.012, 0.5), 0.8)
    dots = Ink()
    q = np.linspace(0, 2 * np.pi, 10, endpoint=False)
    for i in range(8):
        for j in range(8):
            dots.poly(np.column_stack([(i + 0.25) / 8 + np.cos(q) * 0.003, (j + 0.5) / 8 + np.sin(q) * 0.003]))
    B, Cc = b.get(), c.get()
    out = abc(None, np.maximum(B * 0.92, dots.get() * 0.6), Cc * 0.95)
    out[..., 1] *= np.where(B > 0.3, bs.get(), 1.0)
    out[..., 2] *= np.where(Cc > 0.3, cs.get(), 1.0)
    put_albedo("sprig", out * (0.97 * aged(13, 0.05))[..., None])


def a_damask():
    """A mirrored ornament of our own: a palmette over two scrolls in an ogee frame."""
    rng = np.random.default_rng(14)
    b = Ink()
    def half(cx, cy, sx, s):
        for i, (t, l, w) in enumerate(((1.45, 0.20, 0.050), (1.05, 0.17, 0.046), (0.62, 0.135, 0.040), (0.15, 0.10, 0.034))):
            p = outline(0, 0, l, w, -t, "leaf", curl=0.5)
            b.poly(np.column_stack([cx + sx * p[:, 0] * s, cy + p[:, 1] * s]))
        for k, r0 in ((0, 0.085), (1, 0.055)):
            t = np.linspace(0, 2.6 * np.pi, 60)
            r = r0 * np.exp(-0.17 * t)
            x, y = 0.085 + 0.02 * k + r * np.cos(t + 2.4), 0.10 + 0.085 * k + r * np.sin(t + 2.4)
            b.line(np.column_stack([cx + sx * x * s, cy + y * s]), 0.011 - 0.003 * k)
        t = np.linspace(-1, 1, 60)
        b.line(np.column_stack([cx + sx * (0.225 * np.cos(t * np.pi / 2) ** 0.8), cy + 0.03 + 0.245 * t]), 0.010)
        t = np.linspace(-1, 1, 40)
        b.line(np.column_stack([cx + sx * (0.195 * np.cos(t * np.pi / 2) ** 0.8), cy + 0.03 + 0.215 * t]), 0.004)
    for cx, cy in ((0.25, 0.25), (0.75, 0.25), (0.0, 0.75), (0.5, 0.75)):
        for sx in (-1, 1):
            half(cx, cy, sx, 0.92)
        q = np.linspace(0, 2 * np.pi, 20, endpoint=False)
        b.poly(np.column_stack([cx + np.cos(q) * 0.016, cy + 0.245 + np.sin(q) * 0.022]))
    m = b.get()
    sheen = 1 + 0.05 * np.sin((X + Y) * 2 * np.pi * 120) * m
    put_albedo("damask", abc(None, m * 0.92, None, 0.97 * aged(15, 0.05) * sheen))


def a_rosepaper():
    rng = np.random.default_rng(16)
    b, bs, c, cs = Ink(), Ink(), Ink(), Ink()
    # Two climbing stems with roses, as in many a bedroom.
    for i, x0 in enumerate((0.25, 0.75)):
        t = np.linspace(0, 1, 120)
        wave = x0 + 0.075 * np.sin(2 * np.pi * (t + i * 0.5))
        b.line(np.column_stack([wave, t]), 0.006)
        bs.line(np.column_stack([wave, t]), 0.006, 0.6)
        for j in range(4):
            tt = (j + 0.5 * i) / 4 + 0.06
            x = x0 + 0.075 * np.sin(2 * np.pi * (tt + i * 0.5))
            sd = 1 if j % 2 else -1
            spray(b, bs, x, tt, 0.15, (0.0 if sd > 0 else np.pi) - 0.5 * sd, rng, 3, 0.7 * sd)
            spray(b, bs, x, tt + 0.08, 0.10, (np.pi if sd > 0 else 0.0) + 0.6 * sd, rng, 2, -0.5 * sd)
            rose(c, cs, x + sd * 0.012, tt, 0.056 if j % 2 else 0.044, rng.random() * 6, rng)
            flower(c, cs, x - sd * 0.075, tt + 0.115, 0.020, 5, rng.random() * 6, rng, 1)
    B, Cc = b.get(), c.get()
    out = abc(None, B * 0.9, Cc * 0.97)
    out[..., 1] *= np.where(B > 0.3, bs.get(), 1.0)
    out[..., 2] *= np.where(Cc > 0.3, cs.get(), 1.0)
    put_albedo("rosepaper", out * (0.97 * aged(17, 0.05))[..., None])


def a_geo():
    """Rows of rounded lozenges one in the other, as papers were around 1973."""
    d = np.full((SS, SS), 9.0, np.float32)
    for ox in range(-1, 5):
        for oy in range(-1, 4):
            x, y = (X - (ox + 0.5 * (oy % 2)) / 3) * 3, (Y - oy / 2) * 2
            # Super ellipse, pinched at the top.
            d = np.minimum(d, np.abs(x) ** 1.55 / 0.5 ** 1.55 + np.abs(y) ** 1.9 / 0.62 ** 1.9)
    r = np.sqrt(d)
    e = 0.02
    ring = lambda a, b: S(a - e, a + e, r) * S(b + e, b - e, r)
    put_albedo("geo", abc(None, ring(0.72, 0.93) + S(0.26 + e, 0.26 - e, r), ring(0.44, 0.58), 0.96 * aged(18, 0.05)))


def a_ragged():
    n = S(-0.35, 0.45, noise(11, 6, 0.62, 19) + 0.5 * noise(40, 4, 0.6, 20))
    put_albedo("ragged", abc(None, n * 0.85, None, 0.97 * aged(21, 0.03)))


# --- Floors ------------------------------------------------------------------------------------------------------

def planks(count, joints, seed, tones, gap=0.0016, size=1.6, along_y=True):
    rng = np.random.default_rng(seed)
    q = X * count
    i = np.floor(q).astype(int) % count
    f = q - np.floor(q)
    pos = (Y + rng.random(count)[i]) % 1.0
    j = np.floor(pos * joints).astype(int)
    ident = i * joints + j
    end = np.minimum(pos * joints - j, 1 - (pos * joints - j)) * size / joints
    side = np.minimum(f, 1 - f) * size / count
    face = S(gap * 0.4, gap * 1.6, side) * S(0.0004, 0.002, end)
    off = rng.random(count * joints)
    yy = ((Y + off[ident]) % 1.0 * SS).astype(int)
    xx = (X * SS).astype(int)
    fibre = grain(7, 14, seed + 1, 5)[yy, xx]
    fine = grain(20, 20, seed + 2, 3)[yy, xx]
    pal = np.array([C(t) for t in tones])
    a = pal[rng.integers(0, len(pal), count * joints)] * rng.normal(1, 0.09, (count * joints, 1)).clip(0.75, 1.25)
    a = a[ident] * (1 + 0.24 * fibre + 0.14 * fine)[..., None]
    return a, face, fibre, fine, ident, rng


def a_boards():
    a, face, fibre, fine, ident, rng = planks(12, 2, 31, ("9a7a55", "a5845e", "8d6d4a", "b0906a"))
    k = tile_worley(SS, 7, 33)[0]
    a = a * (1 - 0.5 * S(0.085, 0.02, k))[..., None]
    # Worn lighter where people walk, dirt in the joints.
    a = a * (1 - 0.18 * S(0.0, 0.8, noise(4, 4, 0.55, 34)))[..., None]
    put_albedo("boards", a * (0.28 + 0.72 * face)[..., None])


def herring():
    """Blocks of parquet in a herringbone: number of the block, place along and across it."""
    w, l = 1.0 / 12, 4.0 / 12           # the pattern repeats after 12 x 12 widths... l = 4 w
    n = 12
    ident = np.zeros((SS, SS), np.int32)
    u, v = np.zeros((SS, SS), np.float32), np.zeros((SS, SS), np.float32)
    flat = np.zeros((SS, SS), bool)
    gx, gy = X * n, Y * n
    cx, cy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    # Cell (x, y) belongs to a level block when (x + y) mod 8 < 4, else to an upright one.
    k = (cx - cy) % 8
    level = k < 4
    u = np.where(level, (k + gx - cx) / 4, ((k - 4) * -1 + 3 + gy - cy) / 4)
    v = np.where(level, gy - cy, gx - cx)
    sx, sy = np.where(level, cx - k, cx), np.where(level, cy, cy - (7 - k))
    ident = ((sx % 24) * 53 + (sy % 24) * 97 + level * 31).astype(int) % 997
    return ident, u.astype(np.float32), v.astype(np.float32), level


def a_parquet():
    ident, u, v, level = herring()
    rng = np.random.default_rng(35)
    pal = np.array([C(t) for t in ("8a6540", "9b744a", "7a5735", "a88255")])
    a = pal[rng.integers(0, 4, 997)] * rng.normal(1, 0.10, (997, 1)).clip(0.75, 1.25)
    g = grain(6, 12, 36, 5)
    off = rng.random((997, 2))
    fib = g[((u * 0.33 + off[ident, 0]) % 1.0 * SS).astype(int), ((v * 0.085 + off[ident, 1]) % 1.0 * SS).astype(int)]
    edge = np.minimum(np.minimum(u, 1 - u) * 4, np.minimum(v, 1 - v)) * 0.075
    a = a[ident] * (1 + 0.28 * fib)[..., None] * (0.45 + 0.55 * S(0.0002, 0.0014, edge))[..., None]
    put_albedo("parquet", a * (1 - 0.12 * S(0, 0.7, noise(4, 4, 0.5, 37)))[..., None])


def wood(name, dark, light, seed, knots, rings):
    """Sawn board: year rings drawn out along v, with a pointed arch here and there."""
    slow = grain(2, 2, seed, 3)
    arch = noise(2, 2, 0.5, seed + 1)
    field = X * rings + 0.55 * slow + 0.9 * S(0.1, 0.9, np.abs(arch)) + 0.10 * grain(5, 5, seed + 2, 3)
    k = tile_worley(SS, 5, seed + 5)[0] if knots else None
    if knots:
        field = field + 0.55 * np.exp(-(k / 0.11) ** 2)
    ring = np.abs((field % 1.0) * 2 - 1)
    fine = grain(12, 40, seed + 3, 4)
    pore = S(0.42, 0.85, grain(20, 34, seed + 4, 3))
    t = np.clip(0.42 + 0.34 * ring ** 1.4 + 0.26 * fine, 0, 1)
    a = mix(C(dark), C(light), t) * (1 - 0.20 * pore)[..., None] * (1 + 0.08 * noise(3, 3, 0.5, seed + 6))[..., None]
    if knots:
        a = mix(a, C(dark) * 0.50, S(0.060, 0.02, k) * 0.9)
    put_albedo(name, a)


def a_oak():
    wood("oak", "85603a", "c09a6a", 41, False, 14)


def a_pine():
    wood("pine", "b07d45", "e0b780", 47, True, 11)


def a_check():
    t = 2
    ix, iy = np.floor(X * t).astype(int), np.floor(Y * t).astype(int)
    odd = ((ix + iy) % 2).astype(np.float32)
    f = np.minimum(np.minimum(X * t % 1.0, 1 - X * t % 1.0), np.minimum(Y * t % 1.0, 1 - Y * t % 1.0)) * 0.3
    vein = S(0.035, 0.0, np.abs(noise(5, 5, 0.6, 51))) + 0.6 * S(0.03, 0.0, np.abs(noise(9, 5, 0.6, 52)))
    cloud = 1 + 0.10 * noise(6, 5, 0.6, 53)
    a = abc(None, odd, None, cloud * (0.55 + 0.45 * S(0.0002, 0.0012, f)))
    a = mix(a, np.array([0.45, 0.45, 0.0]) + 0.1, np.clip(vein, 0, 1) * 0.16)
    put_albedo("check", a * (1 - 0.10 * S(0, 0.8, noise(4, 4, 0.5, 54)))[..., None])


def a_vinyl():
    n = 4
    x, y = X * n % 1.0, Y * n % 1.0
    d = np.minimum(np.abs(x) + np.abs(y), np.minimum(np.abs(1 - x) + np.abs(y), np.minimum(np.abs(x) + np.abs(1 - y), np.abs(1 - x) + np.abs(1 - y))))
    dot = S(0.30, 0.285, d)
    line = S(0.045, 0.030, np.abs(d - 0.315)) + S(0.018, 0.010, np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)))
    star = S(0.12, 0.10, np.hypot(x - 0.5, y - 0.5) * (1 + 0.45 * np.cos(4 * np.arctan2(y - 0.5, x - 0.5))))
    put_albedo("vinyl", abc(None, np.clip(line, 0, 1) * 0.8 + star * 0.8, dot, (1 + 0.05 * noise(60, 3, 0.6, 55)) * (1 - 0.10 * S(0, 0.8, noise(4, 4, 0.5, 56)))))


def tiling(n, wobble, seed):
    x = X * n + wobble * noise(8, 3, 0.5, seed)
    y = Y * n + wobble * noise(8, 3, 0.5, seed + 1)
    ix, iy = np.floor(x).astype(int) % n, np.floor(y).astype(int) % n
    fx, fy = x - np.floor(x), y - np.floor(y)
    return ix * n + iy, np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)), fx, fy


def a_quarry():
    rng = np.random.default_rng(57)
    ident, d, fx, fy = tiling(4, 0.012, 57)
    face = S(0.018, 0.034, d)
    tone = rng.normal(1, 0.12, 16).clip(0.72, 1.25)[ident]
    b = (1 - face)
    a = abc(tone * (1 + 0.14 * noise(24, 5, 0.6, 58) - 0.16 * S(0.1, 0.8, noise(5, 4, 0.5, 59))), b, None)
    put_albedo("quarry", a * (1 - 0.25 * b)[..., None])


def a_tiles():
    rng = np.random.default_rng(60)
    ident, d, fx, fy = tiling(4, 0.002, 60)
    face = S(0.012, 0.020, d)
    # Two of sixteen tiles bear a small wreath.
    marked = np.isin(ident, (5, 15))
    r, q = np.hypot(fx - 0.5, fy - 0.5), np.arctan2(fy - 0.5, fx - 0.5)
    wreath = S(0.045, 0.030, np.abs(r - 0.25 - 0.022 * np.sin(8 * q))) + S(0.07, 0.055, r * (1 + 0.35 * np.cos(5 * q)))
    c = np.where(marked, np.clip(wreath, 0, 1) * 0.85, 0.0)
    tone = rng.normal(1, 0.018, 16)[ident]
    put_albedo("tiles", abc(tone * (0.97 + 0.02 * noise(9, 3, 0.5, 61)), 1 - face, c))


# --- Carpets ---------------------------------------------------------------------------------------------------------

def a_pile():
    n = noise(150, 2, 0.7, 62)
    f = S(0.25, 0.7, noise(110, 2, 0.6, 63))
    put_albedo("pile", abc(None, f * 0.55, None, (0.92 + 0.16 * n) * (1 + 0.05 * noise(5, 4, 0.55, 64))))


def tufted(a, seed, m, tuft=0.0045):
    """Any drawing knotted into a carpet: whole tufts of one colour."""
    n = int(m / tuft)
    i = (np.floor(np.arange(SS) / SS * n) + 0.5) / n * SS
    i = i.astype(int) % SS
    a = a[i][:, i]
    x, y = X * n % 1.0 - 0.5, Y * n % 1.0 - 0.5
    return a * (0.80 + 0.26 * S(0.55, 0.15, np.hypot(x, y)))[..., None] * (1 + 0.10 * noise(90, 2, 0.6, seed))[..., None]


def a_axminster():
    rng = np.random.default_rng(65)
    b, bs, c, cs = Ink(), Ink(), Ink(), Ink()
    for cx, cy in ((0.25, 0.25), (0.75, 0.75)):
        q = np.linspace(0, 2 * np.pi, 80)
        b.line(np.column_stack([cx + np.cos(q) * (0.20 + 0.018 * np.cos(8 * q)), cy + np.sin(q) * (0.20 + 0.018 * np.cos(8 * q))]), 0.014)
        bs.line(np.column_stack([cx + np.cos(q) * 0.2, cy + np.sin(q) * 0.2]), 0.06, 0.95)
        flower(c, cs, cx, cy, 0.105, 8, 0.2, rng, 3)
        for i in range(8):
            a = i * np.pi / 4 + 0.39
            spray(b, bs, cx + np.cos(a) * 0.11, cy + np.sin(a) * 0.11, 0.085, a - 0.3, rng, 2, 0.6)
    for cx, cy in ((0.75, 0.25), (0.25, 0.75)):
        flower(c, cs, cx, cy, 0.055, 6, 0.5, rng, 2)
        for i in range(4):
            a = i * np.pi / 2 + np.pi / 4
            spray(b, bs, cx + np.cos(a) * 0.05, cy + np.sin(a) * 0.05, 0.17, a - 0.35, rng, 4, 0.8)
    B, Cc = b.get(), c.get()
    out = abc(None, B, Cc)
    out[..., 1] *= np.where(B > 0.3, 0.35 + 0.65 * bs.get(), 1.0)
    out[..., 2] *= np.where(Cc > 0.3, cs.get(), 1.0)
    put_albedo("axminster", tufted(out, 66, 0.9, 0.0055))


def a_rug():
    """A whole rug, 0..1: borders and a medallion of our own drawing."""
    x, y = np.abs(X - 0.5), np.abs(Y - 0.5)
    edge = np.minimum(0.5 - x, 0.5 - y)
    # Along the border runs a row of small lozenges.
    along = np.where((0.5 - x) < (0.5 - y), Y, X)
    band = lambda a, b: ((edge > a) & (edge < b)).astype(np.float32)
    loz = (np.abs(along * 18 % 1.0 - 0.5) * 2 + np.abs(edge - 0.095) / 0.032 < 1.0).astype(np.float32) * band(0.05, 0.14)
    loz2 = (np.abs(along * 36 % 1.0 - 0.5) * 2 + np.abs(edge - 0.158) / 0.012 < 1.0).astype(np.float32) * band(0.14, 0.176)
    d1 = x * 1.45 + y                                   # nested lozenges
    step = np.floor(d1 * 40) / 40
    med = ((step < 0.27) & (step > 0.235)) | ((step < 0.19) & (step > 0.15)) | (step < 0.05)
    med2 = ((step < 0.235) & (step > 0.19)) | ((step < 0.115) & (step > 0.05))
    corner = (np.abs(x - 0.27) * 1.2 + np.abs(y - 0.27) < 0.06)
    corner2 = (np.abs(x - 0.27) * 1.2 + np.abs(y - 0.27) < 0.030)
    star = (np.abs((X * 11) % 1.0 - 0.5) + np.abs((Y * 11) % 1.0 - 0.5) < 0.17) & (step > 0.31) & (edge > 0.20)
    b = np.maximum.reduce([band(0.05, 0.14), med2.astype(np.float32) * (edge > 0.18), corner.astype(np.float32), band(0.008, 0.016) * 0 + band(0.176, 0.184)])
    c = np.maximum.reduce([loz, loz2, med.astype(np.float32) * (edge > 0.18), corner2.astype(np.float32), star.astype(np.float32), band(0.040, 0.050)])
    out = tufted(abc(None, b, c), 67, 1.6, 0.007)
    # Faded in the middle, where people walk.
    fade = 0.16 * S(0.5, 0.1, np.hypot(x, y)) + 0.10 * noise(5, 4, 0.55, 68)
    fringe = S(0.010, 0.006, np.minimum(Y, 1 - Y)) * (np.sin(X * 2 * np.pi * 90) > -0.2)
    out = out * (1 - 0.35 * S(0.2, 0.9, noise(4, 4, 0.5, 69)))[..., None] * (1 + fade)[..., None]
    out = mix(out, np.array([0.30, 0.0, 0.75]), fringe)
    put_albedo("rug", out)


def a_kilim():
    """A woven rug in bands with stepped triangles."""
    bands = [(0.00, 0), (0.05, 1), (0.09, 2), (0.12, 3), (0.24, 2), (0.27, 1), (0.31, 4), (0.45, 2), (0.48, 0), (0.52, 2), (0.55, 4), (0.69, 1), (0.73, 2), (0.76, 3), (0.88, 2), (0.91, 1), (0.95, 0), (1.01, 0)]
    kind, pos = np.zeros((SS, SS), int), np.zeros((SS, SS), np.float32)
    for (a, k), (b, _) in zip(bands[:-1], bands[1:]):
        m = (Y >= a) & (Y < b)
        kind[m] = k
        pos[m] = ((Y - a) / (b - a))[m]
    sx = np.abs(X * 8 % 1.0 - 0.5) * 2
    tri = np.floor(sx * 6) / 6 < np.floor(pos * 6) / 6
    dia = np.floor(np.abs(X * 6 % 1.0 - 0.5) * 12) / 6 + np.floor(np.abs(pos - 0.5) * 12) / 6
    b = (kind == 1) | ((kind == 3) & tri) | ((kind == 4) & (dia < 0.9) & (dia > 0.45))
    c = (kind == 2) | ((kind == 4) & (dia <= 0.3)) | ((kind == 3) & ~tri & (sx > 0.7) & (pos < 0.3))
    weft = 0.86 + 0.14 * np.sin(Y * 2 * np.pi * 170) + 0.08 * noise(120, 2, 0.6, 70)
    edge = 1 - 0.35 * S(0.2, 0.9, noise(5, 4, 0.5, 71))
    put_albedo("kilim", abc(None, b.astype(np.float32), c.astype(np.float32), weft * edge))


# --- Cloth ---------------------------------------------------------------------------------------------------------------

def a_weave():
    n = 64
    over = ((np.floor(X * n) + np.floor(Y * n)) % 2).astype(np.float32)
    u = np.where(over > 0, Y * n % 1.0, X * n % 1.0)
    slub = 1 + 0.10 * noise(40, 3, 0.6, 72)
    put_albedo("weave", abc(None, over * 0.55, None, (0.78 + 0.22 * np.sin(u * np.pi)) * slub))


def a_chintz():
    rng = np.random.default_rng(73)
    b, bs, c, cs = Ink(), Ink(), Ink(), Ink()
    spots = [(0.22, 0.20, 0.115), (0.70, 0.32, 0.095), (0.42, 0.62, 0.125), (0.90, 0.76, 0.100), (0.10, 0.80, 0.070)]
    for x, y, r in spots:
        for i in range(6):
            a = rng.random() * 0.5 + i * np.pi / 3
            spray(b, bs, x + np.cos(a) * r * 0.7, y + np.sin(a) * r * 0.7, r * 1.25, a, rng, 3, rng.uniform(-0.9, 0.9))
    for x, y, r in spots:
        rose(c, cs, x, y, r, rng.random() * 6, rng)
    for i in range(9):
        flower(c, cs, *rng.random(2), 0.022, 5, rng.random() * 6, rng, 1)
    B, Cc = b.get(), c.get()
    out = abc(None, B * 0.92, Cc)
    out[..., 1] *= np.where(B > 0.3, bs.get(), 1.0)
    out[..., 2] *= np.where(Cc > 0.3, cs.get(), 1.0)
    put_albedo("chintz", out * (0.95 + 0.05 * np.sin(X * 2 * np.pi * 200) * np.sin(Y * 2 * np.pi * 200))[..., None])


def sett(t, lines):
    v = np.zeros((SS,), np.float32)
    for a, b, k in lines:
        v[(t >= a) & (t < b)] = k
    return v


def a_tartan():
    t = np.arange(SS) / SS
    lines_b = [(0.10, 0.38, 1.0), (0.62, 0.90, 1.0)]
    lines_c = [(0.235, 0.255, 1.0), (0.745, 0.765, 1.0), (0.47, 0.49, 0.8), (0.51, 0.53, 0.8)]
    b1, c1 = sett(t, lines_b), sett(t, lines_c)
    twill = ((np.floor(X * 160) + np.floor(Y * 160)) % 4 < 2)
    b = np.where(twill, b1[None, :], b1[:, None])
    c = np.where(twill, c1[None, :], c1[:, None])
    put_albedo("tartan", abc(None, b, c, 0.95 + 0.06 * noise(60, 3, 0.6, 74)))


def a_ticking():
    x = X * 4 % 1.0
    b = S(0.0, 0.01, x - 0.08) * S(0.0, 0.01, 0.34 - x)
    c = S(0.0, 0.01, x - 0.46) * S(0.0, 0.01, 0.50 - x) + S(0.0, 0.01, x - 0.92) * S(0.0, 0.01, 0.96 - x)
    put_albedo("ticking", abc(None, b, c, 0.93 + 0.07 * np.sin((X * 2 + Y) * 2 * np.pi * 110)))


def a_leaves():
    """Large quiet leaves, a print of the late nineties."""
    rng = np.random.default_rng(75)
    b, bs, c, cs = Ink(), Ink(), Ink(), Ink()
    for i in range(16):
        x, y = (i % 4 + 0.5 * (i // 4 % 2)) / 4 + rng.normal(0, 0.02), (i // 4 + 0.5) / 4 + rng.normal(0, 0.02)
        a = rng.random() * 2 * np.pi
        ink, inks = (b, bs) if i % 3 else (c, cs)
        p = outline(x, y, 0.19, 0.075, a, "leaf", curl=0.4)
        ink.poly(p)
        inks.poly(p, rng.uniform(0.75, 1.0))
        for t in np.linspace(0.12, 0.9, 8):
            for sd in (-1, 1):
                q = np.array([x + np.cos(a) * 0.19 * t, y + np.sin(a) * 0.19 * t])
                l = 0.035 * np.sin(np.pi * t)
                inks.line([q, q + l * np.array([np.cos(a + sd * 0.8), np.sin(a + sd * 0.8)])], 0.0018, 0.55)
        inks.line([(x, y), (x + np.cos(a) * 0.18, y + np.sin(a) * 0.18)], 0.003, 0.5)
    B, Cc = b.get(), c.get()
    out = abc(None, B * 0.85, Cc * 0.85)
    out[..., 1] *= np.where(B > 0.3, bs.get(), 1.0)
    out[..., 2] *= np.where(Cc > 0.3, cs.get(), 1.0)
    put_albedo("leaves", out * (0.97 + 0.03 * noise(90, 2, 0.6, 76))[..., None])


def a_patchwork():
    rng = np.random.default_rng(77)
    n = 8
    ix, iy = np.floor(X * n).astype(int) % n, np.floor(Y * n).astype(int) % n
    fx, fy = X * n % 1.0, Y * n % 1.0
    half = fx + fy < 1.0
    deal = rng.integers(0, 6, (n, n, 2))
    k = deal[ix, iy, half.astype(int)]
    tile = np.dstack([k % 3 == 0, k % 3 == 1, k % 3 == 2]).astype(np.float32)
    # Small prints: dots, checks, plain.
    dots = (np.hypot(X * 80 % 1.0 - 0.5, Y * 80 % 1.0 - 0.5) < 0.24)
    chk = ((np.floor(X * 64) + np.floor(Y * 64)) % 2 > 0)
    ink = np.where(k == 1, dots, np.where(k == 4, chk, False))
    tile = np.where(ink[..., None], np.roll(tile, 1, 2) * 0.9, tile)
    seam = np.minimum(np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)), np.abs(fx + fy - 1) * 0.7)
    tile = tile * rng.uniform(0.72, 1.0, (n, n, 2))[ix, iy, half.astype(int)][..., None]
    put_albedo("patchwork", tile * (0.55 + 0.45 * S(0.0, 0.09, seam))[..., None])


def a_knit():
    n = 26
    x, y = X * n % 1.0, (Y * n * 1.25)
    v = np.abs(x - 0.5) * 2
    row = (y + v * 0.5) % 1.0
    stitch = S(0.0, 0.35, row) * S(1.0, 0.65, row) * S(1.0, 0.75, v) * S(0.0, 0.2, v)
    band = (np.floor(Y * 5) % 2 > 0).astype(np.float32)
    put_albedo("knit", abc(None, band, None, 0.55 + 0.45 * stitch))


# --- Things with colours of their own ------------------------------------------------------------------------------------

def muted(c):
    """Old cloth and paper: no strong colours, and dark ones except for cream and grey."""
    h, s, v = colorsys.rgb_to_hsv(*(q / 255 for q in c))
    if v < 0.75 or s > 0.25:
        s, v = min(s, 0.48), min(v, 0.58)
    return tuple(int(q * 255) for q in colorsys.hsv_to_rgb(h, s, v))


def a_books():
    """Four rows of spines, each a quarter of the picture high; one picture is a metre of books."""
    rng = np.random.default_rng(81)
    im = Image.new("RGB", (SS, SS), (30, 24, 20))
    dr = ImageDraw.Draw(im)
    cloth = ["6b2d2a", "2f4a3a", "28374f", "7a5a30", "4b3a52", "8a7c62", "a84a35", "335a66", "c9bfa6", "d8d0bc", "394028", "5b1f2c", "b98a3a", "1f2a30", "7f8f8c", "91563c", "e4dccb", "46607d"]
    for row in range(4):
        x, y0 = 0, row * SS // 4
        while x < SS:
            series = int(rng.integers(1, 6)) if rng.random() < 0.35 else 1
            w = int(rng.uniform(13, 44))
            name = cloth[rng.integers(len(cloth))]
            col = muted(tuple(int(name[i:i + 2], 16) for i in (0, 2, 4)))
            light = sum(col) > 380
            ink = (60, 45, 35) if light else ((214, 180, 104) if rng.random() < 0.6 else (232, 226, 212))
            style = int(rng.integers(5))
            for s in range(series):
                if x >= SS:
                    break
                c = tuple(int(np.clip(v * rng.uniform(0.92, 1.06), 0, 255)) for v in col)
                dr.rectangle([x, y0, x + w - 1, y0 + SS // 4], fill=c)
                # Rounded spine: darker at both edges.
                for e in range(min(5, w // 4)):
                    k = 0.52 + 0.10 * e
                    f = tuple(int(v * k) for v in c)
                    dr.line([(x + e, y0), (x + e, y0 + SS // 4)], fill=f)
                    dr.line([(x + w - 1 - e, y0), (x + w - 1 - e, y0 + SS // 4)], fill=f)
                h = SS // 4
                if style in (0, 1, 3):
                    for yy in (0.09, 0.12, 0.80):
                        dr.rectangle([x + 2, y0 + yy * h, x + w - 3, y0 + yy * h + 2], fill=ink)
                if style == 2:
                    dr.rectangle([x + 1, y0 + 0.16 * h, x + w - 2, y0 + 0.40 * h], fill=tuple(int(v * 0.6) for v in c) if light else (226, 218, 200))
                # Title: a run of short strokes along the spine, unreadable as from across a room.
                yy = y0 + 0.20 * h
                end = y0 + h * rng.uniform(0.5, 0.72)
                wide = max(int(w * 0.28), 3)
                while yy < end:
                    l = rng.uniform(4, 11)
                    if rng.random() < 0.82:
                        dr.rectangle([x + (w - wide) // 2, yy, x + (w + wide) // 2, yy + l], fill=ink)
                    yy += l + rng.uniform(2, 5)
                x += w
    a = srgb_image(im)
    dirt = 1 - 0.18 * S(0.0, 0.8, noise(9, 4, 0.55, 82))
    v = Y * 4 % 1.0
    a = a * dirt[..., None] * (0.72 + 0.28 * S(0.0, 0.06, v) * S(1.0, 0.96, v))[..., None]
    put_albedo("books", a)


def srgb_image(im):
    a = np.asarray(im.convert("RGB"), np.float32) / 255
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4).astype(np.float32)


def canvas(px, seed):
    y, x = np.mgrid[0:px, 0:px].astype(np.float32) / px
    n = lambda cells, octaves=5, s=0: tile_noise(px, cells, octaves, 0.55, seed + s)
    return x, y, n


def scene(kind, px, seed):
    """A small painting of our own: land, water, sky, flowers. Linear colours."""
    x, y, n = canvas(px, seed)
    rng = np.random.default_rng(seed)
    brush = 1 + 0.10 * n(34, 4, 9) + 0.05 * np.sin((x * 0.6 + y) * 260 + 6 * n(8, 3, 8))
    if kind in ("hills", "lake", "sea", "evening", "winter"):
        skies = dict(hills=("8fb0c9", "e6e0cc"), lake=("9fb4c4", "ead9c0"), sea=("7fa3bd", "dfe3da"), evening=("5a5f86", "e8a56a"), winter=("a9b6c2", "e9e6e2"))[kind]
        a = mix(C(skies[0]), C(skies[1]), S(0.0, 0.55, y + 0.05 * n(4, 4)))
        cloud = S(0.05, 0.45, n(3, 5, 1) + 0.35 - np.abs(y - 0.2) * 2.4)
        a = mix(a, C("f4efe6") if kind != "evening" else C("f3c08e"), cloud * 0.7)
        if kind == "evening":
            a = mix(a, C("ffe2a8"), S(0.10, 0.03, np.hypot(x - 0.66, (y - 0.42))))
        tones = dict(hills=("8a9aa0", "7b8f6a", "6b7f45", "56682f"), lake=("8d9aa8", "7c8a86", "5f7448", "4a5a30"), sea=("4e7a8c", "44707f", "3b6471", "c8b48c"), evening=("6a5a78", "554a5a", "4a4038", "33301f"), winter=("aab4bd", "c2c8cc", "dcdfe0", "eef0ef"))[kind]
        for i, t in enumerate(tones):
            top = 0.42 + 0.13 * i + (0.0 if kind == "sea" and i < 3 else 0.07 * n(2 + i, 4, 20 + i)[0:1, :])
            a = mix(a, C(t) * (1 + 0.20 * n(14, 4, 30 + i))[..., None], S(-0.004, 0.004, y - top))
        if kind == "lake":
            m = S(-0.004, 0.004, y - 0.66) * S(0.004, -0.004, y - 0.86 - 0.03 * n(3, 3, 40)[0:1, :])
            glint = 0.5 + 0.5 * np.sin(y * 420 + 5 * n(6, 3, 41))
            a = mix(a, mix(C("6f8c9c"), C("d5dcd8"), glint * 0.4), m)
        if kind == "sea":
            foam = S(0.55, 0.8, np.sin(y * 150 + 7 * n(5, 4, 42)) * 0.5 + 0.5) * S(0.42, 0.75, y) * (y < 0.80)
            a = mix(a, C("e8eeec"), foam * 0.55)
            # A small boat with two sails.
            for pts, col in (([(0.52, 0.52), (0.66, 0.52), (0.63, 0.555), (0.545, 0.555)], "6b3a2a"), ([(0.585, 0.30), (0.585, 0.51), (0.50, 0.51)], "efe6d2"), ([(0.595, 0.33), (0.595, 0.51), (0.655, 0.51)], "d8a07a")):
                a = mix(a, C(col), poly_mask(px, pts))
        if kind in ("hills", "evening", "winter"):
            for i in range(9):
                bx, by, r = rng.uniform(0.05, 0.95), rng.uniform(0.62, 0.86), rng.uniform(0.025, 0.055)
                col = dict(hills="3e5128", evening="1f1c16", winter="5a5550")[kind]
                blob = S(1.15, 0.75, np.hypot((x - bx) / r, (y - by + r) / (r * 1.25)) + 0.35 * n(26, 4, 50 + i))
                trunk = (np.abs(x - bx) < r * 0.10) & (y > by - r) & (y < by + r * 0.7)
                a = mix(a, C("3a2c1e"), trunk.astype(np.float32))
                a = mix(a, C(col) * (1 + 0.4 * n(40, 3, 60))[..., None], blob * (0.35 if kind == "winter" else 1.0))
            if kind == "hills":
                # A white farmhouse far off.
                a = mix(a, C("e8dfcf"), poly_mask(px, [(0.30, 0.585), (0.42, 0.585), (0.42, 0.635), (0.30, 0.635)]))
                a = mix(a, C("8a4a36"), poly_mask(px, [(0.29, 0.588), (0.315, 0.55), (0.405, 0.55), (0.43, 0.588)]))
    elif kind in ("flowers", "sunflowers"):
        a = mix(C("6a5a48"), C("3b3530"), S(0.0, 1.0, y + 0.25 * n(3, 4)))
        a = mix(a, C("8a6a48"), S(-0.004, 0.004, y - 0.80))
        cols = ("c9564a", "e7b9ae", "e9dcc6", "9a4a6a", "d99a4a") if kind == "flowers" else ("d9a02c", "e8bb44", "c98a22")
        for i in range(26):
            a = mix(a, C("4d6135") * rng.uniform(0.6, 1.2), poly_mask(px, outline(0.5, 0.60, rng.uniform(0.2, 0.42), 0.07, rng.uniform(-2.9, -0.2))))
        pot = poly_mask(px, [(0.37, 0.60), (0.63, 0.60), (0.67, 0.74), (0.60, 0.88), (0.40, 0.88), (0.33, 0.74)])
        a = mix(a, C("7f97a3") * (1.15 - 0.9 * np.abs(x - 0.43))[..., None], pot)
        for i in range(17):
            ang, d = rng.uniform(-3.0, -0.14), rng.uniform(0.05, 0.34)
            cx, cy, r = 0.5 + np.cos(ang) * d, 0.50 + np.sin(ang) * d, rng.uniform(0.055, 0.095)
            col = C(cols[i % len(cols)])
            for p in range(11):
                a = mix(a, col * rng.uniform(0.7, 1.12), poly_mask(px, outline(cx, cy, r, r * 0.5, p * 0.571 + i, "petal")))
            a = mix(a, C("5a3a1e" if kind == "sunflowers" else "d8b050"), S(r * 0.34, r * 0.26, np.hypot(x - cx, y - cy)))
    elif kind == "fern":
        a = C("ece4d0") * (1 + 0.04 * n(4, 4))[..., None]
        for i in range(17):
            t = i / 17
            cx, cy = 0.5 + 0.05 * np.sin(t * 3), 0.90 - 0.76 * t
            for sd in (-1, 1):
                a = mix(a, C("6d7440") * rng.uniform(0.75, 1.15), poly_mask(px, outline(cx, cy, 0.30 * (1 - t) ** 0.8 + 0.02, 0.045, -np.pi / 2 + sd * 1.05, curl=0.4 * sd)))
        a = mix(a, C("4f522c"), poly_mask(px, [(0.496, 0.93), (0.504, 0.93), (0.51, 0.14), (0.505, 0.14)]))
        brush = 1.0
    elif kind == "shapes":
        a = C("d9cfba") * np.ones((px, px, 1), np.float32)
        for i, col in enumerate(("35506b", "c0562f", "dba33c", "27251f", "7a8f86", "a83a3a")):
            cx, cy, r = rng.uniform(0.2, 0.8), rng.uniform(0.2, 0.8), rng.uniform(0.10, 0.26)
            if i % 2:
                m = S(r, r - 0.006, np.hypot(x - cx, y - cy))
            else:
                q = rng.random() * 3
                u, v = (x - cx) * np.cos(q) + (y - cy) * np.sin(q), (y - cy) * np.cos(q) - (x - cx) * np.sin(q)
                m = S(r, r - 0.006, np.abs(u)) * S(r * 0.4, r * 0.4 - 0.006, np.abs(v))
            a = mix(a, C(col), m * 0.92)
    elif kind == "bird":
        a = mix(C("cdd3c8"), C("e9e2cf"), y)
        a = mix(a, C("5a4632"), poly_mask(px, [(0.0, 0.74), (0.6, 0.66), (1.0, 0.62), (1.0, 0.655), (0.6, 0.70), (0.0, 0.785)]))
        body = S(1.03, 0.97, np.hypot((x - 0.47) / 0.17, (y - 0.52) / 0.145) + 0.2 * (x - 0.47))
        a = mix(a, C("7a6a55"), body)
        a = mix(a, C("c0643c"), S(1.03, 0.95, np.hypot((x - 0.57) / 0.10, (y - 0.54) / 0.12)))
        a = mix(a, C("7a6a55"), S(1.05, 0.97, np.hypot((x - 0.60) / 0.085, (y - 0.39) / 0.080)))
        a = mix(a, C("4a4034"), poly_mask(px, outline(0.42, 0.50, 0.34, 0.10, 2.75)))
        a = mix(a, C("2c2620"), poly_mask(px, [(0.675, 0.38), (0.735, 0.405), (0.675, 0.42)]) + S(0.014, 0.010, np.hypot(x - 0.625, y - 0.375)))
        for i in range(12):
            a = mix(a, C("5d6b38") * rng.uniform(0.8, 1.2), poly_mask(px, outline(rng.uniform(0.05, 0.95), 0.70 + rng.normal(0, 0.03), 0.12, 0.05, rng.uniform(-3, 0))))
    else:                                                # a map of nowhere
        a = C("e6dcc0") * (1 + 0.05 * n(5, 4))[..., None]
        h = n(3, 5, 2)
        a = mix(a, C("a9c4c9"), S(-0.02, -0.03, h + 0.12))
        a = mix(a, C("8a7a55"), S(0.012, 0.004, np.abs((h * 14) % 1.0 - 0.5) - 0.46 + 0.46) * 0.0 + S(0.05, 0.02, np.abs((h * 11) % 1.0 - 0.5)) * 0.45)
        a = mix(a, C("b0523a"), S(0.007, 0.004, np.abs(n(2, 3, 5) - 0.05)) * 0.8)
        brush = 1.0
    return a * (brush[..., None] if np.ndim(brush) else brush)


def poly_mask(px, pts):
    im = Image.new("L", (px * 2, px * 2), 0)
    ImageDraw.Draw(im).polygon([(p[0] * px * 2, p[1] * px * 2) for p in pts], fill=255)
    return np.asarray(im.resize((px, px), Image.BOX), np.float32) / 255


def a_paintings():
    out = np.zeros((SS, SS, 3), np.float32)
    h = SS // 2
    for i, kind in enumerate(("hills", "sea", "flowers", "lake")):
        out[i // 2 * h:i // 2 * h + h, i % 2 * h:i % 2 * h + h] = scene(kind, h, 90 + i)
    put_albedo("paintings", out)


def a_prints():
    out = np.zeros((SS, SS, 3), np.float32)
    h = SS // 4
    kinds = ("evening", "winter", "sunflowers", "fern", "shapes", "bird", "map", "hills", "sea", "flowers", "lake", "evening", "shapes", "fern", "winter", "bird")
    for i, kind in enumerate(kinds):
        out[i // 4 * h:i // 4 * h + h, i % 4 * h:i % 4 * h + h] = scene(kind, h, 120 + i * 7)
    put_albedo("prints", out)


FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def font(size, bold=True, serif=False):
    from PIL import ImageFont
    name = "DejaVuS%s%s.ttf" % ("erif" if serif else "ans", "-Bold" if bold else "")
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/" + name, size)
    except OSError:
        return ImageFont.load_default(size)


def greeked(dr, x0, y0, x1, y1, rng, size=5, ink=(70, 66, 60), gap=3):
    """Lines that look like small print."""
    y = y0
    while y + size < y1:
        x, end = x0, x1 - (rng.uniform(0, 0.5) * (x1 - x0) if rng.random() < 0.18 else 0)
        while x < end - 3:
            w = rng.uniform(5, 22)
            dr.rectangle([x, y + 1, min(x + w, end), y + size - 1], fill=ink)
            x += w + 4
        y += size + gap


def a_papers():
    """Sixteen flat things made of paper: 256 px each."""
    rng = np.random.default_rng(140)
    im = Image.new("RGB", (SS, SS), (236, 231, 220))
    h = SS // 4

    def cell(i, paper):
        tile = Image.new("RGB", (h, h), paper)
        return tile, ImageDraw.Draw(tile)

    tiles = []
    # 0 newspaper of the valley: a weather story, a week before.
    t, d = cell(0, (222, 216, 200))
    d.text((h / 2, 22), "THE VALE COURIER", font=font(21, True, True), fill=(30, 28, 26), anchor="mm")
    d.line([(8, 38), (h - 8, 38)], fill=(40, 38, 34), width=2)
    d.text((10, 44), "GROUND TREMORS PUZZLE", font=font(17, True, True), fill=(30, 28, 26))
    d.text((10, 64), "COUNTY SURVEYORS", font=font(17, True, True), fill=(30, 28, 26))
    pic = Image.fromarray((to_srgb(np.clip(scene("hills", 112, 5).mean(-1, keepdims=True).repeat(3, 2), 0, 1)) * 230).astype(np.uint8))
    t.paste(pic, (10, 90))
    for c in range(2):
        greeked(d, 132 + c * 60, 90, 184 + c * 60, 246, rng, 4, (96, 92, 84), 3)
    greeked(d, 10, 208, 122, 246, rng, 4, (96, 92, 84), 3)
    tiles.append(t)
    # 1 letter by hand.
    t, d = cell(1, (240, 236, 224))
    for i in range(13):
        y = 40 + i * 15
        x = 24
        while x < 226 - (60 if i in (5, 12) else 0):
            w = rng.uniform(8, 26)
            q = np.linspace(0, w, 8)
            d.line([(x + a, y + 2.6 * np.sin(a * 1.1 + i)) for a in q], fill=(48, 62, 110), width=2)
            x += w + 7
    tiles.append(t)
    # 2 calendar with a picture.
    t, d = cell(2, (246, 244, 238))
    t.paste(Image.fromarray((to_srgb(np.clip(scene("lake", h, 6), 0, 1)) * 255).astype(np.uint8)).crop((0, 40, h, 150)), (0, 0))
    d.text((h / 2, 125), "OCTOBER", font=font(20), fill=(150, 50, 40), anchor="mm")
    for i in range(35):
        x, y = 20 + i % 7 * 34, 146 + i // 7 * 21
        d.text((x, y), str(i + 1) if i < 31 else "", font=font(12), fill=(170, 60, 50) if i % 7 == 6 else (50, 50, 54))
        if i == 18:
            d.ellipse([x - 7, y - 4, x + 22, y + 17], outline=(190, 40, 30), width=3)
    tiles.append(t)
    # 3 envelope.
    t, d = cell(3, (226, 220, 204))
    d.line([(0, 0), (h / 2, h * 0.46), (h, 0)], fill=(176, 168, 150), width=3)
    d.rectangle([206, 14, 240, 54], fill=(150, 80, 70)), d.ellipse([170, 20, 214, 62], outline=(80, 80, 90), width=3)
    greeked(d, 70, 140, 190, 200, rng, 8, (60, 60, 80), 8)
    tiles.append(t)
    # 4..7 covers of magazines: gardening, tractors, knitting, sailing. Words of our own.
    for word, kind, col in (("GARDEN & ALLOTMENT", "flowers", (236, 232, 214)), ("SMALLHOLDER", "hills", (240, 200, 70)), ("HOME & HEARTH", "sunflowers", (246, 240, 230)), ("TIDE TABLES", "sea", (236, 240, 244))):
        t, d = cell(4, (255, 255, 255))
        t.paste(Image.fromarray((to_srgb(np.clip(scene(kind, h, 200 + len(word)), 0, 1)) * 255).astype(np.uint8)), (0, 0))
        f = font(24 if len(word) < 13 else 18)
        d.text((h / 2 + 2, 26), word, font=f, fill=(20, 20, 20), anchor="mm")
        d.text((h / 2, 24), word, font=f, fill=col, anchor="mm")
        for i in range(4):
            d.rectangle([14, 160 + i * 18, 14 + rng.uniform(50, 110), 170 + i * 18], fill=col)
        tiles.append(t)
    # 8 cereal box, 9 tea, 10 flour, 11 washing powder: made-up names.
    for word, sub, bg, ink, spot in (("OAT RINGS", "TOASTED", (214, 148, 46), (255, 250, 236), (150, 60, 30)), ("BRAE TEA", "80 BAGS", (120, 36, 34), (240, 214, 150), (200, 160, 70)), ("MILL FLOUR", "PLAIN 1.5 kg", (238, 232, 216), (50, 70, 120), (180, 150, 90)), ("SNOWDROP", "WASHING POWDER", (40, 96, 160), (255, 255, 255), (240, 210, 60))):
        t, d = cell(8, bg)
        d.ellipse([40, 100, 216, 236], fill=spot)
        for i in range(12):
            a = i * 0.52
            d.ellipse([118 + np.cos(a) * 50, 158 + np.sin(a) * 36, 144 + np.cos(a) * 50, 182 + np.sin(a) * 36], outline=ink, width=6)
        d.text((h / 2, 44), word, font=font(34 if len(word) < 9 else 31), fill=ink, anchor="mm")
        d.text((h / 2, 78), sub, font=font(17), fill=ink, anchor="mm")
        d.rectangle([0, 0, h - 1, h - 1], outline=tuple(int(v * 0.8) for v in bg), width=5)
        tiles.append(t)
    # 12 labels of tins and jars side by side.
    t, d = cell(12, (200, 60, 50))
    for i, (bg, w) in enumerate((((196, 58, 44), "TOMATO"), ((58, 110, 62), "PEAS"), ((222, 196, 120), "PEARS"), ((120, 70, 40), "BEANS"))):
        d.rectangle([i * 64, 0, i * 64 + 63, h], fill=bg)
        d.rectangle([i * 64, 0, i * 64 + 63, 18], fill=(190, 190, 192)), d.rectangle([i * 64, h - 18, i * 64 + 63, h], fill=(190, 190, 192))
        d.ellipse([i * 64 + 10, 96, i * 64 + 54, 176], fill=(244, 238, 220))
        d.text((i * 64 + 32, 62), w, font=font(13), fill=(250, 246, 232), anchor="mm")
    tiles.append(t)
    # 13 notes and a shopping list on a pinboard.
    t, d = cell(13, (176, 138, 92))
    for i in range(700):
        x, y = rng.uniform(0, h, 2)
        d.rectangle([x, y, x + 3, y + 2], fill=(150 + int(rng.integers(40)), 112 + int(rng.integers(30)), 70))
    for x, y, w, hh, col in ((14, 18, 90, 110, (250, 244, 190)), (120, 10, 120, 80, (240, 238, 232)), (132, 104, 96, 130, (222, 236, 244)), (20, 146, 96, 92, (246, 214, 206))):
        d.rectangle([x + 3, y + 3, x + w + 3, y + hh + 3], fill=(110, 84, 54)), d.rectangle([x, y, x + w, y + hh], fill=col)
        greeked(d, x + 10, y + 18, x + w - 10, y + hh - 8, rng, 5, (70, 74, 100), 7)
        d.ellipse([x + w / 2 - 5, y + 2, x + w / 2 + 5, y + 12], fill=(200, 40, 36))
    tiles.append(t)
    # 14 sheet of the county map, folded.
    t = Image.fromarray((to_srgb(np.clip(scene("map", h, 33), 0, 1)) * 255).astype(np.uint8))
    d = ImageDraw.Draw(t)
    for i in range(1, 4):
        d.line([(i * 64, 0), (i * 64, h)], fill=(190, 182, 160), width=3)
    d.line([(0, 128), (h, 128)], fill=(190, 182, 160), width=3)
    tiles.append(t)
    # 15 open book.
    t, d = cell(15, (238, 230, 210))
    for c in (0, 1):
        greeked(d, 18 + c * 124, 22, 112 + c * 124, 236, rng, 5, (110, 104, 94), 5)
    d.line([(h / 2, 0), (h / 2, h)], fill=(150, 140, 120), width=8)
    tiles.append(t)
    for i, t in enumerate(tiles):
        im.paste(t, (i % 4 * h, i // 4 * h))
    put_albedo("papers", srgb_image(im) * (1 + 0.03 * noise(60, 3, 0.6, 141))[..., None])


def a_faces():
    """Fronts of appliances and small fittings, 256 px each. No makes, no logos."""
    rng = np.random.default_rng(150)
    im = Image.new("RGB", (SS, SS), (225, 222, 214))
    h = SS // 4
    tiles = []

    def cell(bg):
        t = Image.new("RGB", (h, h), bg)
        return t, ImageDraw.Draw(t)

    def knob(d, x, y, r, col=(60, 60, 62)):
        d.ellipse([x - r, y - r + 2, x + r, y + r + 2], fill=(140, 138, 132))
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)
        d.line([(x, y), (x + r * 0.5, y - r * 0.8)], fill=(236, 234, 228), width=max(r // 5, 2))
        for a in np.linspace(-2.4, 2.4, 9):
            d.line([(x + np.sin(a) * r * 1.22, y - np.cos(a) * r * 1.22), (x + np.sin(a) * r * 1.42, y - np.cos(a) * r * 1.42)], fill=(80, 80, 82), width=2)
    # 0 cooker panel (top half) and oven door glass (bottom half)
    t, d = cell((232, 230, 224))
    for i in range(5):
        knob(d, 30 + i * 49, 62, 15)
    d.rectangle([0, 128, h, h], fill=(26, 25, 26))
    d.polygon([(20, 128), (90, 128), (40, 256), (0, 256), (0, 180)], fill=(38, 38, 42))
    tiles.append(t)
    # 1 kitchen clock
    for style in (0, 1):
        t, d = cell((246, 243, 234) if style == 0 else (238, 228, 200))
        c = h / 2
        d.ellipse([4, 4, h - 4, h - 4], outline=(70, 66, 60), width=3)
        for i in range(60):
            a = i / 60 * 2 * np.pi
            r0 = 112 if i % 5 else 102
            d.line([(c + np.sin(a) * r0, c - np.cos(a) * r0), (c + np.sin(a) * 118, c - np.cos(a) * 118)], fill=(40, 38, 36), width=2 if i % 5 else 5)
        roman = ("XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI")
        for i in range(12):
            a = i / 12 * 2 * np.pi
            d.text((c + np.sin(a) * 82, c - np.cos(a) * 82), (str(i or 12) if style == 0 else roman[i]), font=font(24 if style == 0 else 19, True, style == 1), fill=(34, 32, 30), anchor="mm")
        tiles.append(t)
    # 3 radio front: cloth and dial
    t, d = cell((120, 92, 60))
    for i in range(0, 150, 4):
        d.line([(10 + i, 10), (10 + i, 170)], fill=(96, 72, 46), width=1)
    for i in range(0, 160, 4):
        d.line([(10, 10 + i), (160, 10 + i)], fill=(140, 110, 76), width=1)
    d.rectangle([172, 10, 246, 170], fill=(232, 220, 180))
    for i in range(12):
        d.line([(180, 24 + i * 12), (180 + (34 if i % 3 == 0 else 20), 24 + i * 12)], fill=(60, 50, 40), width=2)
    d.line([(176, 92), (242, 92)], fill=(200, 40, 30), width=3)
    knob(d, 60, 214, 24), knob(d, 196, 214, 24)
    tiles.append(t)
    # 4 video recorder / hi-fi front
    t, d = cell((34, 34, 37))
    d.rectangle([14, 16, 150, 58], fill=(20, 20, 22), outline=(70, 70, 74), width=2)
    d.rectangle([164, 20, 242, 54], fill=(12, 24, 20)), d.text((203, 37), "--:--", font=font(20), fill=(70, 200, 150), anchor="mm")
    for i in range(7):
        d.rectangle([16 + i * 33, 74, 40 + i * 33, 86], fill=(120, 120, 124))
    d.rectangle([0, 128, h, h], fill=(26, 26, 28))
    for i in range(10):
        for j in range(8):
            d.rectangle([20 + i * 22, 140 + j * 13, 34 + i * 22, 148 + j * 13], fill=(58, 58, 62))
    tiles.append(t)
    # 5 washing machine panel
    t, d = cell((238, 237, 233))
    d.rectangle([10, 12, 90, 64], fill=(214, 214, 210), outline=(180, 180, 178), width=2)
    knob(d, 210, 40, 24, (200, 200, 198))
    for i in range(4):
        d.rectangle([106, 14 + i * 14, 160, 20 + i * 14], fill=(90, 110, 140))
    tiles.append(t)
    # 6 microwave panel
    t, d = cell((228, 226, 220))
    d.rectangle([20, 14, 236, 60], fill=(16, 26, 22)), d.text((128, 37), "12:00", font=font(34), fill=(80, 220, 160), anchor="mm")
    for i in range(12):
        d.rounded_rectangle([24 + i % 3 * 74, 76 + i // 3 * 42, 84 + i % 3 * 74, 108 + i // 3 * 42], 6, fill=(204, 202, 196), outline=(150, 148, 142), width=2)
    tiles.append(t)
    # 7 light switch   8 double socket
    t, d = cell((240, 237, 226))
    d.rounded_rectangle([6, 6, 250, 250], 14, outline=(196, 192, 180), width=5)
    d.rectangle([98, 78, 158, 178], fill=(246, 244, 236), outline=(150, 146, 136), width=4), d.rectangle([102, 128, 154, 174], fill=(214, 210, 198))
    for x in (40, 216):
        d.ellipse([x - 8, 120, x + 8, 136], fill=(170, 164, 140)), d.line([(x - 5, 128), (x + 5, 128)], fill=(90, 86, 70), width=2)
    tiles.append(t)
    t, d = cell((240, 237, 226))
    d.rounded_rectangle([4, 60, 252, 196], 10, outline=(196, 192, 180), width=4)
    for x in (70, 186):
        d.rectangle([x - 6, 92, x + 6, 116], fill=(40, 38, 34)), d.rectangle([x - 30, 134, x - 8, 144], fill=(40, 38, 34)), d.rectangle([x + 8, 134, x + 30, 144], fill=(40, 38, 34))
        d.rectangle([x - 12, 160, x + 12, 184], fill=(250, 248, 240), outline=(160, 156, 146), width=2)
    tiles.append(t)
    # 9 telephone keys
    t, d = cell((214, 206, 186))
    for i in range(12):
        x, y = 62 + i % 3 * 66, 40 + i // 3 * 58
        d.rounded_rectangle([x - 26, y - 20, x + 26, y + 20], 8, fill=(240, 236, 222), outline=(150, 142, 122), width=3)
        d.text((x, y), "123456789*0#"[i], font=font(24), fill=(50, 46, 40), anchor="mm")
    tiles.append(t)
    # 10 thermostat   11 boiler panel
    t, d = cell((238, 235, 226))
    d.ellipse([28, 28, 228, 228], fill=(226, 222, 210), outline=(170, 166, 154), width=4), knob(d, 128, 128, 56, (236, 232, 222))
    tiles.append(t)
    t, d = cell((236, 235, 231))
    d.rectangle([20, 90, 236, 170], fill=(60, 64, 70)), knob(d, 70, 128, 20), knob(d, 130, 128, 20), d.ellipse([184, 116, 208, 140], fill=(210, 60, 40))
    tiles.append(t)
    # 12 alarm clock with green figures   13 bathroom scales
    t, d = cell((24, 22, 22))
    d.text((128, 128), "7:42", font=font(84), fill=(90, 230, 120), anchor="mm")
    tiles.append(t)
    t, d = cell((206, 208, 204))
    d.pieslice([60, 20, 196, 156], 200, 340, fill=(250, 248, 240), outline=(90, 90, 90))
    for i in range(24):
        d.line([(12, 20 + i * 10), (h - 12, 20 + i * 10)], fill=(188, 190, 186), width=2)
    d.pieslice([70, 24, 186, 140], 205, 335, fill=(248, 246, 238), outline=(60, 60, 60), width=3), d.line([(128, 82), (144, 34)], fill=(200, 40, 30), width=3)
    tiles.append(t)
    # 14 keyboard of a computer   15 gas and electricity meters
    t, d = cell((208, 202, 186))
    for r in range(5):
        for i in range(14):
            d.rounded_rectangle([8 + i * 17.3, 20 + r * 40, 22 + i * 17.3, 52 + r * 40], 3, fill=(236, 231, 216), outline=(150, 144, 128))
    tiles.append(t)
    t, d = cell((54, 54, 56))
    d.rectangle([30, 40, 226, 110], fill=(236, 232, 220)), d.text((128, 75), "0 4 7 1 8", font=font(32), fill=(20, 20, 20), anchor="mm")
    d.rectangle([60, 140, 196, 160], fill=(200, 200, 196)), d.rectangle([118, 140, 128, 160], fill=(200, 30, 30))
    greeked(d, 60, 180, 196, 236, rng, 7, (170, 170, 170), 6)
    tiles.append(t)
    for i, t in enumerate(tiles):
        im.paste(t, (i % 4 * h, i // 4 * h))
    put_albedo("faces", srgb_image(im))


# --- Stone, brick, the rest ------------------------------------------------------------------------------------------------

def brick_field():
    """Bricks of a fireplace, 13 courses to the metre, laid out for 1 m."""
    rows, per = 14, 9
    r = np.floor(Y * rows).astype(int)
    shift = np.where(r % 2, 0.5, 0.0) / per
    x = (X + shift + 0.0015 * noise(12, 3, 0.5, 160)) % 1.0
    c = np.floor(x * per).astype(int) % per
    fx, fy = x * per % 1.0, Y * rows % 1.0
    d = np.minimum(np.minimum(fx, 1 - fx) / per, np.minimum(fy, 1 - fy) / rows)
    return r * per + c, d


def a_brick():
    rng = np.random.default_rng(161)
    ident, d = brick_field()
    face = S(0.0035, 0.0065, d + 0.0012 * noise(60, 4, 0.6, 162))
    pal = np.array([C(t) for t in ("9a5540", "a8604a", "874737", "b06d54", "7b4234")])
    a = pal[rng.integers(0, 5, 400)] * rng.normal(1, 0.10, (400, 1)).clip(0.7, 1.3)
    a = a[ident] * (1 + 0.20 * noise(50, 5, 0.6, 163))[..., None]
    a = mix(C("b5ab9a") * (1 + 0.15 * noise(120, 3, 0.6, 164))[..., None], a, face)
    put_albedo("brick", a)


def flag_field():
    """Flagstones of three widths in five courses, 2.4 m."""
    rng = np.random.default_rng(170)
    x, y = X + 0.0022 * noise(9, 3, 0.5, 171), Y + 0.0022 * noise(9, 3, 0.5, 172)
    edges = np.array([0.0, 0.19, 0.42, 0.60, 0.83, 1.0])
    r = np.clip(np.searchsorted(edges, y % 1.0, "right") - 1, 0, 4)
    dy = np.minimum(y % 1.0 - edges[r], edges[r + 1] - y % 1.0)
    ident, dx = np.zeros((SS, SS), int), np.zeros((SS, SS), np.float32)
    for i in range(5):
        w = rng.uniform(0.7, 1.5, 4)
        q = (np.concatenate([[0], np.cumsum(w) / w.sum()]))
        off = rng.random()
        xx = (x + off) % 1.0
        j = np.clip(np.searchsorted(q, xx, "right") - 1, 0, 3)
        d = np.minimum(xx - q[j], q[j + 1] - xx)
        m = r == i
        ident[m], dx[m] = (i * 4 + j)[m], d[m]
    return ident, np.minimum(dx, dy)


def a_flags():
    rng = np.random.default_rng(173)
    ident, d = flag_field()
    face = S(0.0022, 0.0045, d + 0.0010 * noise(40, 4, 0.6, 174))
    pal = np.array([C(t) for t in ("9c9484", "8d8779", "a89f8c", "857d6e")])
    a = pal[rng.integers(0, 4, 20)] * rng.normal(1, 0.07, (20, 1))
    a = a[ident] * (1 + 0.16 * noise(18, 6, 0.6, 175) + 0.08 * noise(120, 3, 0.6, 176))[..., None]
    a = a * (1 - 0.22 * S(0.0, 0.8, noise(4, 4, 0.55, 177)))[..., None]
    put_albedo("flags", mix(C("6b6355") * (1 + 0.2 * noise(120, 3, 0.6, 178))[..., None], a, face))


def a_wicker():
    n = 10
    x, y = X * n, Y * n * 2
    over = (np.floor(x) + np.floor(y)) % 2
    u = np.where(over > 0, x % 1.0, y % 1.0)
    a = mix(C("8a6236"), C("c69a5e"), np.sin(u * np.pi) ** 0.7) * (1 + 0.15 * noise(60, 3, 0.6, 165))[..., None]
    put_albedo("wicker", a * (0.55 + 0.45 * np.sin((y % 1.0) * np.pi) ** 0.5)[..., None])


def a_leather():
    w = tile_worley(SS, 70, 166)
    crease = S(0.05, 0.0, np.abs(noise(6, 5, 0.6, 167)))
    put_albedo("leather", abc(None, None, None, (0.90 + 0.10 * S(0.0, 0.5, w[0])) * (1 - 0.22 * crease) * (1 + 0.12 * noise(4, 4, 0.55, 168))))


def a_speckle():
    w = tile_worley(SS, 60, 170)
    k = (np.abs(w[2].astype(np.float64)) * 0.6180339 % 1.0).astype(np.float32)
    chip = S(0.42, 0.30, w[0])
    put_albedo("speckle", abc(None, chip * (k < 0.34), chip * (k > 0.72), 0.95 + 0.06 * noise(90, 3, 0.6, 171)))


def a_bark():
    ridge = np.abs(grain(9, 3, 172, 5))
    a = mix(C("3b2d20"), C("8a7258"), S(0.02, 0.30, ridge)) * (1 + 0.25 * noise(60, 4, 0.6, 173))[..., None]
    put_albedo("bark", mix(a, C("8a8f6a"), S(0.35, 0.6, noise(9, 4, 0.6, 174)) * 0.4))


def a_leaf():
    """One leaf: v runs along it, u across."""
    u = np.abs(X - 0.5) * 2
    vein = S(0.05, 0.0, np.abs((Y * 9 - u * 2.2) % 1.0 - 0.5) * 0.5) * (1 - u) + S(0.045, 0.01, u)
    put_albedo("leaf", abc(1 + 0.12 * noise(12, 4, 0.55, 175), np.clip(vein, 0, 1) * 0.65, S(0.75, 1.0, u + 0.2 * noise(9, 3, 0.5, 176)) * 0.5))


def beam_field():
    """Old oak: long drying cracks, adze marks."""
    fibre, fine = grain(4, 10, 180, 5), grain(14, 30, 181, 4)
    crack = S(0.045, 0.0, np.abs(grain(2, 7, 182, 4))) * S(0.0, 0.35, noise(3, 3, 0.5, 183))
    adze = noise(9, 2, 0.5, 184)
    return fibre, fine, crack, adze


def a_beam():
    fibre, fine, crack, adze = beam_field()
    a = mix(C("6a5238"), C("a08862"), np.clip(0.45 + 0.5 * fibre + 0.25 * fine, 0, 1)) * (1 + 0.10 * adze)[..., None]
    put_albedo("beam", a * (1 - 0.72 * crack)[..., None])


def a_coal():
    w = tile_worley(SS, 13, 177)
    k = (np.abs(w[2].astype(np.float64)) * 0.6180339 % 1.0).astype(np.float32)
    a = (0.05 + 0.10 * k)[..., None] * np.array([1.0, 0.98, 1.05]) * (1 + 0.5 * noise(50, 4, 0.6, 178))[..., None]
    put_albedo("coal", a * S(0.62, 0.35, w[0])[..., None])


# --- Relief ----------------------------------------------------------------------------------------------------------------------

def n_smooth():
    put_relief("smooth", 0.00016 * noise(80, 3, 0.6, 201) + 0.0004 * noise(9, 4, 0.5, 202), 0.45 + 0.05 * noise(20, 4, 0.6, 203))


def n_paper():
    put_relief("paper", 0.00006 * noise(150, 3, 0.7, 204) + 0.0003 * noise(5, 4, 0.5, 205), 0.86 + 0.04 * noise(60, 3, 0.6, 206))


def n_chip():
    w = tile_worley(SS, 44, 207)
    k = (np.abs(w[2].astype(np.float64)) * 0.6180339 % 1.0).astype(np.float32)
    put_relief("chip", 0.0011 * S(0.40, 0.18, w[0]) * (0.3 + 0.7 * k) + 0.0002 * noise(120, 3, 0.6, 208), 0.80, 1.0, 0.004, 0.7)


def n_boards():
    a, face, fibre, fine, ident, rng = planks(12, 2, 31, ("9a7a55",))
    put_relief("boards", face * 0.004 + 0.0005 * fibre + rng.normal(0, 0.0004, 24)[ident], 0.52 + 0.12 * fibre + 0.2 * (1 - face), 1.0, 0.006)


def n_parquet():
    ident, u, v, level = herring()
    rng = np.random.default_rng(210)
    edge = np.minimum(np.minimum(u, 1 - u) * 4, np.minimum(v, 1 - v)) * 0.075
    put_relief("parquet", S(0.0, 0.0012, edge) * 0.0012 + rng.normal(0, 0.00025, 997)[ident], 0.40 + 0.08 * noise(12, 4, 0.6, 211), 1.0, 0.005)


def n_grain():
    f = grain(24, 24, 212, 4)
    put_relief("grain", 0.00012 * f + 0.0003 * noise(4, 3, 0.5, 213), 0.42 + 0.10 * f, 1.0, 0.004, 0.6)


def n_tiles():
    ident, d, fx, fy = tiling(4, 0.002, 60)
    rng = np.random.default_rng(214)
    face = S(0.010, 0.030, d)
    a, b = rng.normal(0, 0.0007, 16)[ident], rng.normal(0, 0.0007, 16)[ident]
    put_relief("tiles", face * 0.0022 + a * (fx - 0.5) + b * (fy - 0.5) + 0.00012 * noise(14, 4, 0.5, 215), 0.14 + 0.66 * (1 - face), 1.0, 0.006)


def n_lino():
    put_relief("lino", 0.00045 * noise(6, 4, 0.5, 216) + 0.00004 * noise(90, 3, 0.6, 217), 0.36 + 0.12 * S(-0.2, 0.7, noise(5, 5, 0.6, 218)))


def n_pile():
    n = noise(150, 2, 0.7, 62)
    put_relief("pile", 0.0016 * n + 0.0014 * noise(20, 4, 0.5, 219), 0.97, 0.8, 0.004, 0.9)


def n_weave():
    n = 64
    over = ((np.floor(X * n) + np.floor(Y * n)) % 2)
    a, b = np.sin((X * n % 1.0) * np.pi), np.sin((Y * n % 1.0) * np.pi)
    put_relief("weave", 0.0007 * np.where(over > 0, a * (0.5 + 0.5 * b), b * (0.5 + 0.5 * a)) + 0.0002 * noise(60, 3, 0.6, 220), 0.94, 0.8, 0.003, 0.8)


def n_cord():
    put_relief("cord", 0.0011 * np.sin((X * 28 % 1.0) * np.pi) ** 0.6 + 0.0002 * noise(90, 3, 0.6, 221), 0.92, 0.9, 0.004, 0.8)


def n_knit():
    n = 26
    x, y = X * n % 1.0, (Y * n * 1.25)
    v = np.abs(x - 0.5) * 2
    row = (y + v * 0.5) % 1.0
    put_relief("knit", 0.0022 * np.sin(row * np.pi) ** 0.6 * np.sin(np.clip(1 - np.abs(v - 0.5) * 2, 0, 1) * np.pi / 2), 0.96, 0.8, 0.006, 0.9)


def n_wrinkle():
    a = np.abs(noise(4, 5, 0.52, 222) + 0.25 * noise(9, 3, 0.5, 223))
    b = np.abs(bend(noise(5, 4, 0.5, 224), 0.06 * noise(3, 3, 0.5, 225), 0.0))
    put_relief("wrinkle", wrap_blur(0.010 * np.sqrt(a + 0.01) + 0.006 * np.sqrt(b + 0.02), 3.0) + 0.00004 * noise(200, 2, 0.6, 226), 0.90, 0.8, 0.03, 0.6)


def n_brick():
    ident, d = brick_field()
    rng = np.random.default_rng(227)
    face = S(0.0025, 0.0075, d + 0.0012 * noise(60, 4, 0.6, 162))
    put_relief("brick", face * (0.006 + rng.normal(0, 0.0008, 400)[ident]) + 0.0008 * noise(70, 4, 0.6, 228), 0.90, 1.0, 0.012)


def n_flags():
    ident, d = flag_field()
    rng = np.random.default_rng(179)
    face = S(0.0, 0.0075, d + 0.0010 * noise(40, 4, 0.6, 174))
    put_relief("flags", face * (0.007 + rng.normal(0, 0.0012, 20)[ident]) + 0.0011 * noise(18, 6, 0.6, 175), 0.72 + 0.15 * (1 - face), 1.0, 0.02)


def n_beam():
    fibre, fine, crack, adze = beam_field()
    put_relief("beam", 0.0012 * fibre + 0.0004 * fine + 0.0035 * adze - 0.006 * crack, 0.82 + 0.08 * fine, 0.9, 0.012)


def n_wicker():
    n = 10
    x, y = X * n, Y * n * 2
    over = (np.floor(x) + np.floor(y)) % 2
    put_relief("wicker", 0.0040 * np.sin((y % 1.0) * np.pi) ** 0.6 * np.where(over > 0, np.sin((x % 1.0) * np.pi) ** 0.5, 0.45), 0.72, 0.8, 0.01)


def n_leather():
    w = tile_worley(SS, 70, 166)
    crease = S(0.05, 0.0, np.abs(noise(6, 5, 0.6, 167)))
    put_relief("leather", 0.00035 * S(0.0, 0.5, w[0]) - 0.0010 * crease + 0.0015 * noise(4, 3, 0.5, 229), 0.46 + 0.10 * crease, 1.0, 0.008, 0.7)


def n_artex():
    """Stippled ceiling paint with half turns of a brush."""
    h = np.zeros((SS, SS), np.float32)
    rng = np.random.default_rng(230)
    for j in range(5):
        for i in range(5):
            cx, cy = (i + 0.5 * (j % 2)) / 5 + rng.normal(0, 0.01), (j + 0.5) / 5 + rng.normal(0, 0.01)
            dx, dy = (X - cx + 0.5) % 1.0 - 0.5, (Y - cy + 0.5) % 1.0 - 0.5
            r = np.hypot(dx, dy)
            m = S(0.155, 0.13, r)
            h = h * (1 - m) + m * (0.0016 * np.abs(np.sin(r * 2 * np.pi * 42 + rng.random() * 6)) + 0.0004 * np.cos(np.arctan2(dy, dx) * 1.0 + rng.random() * 6))
    put_relief("artex", h + 0.0003 * noise(120, 3, 0.6, 231), 0.88, 0.9, 0.006, 0.6)


def n_books():
    a = np.asarray(Image.open(os.path.join(OUT, "books_a.png")).convert("L").resize((SS, SS), Image.LANCZOS), np.float32) / 255
    gap = np.minimum(np.roll(a, 1, 1), np.roll(a, -1, 1)) < 0.12
    put_relief("books", 0.002 * wrap_blur(1.0 - gap.astype(np.float32), 2.0), 0.62, 0.7, 0.004, 0.8)


# --- Sheets ----------------------------------------------------------------------------------------------------------------------

def sheet(names, ext, cols):
    rows = -(-len(names) // cols)
    mode = "RGB" if ext == "a" else "RGBA"
    out = Image.new(mode, (cols * PX, rows * PX))
    for i, n in enumerate(names):
        out.paste(Image.open(os.path.join(OUT, f"{n}_{ext}.png")).convert(mode), (i % cols * PX, i // cols * PX))
    return out, rows


def squeeze(path):
    """Colours go into the game as Basis Universal: unpacked to the same 4x4 blocks when a house comes near (36 dB and
    better), but half as large on the disk. The three masks of a picture do not survive coarser blocks."""
    s = open(path).read()
    s = s.replace("compress/mode=2\n", "compress/mode=4\n").replace("compress/lossy_quality=0.7\n", "compress/lossy_quality=0.7\ncompress/uastc_level=1\ncompress/rdo_quality_loss=1.0\n")
    open(path, "w").write(s)


def pack(sizes=(False, True)):
    sys.path.insert(0, os.path.join(ROOT, "tools", "world"))
    import imports
    folder = os.path.join(ROOT, "textures", "interiors")
    os.makedirs(folder, exist_ok=True)
    for file, names, ext, extra in (("interior_albedo", ALBEDO, "a", imports.FINE), ("interior_relief", RELIEF, "n", imports.FINE)):
        im, rows = sheet([n for n, _ in names], ext, 4)
        for half in sizes if ext == "a" else (True,):         # relief needs less than colour
            path = "textures/interiors/%s%s.webp" % (file, "_half" if half else "")
            q = im.resize((im.width // 2, im.height // 2), Image.BOX) if half else im
            # Never lossy: colour would creep over the borders of the tiles and show as thin lines in every room.
            q.save(os.path.join(ROOT, path), lossless=True, quality=80, method=4)
            imports.write(path, (imports.ARRAY, dict(h=4, v=rows, **extra)), force=True)
            if ext == "a":
                squeeze(os.path.join(ROOT, path + ".import"))
            print(path, q.size, "%.2f MB" % (os.path.getsize(os.path.join(ROOT, path)) / 1e6))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if "--pack" in sys.argv:
        pack((True,) if "--half" in sys.argv else (False, True))
    elif "--sheet" in sys.argv:
        for ext, names in (("a", ALBEDO), ("n", RELIEF)):
            im, rows = sheet([n for n, _ in names], ext, 8)
            q = im.convert("RGB").resize((8 * 200, rows * 200), Image.LANCZOS)
            q.save(os.path.join(args[0], "sheet_%s.jpg" % ext), quality=88)
    else:
        jobs = [("a_" + n) for n, _ in ALBEDO] + [("n_" + n) for n, _ in RELIEF]
        for j in jobs:
            if args and j not in args and j[2:] not in args:
                continue
            globals()[j]()
            print(j, flush=True)
