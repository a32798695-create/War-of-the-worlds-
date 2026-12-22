"""Tileable PBR layers for the Harrow, packed as two texture arrays.

  tools/common/heavy.sh /opt/art/bin/python tools/tripod/make_textures.py [layer ...]

harrow_layers_color.webp   RGB albedo (sRGB), A roughness
harrow_layers_detail.jpg   R,G tangent normal, B height
Layers top to bottom: iron, ceramic, copper, cable, soil, steel. One tile is
2 m square (cable 1 m), 2048 px, so 1024 px per metre at the feet.
"""
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

N = 2048
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "textures", "tripod")
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_cache")
Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N


def rng(s):
    return np.random.default_rng(s)


def spectral(seed, beta, lo=1.0, hi=N / 2, stretch=(1.0, 1.0)):
    """Seamless noise with power 1/f^beta between two cycle counts, 0..1."""
    r = rng(seed)
    f = np.fft.rfft2(r.standard_normal((N, N)).astype(np.float32))
    ky = np.fft.fftfreq(N, 1 / N)[:, None] * stretch[1]
    kx = np.fft.rfftfreq(N, 1 / N)[None] * stretch[0]
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    amp = k ** (-beta / 2) * (1 / (1 + (lo / k) ** 6)) * (1 / (1 + (k / hi) ** 6))
    amp[0, 0] = 0
    a = np.fft.irfft2(f * amp, s=(N, N)).astype(np.float32)
    a = (a - a.mean()) / a.std()
    return np.clip(a / 6 + 0.5, 0, 1)


def cells(seed, count, k=2, warp=0.0, squash=1.0):
    """Seamless Voronoi: distances (in cell sizes) and id of the nearest."""
    r = rng(seed)
    p = r.random((count, 2))
    q = np.stack([X, Y], -1).reshape(-1, 2)
    if warp > 0:
        q = q + warp * np.stack([spectral(seed + 71, 2.5, 3, 60).ravel() - 0.5, spectral(seed + 72, 2.5, 3, 60).ravel() - 0.5], -1)
    d, i = cKDTree(p, boxsize=1.0).query(q % 1.0, k=k, workers=2)
    s = np.sqrt(count)
    return [d[:, j].reshape(N, N).astype(np.float32) * s for j in range(k)], i[:, 0].reshape(N, N)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, s):
    return gaussian_filter(a, s, mode="wrap")


def mix(a, b, t):
    if np.ndim(a) == 1:
        a = np.broadcast_to(np.asarray(a, np.float32), (N, N, 3))
    if np.ndim(b) == 1:
        b = np.asarray(b, np.float32)
    return a + (b - a) * t[..., None]


