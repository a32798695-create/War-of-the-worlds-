"""Modelling for things indoors, on the kernel of the building kit: edges that are never quite sharp, cushions,
creased cloth, curtains, turned legs, leaves. Metres, y up.

A piece of furniture stands with the middle of its back on the origin and looks to +z, x to the right of
somebody in front of it: the frame of a wall seen from inside the room. Things that stand free have their
middle there. While it is built a piece also says what one needs to know about it: solids, places to sit,
things to use, lamps, parts that move."""
import os
import sys
from contextlib import contextmanager

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
for folder in (os.path.join(ROOT, "tools", "world", "kit"), os.path.join(ROOT, "tools", "world"), HERE):
    if folder not in sys.path:
        sys.path.insert(0, folder)

import finishes
from kernel import UP, Kit, planar, unit

AXES = {"x": np.array([1.0, 0, 0]), "y": UP, "z": np.array([0, 0, 1.0])}
# Finishes with a grain or ribs that run along a board.
FIBRE = {"WOOD_A", "WOOD_B", "WOOD_C", "UNIT", "WORKTOP", "BEAMS", "DOORS", "JOINERY", "LOG", "BRISTLE"}
# Curtains have numbers of their own from here on, one for each window, see interior.gdshaderinc.
CURTAINS = 128


