"""Smoke and dust sprites for the machine, rendered from real 3D density.

  tools/common/heavy.sh /opt/art/bin/python tools/tripod/make_fx_textures.py

machine_puffs.webp: 2 x 2 different clouds. R lit from the right, G from the
left, B from above, A opacity. machine_smoke.gdshader mixes the three by the
real light direction, so one texture serves smoke, dust and steam at any hour.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "textures", "tripod")
N, D = 512, 176


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def band(rng, lo, hi):
    """Smooth 3D noise with wavelengths from 1/hi to 1/lo of the frame, unit variance."""
    fy, fx, fz = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, np.fft.rfftfreq(D) * D * (N / D), indexing="ij")
    f = np.sqrt(fx * fx + fy * fy + fz * fz)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 0.5) ** -1.5, 0).astype(np.float32)
    del fx, fy, fz, f
    ph = rng.random(amp.shape, np.float32) * 2 * np.pi
    v = np.fft.irfftn(amp * np.exp(1j * ph).astype(np.complex64), s=(N, N, D), axes=(0, 1, 2)).astype(np.float32)
    return v / v.std()


def puff(seed, stretch, dense):
    rng = np.random.default_rng(seed)
    y, x, z = np.meshgrid(np.linspace(1, -1, N, dtype=np.float32), np.linspace(-1, 1, N, dtype=np.float32), np.linspace(-1, 1, D, dtype=np.float32), indexing="ij")
    big = band(rng, 1.2, 3.2)
    r = np.sqrt((x * stretch) ** 2 + (y / stretch * 1.02) ** 2 + z ** 2) * 1.34 + big * 0.085
    # Billows: absolute noise swells between sharp creases, like cauliflower.
    bil = np.abs(band(rng, 2.6, 6.5)) * 0.58
    bil += np.abs(band(rng, 6.5, 17.0)) * 0.27
    bil += np.abs(band(rng, 17.0, 46.0)) * 0.13
    bil += band(rng, 46.0, 120.0) * 0.035
    rho = np.clip((1.0 - r) * 2.3 + (bil - 0.70) * 0.95, 0, None)
    rho = ss(0.0, 0.62, rho) * ss(1.0, 0.82, np.maximum(np.abs(x), np.abs(y)))
    del bil, big, r
    k = dense / N * 2.0
    depth = lambda ax, rev: np.exp(-0.62 * k * (np.flip(np.cumsum(np.flip(rho, ax), ax), ax) if rev else np.cumsum(rho, ax)))
    view = np.exp(-k * (N / D) * np.cumsum(rho, 2))
    w = rho * view
    total = np.maximum(w.sum(2), 1e-5)
    # Multiple scattering: a second, softer transmittance lifts the shadow side.
    lit = lambda t: ((0.78 * t + 0.22 * np.sqrt(np.sqrt(np.clip(t, 0, 1)))) * w).sum(2) / total
    right, left, top = lit(depth(1, True)), lit(depth(1, False)), lit(depth(0, False))
    alpha = 1.0 - view[:, :, -1]
    out = np.dstack([right, left, top, alpha])
    # Bleed colour outwards so mip-mapped edges do not darken.
    from scipy.ndimage import gaussian_filter
    a = alpha[..., None]
    soft = np.dstack([gaussian_filter(out[..., c] * alpha, 9) for c in range(3)]) / np.maximum(gaussian_filter(alpha, 9), 1e-3)[..., None]
    out[..., :3] = out[..., :3] * np.clip(a * 6, 0, 1) + soft * (1 - np.clip(a * 6, 0, 1))
    return out


def main():
    frames = [puff(11, 1.0, 13), puff(23, 0.92, 11), puff(37, 1.1, 12), puff(53, 1.0, 8)]
    im = np.concatenate([np.concatenate(frames[:2], 1), np.concatenate(frames[2:], 1)], 0)
    print("lit mean", im[..., :3][im[..., 3] > 0.5].mean(), "alpha max", im[..., 3].max())
    Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "machine_puffs.webp"), quality=88, alpha_quality=92, method=5)
    if len(sys.argv) > 1:  # preview on grey, lit from the upper right
        c = im[..., 0] * 0.6 + im[..., 2] * 0.5 + 0.06
        a = im[..., 3]
        Image.fromarray((np.clip(c * a + 0.22 * (1 - a), 0, 1) * 255).astype(np.uint8)).save(sys.argv[1])
    print("machine_puffs.webp %.2f MB" % (os.path.getsize(os.path.join(OUT, "machine_puffs.webp")) / 1e6))


if __name__ == "__main__":
    main()
