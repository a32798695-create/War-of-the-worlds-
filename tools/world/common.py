"""Shared helpers for the world build scripts: grid, noise, splines, rasters.

Grid convention (matches the game exactly): sample [row, col] lies at world
x = -HALF + col * CELL, z = -HALF + row * CELL. +x is east, +z is south.
"""
from __future__ import annotations

import json
import os
import sys
import time

import numpy as np
from numba import njit, prange

N = 4096
CELL = 2.0
HALF = 4096.0
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CACHE = os.path.join(ROOT, "tools", "world", "_cache")
OUT = os.path.join(ROOT, "resources", "world")
os.makedirs(CACHE, exist_ok=True)
os.makedirs(OUT, exist_ok=True)

# Stages 3 and 4 run twice. The run called "plan" draws the roads as they were first designed, and
# stage 5 chooses all places on that land. The second run corrects roads, pools and banks; in this
# way a better bend in the mountains does not move houses at the other end of the valley.
PLAN = "plan" in sys.argv[1:]

_t0 = time.time()


def log(*args):
    print(f"[{time.time() - _t0:7.1f}s]", *args, flush=True)


def cache_path(name: str, plan: bool | None = None) -> str:
    if (PLAN if plan is None else plan) and name[:3] in ("s3_", "s4_"):
        name = "plan_" + name
    return os.path.join(CACHE, name)


def save(name: str, array: np.ndarray):
    np.save(cache_path(name + ".npy"), array)


def load(name: str, plan: bool | None = None) -> np.ndarray:
    return np.load(cache_path(name + ".npy", plan))


# --- Noise ------------------------------------------------------------------

