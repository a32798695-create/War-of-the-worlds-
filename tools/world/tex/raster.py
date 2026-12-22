"""Orthographic software rasteriser and scatter primitives for making textures
from modelled geometry. Looks straight down: x right, y down in the image, z up.

The tile is [0, size_m) in both axes and wraps, so everything scattered on it
tiles seamlessly. The result is a G-buffer (height, normal, uv, instance id)
that the material scripts shade with plain array code."""
import numpy as np
from numba import njit, prange


class GBuffer:
    def __init__(self, px, size_m, wrap=True):
        self.px, self.size, self.wrap = px, float(size_m), wrap
        self.z = np.full((px, px), -1e9, np.float32)
        self.id = np.full((px, px), -1, np.int32)
        self.u = np.zeros((px, px), np.float32)
        self.v = np.zeros((px, px), np.float32)
        self.n = np.zeros((px, px, 3), np.float32)
        self.n[..., 2] = 1.0

    def base(self, height):
        """Start from a height field (instance id stays -1)."""
        self.z[:] = height
        k = self.size / self.px
        gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * k)
        gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * k)
        l = np.sqrt(gx * gx + gy * gy + 1)
        self.n[..., 0], self.n[..., 1], self.n[..., 2] = -gx / l, -gy / l, 1 / l

    def draw(self, mesh):
        P, N, UV, T, I = mesh
        _raster(P.astype(np.float32), N.astype(np.float32), UV.astype(np.float32), T.astype(np.int64), I.astype(np.int32),
                self.px / self.size, self.z, self.id, self.u, self.v, self.n, self.wrap)
        return self


@njit(cache=True)
def _raster(P, N, UV, T, I, scale, Z, ID, U, V, NN, wrap):
    px = Z.shape[0]
    for t in range(T.shape[0]):
        a, b, c = T[t, 0], T[t, 1], T[t, 2]
        ax, ay = P[a, 0] * scale, P[a, 1] * scale
        bx, by = P[b, 0] * scale, P[b, 1] * scale
        cx, cy = P[c, 0] * scale, P[c, 1] * scale
        den = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(den) < 1e-9:
            continue
        x0 = int(np.floor(min(ax, bx, cx) - 0.5))
        x1 = int(np.ceil(max(ax, bx, cx) + 0.5))
        y0 = int(np.floor(min(ay, by, cy) - 0.5))
        y1 = int(np.ceil(max(ay, by, cy) + 0.5))
        inv = 1.0 / den
        for y in range(y0, y1 + 1):
            fy = y + 0.5
            for x in range(x0, x1 + 1):
                fx = x + 0.5
                w1 = ((fx - ax) * (cy - ay) - (fy - ay) * (cx - ax)) * inv
                w2 = ((bx - ax) * (fy - ay) - (by - ay) * (fx - ax)) * inv
                w0 = 1.0 - w1 - w2
                if w0 < -1e-5 or w1 < -1e-5 or w2 < -1e-5:
                    continue
                z = w0 * P[a, 2] + w1 * P[b, 2] + w2 * P[c, 2]
                if wrap:
                    xx, yy = x % px, y % px
                else:
                    if x < 0 or y < 0 or x >= px or y >= px:
                        continue
                    xx, yy = x, y
                if z <= Z[yy, xx]:
                    continue
                Z[yy, xx] = z
                ID[yy, xx] = I[t]
                U[yy, xx] = w0 * UV[a, 0] + w1 * UV[b, 0] + w2 * UV[c, 0]
                V[yy, xx] = w0 * UV[a, 1] + w1 * UV[b, 1] + w2 * UV[c, 1]
                nx = w0 * N[a, 0] + w1 * N[b, 0] + w2 * N[c, 0]
                ny = w0 * N[a, 1] + w1 * N[b, 1] + w2 * N[c, 1]
                nz = w0 * N[a, 2] + w1 * N[b, 2] + w2 * N[c, 2]
                if nz < 0:
                    nx, ny, nz = -nx, -ny, -nz
                l = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-9
                NN[yy, xx, 0] = nx / l
                NN[yy, xx, 1] = ny / l
                NN[yy, xx, 2] = nz / l


