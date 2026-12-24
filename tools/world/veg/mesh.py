"""Plant meshes: collects wood, leaf cards and herbs in up to four levels of detail, and a
small cut-out rasteriser used for previews and for the far-distance images.

Vertex layout shared by all foliage shaders:
  UV      leaves: place in the atlas. bark: metres around / along the branch
  UV2.x   what it is made of: 0-3 bark layer, 8-31 plain colour (PLAIN), 100 + cell for
          leaves (cells 0-15 single sprays, 16-31 clumps of the same kind); 132 + kind: the
          closed walls of leaves of a hedge
  UV2.y   phase of the branch it hangs on (0..1)
  COLOR   r light reaching it, g random per card, b how freely it swings, a 1 for leaves
"""
import os
import sys

import numpy as np
from numba import njit, prange

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tex"))
from common import cache_path  # noqa: E402
from meshpack import surface  # noqa: E402

CELLS = ["oak", "beech", "maple", "birch", "ash", "lime", "willow", "pine", "spruce", "larch", "hawthorn", "box", "fern", "bramble", "bare", "gorse"]
CLUMP = 16
BARK = {"furrowed": 0, "smooth": 1, "birch": 2, "plated": 3}
# Plain colours, linear. Keep in step with foliage.gdshaderinc.
PLAIN = {"reed": 8, "reed_green": 9, "cattail": 10, "white": 11, "yellow": 12, "violet": 13, "heather": 14, "dock": 15, "maize": 16, "cob": 17, "wood": 18, "rush": 19, "straw": 20, "apple": 21, "red": 22, "shade": 23}
PLAIN_COLOR = {8: (0.36, 0.27, 0.13), 9: (0.16, 0.18, 0.05), 10: (0.10, 0.045, 0.02), 11: (0.62, 0.60, 0.52), 12: (0.62, 0.42, 0.04), 13: (0.26, 0.10, 0.30), 14: (0.15, 0.065, 0.085),
               15: (0.115, 0.045, 0.020), 16: (0.30, 0.235, 0.10), 17: (0.50, 0.33, 0.08), 18: (0.40, 0.29, 0.17), 19: (0.085, 0.115, 0.04), 20: (0.42, 0.32, 0.14), 21: (0.42, 0.06, 0.03), 22: (0.30, 0.02, 0.012), 23: (0.034, 0.044, 0.018)}


def unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


