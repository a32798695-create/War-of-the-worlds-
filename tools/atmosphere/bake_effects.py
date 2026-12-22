"""Bake sprites for rain, dust and leaves.

Writes to textures/effects/
  dust.png     1024^2, 2 x 2 puffs: rgb height shading, a density
  leaves.png   1024 x 512, 4 x 2 autumn leaves with veins, a cut-out
  splash.png   512 x 128, 4 frames of a drop landing
  streaks.png  512 x 1024 tileable rain: r near, g middle, b far
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, zoom

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
OUT = os.path.join(ROOT, "textures/effects")
rng = np.random.default_rng(404)


def fbm(n, base, octaves, seed, gain=0.55):
    g = np.random.default_rng(seed)
    total, amp, norm = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        cells = base * 2 ** o
        grid = g.random((cells, cells))
        grid = np.pad(grid, 3, mode="wrap")
        layer = zoom(grid, n / cells, order=3)
        cut = int(round(3 * n / cells))
        layer = layer[cut:cut + n, cut:cut + n]
        total += amp * layer
        norm += amp
        amp *= gain
    return total / norm


def dust():
    size = 512
    sheet = np.zeros((1024, 1024, 4))
    yy, xx = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    for i in range(4):
        warp = (fbm(size, 3, 4, 10 + i) - 0.5) * 0.7
        warp2 = (fbm(size, 3, 4, 20 + i) - 0.5) * 0.7
        r = np.sqrt((xx + warp) ** 2 + (yy * 1.12 + warp2) ** 2)
        edge = np.sqrt(xx ** 2 + yy ** 2)
        body = np.clip(1.15 - r * 1.35, 0, 1)
        clumps = fbm(size, 5, 6, 30 + i, 0.6)
        density = np.clip(body * 1.25 - (1 - clumps) * 0.85 + 0.12, 0, 1) ** 1.2
        density *= np.clip((1.0 - edge) / 0.35, 0, 1) ** 1.5
        height = gaussian_filter(density, 6) * 0.7 + clumps * 0.3
        gx, gy = np.gradient(gaussian_filter(height, 2.0))
        y0, x0 = (i // 2) * size, (i % 2) * size
        # rg: slope for lighting, b: thickness
        sheet[y0:y0 + size, x0:x0 + size, 0] = np.clip(0.5 - gy * 16, 0, 1)
        sheet[y0:y0 + size, x0:x0 + size, 1] = np.clip(0.5 - gx * 16, 0, 1)
        sheet[y0:y0 + size, x0:x0 + size, 2] = np.clip(clumps, 0, 1)
        sheet[y0:y0 + size, x0:x0 + size, 3] = np.clip(density * 1.4, 0, 1)
    save("dust.png", sheet)


def leaf_outline(kind, t):
    """Radius of the leaf at angle t (0 at the tip, pi at the stem)."""
    a = np.abs(t)
    oval = 1.0 / np.sqrt((np.cos(a)) ** 2 + (np.sin(a) / 0.55) ** 2)
    if kind == 0:  # beech
        return oval * (1 + 0.025 * np.cos(a * 26))
    if kind == 1:  # birch
        base = 1.0 / np.sqrt(np.cos(a) ** 2 + (np.sin(a) / 0.72) ** 2)
        return base * (0.92 + 0.08 * np.cos(a)) * (1 + 0.05 * np.abs(np.sin(a * 17)))
    if kind == 2:  # field maple, five lobes
        lobes = 0.62 + 0.38 * np.abs(np.cos(a * 2.5 / 1.0)) ** 0.8
        return lobes * (0.95 + 0.05 * np.cos(a * 21)) * (1.0 - 0.25 * (a > 2.6))
    return oval * (0.82 + 0.18 * np.cos(a * 9.0))  # oak


def leaves():
    cell = 256
    ss = 3
    sheet = np.zeros((512, 1024, 4))
    colors = [(0.62, 0.40, 0.12), (0.72, 0.55, 0.16), (0.60, 0.22, 0.09), (0.42, 0.27, 0.12),
              (0.52, 0.46, 0.15), (0.76, 0.48, 0.10), (0.50, 0.16, 0.08), (0.33, 0.24, 0.13)]
    n = cell * ss
    yy, xx = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    for i in range(8):
        kind = i % 4
        bend = 0.16 * (1 if i % 2 else -1)
        x = xx - bend * (yy ** 2)
        angle = np.arctan2(x, -yy)
        radius = np.sqrt(x ** 2 + yy ** 2) / 0.86
        outline = leaf_outline(kind, angle)
        inside = radius < outline
        stem = (np.abs(x) < 0.018) & (yy > 0.3) & (yy < 0.98)
        # Veins run from the midrib towards the edge.
        slant = np.abs(x) * 0.9 + yy
        side = np.exp(-((((slant * 5.5) % 1.0) - 0.5) / 0.09) ** 2) * (np.abs(x) > 0.02)
        rib = np.exp(-(x / 0.022) ** 2)
        blotch = zoom(rng.random((12, 12)), n / 12, order=3)[:n, :n]
        rim = np.clip((outline - radius) / 0.22, 0, 1)
        base = np.array(colors[i])
        shade = (0.66 + 0.40 * rim) * (0.78 + 0.42 * blotch) - 0.10 * side + 0.16 * rib
        color = base[None, None, :] * shade[..., None]
        color += np.array([0.10, 0.02, -0.02]) * (1 - rim)[..., None] * 0.6
        color[stem] = (0.30, 0.20, 0.10)
        alpha = (inside | stem).astype(float)
        rgba = np.dstack([np.clip(color, 0, 1), alpha])
        # Bleed colour outwards so mipmaps get no dark rim.
        weight = gaussian_filter(alpha, 9) + 1e-4
        for c in range(3):
            spread = gaussian_filter(rgba[..., c] * alpha, 9) / weight
            rgba[..., c] = np.where(alpha > 0, rgba[..., c], spread)
        small = rgba.reshape(cell, ss, cell, ss, 4).mean(axis=(1, 3))
        y0, x0 = (i // 4) * cell, (i % 4) * cell
        sheet[y0:y0 + cell, x0:x0 + cell] = small
    save("leaves.png", sheet)


def splash():
    ss = 4
    frame = 128 * ss
    out = Image.new("L", (frame * 4, frame), 0)
    draw = ImageDraw.Draw(out)
    for f in range(4):
        cx, cy = f * frame + frame // 2, int(frame * 0.86)
        t = (f + 0.6) / 4
        w, h = frame * (0.10 + 0.34 * t), frame * (0.03 + 0.07 * t)
        bright = int(255 * (1 - t * 0.75))
        draw.ellipse([cx - w, cy - h, cx + w, cy + h], outline=bright, width=int(ss * (3.2 - 2 * t)))
        for k in range(11):
            a = np.pi * (0.10 + 0.80 * (k + rng.random() * 0.7) / 11)
            reach = frame * (0.18 + 0.52 * t) * rng.uniform(0.55, 1.0)
            px = cx + np.cos(a) * reach * 0.62
            py = cy - np.sin(a) * reach * (1.25 - 0.9 * t * t) + frame * 0.12 * t * t
            size = ss * rng.uniform(0.9, 2.4) * (1.25 - t * 0.6)
            draw.ellipse([px - size, py - size * 1.5, px + size, py + size * 1.5], fill=bright)
            if f < 2:
                draw.line([cx + np.cos(a) * w * 0.7, cy - h * 0.4, px, py], fill=int(bright * 0.45), width=ss)
    out = out.filter(ImageFilter.GaussianBlur(ss * 0.7)).resize((512, 128), Image.LANCZOS)
    a = np.asarray(out) / 255.0
    save("splash.png", np.dstack([np.ones_like(a), np.ones_like(a), np.ones_like(a), a]))


def streaks():
    w, h = 512, 1024
    out = np.zeros((h, w, 3))
    for channel, (count, length, width, strength) in enumerate([(120, 210, 1.1, 0.95), (420, 120, 0.75, 0.7), (1500, 60, 0.55, 0.5)]):
        layer = np.zeros((h * 1, w * 3))
        for _ in range(count):
            x, y = rng.random() * w, rng.random() * h
            size = length * rng.uniform(0.5, 1.2)
            power = strength * rng.uniform(0.35, 1.0)
            ys = np.arange(int(size))
            fade = np.sin(np.pi * (ys + 0.5) / size) ** 0.8 * (0.55 + 0.45 * ys / size)
            for dx in range(-3, 4):
                px = int(x * 3 + dx) % (w * 3)
                layer[(int(y) + ys) % h, px] += power * fade * np.exp(-(dx / 3 / (width * 0.6)) ** 2)
        out[..., channel] = layer.reshape(h, w, 3).mean(axis=2)
    save("streaks.png", np.clip(out, 0, 1))


def save(name, image):
    data = (np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(data).save(os.path.join(OUT, name), optimize=True)


dust()
leaves()
splash()
streaks()


def lamp_beam():
    """What a cheap reflector throws: bright heart, faint rings, a soft edge."""
    n = 512
    yy, xx = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    r = np.hypot(xx, yy)
    a = np.arctan2(yy, xx)
    wobble = 1 + 0.02 * np.sin(a * 3 + 0.4) + 0.012 * np.sin(a * 7)
    q = r * wobble
    beam = 0.95 * np.exp(-(q / 0.24) ** 2) + 0.42 * np.clip(1 - q / 0.86, 0, 1) ** 0.65
    beam *= 1 + 0.07 * np.sin(q * 34) * np.exp(-q * 2.0)
    beam += 0.10 * np.exp(-((q - 0.72) / 0.035) ** 2)
    beam *= 1 / (1 + np.exp((q - 0.90) / 0.02))
    warm = np.dstack([beam, beam * (0.985 - 0.05 * q), beam * (0.97 - 0.16 * q)])
    save("lamp_beam.png", np.dstack([warm, np.ones_like(beam)]))


lamp_beam()