def merge(meshes):
    P, N, UV, T, I = [], [], [], [], []
    o = 0
    for m in meshes:
        P.append(m[0]); N.append(m[1]); UV.append(m[2]); T.append(m[3] + o); I.append(m[4])
        o += len(m[0])
    return tuple(np.concatenate(k) for k in (P, N, UV, T, I))


# --- Primitives. Each takes per-instance arrays and returns (P, N, UV, T, I) ------------

def blades(base, z0, phi, length, width, lift, segs=4, first_id=0, droop=0.6, curl=None, width_pow=0.7):
    """Curved tapered ribbons: grass, straw, needles, sprouts.
    lift: 0 lies flat, 1 stands nearly upright."""
    n = len(base)
    t = np.linspace(0, 1, segs + 1)[None, :]
    curl = np.zeros(n) if curl is None else curl
    a = phi[:, None] + curl[:, None] * t
    run = length[:, None] * (1 - 0.72 * lift[:, None])
    dx = np.cumsum(np.concatenate([np.zeros((n, 1)), np.cos(a[:, 1:]) * run / segs], 1), 1)
    dy = np.cumsum(np.concatenate([np.zeros((n, 1)), np.sin(a[:, 1:]) * run / segs], 1), 1)
    hh = length[:, None] * lift[:, None]
    z = z0[:, None] + hh * (np.sin(t * np.pi * 0.5) - droop * t * t * 0.55) + 0.0006
    w = width[:, None] * 0.5 * (1 - t ** 2.2) ** width_pow
    w[:, 0] *= 0.7
    cx, cy = base[:, 0:1] + dx, base[:, 1:2] + dy
    px, py = -np.sin(a), np.cos(a)
    P = np.empty((n, segs + 1, 2, 3))
    fold = 0.25 * w
    P[:, :, 0] = np.stack([cx - px * w, cy - py * w, z + fold], -1)
    P[:, :, 1] = np.stack([cx + px * w, cy + py * w, z + fold], -1)
    dz = np.gradient(z, axis=1)
    dr = run / segs
    N = np.empty_like(P)
    l = np.sqrt(dz * dz + dr * dr) + 1e-9
    nx, ny, nz = -np.cos(a) * dz / l, -np.sin(a) * dz / l, dr / l
    N[:, :, 0] = np.stack([nx + px * 0.55, ny + py * 0.55, nz], -1)
    N[:, :, 1] = np.stack([nx - px * 0.55, ny - py * 0.55, nz], -1)
    UV = np.empty((n, segs + 1, 2, 2))
    UV[:, :, 0] = np.stack([np.broadcast_to(t, z.shape), np.zeros_like(z)], -1)
    UV[:, :, 1] = np.stack([np.broadcast_to(t, z.shape), np.ones_like(z)], -1)
    k = np.arange(segs)[None, :] * 2 + (np.arange(n) * (segs + 1) * 2)[:, None]
    T = np.stack([np.stack([k, k + 1, k + 2], -1), np.stack([k + 1, k + 3, k + 2], -1)], 2).reshape(-1, 3)
    I = np.repeat(np.arange(n) + first_id, segs * 2)
    return P.reshape(-1, 3), N.reshape(-1, 3), UV.reshape(-1, 2), T, I