@njit(cache=True, inline="always")
def _hash(ix, iz, seed):
    h = (ix * 374761393 + iz * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = (h ^ (h >> 16)) & 0xFFFFFFFF
    h = (h * 2246822519) & 0xFFFFFFFF
    return (h ^ (h >> 13)) & 0xFFFFFFFF


@njit(cache=True, inline="always")
def _grad(ix, iz, seed, fx, fz):
    a = _hash(ix, iz, seed) * (6.283185307179586 / 4294967296.0)
    return np.cos(a) * fx + np.sin(a) * fz


@njit(cache=True)
def gnoise(x, z, seed):
    """Gradient noise, about -1..1."""
    ix = int(np.floor(x))
    iz = int(np.floor(z))
    fx = x - ix
    fz = z - iz
    u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    v = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    a = _grad(ix, iz, seed, fx, fz)
    b = _grad(ix + 1, iz, seed, fx - 1, fz)
    c = _grad(ix, iz + 1, seed, fx, fz - 1)
    d = _grad(ix + 1, iz + 1, seed, fx - 1, fz - 1)
    return 1.5 * ((a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v)


@njit(cache=True)
def fbm_at(x, z, octaves, gain, lac, seed):
    s = 0.0
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        s += amp * gnoise(x, z, seed + o * 17)
        norm += amp
        amp *= gain
        x = x * lac + 19.19
        z = z * lac - 7.73
    return s / norm


@njit(cache=True)
def ridged_at(x, z, octaves, gain, lac, seed):
    """Ridged multifractal, 0..1 with sharp crests."""
    s = 0.0
    amp = 1.0
    norm = 0.0
    w = 1.0
    for o in range(octaves):
        n = 1.0 - abs(gnoise(x, z, seed + o * 31))
        n = n * n * w
        w = min(1.0, max(0.0, n * 1.8))
        s += amp * n
        norm += amp
        amp *= gain
        x = x * lac + 5.3
        z = z * lac + 11.1
    return s / norm


@njit(cache=True, parallel=True)
def fbm(X0, Z0, step, rows, cols, freq, octaves, gain, lac, seed, warp_freq, warp_amp):
    out = np.empty((rows, cols), np.float32)
    for r in prange(rows):
        z = Z0 + r * step
        for c in range(cols):
            x = X0 + c * step
            wx = x
            wz = z
            if warp_amp > 0:
                wx = x + warp_amp * fbm_at(x * warp_freq, z * warp_freq, 3, 0.5, 2.0, seed + 501)
                wz = z + warp_amp * fbm_at(x * warp_freq + 37.7, z * warp_freq - 91.3, 3, 0.5, 2.0, seed + 777)
            out[r, c] = fbm_at(wx * freq, wz * freq, octaves, gain, lac, seed)
    return out


@njit(cache=True, parallel=True)
def ridged(X0, Z0, step, rows, cols, freq, octaves, gain, lac, seed, warp_freq, warp_amp):
    out = np.empty((rows, cols), np.float32)
    for r in prange(rows):
        z = Z0 + r * step
        for c in range(cols):
            x = X0 + c * step
            wx = x + warp_amp * fbm_at(x * warp_freq, z * warp_freq, 3, 0.5, 2.0, seed + 501)
            wz = z + warp_amp * fbm_at(x * warp_freq + 37.7, z * warp_freq - 91.3, 3, 0.5, 2.0, seed + 777)
            out[r, c] = ridged_at(wx * freq, wz * freq, octaves, gain, lac, seed)
    return out


def grid_noise(freq, octaves=4, gain=0.5, lac=2.0, seed=0, warp_freq=0.0, warp_amp=0.0, cell=CELL, kind="fbm"):
    n = int(round(2 * HALF / cell))
    f = fbm if kind == "fbm" else ridged
    return f(-HALF, -HALF, cell, n, n, freq, octaves, gain, lac, seed, warp_freq, warp_amp)


# --- Scalars ------------------------------------------------------------------

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smin(a, b, k):
    """Polynomial smooth minimum."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def lerp(a, b, t):
    return a + (b - a) * t


# --- Splines -----------------------------------------------------------------------

def catmull(points, spacing=2.0, closed=False):
    """Centripetal Catmull-Rom through points (n x d), resampled evenly by the
    first two coordinates. Extra columns are interpolated along."""
    p = np.asarray(points, dtype=np.float64)
    if closed:
        p = np.vstack([p[-1], p, p[0], p[1]])
    else:
        p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        d = lambda a, b: max(np.linalg.norm(a[:2] - b[:2]) ** 0.5, 1e-6)
        t0, t1 = 0.0, d(p0, p1)
        t2 = t1 + d(p1, p2)
        t3 = t2 + d(p2, p3)
        n = max(8, int(np.linalg.norm(p2[:2] - p1[:2]) / 1.0))
        t = np.linspace(t1, t2, n, endpoint=False)[:, None]
        a1 = (t1 - t) / (t1 - t0) * p0 + (t - t0) / (t1 - t0) * p1
        a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
        a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
        b1 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
        b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
        out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    out.append(p[-2][None, :])
    return resample(np.vstack(out), spacing)


def arclength(p):
    return np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1))])


def resample(p, spacing):
    """Evenly spaced points along a polyline; keeps both ends."""
    p = np.asarray(p, dtype=np.float64)
    s = arclength(p)
    keep = np.concatenate([[True], np.diff(s) > 1e-9])
    p, s = p[keep], s[keep]
    n = max(2, int(round(s[-1] / spacing)) + 1)
    t = np.linspace(0, s[-1], n)
    return np.column_stack([np.interp(t, s, p[:, k]) for k in range(p.shape[1])])


# --- Rasters --------------------------------------------------------------------------

@njit(cache=True)
def _stamp_polyline(px, pz, x0, z0, cell, rows, cols, radius, dist, idx, side, along, sarr, tag, tags, bias):
    for i in range(len(px) - 1):
        ax, az, bx, bz = px[i], pz[i], px[i + 1], pz[i + 1]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        if l2 < 1e-12:
            continue
        c0 = max(0, int(np.floor((min(ax, bx) - radius - x0) / cell)))
        c1 = min(cols - 1, int(np.ceil((max(ax, bx) + radius - x0) / cell)))
        r0 = max(0, int(np.floor((min(az, bz) - radius - z0) / cell)))
        r1 = min(rows - 1, int(np.ceil((max(az, bz) + radius - z0) / cell)))
        for r in range(r0, r1 + 1):
            z = z0 + r * cell
            for c in range(c0, c1 + 1):
                x = x0 + c * cell
                t = ((x - ax) * dx + (z - az) * dz) / l2
                t = 0.0 if t < 0 else (1.0 if t > 1 else t)
                ex, ez = x - (ax + dx * t), z - (az + dz * t)
                d = np.sqrt(ex * ex + ez * ez) - bias
                if d < dist[r, c]:
                    dist[r, c] = d
                    idx[r, c] = i + t
                    side[r, c] = 1 if dx * ez - dz * ex > 0 else -1
                    along[r, c] = sarr[i] + (sarr[i + 1] - sarr[i]) * t
                    tags[r, c] = tag


class PolylineField:
    """Distance to the nearest of several polylines over a grid window."""

    def __init__(self, radius, x0=-HALF, z0=-HALF, cell=CELL, rows=None, cols=None):
        self.radius, self.x0, self.z0, self.cell = radius, x0, z0, cell
        self.rows = rows or int(round(2 * HALF / cell))
        self.cols = cols or int(round(2 * HALF / cell))
        shape = (self.rows, self.cols)
        self.dist = np.full(shape, radius, np.float32)
        self.idx = np.zeros(shape, np.float32)
        self.side = np.zeros(shape, np.int8)
        self.along = np.zeros(shape, np.float32)
        self.tag = np.full(shape, -1, np.int32)

    def add(self, p, tag=0, bias=0.0):
        """Stamp a polyline. `bias` is subtracted from the distance, so a road of
        half width `bias` yields the distance to its edge."""
        p = np.asarray(p, np.float64)
        _stamp_polyline(p[:, 0], p[:, 1], self.x0, self.z0, self.cell, self.rows, self.cols,
                        self.radius + bias, self.dist, self.idx, self.side, self.along, arclength(p), tag, self.tag, bias)


@njit(cache=True, parallel=True)
def bilinear(a, x, z, x0, z0, cell):
    out = np.empty(len(x), np.float64)
    rows, cols = a.shape
    for i in prange(len(x)):
        fx = min(max((x[i] - x0) / cell, 0.0), cols - 1.001)
        fz = min(max((z[i] - z0) / cell, 0.0), rows - 1.001)
        c, r = int(fx), int(fz)
        u, v = fx - c, fz - r
        out[i] = (a[r, c] * (1 - u) + a[r, c + 1] * u) * (1 - v) + (a[r + 1, c] * (1 - u) + a[r + 1, c + 1] * u) * v
    return out


def sample(a, x, z, cell=CELL):
    return bilinear(a, np.atleast_1d(np.asarray(x, np.float64)), np.atleast_1d(np.asarray(z, np.float64)), -HALF, -HALF, cell)


@njit(cache=True, parallel=True)
def polygon_mask(px, pz, x0, z0, cell, rows, cols):
    """Even-odd fill of a polygon."""
    out = np.zeros((rows, cols), np.bool_)
    n = len(px)
    for r in prange(rows):
        z = z0 + r * cell
        for i in range(n):
            j = (i + 1) % n
            z1, z2 = pz[i], pz[j]
            if (z1 > z) != (z2 > z):
                x = px[i] + (z - z1) / (z2 - z1) * (px[j] - px[i])
                c = int(np.ceil((x - x0) / cell))
                for k in range(max(c, 0), cols):
                    out[r, k] = not out[r, k]
    return out


def poly_mask(points, cell=CELL):
    p = np.asarray(points, np.float64)
    n = int(round(2 * HALF / cell))
    return polygon_mask(p[:, 0], p[:, 1], -HALF, -HALF, cell, n, n)


def signed_distance(mask, cell=CELL):
    """Negative inside the mask."""
    from scipy.ndimage import distance_transform_edt as edt
    return ((edt(~mask) - edt(mask)) * cell).astype(np.float32)


# --- Images ------------------------------------------------------------------------------

def hillshade(h, cell, az=315.0, alt=40.0, ve=1.0):
    gz, gx = np.gradient(h.astype(np.float32) * ve, cell)
    a, e = np.radians(az), np.radians(alt)
    lx, ly, lz = np.sin(a) * np.cos(e), np.sin(e), -np.cos(a) * np.cos(e)
    n = np.sqrt(gx * gx + gz * gz + 1)
    return np.clip((-gx * lx + ly - gz * lz) / n, 0, 1)


def save_png(path, array):
    from PIL import Image
    a = array
    if a.dtype != np.uint8:
        a = np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(a).save(path)


# --- Packed array container ----------------------------------------------------------------

def write_pack(path, arrays: dict, meta: dict | None = None, level=19):
    """One zstd-compressed file of named arrays with a JSON header.

    Layout: b'HGWP', u32 header length, header JSON, u32 compressed blocks...
    Each array is its own zstd frame so the game can load them one by one."""
    import zstandard as zstd
    header = {"meta": meta or {}, "arrays": {}}
    blobs = []
    offset = 0
    for name, a in arrays.items():
        a = np.ascontiguousarray(a)
        raw = a.tobytes()
        c = zstd.ZstdCompressor(level=level, threads=-1).compress(raw) if raw else b""
        header["arrays"][name] = {"dtype": str(a.dtype), "shape": list(a.shape), "offset": offset,
                                  "size": len(c), "raw": len(raw)}
        blobs.append(c)
        offset += len(c)
    text = json.dumps(header, separators=(",", ":")).encode()
    text += b" " * ((-len(text)) % 4)
    with open(path, "wb") as f:
        f.write(b"HGWP")
        f.write(np.uint32(len(text)).tobytes())
        f.write(text)
        for b in blobs:
            f.write(b)
    log(f"wrote {os.path.relpath(path, ROOT)}  {os.path.getsize(path) / 1e6:.2f} MB")