class Maker(Kit):
    def __init__(self, seed=0):
        super().__init__(0, seed)
        self.solids, self.spots, self.uses, self.lamps, self.parts, self.screens = [], [], [], [], [], []
        self.top = 0.0           # height of the surface other things stand on
        self.clear = 0.0         # room it needs in front of it to be used
        self._soft = []

    # --- What a piece says about itself ---------------------------------------------------------------

    def _place(self, x, y, z):
        return (self.M[-1] @ np.array([x, y, z, 1.0]))[:3]

    def _yaw(self):
        d = self.M[-1][:3, 2]
        return float(np.arctan2(d[0], d[2]))

    def solid(self, x0, x1, y0, y1, z0, z1, big=False):
        """A box one runs into. big: it also stops the camera."""
        c = self._place((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        self.solids.append((*c, (x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2, self._yaw(), bool(big)))

    def spot(self, kind, x, y, z, yaw=0.0):
        """Where somebody can be: looks along +z turned by yaw."""
        self.spots.append((kind, *self._place(x, y, z), self._yaw() + yaw))

    def use(self, kind, x, y, z):
        self.uses.append((kind, *self._place(x, y, z), self._yaw()))

    def lamp(self, group, x, y, z, power=1.0, radius=0.10, up=0.5, down=0.7, side=0.45):
        """A bulb with its shade. group 1: the main lamp of the room, 2: small ones. up, down, side: how
        much comes out that way."""
        self.lamps.append((group, *self._place(x, y, z), power, radius, up, down, side))

    def screen(self, x0, x1, y0, y1, z):
        """Front of a television, drawn by itself."""
        self.screens.append(([list(self._place(*p)) for p in ((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z))]))

    @contextmanager
    def part(self, name, x, y, z, turn=0.0, slide=0.0, prompt=""):
        """A piece that moves: round an upright hinge at (x, y, z) by `turn` radians, or out along +z by `slide`."""
        m = Maker()
        yield m
        place = np.eye(4)
        place[:3, 3] = x, y, z
        self.parts.append(dict(name=name, maker=m, frame=self.M[-1] @ place, turn=turn, slide=slide, prompt=prompt))

    # --- Faces -------------------------------------------------------------------------------------------

    def face(self, pts, code, tint=(1, 1, 1), uv=None, turn=False, ao=1.0, par=0.0, nrm=None, shift=(0.0, 0.0), g=None):
        """As in the kernel; `code` is a finish. Wood finds its grain by itself: along g."""
        if isinstance(code, str):
            number = finishes.CODE[code]
        else:
            number = code
        p = np.asarray(pts, float)
        if uv is None and g is not None:
            n = np.cross(p[1] - p[0], p[2] - p[0])
            if np.linalg.norm(n) > 1e-12:
                uv = grained(p, unit(n), AXES[g] if isinstance(g, str) else g) + np.array(shift)
        super().face(pts, number, tint, uv, turn, ao, par, nrm, shift)

    def box(self, x0, x1, y0, y1, z0, z1, code, skip="", g=None, **kw):
        if g is None and code in FIBRE:
            g = "xyz"[int(np.argmax((x1 - x0, y1 - y0, z1 - z0)))]
        super().box(x0, x1, y0, y1, z0, z1, code, skip, **({"g": g} if g else {}), **kw)

    def rbox(self, x0, x1, y0, y1, z0, z1, code, r=0.008, skip="", g=None, shift=None, **kw):
        """Box with rounded edges: narrow strips whose corners keep the direction of the faces beside them,
        so light runs softly round the edge. skip: l r b t k f as in box; there the edge stays sharp."""
        lo, hi = np.array([x0, y0, z0], float), np.array([x1, y1, z1], float)
        if g is None and code in FIBRE:
            g = "xyz"[int(np.argmax(hi - lo))]
        if shift is None:
            shift = tuple(self.rng.random(2)) if code in FIBRE else (0.0, 0.0)
        r = min(r, 0.49 * float((hi - lo).min()))
        gone = {("l", 0, 0), ("r", 0, 1), ("b", 1, 0), ("t", 1, 1), ("k", 2, 0), ("f", 2, 1)}
        gone = {(a, s) for key, a, s in gone if key in skip}
        cut = lambda a, s: 0.0 if (a, s) in gone else r
        quads = {}
        for a in range(3):
            b, c = (a + 1) % 3, (a + 2) % 3
            for s in (0, 1):
                n = np.zeros(3)
                n[a] = 1.0 if s else -1.0
                pts = {}
                for i in (0, 1):
                    for j in (0, 1):
                        p = np.zeros(3)
                        p[a] = (lo, hi)[s][a]
                        p[b] = lo[b] + cut(b, 0) if i == 0 else hi[b] - cut(b, 1)
                        p[c] = lo[c] + cut(c, 0) if j == 0 else hi[c] - cut(c, 1)
                        pts[(i, j)] = p
                order = [(0, 0), (1, 0), (1, 1), (0, 1)] if s else [(0, 0), (0, 1), (1, 1), (1, 0)]
                q = np.array([pts[o] for o in order])
                uv = (grained(q, n, AXES[g]) if g else planar(q, n)) + np.array(shift)
                quads[(a, s)] = {o: (q[i], n, uv[i]) for i, o in enumerate(order)}
                if (a, s) not in gone:
                    self.face(q, code, uv=uv, **kw)
        if r <= 1e-5:
            return
        def corner(a, s, want):
            """Corner of face (a, s) at the ends `want` of its two axes, {axis: end}."""
            b, c = (a + 1) % 3, (a + 2) % 3
            return quads[(a, s)][(want[b], want[c])]
        def sew(cs):
            pts, nn, uv = [c[0] for c in cs], [c[1] for c in cs], [c[2] for c in cs]
            facing = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if np.dot(facing, np.sum(nn, 0)) < 0:
                pts, nn, uv = pts[::-1], nn[::-1], uv[::-1]
            self.face(pts, code, uv=uv, nrm=nn, **kw)
        for a, b in ((0, 1), (1, 2), (0, 2)):
            c = 3 - a - b
            for s in (0, 1):
                for t in (0, 1):
                    if (a, s) in gone or (b, t) in gone:
                        continue
                    sew([corner(a, s, {b: t, c: 0}), corner(a, s, {b: t, c: 1}), corner(b, t, {a: s, c: 1}), corner(b, t, {a: s, c: 0})])
        for s in (0, 1):
            for t in (0, 1):
                for u in (0, 1):
                    if not {(0, s), (1, t), (2, u)} & gone:
                        sew([corner(0, s, {1: t, 2: u}), corner(1, t, {0: s, 2: u}), corner(2, u, {0: s, 1: t})])

    def mesh(self, V, T, code, uv, crease=None, both=False, **kw):
        """Triangles over shared points with smooth directions; `uv` for every point. crease: points that
        lie on one another but do not share (list of groups is found by place unless crease is False)."""
        V, T, uv = np.asarray(V, float), np.asarray(T, int), np.asarray(uv, float)
        fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        own = np.arange(len(V))
        if crease is not False:
            _, own = np.unique(np.round(V * 20000).astype(np.int64), axis=0, return_inverse=True)
            own = own.reshape(-1)
        N = np.zeros((own.max() + 1, 3))
        for i in range(3):
            np.add.at(N, own[T[:, i]], fn)
        N = N[own]
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
        ok = np.linalg.norm(fn, axis=1) > 1e-12
        self._add(V, N, uv, T[ok], code, **kw)
        if both:
            self._add(V, -N, uv, T[ok][:, ::-1], code, **kw)

    def _add(self, V, N, uv, T, code, tint=(1, 1, 1), ao=1.0, par=0.0):
        m = self.M[-1]
        r = m[:3, :3]
        scale = np.linalg.norm(r[:, 0])
        n = len(V)
        q = V @ r.T + m[:3, 3]
        self.P.append(q)
        self.Q.append(q)
        self.N.append(N @ r.T / scale)
        self.UV.append(uv)
        number = finishes.CODE[code] if isinstance(code, str) else code
        self.U2.append(np.tile([number, par], (n, 1)))
        self.C.append(np.column_stack([np.broadcast_to(np.asarray(tint, float), (n, 3)), np.broadcast_to(np.asarray(ao, float) * self.shade, (n,))]))
        self.I.append(T + self.count)
        self.count += n

    def grid(self, P, code, uv=None, both=False, wrap=False, flip=False, **kw):
        """A sheet of points (n, m, 3), front where rows run right and columns run up. uv in metres along it."""
        P = np.asarray(P, float)
        n, m = P.shape[:2]
        if uv is None:
            du = np.linalg.norm(np.diff(P, axis=0), axis=2).mean(1)
            dv = np.linalg.norm(np.diff(P, axis=1), axis=2).mean(0)
            uu, vv = np.concatenate([[0], np.cumsum(du)]), np.concatenate([[0], np.cumsum(dv)])
            uv = np.dstack(np.meshgrid(uu, -vv, indexing="ij"))
        i, j = np.meshgrid(np.arange(n - 1), np.arange(m - 1), indexing="ij")
        a = (i * m + j).ravel()
        T = np.vstack([np.column_stack([a, a + m, a + m + 1]), np.column_stack([a, a + m + 1, a + 1])])
        self.mesh(P.reshape(-1, 3), T[:, ::-1] if flip else T, code, np.asarray(uv).reshape(-1, 2), both=both, **kw)

    # --- Soft things -----------------------------------------------------------------------------------------

    def cushion(self, x0, x1, y0, y1, z0, z1, code, r=0.05, puff=0.03, n=5, sides=0.35, lump=0.0, seed=0, skip="", turn=False):
        """Filled cushion: rounded box whose faces swell by `puff`, the narrow ones by `sides` of it."""
        lo, hi = np.array([x0, y0, z0], float), np.array([x1, y1, z1], float)
        half, mid = (hi - lo) / 2, (hi + lo) / 2
        r = np.minimum(r, half * 0.98)
        t = np.sin(np.linspace(-1, 1, n + 1) * np.pi / 2) * 0.35 + np.linspace(-1, 1, n + 1) * 0.65
        rng = np.random.default_rng(seed + 17)
        ph = rng.random(6) * 6.28
        thin = int(np.argmin(half))
        for a in range(3):
            b, c = (a + 1) % 3, (a + 2) % 3
            for s in (-1, 1):
                if {0: "lr", 1: "bt", 2: "kf"}[a][(s + 1) // 2] in skip:
                    continue
                U, V = np.meshgrid(t, t, indexing="ij")
                p = np.zeros((n + 1, n + 1, 3))
                p[..., a], p[..., b], p[..., c] = s, U, V
                q = p * half
                inner = np.clip(q, -(half - r), half - r)
                d = q - inner
                d = d / np.maximum(np.linalg.norm(d, axis=2, keepdims=True), 1e-9)
                q = inner + d * r
                for ax in range(3):
                    o1, o2 = (ax + 1) % 3, (ax + 2) % 3
                    swell = (1 - np.clip(np.abs(q[..., o1] / half[o1]), 0, 1) ** 2.5) * (1 - np.clip(np.abs(q[..., o2] / half[o2]), 0, 1) ** 2.5)
                    q[..., ax] += np.sign(q[..., ax]) * swell * puff * (1.0 if ax == thin else sides) * (np.abs(q[..., ax]) > half[ax] * 0.3)
                if lump:
                    w = lump * (np.sin(q[..., 0] * 9 + ph[0]) * np.sin(q[..., 2] * 8 + ph[1]) + 0.6 * np.sin(q[..., 0] * 17 + ph[2] + q[..., 2] * 11))
                    q[..., thin] += w * np.sign(q[..., thin])
                q = q + mid
                uv = np.dstack([q[..., 2], -q[..., 1]]) if a == 0 else np.dstack([q[..., 0], -q[..., 3 - a]])
                if turn:
                    uv = uv[..., ::-1]
                i, j = np.meshgrid(np.arange(n), np.arange(n), indexing="ij")
                k0 = (i * (n + 1) + j).ravel()
                T = np.vstack([np.column_stack([k0, k0 + n + 1, k0 + n + 2]), np.column_stack([k0, k0 + n + 2, k0 + 1])])
                self._soft.append((q.reshape(-1, 3), T if s > 0 else T[:, ::-1], uv.reshape(-1, 2)))
        parts, self._soft = self._soft, []
        base, VV, TT, UU = 0, [], [], []
        for v, tt, u in parts:
            VV.append(v), TT.append(tt + base), UU.append(u)
            base += len(v)
        self.mesh(np.vstack(VV), np.vstack(TT), code, np.vstack(UU))

    def blanket(self, x0, x1, z0, z1, y, code, drop=(0.35, 0.35, 0.0, 0.35), thick=0.03, step=0.12, seed=0, crease=0.010, wave=0.05, both=False):
        """A cover over a box: lies on top and hangs over the sides by drop (left, right, back, front)."""
        rng = np.random.default_rng(seed + 5)
        l, r, b, f = drop
        def axis(a, c, before, after):
            n = max(int((c - a) / step), 2)
            out = list(np.linspace(a, c, n + 1))
            if before:
                k = max(int(before / step), 1) + 1
                out = [a - before * (1 - i / k) for i in range(k)] + out
                out.insert(k, a - 0.02)
            if after:
                k = max(int(after / step), 1) + 1
                out = out + [c + 0.02] + [c + after * (i + 1) / k for i in range(k)]
            return np.array(out)
        us, vs = axis(x0, x1, l, r), axis(z0, z1, b, f)
        U, V = np.meshgrid(us, vs, indexing="ij")
        dx = np.maximum(np.maximum(x0 - U, U - x1), 0.0)
        dz = np.maximum(np.maximum(z0 - V, V - z1), 0.0)
        ph = rng.random(8) * 6.28
        X = np.clip(U, x0, x1)
        Z = np.clip(V, z0, z1)
        fall = np.hypot(dx, dz)
        rr = thick + 0.02
        ang = np.clip(fall / rr, 0, np.pi / 2)
        out = np.sin(ang) * rr
        down = np.where(fall < rr * np.pi / 2, (1 - np.cos(ang)) * rr, rr + fall - rr * np.pi / 2)
        fold = wave * np.clip(down / 0.35, 0, 1) * (np.sin(V * 17 + ph[0] + 1.3 * np.sin(V * 5 + ph[1])) * (dx > 0) + np.sin(U * 16 + ph[2] + 1.3 * np.sin(U * 6 + ph[3])) * (dz > 0))
        out = out + np.maximum(fold + 0.3 * wave * np.clip(down / 0.35, 0, 1), 0) * 0.8
        ux = np.where(fall > 0, np.sign(U - X) * dx / np.maximum(fall, 1e-9), 0)
        uz = np.where(fall > 0, np.sign(V - Z) * dz / np.maximum(fall, 1e-9), 0)
        bump = crease * (np.sin(U * 7 + ph[4] + 2 * np.sin(V * 3 + ph[5])) * np.sin(V * 6 + ph[6]) + 0.5 * np.sin(U * 15 + V * 9 + ph[7])) * (fall < rr)
        edge = np.minimum(np.minimum(U - x0 + (0.3 if l == 0 else 0), x1 - U + (0.3 if r == 0 else 0)), np.minimum(V - z0 + (0.3 if b == 0 else 0), z1 - V + (0.3 if f == 0 else 0)))
        puffed = thick * np.clip(edge / 0.10, 0, 1) ** 0.5
        P = np.dstack([X + ux * out, y + puffed - down + bump, Z + uz * out])
        uv = np.dstack([U, V])
        self.grid(P, code, uv, flip=True, both=both)

    def curtain(self, x0, x1, y0, y1, z, code, folds=9, depth=0.05, seed=0, rows=5, edge=0, belly=0.0, both=True):
        """One half of a pair, drawn across x0..x1. Its u runs from the side it hangs on: the shader pushes it
        together towards there. edge 0: hangs at x0, 1: at x1."""
        rng = np.random.default_rng(seed + 3)
        n = folds * 4
        t = np.linspace(0, 1, n + 1)
        ph = rng.random(4) * 6.28
        warp = t + 0.018 * np.sin(t * 13 + ph[0])
        P = np.zeros((n + 1, rows + 1, 3))
        for j in range(rows + 1):
            v = j / rows
            low = 1 - v
            a = depth * (0.55 + 0.45 * low) * (1 + 0.25 * np.sin(t * 9 + ph[1]))
            P[:, j, 0] = x0 + (x1 - x0) * np.clip(warp + 0.006 * low * np.sin(t * 21 + ph[2]), 0, 1)
            P[:, j, 1] = y0 + (y1 - y0) * v
            P[:, j, 2] = z + a * np.sin(t * folds * 2 * np.pi + 0.5 * low * np.sin(t * 5 + ph[3])) + belly * np.sin(v * np.pi)
        run = np.linspace(0, x1 - x0, n + 1) if edge == 0 else np.linspace(x1 - x0, 0, n + 1)
        uv = np.dstack(np.meshgrid(run, -(np.arange(rows + 1) / rows * (y1 - y0)), indexing="ij"))
        self.grid(P, code, uv, both=both, par=float(edge))

    # --- Turned, swept, grown -------------------------------------------------------------------------------------

    def sweep(self, profile, path, code, closed=False, caps=True, up=UP, flip=False, **kw):
        """A moulding: profile (across, up) drawn along a path of points; mitred at corners."""
        p = np.asarray(path, float)
        q = np.asarray(profile, float)
        n = len(p)
        rings = []
        for i in range(n):
            a = p[i] - p[i - 1] if i > 0 or closed else None
            b = p[(i + 1) % n] - p[i] if i < n - 1 or closed else None
            ta = unit(a) if a is not None else unit(b)
            tb = unit(b) if b is not None else ta
            sa, sb = unit(np.cross(ta, up)), unit(np.cross(tb, up))
            s = sa + sb
            s = s / max(np.dot(s, sa), 0.2)
            v = unit(np.cross(sa, ta))
            rings.append(p[i] + np.outer(q[:, 0], s) + np.outer(q[:, 1], v))
        count = n if closed else n - 1
        s = 0.0
        for i in range(count):
            r0, r1 = rings[i], rings[(i + 1) % n]
            l = np.linalg.norm(p[(i + 1) % n] - p[i])
            w = 0.0
            for j in range(len(q) - 1):
                d = np.linalg.norm(q[j + 1] - q[j])
                pts = [r0[j], r1[j], r1[j + 1], r0[j + 1]]
                uv = [(w, s), (w, s + l), (w + d, s + l), (w + d, s)]
                if flip:
                    pts, uv = pts[::-1], uv[::-1]
                self.face(pts, code, uv=uv, **kw)
                w += d
            s += l
        if caps and not closed:
            self.face(rings[0] if flip else rings[0][::-1], code, **kw)
            self.face(rings[-1][::-1] if flip else rings[-1], code, **kw)

    def lathe(self, profile, sides, code, x=0.0, z=0.0, **kw):
        """As in the kernel, but the profile is smooth wherever it bends less than 50 degrees."""
        q = np.asarray(profile, float)
        d = np.diff(q, axis=0)
        keep = np.concatenate([[True], np.hypot(*d.T) > 1e-6])
        codes = code if isinstance(code, (list, tuple)) else [code] * (len(q) - 1)
        codes = [c for c, k in zip(codes, keep[1:]) if k]
        q = q[keep]
        d = np.diff(q, axis=0)
        n = np.column_stack([d[:, 1], -d[:, 0]]) / np.hypot(*d.T)[:, None]
        a = np.arange(sides + 1) / sides * 2 * np.pi
        ring = np.column_stack([np.sin(a), np.cos(a)])
        s = np.concatenate([[0], np.cumsum(np.hypot(*d.T))])
        wide = 2 * np.pi * max(q[:, 0].max(), 1e-3) / sides
        for i in range(len(d)):
            ends = []
            for j, o in ((i, i - 1), (i + 1, i + 1)):
                m = n[i] + n[o] if 0 <= o < len(d) and np.dot(n[i], n[o]) > 0.64 else n[i]
                ends.append(m / np.hypot(*m))
            P = np.array([[(x + r[0] * q[j, 0], q[j, 1], z + r[1] * q[j, 0]) for j in (i, i + 1)] for r in ring])
            N = np.array([[(r[0] * e[0], e[1], r[1] * e[0]) for e in ends] for r in ring])
            U = np.array([[(t * wide, -s[j]) for j in (i, i + 1)] for t in range(sides + 1)])
            k0 = np.arange(sides) * 2
            T = [np.column_stack([k0, k0 + 2, k0 + 3])] if q[i, 0] > 1e-6 else []
            if q[i + 1, 0] > 1e-6:
                T.append(np.column_stack([k0, k0 + 3, k0 + 1]))
            if T:
                self._add(P.reshape(-1, 3), N.reshape(-1, 3), U.reshape(-1, 2), np.vstack(T), codes[i], **{k: v for k, v in kw.items() if k in ("tint", "ao", "par")})

    def leg(self, x, z, y0, y1, w, code, taper=0.7, splay=(0.0, 0.0)):
        """Square leg, thinner at the foot."""
        a, b = w * taper / 2, w / 2
        lo = np.array([x + splay[0], y0, z + splay[1]])
        hi = np.array([x, y1, z])
        c = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        for i in range(4):
            p, q = c[i], c[(i + 1) % 4]
            pts = [lo + (q[0] * a, 0, q[1] * a), lo + (p[0] * a, 0, p[1] * a), hi + (p[0] * b, 0, p[1] * b), hi + (q[0] * b, 0, q[1] * b)]
            self.face(pts, code, g="y")

    def turned(self, x, z, y0, y1, r, code, style="plain", sides=8):
        """Leg or baluster from the lathe."""
        h = y1 - y0
        shapes = {"plain": [(0.72, 0), (0.80, 0.06), (0.70, 0.12), (0.95, 0.75), (1.0, 1.0)], "vase": [(0.62, 0), (0.95, 0.05), (0.60, 0.10), (0.72, 0.20), (1.0, 0.42), (0.80, 0.62), (0.52, 0.76), (0.92, 0.80), (0.55, 0.84), (1.0, 0.88), (1.0, 1.0)],
                  "bun": [(0.5, 0), (0.95, 0.12), (1.0, 0.30), (0.6, 0.55), (0.6, 1.0)], "pole": [(1.0, 0), (1.0, 1.0)]}
        self.lathe([(a * r, y0 + b * h) for a, b in shapes[style]], sides, code, x, z)

    def leafy(self, x, y, z, length, width, yaw, lift, code, droop=0.9, segs=3, fold=0.25):
        """One leaf on a stalk: rises at `lift`, bends down by `droop` radians along its length. Both sides."""
        a = lift
        p = np.array([x, y, z], float)
        d = np.array([np.sin(yaw), 0, np.cos(yaw)])
        s = np.array([np.cos(yaw), 0, -np.sin(yaw)])
        rows, uv = [], []
        for i in range(segs + 1):
            t = i / segs
            w = width / 2 * np.sin(np.pi * min(0.08 + t * 0.92, 0.985)) ** 0.8
            n = -d * np.sin(a) + UP * np.cos(a)
            rows.append([p - s * w + n * w * fold, p.copy(), p + s * w + n * w * fold])
            uv.append([(0.5 - 0.5 * w / (width / 2), t), (0.5, t), (0.5 + 0.5 * w / (width / 2), t)])
            p = p + (d * np.cos(a) + UP * np.sin(a)) * length / segs
            a -= droop / segs
        P = np.array(rows).transpose(1, 0, 2)
        U = np.array(uv).transpose(1, 0, 2)
        self.grid(P, code, U, both=True)

    def picture(self, x0, x1, y0, y1, z, code, cell, cells=4, part=(0, 0, 1, 1), **kw):
        """A cell of one of the sheets with colours of their own, upright and the right way round."""
        s = 1.0 / cells
        u0, v0 = (cell % cells + part[0]) * s, (cell // cells + part[1]) * s
        u1, v1 = (cell % cells + part[2]) * s, (cell // cells + part[3]) * s
        e = 0.004 * s * 4
        self.rect(x0, x1, y0, y1, z, code, uv=[(u0 + e, v1 - e), (u1 - e, v1 - e), (u1 - e, v0 + e), (u0 + e, v0 + e)], **kw)

    def flat(self, x0, x1, z0, z1, y, code, cell, cells=4, part=(0, 0, 1, 1)):
        """The same lying down, its head towards -z."""
        with self.at(0, y, 0, 0.0, -np.pi / 2):
            self.picture(x0, x1, -z1, -z0, 0.0, code, cell, cells, part)


def grained(p, n, axis):
    """Metre UVs with v along the grain."""
    if abs(np.dot(n, axis)) > 0.9:
        return planar(p, n) * 0.35
    v = axis - n * np.dot(axis, n)
    v = v / np.linalg.norm(v)
    u = np.cross(v, n)
    return np.column_stack([p @ u, -(p @ v)])