def leaf_outline(kind, count=40):
    """Outline radius over angle; 0 points to the tip."""
    a = np.linspace(-np.pi, np.pi, count, endpoint=False)
    if kind == "beech":
        r = 0.5 * (1 + 0.0 * a) / np.sqrt((np.cos(a)) ** 2 + (np.sin(a) / 0.62) ** 2)
        r *= 1 + 0.035 * np.cos(18 * a)
    elif kind == "birch":
        r = 0.5 / np.sqrt(np.cos(a) ** 2 + (np.sin(a) / 0.72) ** 2)
        r *= 1 + 0.10 * np.cos(a) + 0.05 * np.cos(16 * a)
    elif kind == "oak":
        r = 0.5 / np.sqrt(np.cos(a) ** 2 + (np.sin(a) / 0.60) ** 2)
        r *= 1 + 0.17 * np.cos(9 * a) * (0.4 + 0.6 * np.abs(np.sin(a)))
    elif kind == "maple":
        # Five broad pointed lobes with toothed edges.
        r = np.full(count, 0.23)
        for at, reach, width in ((0.0, 0.52, 0.62), (0.98, 0.48, 0.58), (-0.98, 0.48, 0.58), (1.98, 0.36, 0.55), (-1.98, 0.36, 0.55)):
            q = np.abs(np.angle(np.exp(1j * (a - at)))) / width
            r = np.maximum(r, 0.23 + (reach - 0.23) * np.clip(1 - q, 0, 1) ** 0.75)
        r = r * (1 + 0.06 * np.cos(17 * a))
    elif kind == "ivy":
        r = np.full(count, 0.26)
        for at, reach, width in ((0.0, 0.52, 0.80), (1.15, 0.42, 0.62), (-1.15, 0.42, 0.62), (2.3, 0.33, 0.6), (-2.3, 0.33, 0.6)):
            q = np.abs(np.angle(np.exp(1j * (a - at)))) / width
            r = np.maximum(r, 0.24 + (reach - 0.24) * np.clip(1 - q, 0, 1) ** 0.9)
    elif kind == "clover":
        r = 0.5 * (0.35 + 0.65 * np.abs(np.cos(1.5 * a)) ** 0.5)
    else:
        r = np.full(count, 0.5)
    return a, r