class Plant:
    def __init__(self, levels=4):
        self.parts = [[] for _ in range(levels)]
        self.center = np.zeros(3)

    def add(self, lod, P, N, UV, code, phase, ao, rnd, sway, leaf, T):
        n = len(P)
        f = lambda a: np.broadcast_to(np.asarray(a, np.float32), (n,)).copy()
        self.parts[lod].append((np.asarray(P, np.float32), unit(np.asarray(N, np.float32)), np.asarray(UV, np.float32), f(code), f(phase), f(ao), f(rnd), f(sway), f(leaf), np.asarray(T, np.int64)))

    def tube(self, lod, pts, rad, sides, code, phase, ao, sway, along=0.0, flare=None, cap=False, wrap=None):
        """A branch: rings of `sides` points; the last ring closes to a point when thin."""
        n = len(pts)
        d = unit(np.gradient(pts, axis=0))
        up = np.array([0.0, 0.0, 1.0]) if abs(d[0][1]) > 0.8 else np.array([0.0, 1.0, 0.0])
        x = unit(np.cross(up, d[0]))
        frames = []
        for k in range(n):
            x = unit(x - d[k] * np.dot(x, d[k]))
            frames.append((x, np.cross(d[k], x)))
        fx, fy = np.array([f[0] for f in frames]), np.array([f[1] for f in frames])
        a = np.linspace(0, 2 * np.pi, sides + 1)
        c, s = np.cos(a), np.sin(a)
        r = np.repeat(rad[:, None], sides + 1, 1)
        if flare is not None:
            r = r * flare(pts, a)
        out = fx[:, None] * c[None, :, None] + fy[:, None] * s[None, :, None]
        P = pts[:, None] + out * r[..., None]
        length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]) + along
        around = max(round(2 * np.pi * rad.max() / 1.0 * (wrap or 1.0)), 1) if rad.max() > 0.09 else 2 * np.pi * rad.max()
        UV = np.stack([np.broadcast_to(a / (2 * np.pi) * around, r.shape), np.broadcast_to(length[:, None], r.shape)], -1)
        k = (np.arange(n - 1)[:, None] * (sides + 1) + np.arange(sides)[None]).ravel()
        T = np.concatenate([np.stack([k, k + sides + 1, k + 1], 1), np.stack([k + 1, k + sides + 1, k + sides + 2], 1)])
        rep = lambda v: np.repeat(np.broadcast_to(np.asarray(v, float), (n,)), sides + 1)
        self.add(lod, P.reshape(-1, 3), out.reshape(-1, 3), UV.reshape(-1, 2), code, phase, rep(ao), 0.5, rep(sway), 0, T)
        if cap:
            q = P[-1, :-1]
            m = len(q)
            self.add(lod, np.vstack([q, q.mean(0)]), np.tile(d[-1], (m + 1, 1)), np.zeros((m + 1, 2)) + 0.3, PLAIN["wood"], phase, rep(ao)[-1], 0.5, rep(sway)[-1], 0, np.stack([np.arange(m), np.full(m, m), (np.arange(m) + 1) % m], 1)[:, [0, 2, 1]])

    def cards(self, lod, base, axis, normal, length, width, cell, ao, sway, phase, rng, fold=0.35, crown=0.62, bend=0.0, folded=True, upright=False, under=0.0, center=None):
        """Leaf cards. The twig of the atlas cell runs from base along axis. ao: one value a card,
        or two for its foot and its tip. under: how much darker a card is at its lower edge than
        at its upper one. center: from where the leaves of a card seem to bulge (the crown's
        middle, or one point a card)."""
        n = len(base)
        axis, normal = unit(axis), unit(normal)
        side = unit(np.cross(axis, normal))
        normal = np.cross(side, axis)
        L, W = np.broadcast_to(length, (n,))[:, None], np.broadcast_to(width, (n,))[:, None]
        cols = [-0.5, 0.0, 0.5] if folded else [-0.5, 0.5]
        P, UV = [], []
        cell = np.broadcast_to(cell, (n,))
        cu, cv = (cell % 4) / 4.0, (cell // 4) / 8.0
        m = 0.004
        for t in (0.0, 1.0):
            for s in cols:
                lift = -abs(s) * 2 * fold * 0.5 if folded else 0.0
                P.append(base + axis * L * t + side * W * s + normal * W * lift - normal * L * bend * t * t)
                UV.append(np.stack([cu + m + (0.25 - 2 * m) * (s + 0.5), cv + 0.125 - m * 0.5 - (0.125 - m) * t], 1))
        k = len(P)
        P = np.stack(P, 1)
        UV = np.stack(UV, 1)
        if upright:  # Conifers: lit from above and outside, never from below.
            out = unit((P - self.center) * np.array([1.0, 0, 1.0])) * 0.8 + np.array([0, 0.75, 0])
            flip = np.where(normal[:, 1] < 0, -1.0, 1.0)[:, None, None]
        else:
            out = unit(P - (self.center if center is None else center[:, None]) + np.array([0, 0.2, 0]))
            flip = np.where((normal * out.mean(1)).sum(1) < 0, -1.0, 1.0)[:, None, None]
        N = unit(normal[:, None] * flip * (1 - crown) + out * crown)
        c = len(cols)
        quad = np.concatenate([[[j, j + c, j + 1], [j + 1, j + c, j + c + 1]] for j in range(c - 1)])
        T = (quad[None] + (np.arange(n) * k)[:, None, None]).reshape(-1, 3)
        r = lambda v: np.repeat(np.broadcast_to(np.asarray(v, float), (n,)), k)
        high = P[..., 1] - P[..., 1].mean(1, keepdims=True)
        shade = np.clip(1 + under * high / np.maximum(L * 0.5, 1e-6), 0.2, 1.3).ravel()
        tip = np.tile(np.repeat([0.0, 0.10], c), n)
        ao = np.repeat(ao, c, axis=1).ravel() if np.ndim(ao) == 2 else r(ao)
        self.add(lod, P.reshape(-1, 3), N.reshape(-1, 3), UV.reshape(-1, 2), 100 + r(cell), r(phase), np.clip(ao * shade, 0, 1), r(rng.random(n)), np.clip(r(sway) + tip, 0, 1), 1, T)

    def copy_level(self, src, dst):
        self.parts[dst] += self.parts[src]

    def level(self, lod):
        """Arrays of one level."""
        out = [np.concatenate([p[k] for p in self.parts[lod]]) for k in range(9)]
        o, tri = 0, []
        for p in self.parts[lod]:
            tri.append(p[9] + o)
            o += len(p[0])
        return out + [np.concatenate(tri)]

    def surface(self, edges):
        """One renderer surface; edges: size on screen (metres) at which each coarser level takes over."""
        cols = [[] for _ in range(9)]
        idx, o = [], 0
        for lod, parts in enumerate(self.parts):
            if not parts:
                continue
            a = self.level(lod)
            for k in range(9):
                cols[k].append(a[k])
            idx.append((a[9] + o)[:, [0, 2, 1]])
            o += len(a[0])
        P, N, UV, code, phase, ao, rnd, sway, leaf = [np.concatenate(c) for c in cols]
        q = lambda v: np.clip(np.round(v * 255), 0, 255).astype(np.uint8)
        return surface(P, idx[0], N, UV, np.stack([code, phase], 1), np.stack([q(ao), q(rnd), q(sway), q(leaf)], 1), list(zip(edges, idx[1:])))

    def single(self, lod):
        """One level as a mesh of its own."""
        P, N, UV, code, phase, ao, rnd, sway, leaf, T = self.level(lod)
        q = lambda v: np.clip(np.round(v * 255), 0, 255).astype(np.uint8)
        return surface(P, T[:, [0, 2, 1]], N, UV, np.stack([code, phase], 1), np.stack([q(ao), q(rnd), q(sway), q(leaf)], 1))

    def triangles(self):
        return [sum(len(p[9]) for p in parts) for parts in self.parts]

    def height(self):
        return max(p[0][:, 1].max() for p in self.parts[0])

    def spread(self):
        return max(np.abs(p[0][:, [0, 2]]).max() for p in self.parts[0])


# --- Drawing --------------------------------------------------------------------------------------

_atlas = None


def atlas():
    global _atlas
    if _atlas is None:
        from PIL import Image
        import raster
        f = np.load(cache_path("foliage.npz"))
        ca = np.array(Image.open(os.path.join(os.path.dirname(HERE), "..", "..", "textures/world/bark_albedo.webp")).convert("RGB"), np.float32) / 255
        lin = lambda c: np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
        alb = f["albedo"].astype(np.float32) / 255
        alb[..., :3] = lin(alb[..., :3])
        k = ca.shape[1]
        _atlas = (alb, f["normal"].astype(np.float32) / 255, lin(ca).astype(np.float32).reshape(4, k, k, 3)[:, ::k // 256, ::k // 256].copy())
        del raster
    return _atlas


@njit(cache=True, parallel=False)
def _cutout(S, N, UV, CODE, AO, LEAF, T, alb, nrm, bark, plain, w, h, Z, C, NN, TH):
    rows, cols = alb.shape[0], alb.shape[1]
    for t in range(T.shape[0]):
        a, b, c = T[t, 0], T[t, 1], T[t, 2]
        ax, ay, bx, by, cx, cy = S[a, 0], S[a, 1], S[b, 0], S[b, 1], S[c, 0], S[c, 1]
        den = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(den) < 1e-9:
            continue
        inv = 1.0 / den
        x0, x1 = max(int(np.floor(min(ax, bx, cx) - 0.5)), 0), min(int(np.ceil(max(ax, bx, cx) + 0.5)), w - 1)
        y0, y1 = max(int(np.floor(min(ay, by, cy) - 0.5)), 0), min(int(np.ceil(max(ay, by, cy) + 0.5)), h - 1)
        code = int(CODE[a])
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                fx, fy = x + 0.5, y + 0.5
                w1 = ((fx - ax) * (cy - ay) - (fy - ay) * (cx - ax)) * inv
                w2 = ((bx - ax) * (fy - ay) - (by - ay) * (fx - ax)) * inv
                w0 = 1 - w1 - w2
                if w0 < 0 or w1 < 0 or w2 < 0:
                    continue
                z = w0 * S[a, 2] + w1 * S[b, 2] + w2 * S[c, 2]
                if z <= Z[y, x]:
                    continue
                u = w0 * UV[a, 0] + w1 * UV[b, 0] + w2 * UV[c, 0]
                v = w0 * UV[a, 1] + w1 * UV[b, 1] + w2 * UV[c, 1]
                th = 0.0
                if LEAF[a] > 0.5:
                    i, j = min(int(v * rows), rows - 1), min(int(u * cols), cols - 1)
                    if alb[i, j, 3] < 0.45:
                        continue
                    r, g, bl = alb[i, j, 0], alb[i, j, 1], alb[i, j, 2]
                    th = nrm[i, j, 2]
                elif code < 4:
                    i, j = int((v - np.floor(v)) * 256) % 256, int((u - np.floor(u)) * 256) % 256
                    r, g, bl = bark[code, i, j, 0], bark[code, i, j, 1], bark[code, i, j, 2]
                else:
                    r, g, bl = plain[code, 0], plain[code, 1], plain[code, 2]
                ao = w0 * AO[a] + w1 * AO[b] + w2 * AO[c]
                Z[y, x] = z
                C[y, x, 0], C[y, x, 1], C[y, x, 2] = r * ao, g * ao, bl * ao
                for k in range(3):
                    NN[y, x, k] = w0 * N[a, k] + w1 * N[b, k] + w2 * N[c, k]
                TH[y, x] = th


def draw(level, yaw, width_m, height_m, w, h, ss=3, y0=0.0, pitch=0.0):
    """Orthographic side view. Returns colour (linear), normal (view space), cover, light let through."""
    alb, nrm, bark = atlas()
    plain = np.zeros((128, 3), np.float32)
    for k, v in PLAIN_COLOR.items():
        plain[k] = v
    P, N, UV, code, _, ao, _, _, leaf, T = level
    c, s = np.cos(yaw), np.sin(yaw)
    R = np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
    cp, sp = np.cos(pitch), np.sin(pitch)
    R = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ R
    Q, M = P @ R.T, N @ R.T
    w2, h2 = w * ss, h * ss
    S = np.stack([(Q[:, 0] / width_m + 0.5) * w2, (1 - (Q[:, 1] - y0) / height_m) * h2, Q[:, 2]], 1).astype(np.float64)
    Z = np.full((h2, w2), -1e9)
    C, NN, TH = np.zeros((h2, w2, 3), np.float32), np.zeros((h2, w2, 3), np.float32), np.zeros((h2, w2), np.float32)
    _cutout(S, M, UV, code, ao, leaf, T.astype(np.int64), alb, nrm, bark, plain, w2, h2, Z, C, NN, TH)
    a = (Z > -1e8).astype(np.float32)
    box = lambda x: x.reshape(h, ss, w, ss, *x.shape[2:]).mean((1, 3))
    cover = box(a)
    k = np.maximum(cover, 1e-4)
    n = box(NN)
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-6
    return box(C) / k[..., None], n, cover, box(TH) / k


def picture(level, yaw, width_m, height_m, w, h, y0=0.0, pitch=0.0, back=(0.42, 0.47, 0.52)):
    """Lit preview, sRGB 0..1."""
    c, n, a, th = draw(level, yaw, width_m, height_m, w, h, 2, y0, pitch)
    sun = np.array([0.55, 0.55, 0.63])
    d = (n * sun).sum(-1)
    light = np.clip(d, 0, 1) * 1.9 + 0.45 + 0.25 * n[..., 1] + np.clip(-d, 0, 1) * th * 0.8
    c = c * light[..., None] * a[..., None] + np.array(back) ** 2.2 * (1 - a[..., None])
    return np.clip(c, 0, 1) ** (1 / 2.2)