def scratches(seed, count, length, width, angle=None, spread=0.4):
    """Fine straight scratches, seamless by wrapping."""
    from PIL import ImageDraw
    r = rng(seed)
    im = Image.new("F", (N, N), 0.0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random(2) * N
        a = r.random() * np.pi if angle is None else angle + r.normal() * spread
        l = length * (0.3 + r.random())
        v = float(0.25 + 0.75 * r.random() ** 2)
        dx, dy = np.cos(a) * l, np.sin(a) * l
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line((x + ox, y + oy, x + dx + ox, y + dy + oy), fill=v, width=int(width))
    return blur(np.asarray(im, np.float32), 0.6)


def pack(color, rough, height, depth):
    """depth: metres of relief per unit height over a 2 m tile."""
    h = height * depth * N / 2.0
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    ln = np.sqrt(dx * dx + dy * dy + 1)
    c = np.clip(color, 0, 1)
    srgb = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    a = np.dstack([srgb, np.clip(rough, 0.04, 1)])
    # Image rows run down while V runs down too in Godot: +G points up (OpenGL).
    b = np.dstack([-dx / ln * 0.5 + 0.5, dy / ln * 0.5 + 0.5, np.clip(height, 0, 1)])
    return (a * 255 + 0.5).astype(np.uint8), (b * 255 + 0.5).astype(np.uint8)


def iron():
    """Sand-cast black iron: grain, blow holes, thin bitumen, rust in the pits."""
    grain = spectral(1, 1.0, 60, 700)
    lump = spectral(2, 2.2, 4, 90)
    broad = spectral(3, 2.6, 1, 10)
    (d1, _), _ = cells(4, 2600, warp=0.01)
    pit = 1 - ss(0.05, 0.42, d1 + (spectral(5, 2, 4, 80) - 0.5) * 1.7)
    (d2, _), _ = cells(6, 260, warp=0.03)
    hole = 1 - ss(0.04, 0.2, d2 + (spectral(7, 2, 2, 30) - 0.42) * 1.4)
    flake = ss(0.52, 0.6, spectral(8, 2.4, 6, 300) * 0.75 + broad * 0.25)
    h = 0.55 + (grain - 0.5) * 0.35 + (lump - 0.5) * 0.7 - pit * 0.22 - hole * 0.4 - flake * 0.05
    rust = np.clip(pit * 0.55 + hole * 0.9 + ss(0.6, 0.78, spectral(9, 2.0, 3, 400)) * 0.7, 0, 1) * (0.35 + 0.65 * ss(0.4, 0.65, broad))
    col = mix((0.024, 0.025, 0.028), (0.052, 0.053, 0.058), np.clip(grain * 0.7 + lump * 0.5 - 0.1, 0, 1))
    col = mix(col, np.array((0.085, 0.082, 0.080)), flake * 0.55)
    col = mix(col, np.array((0.078, 0.036, 0.019)), np.clip(rust, 0, 1) * 0.5)
    rough = 0.56 + (grain - 0.5) * 0.35 + rust * 0.28 + flake * 0.1 - (broad - 0.5) * 0.3
    return pack(col, rough, h, 0.010)


def ceramic():
    """Ash-glazed bone ceramic: crackle, iron spots, pooled glaze, pinholes."""
    broad = spectral(21, 2.6, 1, 8)
    cloud = spectral(22, 2.2, 3, 60)
    fine = spectral(23, 1.2, 80, 800)
    (a1, a2), ida = cells(24, 260, warp=0.016)
    (b1, b2), _ = cells(25, 2100, warp=0.007)
    keep = ss(0.40, 0.56, spectral(33, 2.4, 2, 24))
    crack1 = (1 - ss(0.0, 0.020, a2 - a1)) * keep
    crack2 = (1 - ss(0.0, 0.034, b2 - b1)) * ss(0.47, 0.6, spectral(26, 2.5, 2, 12))
    soft1 = (1 - ss(0.0, 0.12, a2 - a1)) * keep
    (s1, _), sid = cells(27, 2100)
    size = rng(28).random(2100)[sid] ** 4
    spots = 1 - ss(0.0, 1.0, s1 / (0.05 + 0.34 * size))
    (p1, _), pid = cells(29, 5200)
    pin = (1 - ss(0.05, 0.16, p1)) * (rng(30).random(5200)[pid] > 0.72)
    runs = ss(0.45, 0.75, spectral(31, 2.0, 3, 200, (1.0, 12.0)))
    tile_tone = rng(32).random(260)[ida]
    col = mix((0.400, 0.352, 0.262), (0.560, 0.508, 0.398), np.clip(cloud * 0.8 + broad * 0.6 - 0.2, 0, 1))
    col = mix(col, np.array((0.42, 0.40, 0.34)), runs * 0.35)
    col = col * (0.93 + 0.12 * tile_tone[..., None])
    col = mix(col, np.array((0.150, 0.085, 0.045)), np.clip(spots, 0, 1) * 0.72)
    col = mix(col, np.array((0.085, 0.066, 0.048)), np.clip(crack1 * 0.95 + crack2 * 0.6, 0, 1))
    col = mix(col, np.array((0.25, 0.20, 0.14)), np.clip(soft1 * 0.28, 0, 1))
    col = mix(col, np.array((0.10, 0.08, 0.06)), pin * 0.8)
    h = 0.62 + (cloud - 0.5) * 0.35 + (fine - 0.5) * 0.06 - crack1 * 0.42 - crack2 * 0.2 - pin * 0.4 + runs * 0.06 - spots * 0.05
    rough = 0.44 + (fine - 0.5) * 0.25 + (cloud - 0.5) * 0.3 + crack1 * 0.35 + crack2 * 0.2 - runs * 0.12 + spots * 0.12
    return pack(col, rough, h, 0.006)


def copper():
    """Copper gone green: dark oxide under crusty verdigris with run-off."""
    broad = spectral(41, 2.6, 1, 8)
    streak = spectral(42, 2.0, 5, 300, (1.0, 13.0))
    crust = spectral(43, 1.9, 6, 500)
    grain = spectral(44, 1.0, 100, 900)
    (d, _), i = cells(45, 5200, warp=0.012)
    speck = (1 - ss(0.1, 0.5, d)) * (rng(46).random(5200)[i] > 0.5)
    patina = ss(0.42, 0.62, broad * 0.35 + streak * 0.35 + crust * 0.35 + speck * 0.09)
    pale = ss(0.55, 0.75, crust * 0.6 + streak * 0.45)
    col = mix((0.105, 0.052, 0.030), (0.215, 0.098, 0.052), np.clip(crust * 1.2 - 0.1, 0, 1))
    green = mix((0.080, 0.190, 0.158), (0.235, 0.400, 0.335), np.clip(pale * 0.8 + (grain - 0.5) * 0.7, 0, 1))
    col = col + (green - col) * patina[..., None]
    h = 0.45 + patina * 0.22 + (crust - 0.5) * 0.5 + (grain - 0.5) * 0.22 * patina
    rough = 0.40 + patina * 0.42 + (grain - 0.5) * 0.25
    return pack(col, rough, h, 0.005)


def cable():
    """Braided sheath over rubber, 1 m tile: 32 x 32 strand crossings."""
    n = 32
    u, v = (X + Y) * n, (X - Y) * n
    a, b = np.abs((u % 1) - 0.5) * 2, np.abs((v % 1) - 0.5) * 2
    over = ((np.floor(u) + np.floor(v)) % 2) == 0
    strand = lambda t: np.sqrt(np.clip(1 - t * t, 0, 1))
    ua, vb = strand(a), strand(b)
    lift_u, lift_v = 0.5 + 0.5 * np.cos((v % 1 - 0.5) * 2 * np.pi * 0.5), 0.5 + 0.5 * np.cos((u % 1 - 0.5) * 2 * np.pi * 0.5)
    h = np.where(over, ua * (0.6 + 0.4 * lift_u), vb * (0.6 + 0.4 * lift_v))
    fib = np.where(over, np.sin(u * 2 * np.pi * 5), np.sin(v * 2 * np.pi * 5)) * 0.5 + 0.5
    worn = ss(0.55, 0.72, spectral(51, 2.2, 3, 200))
    dirt = spectral(52, 2.0, 2, 120)
    col = mix((0.016, 0.016, 0.017), (0.040, 0.038, 0.036), np.clip(h * 0.8 + fib * 0.2, 0, 1))
    col = mix(col, np.array((0.085, 0.070, 0.052)), worn * h * 0.55)
    col = mix(col, np.array((0.060, 0.045, 0.030)), ss(0.5, 0.75, dirt) * (1 - h) * 0.8)
    rough = 0.74 - h * 0.18 + worn * 0.1
    return pack(col, rough, h * 0.85 + fib * 0.1, 0.012)


def soil():
    """Clay crust: clods, embedded stones, root fibres, dried cracks."""
    broad = spectral(61, 2.8, 1, 12)
    clod = spectral(62, 2.1, 5, 260)
    grain = spectral(63, 0.9, 150, 1000)
    (d1, d2), i1 = cells(64, 420, warp=0.05)
    cl = 1 - ss(0.15, 0.85, d1)
    (s1, _), si = cells(65, 900, warp=0.01)
    ssize = 0.10 + 0.42 * rng(66).random(900)[si] ** 3
    stone = 1 - ss(0.6, 1.0, s1 / ssize)
    dome = np.sqrt(np.clip(1 - (s1 / ssize) ** 2, 0, 1))
    crack = 1 - ss(0.0, 0.07, d2 - d1)
    root = scratches(67, 420, 190, 3)
    h = 0.32 + cl * 0.24 + (clod - 0.5) * 0.62 + (grain - 0.5) * 0.16 + stone * dome * 0.26 - crack * 0.16 + root * 0.06
    tone = rng(68).random(900)[si]
    col = mix((0.046, 0.030, 0.018), (0.118, 0.080, 0.048), np.clip(clod * 0.9 + cl * 0.35 + (broad - 0.5) * 0.9 - 0.1, 0, 1))
    stone_col = mix((0.105, 0.098, 0.088), (0.205, 0.190, 0.160), tone)
    col = col + (stone_col - col) * (stone * 0.85)[..., None]
    col = mix(col, np.array((0.170, 0.125, 0.070)), root * 0.6)
    col = col * (0.72 + 0.56 * grain[..., None]) * (1 - crack[..., None] * 0.45)
    rough = 0.93 - stone * 0.14 + (grain - 0.5) * 0.1
    return pack(col, rough, h, 0.045)


def steel():
    """Ground and scored steel with oil film and light bruising."""
    brush = spectral(81, 0.8, 30, 1000, (1.0, 0.03))
    broad = spectral(82, 2.6, 1, 9)
    scr = scratches(83, 900, 420, 1, np.pi / 2, 0.16)
    deep = scratches(84, 60, 640, 3, np.pi / 2, 0.22)
    (d, _), _ = cells(85, 500, warp=0.03)
    ding = 1 - ss(0.02, 0.16, d)
    oil = ss(0.42, 0.85, spectral(86, 2.2, 3, 200, (1.0, 5.0)) * 0.6 + broad * 0.4)
    h = 0.6 + (brush - 0.5) * 0.35 - scr * 0.18 - deep * 0.5 - ding * 0.3
    col = mix((0.270, 0.262, 0.250), (0.430, 0.420, 0.400), np.clip(brush * 0.8 + broad * 0.5 - 0.15, 0, 1))
    col = mix(col, np.array((0.105, 0.078, 0.052)), oil * 0.62)
    col = mix(col, np.array((0.115, 0.060, 0.032)), np.clip(deep * 0.5 + ding * 0.6, 0, 1) * 0.7)
    rough = 0.32 + (brush - 0.5) * 0.3 + scr * 0.16 + deep * 0.2 - oil * 0.06 + (broad - 0.5) * 0.2
    return pack(col, rough, h, 0.0022)


def noise_map():
    """machine_noise.png: R soft fbm, G fine fbm, B cells, A ridges. 512 px."""
    global N, X, Y
    keep = N, X, Y
    N = 512
    Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N
    r = spectral(91, 2.0, 2, 90)
    g = spectral(92, 1.3, 8, 256)
    (d1, _), _ = cells(93, 90, warp=0.06)
    rid = 1 - np.abs(spectral(94, 2.2, 3, 90) - 0.5) * 5
    im = np.dstack([r, g, np.clip(d1 * 0.9, 0, 1), np.clip(rid, 0, 1)])
    Image.fromarray((im * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "machine_noise.png"), optimize=True)
    N, X, Y = keep


LAYERS = [("iron", iron), ("ceramic", ceramic), ("copper", copper), ("cable", cable), ("soil", soil), ("steel", steel)]


def main():
    os.makedirs(CACHE, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    want = [a for a in sys.argv[1:] if not a.startswith("-")]

    def run(item):
        name, fn = item
        f = os.path.join(CACHE, "layer_%s.npz" % name)
        if want and name not in want and os.path.exists(f):
            return
        a, b = fn()
        np.savez(f, a=a, b=b)
        print(name, "albedo %.3f rough %.2f" % (a[..., :3].mean() / 255, a[..., 3].mean() / 255), flush=True)
    with ThreadPoolExecutor(2) as ex:
        list(ex.map(run, LAYERS))
    data = [np.load(os.path.join(CACHE, "layer_%s.npz" % n)) for n, _ in LAYERS]
    Image.fromarray(np.concatenate([d["a"] for d in data]), "RGBA").save(os.path.join(OUT, "harrow_layers_color.webp"), quality=82, alpha_quality=80, method=4)
    Image.fromarray(np.concatenate([d["b"] for d in data])).save(os.path.join(OUT, "harrow_layers_detail.jpg"), quality=86, subsampling=0)
    noise_map()
    # Preview: every layer with simple lighting, for review only.
    tiles = []
    for d in data:
        c, n = d["a"][..., :3] / 255.0, d["b"] / 255.0
        nx, ny = n[..., 0] * 2 - 1, n[..., 1] * 2 - 1
        nz = np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1))
        l = np.clip(nx * -0.55 + ny * 0.5 + nz * 0.67, 0, 1)
        tiles.append(np.clip((c ** 2.2 * (0.25 + 1.7 * l[..., None])) ** (1 / 2.2), 0, 1)[:1024, :1024])
    rows = [np.concatenate(tiles[:3], 1), np.concatenate(tiles[3:], 1)]
    Image.fromarray((np.concatenate(rows) * 255).astype(np.uint8)).resize((1536, 1024), Image.LANCZOS).save(os.path.join(CACHE, "layers_preview.jpg"), quality=88)
    for f in os.listdir(OUT):
        print(f, "%.1f MB" % (os.path.getsize(os.path.join(OUT, f)) / 1e6))


if __name__ == "__main__":
    main()