def leaves(kind, base, z, phi, size, tilt_x, tilt_y, curl, first_id=0, count=36):
    """Flat fans with a raised rim: fallen leaves seen from above."""
    a, r = leaf_outline(kind, count)
    n = len(base)
    ring = np.stack([np.cos(a) * r, np.sin(a) * r], -1)
    pts = np.concatenate([[[0.0, 0.0]], ring * 0.55, ring])           # 1 + 2 * count
    m = len(pts)
    u, v = pts[:, 0][None], pts[:, 1][None]
    s = size[:, None]
    zz = curl[:, None] * (0.9 * v * v * 4 + 0.35 * u * u * 4) * s * 0.5 - 0.10 * s * np.exp(-(v / 0.05) ** 2) * 0.3
    zz = zz + (u * tilt_x[:, None] + v * tilt_y[:, None]) * s
    c, sn = np.cos(phi)[:, None], np.sin(phi)[:, None]
    P = np.stack([base[:, 0:1] + (u * c - v * sn) * s, base[:, 1:2] + (u * sn + v * c) * s, z[:, None] + zz], -1)
    du = curl[:, None] * 1.4 * u + tilt_x[:, None]
    dv = curl[:, None] * 3.6 * v + tilt_y[:, None]
    N = np.stack([-(du * c - dv * sn), -(du * sn + dv * c), np.ones_like(du)], -1)
    UV = np.broadcast_to(pts[None], (n, m, 2))
    i = np.arange(count)
    j = (i + 1) % count
    tri = np.concatenate([np.stack([np.zeros_like(i), 1 + i, 1 + j], -1), np.stack([1 + i, 1 + count + i, 1 + j], -1),
                          np.stack([1 + j, 1 + count + i, 1 + count + j], -1)])
    T = (tri[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 3)
    I = np.repeat(np.arange(n) + first_id, len(tri))
    return P.reshape(-1, 3), N.reshape(-1, 3), UV.reshape(-1, 2).copy(), T, I


_ico = {}


def icosphere(level):
    if level not in _ico:
        import trimesh
        m = trimesh.creation.icosphere(subdivisions=level, radius=1.0)
        _ico[level] = (np.array(m.vertices), np.array(m.faces))
    return _ico[level]


def stones(base, z, radius, flat, rng, level=2, rough=0.35, first_id=0, angular=0.5, sink=0.35, stretch=None, turn=np.pi, cuts=7):
    """Lumpy stones and clods. `angular` pushes them towards broken facets."""
    V, F = icosphere(level)
    n, m = len(base), len(V)
    P = np.empty((n, m, 3))
    N = np.empty((n, m, 3))
    for i in range(n):
        r = np.ones(m)
        # Chop with random planes, then add bumps.
        for _ in range(cuts):
            d = rng.normal(size=3)
            d /= np.linalg.norm(d)
            k = V @ d
            cut = rng.uniform(0.55, 0.95)
            r = np.where(k * r > cut, r + (cut / np.maximum(k, 1e-3) - r) * angular, r)
        q = rng.normal(size=(4, 3)) * 2.2
        for w in q:
            r = r + rough * 0.12 * np.sin(V @ w + rng.uniform(0, 6))
        sc = np.array([rng.uniform(0.75, 1.25), rng.uniform(0.75, 1.25), flat[i]])
        if stretch is not None:
            sc[:2] *= stretch
        a = rng.uniform(-turn, turn)
        R = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
        v = (V * r[:, None] * sc) @ R.T
        fn = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]])
        vn = np.zeros((m, 3))
        for k in range(3):
            np.add.at(vn, F[:, k], fn)
        vn /= np.linalg.norm(vn, axis=1, keepdims=True) + 1e-9
        P[i] = v * radius[i] + [base[i, 0], base[i, 1], z[i] + radius[i] * flat[i] * (1 - 2 * sink)]
        N[i] = vn
    T = (F[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 3)
    I = np.repeat(np.arange(n) + first_id, len(F))
    UV = np.broadcast_to(V[None, :, :2], (n, m, 2)).reshape(-1, 2).copy()
    return P.reshape(-1, 3), N.reshape(-1, 3), UV, T, I


def twigs(base, z, phi, length, radius, rng, first_id=0, segs=7, sides=6, wobble=0.25):
    """Bent tubes."""
    n = len(base)
    t = np.linspace(0, 1, segs + 1)
    Ps, Ns, UVs, Ts, Is = [], [], [], [], []
    k = np.arange(sides + 1) / sides * 2 * np.pi
    for i in range(n):
        a = phi[i] + np.cumsum(rng.normal(0, wobble, segs + 1))
        c = np.column_stack([np.cumsum(np.cos(a)), np.cumsum(np.sin(a))]) * length[i] / segs
        c = c - c.mean(0) + base[i]
        r = radius[i] * (1 - 0.55 * t)
        side = np.column_stack([-np.sin(a), np.cos(a)])
        P = np.zeros((segs + 1, sides + 1, 3))
        P[..., 0] = c[:, 0:1] + side[:, 0:1] * np.cos(k)[None] * r[:, None]
        P[..., 1] = c[:, 1:2] + side[:, 1:2] * np.cos(k)[None] * r[:, None]
        P[..., 2] = z[i] + r[:, None] * (1 + np.sin(k)[None])
        N = np.zeros_like(P)
        N[..., 0] = side[:, 0:1] * np.cos(k)[None]
        N[..., 1] = side[:, 1:2] * np.cos(k)[None]
        N[..., 2] = np.sin(k)[None]
        uv = np.stack(np.broadcast_arrays(t[:, None], (k / 6.2832)[None]), -1)
        g = np.arange((segs + 1) * (sides + 1)).reshape(segs + 1, sides + 1)
        q = np.stack([g[:-1, :-1], g[1:, :-1], g[:-1, 1:], g[1:, 1:]], -1).reshape(-1, 4)
        T = np.concatenate([q[:, [0, 1, 2]], q[:, [2, 1, 3]]])
        Ps.append(P.reshape(-1, 3)); Ns.append(N.reshape(-1, 3)); UVs.append(uv.reshape(-1, 2)); Ts.append(T); Is.append(np.full(len(T), first_id + i))
    return merge(list(zip(Ps, Ns, UVs, Ts, Is))) if n else None


# --- Periodic noise ---------------------------------------------------------------------------

@njit(cache=True, parallel=True)
def tile_noise(px, cells, octaves, gain, seed):
    """Tileable gradient fbm with `cells` cells across the tile, about -1..1."""
    out = np.empty((px, px), np.float32)
    for r in prange(px):
        for c in range(px):
            s = 0.0
            amp = 1.0
            norm = 0.0
            k = cells
            for o in range(octaves):
                x = c / px * k
                y = r / px * k
                ix, iy = int(np.floor(x)), int(np.floor(y))
                fx, fy = x - ix, y - iy
                u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
                v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
                g = 0.0
                for i in range(2):
                    for j in range(2):
                        h = ((ix + i) % k) * 374761393 + ((iy + j) % k) * 668265263 + (seed + o * 101) * 1274126177
                        h = h & 0xFFFFFFFF
                        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
                        h = ((h ^ (h >> 15)) * 2246822519) & 0xFFFFFFFF
                        h = ((h ^ (h >> 13)) * 3266489917) & 0xFFFFFFFF
                        h = (h ^ (h >> 16)) & 0xFFFFFFFF
                        a = h * (6.283185307179586 / 4294967296.0)
                        w = (u if i else 1 - u) * (v if j else 1 - v)
                        g += w * (np.cos(a) * (fx - i) + np.sin(a) * (fy - j))
                s += amp * g * 1.5
                norm += amp
                amp *= gain
                k *= 2
            out[r, c] = s / norm
    return out


@njit(cache=True, parallel=True)
def tile_worley(px, cells, seed, jitter=0.9):
    """Tileable cellular noise: distance to nearest, second nearest, cell id."""
    f1 = np.empty((px, px), np.float32)
    f2 = np.empty((px, px), np.float32)
    ids = np.empty((px, px), np.int32)
    for r in prange(px):
        for c in range(px):
            x, y = c / px * cells, r / px * cells
            ix, iy = int(x), int(y)
            a = b = 1e9
            who = 0
            for i in range(-1, 2):
                for j in range(-1, 2):
                    cx, cy = (ix + i) % cells, (iy + j) % cells
                    h = (cx * 374761393 + cy * 668265263 + seed * 1274126177) & 0xFFFFFFFF
                    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
                    h = (h ^ (h >> 16)) & 0xFFFFFFFF
                    h2 = (cx * 1103515245 + cy * 2654435761 + (seed + 911) * 3266489917) & 0xFFFFFFFF
                    h2 = ((h2 ^ (h2 >> 15)) * 2246822519) & 0xFFFFFFFF
                    h2 = ((h2 ^ (h2 >> 13)) * 3266489917) & 0xFFFFFFFF
                    h2 = (h2 ^ (h2 >> 16)) & 0xFFFFFFFF
                    px_ = ix + i + 0.5 + jitter * (h / 4294967296.0 - 0.5)
                    py_ = iy + j + 0.5 + jitter * (h2 / 4294967296.0 - 0.5)
                    d = (px_ - x) ** 2 + (py_ - y) ** 2
                    if d < a:
                        b = a
                        a = d
                        who = cy * cells + cx
                    elif d < b:
                        b = d
            f1[r, c] = np.sqrt(a)
            f2[r, c] = np.sqrt(b)
            ids[r, c] = who
    return f1, f2, ids


# --- Occlusion ------------------------------------------------------------------------------------

@njit(cache=True, parallel=True)
def height_ao(H, px_per_m, radius_m, dirs, steps):
    """Sky visibility of a wrapping height field, 0..1."""
    n = H.shape[0]
    out = np.empty((n, n), np.float32)
    rad = radius_m * px_per_m
    for r in prange(n):
        for c in range(n):
            s = 0.0
            z = H[r, c]
            for d in range(dirs):
                a = (d + 0.37 * ((r * 7 + c * 13) % 4) / 4.0) * 6.283185307179586 / dirs
                dx, dy = np.cos(a), np.sin(a)
                best = 0.0
                for k in range(1, steps + 1):
                    l = rad * (k / steps) ** 1.6 + 0.7
                    x = int(np.floor(c + dx * l + 0.5)) % n
                    y = int(np.floor(r + dy * l + 0.5)) % n
                    t = (H[y, x] - z) * px_per_m / l
                    if t > best:
                        best = t
                s += 1.0 - best / np.sqrt(1.0 + best * best)
            out[r, c] = s / dirs
    return out


def down(a, k=2):
    n = a.shape[0] // k
    return a.reshape(n, k, n, k, *a.shape[2:]).mean((1, 3))


def srgb(c):
    """sRGB hex string or 0-255 tuple to linear."""
    if isinstance(c, str):
        c = [int(c[i:i + 2], 16) for i in (0, 2, 4)]
    c = np.asarray(c, np.float32) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)
