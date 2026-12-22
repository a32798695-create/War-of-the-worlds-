"""Hard-surface modelling kit for the Harrow, on numpy and Blender's mathutils.

Every primitive writes a chunk: vertices, triangles, metric UVs, an edge-wear
value per vertex and the current bone and material. finalize() welds, computes
face-weighted normals (so one chamfer reads as a rounded edge) and tangents, and
returns flat vertex arrays.

Detail is a number: 0 is the source every map is baked from (support loops,
fasteners, chips), 1 has no small parts, 2 plain edges, 3 only big shapes. The
shipped levels lie between, see LEVELS in build_harrow.py.
"""
import math
from contextlib import contextmanager

import bpy  # noqa: F401  (makes mathutils importable)
import numba
import numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

IRON, CERAMIC, COPPER, RUBBER, SOIL, STEEL, GLOW, LENS = range(8)
TAU = math.tau


# --- transforms -------------------------------------------------------------
def T(x=0.0, y=0.0, z=0.0):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


def _axis_rot(i, j, a):
    m = np.eye(4)
    c, s = math.cos(a), math.sin(a)
    m[i, i] = m[j, j] = c
    m[i, j], m[j, i] = -s, s
    return m


def Rx(a): return _axis_rot(1, 2, a)
def Ry(a): return _axis_rot(2, 0, a)
def Rz(a): return _axis_rot(0, 1, a)


def S(x, y=None, z=None):
    m = np.eye(4)
    m[0, 0], m[1, 1], m[2, 2] = x, x if y is None else y, x if z is None else z
    return m


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-12)


def frame(origin, z, x_hint=(0, 1, 0)):
    """Right-handed frame whose local +Z is z and whose +X leans to x_hint."""
    z = unit(z)
    x = np.asarray(x_hint, float)
    x = x - z * x.dot(z)
    if np.linalg.norm(x) < 1e-5:
        x = np.array((1.0, 0, 0)) - z * z[0]
        if np.linalg.norm(x) < 1e-5:
            x = np.array((0, 0, 1.0)) - z * z[2]
    x = unit(x)
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, np.cross(z, x), z, origin
    return m


# --- 2D shapes (counter-clockwise) --------------------------------------------
def rect(w, h, x=0.0, y=0.0):
    return np.array([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], float)


def circle(r, n, x=0.0, y=0.0, a0=0.0):
    a = a0 + np.arange(n) * TAU / n
    return np.stack([x + r * np.cos(a), y + r * np.sin(a)], 1)


def round_poly(p, r, k=3):
    """Fillet every corner of a polygon. r may be a list, one radius per corner."""
    p = np.asarray(p, float)
    n = len(p)
    out = []
    for i in range(n):
        ri = r[i] if hasattr(r, "__len__") else r
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        u, v = unit(a - b), unit(c - b)
        ang = math.acos(np.clip(u.dot(v), -1, 1))
        if ri <= 1e-6 or ang > math.pi - 0.05:
            out.append(b)
            continue
        t = min(ri / math.tan(ang / 2), 0.49 * np.linalg.norm(a - b), 0.49 * np.linalg.norm(c - b))
        rr = t * math.tan(ang / 2)
        center = b + unit(u + v) * (rr / math.sin(ang / 2))
        p0, p1 = b + u * t - center, b + v * t - center
        a0, a1 = math.atan2(p0[1], p0[0]), math.atan2(p1[1], p1[0])
        da = (a1 - a0 + math.pi) % TAU - math.pi
        for j in range(k + 1):
            aa = a0 + da * j / k
            out.append(center + rr * np.array((math.cos(aa), math.sin(aa))))
    return np.array(out)


def gear(teeth, r_root, r_tip, fill=0.5):
    """Outline of a spur gear with slanted flanks."""
    pts = []
    for i in range(teeth):
        a = TAU * i / teeth
        w = TAU / teeth
        for r, f in ((r_root, -0.5 * fill - 0.13), (r_tip, -0.5 * fill + 0.09), (r_tip, 0.5 * fill - 0.09), (r_root, 0.5 * fill + 0.13)):
            pts.append((r * math.cos(a + w * f), r * math.sin(a + w * f)))
    return np.array(pts)


def subdivide(p, step):
    out = []
    n = len(p)
    for i in range(n):
        a, b = p[i], p[(i + 1) % n]
        k = max(1, int(round(np.linalg.norm(b - a) / step)))
        for j in range(k):
            out.append(a + (b - a) * j / k)
    return np.array(out)


def offset(p, d):
    """Move a CCW outline inward by d with limited mitres."""
    if abs(d) < 1e-9:
        return p.copy()
    e = np.roll(p, -1, 0) - p
    e /= np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)
    n = np.stack([-e[:, 1], e[:, 0]], 1)
    m = np.roll(n, 1, 0)
    k = 1.0 + (n * m).sum(1, keepdims=True)
    v = (n + m) / np.maximum(k, 0.32)
    return p + v * d


def area2(p):
    x, y = p[:, 0], p[:, 1]
    return float((x * np.roll(y, -1) - np.roll(x, -1) * y).sum())


def ccw(p):
    p = np.asarray(p, float)
    return p if area2(p) > 0 else p[::-1].copy()


def fillet_path(pts, r, k=5):
    """3D polyline with rounded bends, for pipe runs."""
    pts = [np.asarray(p, float) for p in pts]
    out = [pts[0]]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        u, v = unit(a - b), unit(c - b)
        ang = math.acos(np.clip(u.dot(v), -1, 1))
        if ang > math.pi - 0.03:
            out.append(b)
            continue
        t = min(r / math.tan(ang / 2), 0.48 * np.linalg.norm(a - b), 0.48 * np.linalg.norm(c - b))
        p0, p1 = b + u * t, b + v * t
        for j in range(k + 1):
            f = j / k
            out.append((1 - f) ** 2 * p0 + 2 * f * (1 - f) * b + f * f * p1)
    out.append(pts[-1])
    return np.array(out)


def spline(pts, n):
    """Catmull-Rom through points, n samples."""
    p = np.asarray(pts, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for t in np.linspace(0, len(p) - 3 - 1e-9, n):
        i = int(t)
        f = t - i
        a, b, c, d = p[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.array(out)


def soften(profile, c, sup):
    """Chamfer the corners of an open profile. Returns points and wear."""
    p = [np.asarray(q, float) for q in profile]
    pts, wear = [p[0]], [0.0]
    for i in range(1, len(p) - 1):
        u, v = p[i - 1] - p[i], p[i + 1] - p[i]
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        turn = math.acos(np.clip(-u.dot(v) / max(lu * lv, 1e-9), -1, 1))
        if turn < 0.3 or c <= 0:
            pts.append(p[i])
            wear.append(0.0)
            continue
        cc = min(c, 0.3 * lu, 0.3 * lv)
        if sup > 0 and lu > max(0.5, 2.5 * (cc + sup)):
            pts.append(p[i] + u / lu * (cc + sup))
            wear.append(0.0)
        pts += [p[i] + u / lu * cc, p[i] + v / lv * cc]
        wear += [1.0, 1.0]
        if sup > 0 and lv > max(0.5, 2.5 * (cc + sup)):
            pts.append(p[i] + v / lv * (cc + sup))
            wear.append(0.0)
    pts.append(p[-1])
    wear.append(0.0)
    return np.array(pts), np.array(wear)


class Kit:
    def __init__(self, detail=0, seed=7):
        self.d = detail
        self.rng = np.random.default_rng(seed)
        self.M = np.eye(4)
        self.bone = "yoke"
        self.mat = IRON
        self.glow = -1
        self.soot = 0.0
        self.soil = 0.0
        self.weights = None  # f(points in rig space) -> (bone_b, weight_b)
        self.chunks = []
        self.dropped = False
        self.keep = False    # outline parts that survive every level
        self.share = None    # equal pieces share a texture chart per value
        # Parts above this height never come closer than a dozen metres: they
        # get fewer segments. The source for baking pays for nothing.
        self.far_y = 13.0 if detail > 0 else math.inf
        self.far = False

    # --- state ---------------------------------------------------------------
    @contextmanager
    def at(self, *ms):
        old = self.M
        for m in ms:
            self.M = self.M @ m
        yield self
        self.M = old

    @contextmanager
    def use(self, **kw):
        old = {k: getattr(self, k) for k in kw}
        for k, v in kw.items():
            setattr(self, k, v)
        yield self
        for k, v in old.items():
            setattr(self, k, v)

    # Smallest length and second-largest width a part needs to survive, for
    # detail 0, 1, 2, 3 and 4.
    KEEP_LENGTH = (0.0, 0.5, 1.5, 3.2, 6.0)
    KEEP_WIDTH = (0.0, 0.16, 0.42, 1.0, 1.4)

    def lv(self, values):
        """Pick from per-level values, blending between whole levels."""
        return float(np.interp(self.d, range(len(values)), values))

    @contextmanager
    def detail(self, d):
        """Build the parts inside at another level of detail."""
        old, self.d = self.d, d
        yield self
        self.d = old

    @contextmanager
    def part(self, length, width):
        """Skip everything inside when a part this big is too small to matter."""
        old = self.dropped
        self.dropped = old or not self.keep and (length < self.lv(self.KEEP_LENGTH) or width < self.lv(self.KEEP_WIDTH))
        yield self
        self.dropped = old

    def _place(self, p):
        """Note whether local point p sits high up, for the primitive being built."""
        self.far = float(self.M[1, :3] @ np.asarray(p, float) + self.M[1, 3]) > self.far_y

    def seg(self, r, lo=6, hi=48):
        """Circle segments for a radius at this detail level."""
        n = int(round(np.interp(r, (0.03, 0.12, 0.5, 1.5, 7.0), (5, 6, 10, 18, 52) if self.far else (5, 7, 13, 22, 60))))
        n = max(lo, min(hi if r < 3 else 96, n))
        return max(4 if self.d >= 2.5 else 5, int(n * self.lv((1.0, 0.52, 0.36, 0.22, 0.12)) + 0.5))

    def emit(self, v, t, uv, wear=None, angle=50.0):
        """v (n,3), t (m,3) indices, uv (m,3,2) per corner, wear (n)."""
        v = np.asarray(v, float)
        t = np.asarray(t, np.int64)
        uv = np.asarray(uv, float)
        if len(t) == 0 or self.dropped:
            return
        p = v @ self.M[:3, :3].T + self.M[:3, 3]
        if np.linalg.det(self.M[:3, :3]) < 0:
            t, uv = t[:, ::-1], uv[:, ::-1]
        a = np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1)
        keep = a > 1e-9
        t, uv = t[keep], uv[keep]
        if len(t) == 0:
            return
        bone_b, wb = (self.weights(p) if self.weights else (self.bone, np.zeros(len(p))))
        self.chunks.append(dict(
            v=p, t=t, uv=uv + self.rng.random(2) * 8.0, wear=np.zeros(len(p)) if wear is None else np.asarray(wear, float),
            bone=self.bone, bone_b=bone_b, wb=wb, mat=self.mat, glow=self.glow, soot=self.soot, soil=self.soil,
            angle=angle, seed=self.rng.random(), share=self.share))

    # --- grids ---------------------------------------------------------------
    def grid(self, p, uv, wear=None, close_u=False, angle=50.0, flip=False):
        """Quad grid p (rows, cols, 3) with per-vertex uv (rows, cols[+1], 2)."""
        r, c = p.shape[:2]
        cols = c if close_u else c - 1
        i, j = np.meshgrid(np.arange(r - 1), np.arange(cols), indexing="ij")
        i, j = i.ravel(), j.ravel()
        jn = (j + 1) % c
        a, b, d, e = i * c + j, i * c + jn, (i + 1) * c + jn, (i + 1) * c + j
        ua, ub, ud, ue = uv[i, j], uv[i, j + 1], uv[i + 1, j + 1], uv[i + 1, j]
        t = np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, e], 1)])
        q = np.concatenate([np.stack([ua, ub, ud], 1), np.stack([ua, ud, ue], 1)])
        if flip:
            t, q = t[:, ::-1], q[:, ::-1]
        self.emit(p.reshape(-1, 3), t, q, None if wear is None else wear.ravel(), angle)

    def loft(self, rings, wear=None, caps=(True, True), angle=50.0, uv_v=None):
        """Skin closed rings (k, n, 3). Rings run counter-clockwise seen from the
        far end, i.e. the surface faces outward when rings advance along +Z."""
        rings = np.asarray(rings, float)
        k, n = rings.shape[:2]
        per = np.linalg.norm(np.roll(rings, -1, 1) - rings, axis=2)
        ref = per[np.argmax(per.sum(1))]
        u = np.concatenate([[0], np.cumsum(ref)])
        mid = rings.mean(1)
        if uv_v is None:
            uv_v = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rings, axis=0), axis=2).max(1))])
        uv = np.stack(np.meshgrid(u, uv_v), -1)
        if wear is not None:
            wear = np.broadcast_to(wear, (k, n))
        self.grid(rings, uv, wear, close_u=True, angle=angle)
        for end, ring, w in ((0, rings[0], None if wear is None else wear[0]), (1, rings[-1], None if wear is None else wear[-1])):
            if caps[end]:
                axis = mid[-1] - mid[0]
                self._cap(ring, -axis if end == 0 else axis, w, angle)

    def _cap(self, ring, normal, wear, angle):
        m = np.linalg.inv(frame(ring.mean(0), normal))
        q = ring @ m[:3, :3].T + m[:3, 3]
        idx = list(range(len(ring)))
        if area2(q[:, :2]) < 0:
            idx = idx[::-1]
        tri = tess([q[idx, :2]])
        t = np.array(idx)[tri]
        self.emit(ring, t, q[t][:, :, :2], wear, angle)

    # --- solids --------------------------------------------------------------
    def plate(self, outline, z0, z1, c=0.03, holes=(), sup=0.09, back=True, angle=50.0):
        """Extruded outline with chamfered edges, along local +Z."""
        c = min(c, 0.45 * abs(z1 - z0))
        outline = ccw(outline)
        self._place((*outline.mean(0), (z0 + z1) * 0.5))
        ext = np.ptp(outline, axis=0)
        width = abs(area2(outline)) * 0.5 / max(ext.max(), 1e-6)
        if holes and self.d >= 1:  # drop windows too small to read
            holes = [h for h in holes if self.d < 3 and np.ptp(np.asarray(h), axis=0).max() > self.lv((0, 0.7, 1.5, 2.1))]
        loops = [outline] + [ccw(h) for h in holes]
        sign = [1.0] + [-1.0] * len(holes)
        if self.d >= 2:
            c = 0.0
        if self.d >= 1 or self.far or width < 0.55:
            sup = 0.0
        if width < (0.8 if self.d >= 1 else 0.35 if self.far else 0.0):
            c = 0.0
        if holes and (self.far or self.d):  # thin frames around windows
            solid = abs(area2(outline)) - sum(abs(area2(ccw(h))) for h in holes)
            around = sum(np.linalg.norm(np.roll(l, -1, 0) - l, axis=1).sum() for l in loops)
            if solid / around < 0.3:
                c = 0.0
        with self.part(ext.max(), max(width, abs(z1 - z0))):
            self._plate(loops, sign, z0, z1, c, sup, back, angle)

    def _plate(self, loops, sign, z0, z1, c, sup, back, angle):
        for z_face, z_other, up in ((z1, z0, True), (z0, z1, False)):
            if not up and not back:
                continue
            s = 1.0 if up else -1.0
            tops = []
            for p, sg in zip(loops, sign):
                rows, hs, wear = [offset(p, 0.0)], [z_face - s * c], [1.0]
                if c > 0:
                    rows.append(offset(p, sg * c)); hs.append(z_face); wear.append(1.0 if sup > 0 and up else 0.5)
                if sup > 0 and up:
                    rows.append(offset(p, sg * (c + sup))); hs.append(z_face); wear.append(0.0)
                tops.append(rows[-1])
                if len(rows) > 1:
                    g = np.stack([np.column_stack([r, np.full(len(r), h)]) for r, h in zip(rows, hs)])
                    loop = np.concatenate([g, g[:, :1]], 1)
                    self.grid(g, loop[:, :, :2], np.repeat(np.array(wear)[:, None], len(p), 1), close_u=True,
                              angle=angle, flip=(sg < 0) == up)
            tri = tess(tops)
            pts = np.concatenate(tops)
            v = np.column_stack([pts, np.full(len(pts), z_face)])
            if not up:
                tri = tri[:, ::-1]
            self.emit(v, tri, v[tri][:, :, :2], np.full(len(v), 0.0 if (sup > 0 and up) else (0.3 if c > 0 else 0.0)), angle)
        lo, hi = (z0 + c if back else z0), z1 - c
        for p, sg in zip(loops, sign):
            per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(p, -1, 0) - p, axis=1))])
            zs, ws = [lo, hi], [1.0 if back else 0.0, 1.0]
            if self.d == 0 and hi - lo > (1.2 if self.far else 0.5):
                zs, ws = [lo, lo + 0.12, hi - 0.12, hi], [ws[0], 0.0, 0.0, 1.0]
            g = np.stack([np.column_stack([p, np.full(len(p), z)]) for z in zs])
            uv = np.stack(np.meshgrid(per, zs), -1)
            self.grid(g, uv, np.repeat(np.array(ws)[:, None], len(p), 1), close_u=True, angle=angle, flip=sg < 0)

    def box(self, sx, sy, sz, c=0.03, x=0.0, y=0.0, z=0.0, sup=0.09):
        """Chamfered box centred on x, y, z."""
        m = min(sx, sy)
        e = sorted((sx, sy, sz))
        if e[0] < 0.6:
            sup = 0.0
        self._place((x, y, z))
        if e[2] < (0.8 if self.far else 0.55) or e[0] < (0.1 if self.far else 0.06):  # hand-sized: a hard edge is enough
            c = 0.0
        with self.at(T(x, y, z)), self.part(e[2], e[1]):
            self.beam([(-sz / 2, sx, sy), (sz / 2, sx, sy)], min(c, 0.3 * min(m, sz)), min(sup, 0.2 * m))

    def beam(self, stations, c=0.04, sup=0.1, frames=None, caps=(True, True), step=None):
        """Chamfered rectangular beam along local +Z.
        stations: (z, width x, height y[, cx, cy]). frames: optional 4x4 per
        station that replaces the plain z offset (curved arms)."""
        if self.d >= 2:
            c = 0.0
        if self.d >= 1:
            sup = 0.0
        st = [tuple(q) + (0.0,) * (5 - len(q)) for q in stations]
        fr = list(frames) if frames is not None else [T(0, 0, q[0]) for q in st]
        if step and self.d == 0 and frames is None:
            st2, fr2 = [st[0]], [fr[0]]
            for a, b in zip(st, st[1:]):
                k = max(1, int(round((b[0] - a[0]) / step)))
                for j in range(1, k + 1):
                    q = tuple(np.array(a) + (np.array(b) - np.array(a)) * j / k)
                    st2.append(q)
                    fr2.append(T(0, 0, q[0]))
            st, fr = st2, fr2
        rows, wears = [], []

        def ring(q, m, inset, dz, w_all):
            a, b = q[1] / 2 - inset, q[2] / 2 - inset
            pts, w = [], []
            cc = min(c, 0.45 * min(a, b)) if c > 0 else 0.0
            sx, sy = min(sup, 0.35 * a), min(sup, 0.35 * b)
            corners = ((-a, -b, 1, 0, sx), (a, -b, 0, 1, sy), (a, b, -1, 0, sx), (-a, b, 0, -1, sy))
            lens = (2 * a, 2 * b, 2 * a, 2 * b)
            for (x, y, dx, dy, s), ln in zip(corners, lens):
                ds = [cc, ln - cc] if s <= 0 else [cc, cc + s, ln - cc - s, ln - cc]
                ws = [1, 1] if s <= 0 else [1, 0, 0, 1]
                if cc == 0 and s <= 0:
                    ds, ws = [0.0], [0]
                for d_, ww in zip(ds, ws):
                    pts.append((x + dx * d_, y + dy * d_))
                    w.append(max(ww, w_all))
            p = np.array(pts) + (q[3], q[4])
            p = np.column_stack([p, np.full(len(p), dz)])
            rows.append(p @ m[:3, :3].T + m[:3, 3])
            wears.append(w)

        n = len(st)
        for i, (q, m) in enumerate(zip(st, fr)):
            if i == 0 and c > 0 and caps[0]:
                ring(q, m, c, 0.0, 1.0)
                ring(q, m, 0.0, c, 1.0)
                if sup > 0:
                    ring(q, m, 0.0, c + sup, 0.0)
            elif i == n - 1 and c > 0 and caps[1]:
                if sup > 0:
                    ring(q, m, 0.0, -c - sup, 0.0)
                ring(q, m, 0.0, -c, 1.0)
                ring(q, m, c, 0.0, 1.0)
            else:
                ring(q, m, 0.0, 0.0, 0.0)
        self.loft(np.array(rows), np.array(wears, float), caps)

    def lathe(self, profile, c=0.03, sup=0.08, seg=None, arc=TAU, start=0.0, angle=50.0, facets=None):
        """Revolve (r, z) points around local +Z. The outside is to the right of
        the travel direction, so a post is listed from bottom to top."""
        prof = np.asarray(profile, float)
        if self.d >= 2:
            c = 0.0
        size = np.ptp(prof, axis=0)
        self._place((0, 0, prof[:, 1].mean()))
        if self.far:
            sup = 0.0
        e = sorted((prof[:, 0].max() * 2, prof[:, 0].max() * 2 if prof[:, 0].min() < 0.05 else size[0] * 2, size[1]))
        if prof[:, 0].max() < (0.9 if self.d >= 1 else 0.5 if self.far else 0.3):
            c = 0.0
        with self.part(e[2], e[1]):
            self._lathe(prof, c, sup, seg, arc, start, angle, facets)

    def _lathe(self, prof, c, sup, seg, arc, start, angle, facets):
        pts, wear = soften(prof, c, sup if self.d == 0 else 0.0) if c > 0 else (prof, np.zeros(len(prof)))
        rmax = pts[:, 0].max()
        n = facets or seg and max(5, int(seg * self.lv((1, 0.62, 0.4, 0.24, 0.16)))) or self.seg(rmax)
        full = arc >= TAU - 1e-6
        n = n if full else max(2, int(n * arc / TAU))
        a = start + np.arange(n + (0 if full else 1)) * arc / n
        g = np.stack([np.stack([r * np.cos(a), r * np.sin(a), np.full(len(a), z)], 1) for r, z in pts])
        cols = n + 1
        aa = np.arange(cols) * arc / n
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        around = max(1.0, round(arc * rmax))
        uv = np.zeros((len(pts), cols, 2))
        uv[:, :, 0] = aa / arc * around
        uv[:, :, 1] = ln[:, None]
        w = np.repeat(wear[:, None], g.shape[1], 1)
        # Flat rings get planar UVs so the texture does not swirl.
        dr, dz = np.abs(np.diff(pts[:, 0])), np.abs(np.diff(pts[:, 1]))
        flat = (dz < 0.35 * dr) & (np.maximum(pts[:-1, 0], pts[1:, 0]) > 0.12)
        i = 0
        while i < len(flat):
            j = i
            while j < len(flat) and flat[j] == flat[i]:
                j += 1
            sub = slice(i, j + 1)
            if flat[i]:
                q = np.concatenate([g[sub], g[sub][:, :1]], 1)[:, :cols, :2] if full else g[sub][:, :, :2]
                self.grid(g[sub], q, w[sub], close_u=full, angle=angle)
            else:
                self.grid(g[sub], uv[sub], w[sub], close_u=full, angle=angle)
            i = j

    def tube(self, path, r, seg=None, caps=True, tile=1.0):
        """Round pipe along a 3D polyline. r is a number or one per point."""
        p = np.asarray(path, float)
        self._place(p.mean(0))
        if self.far and np.max(r) < 0.075:
            seg = min(seg or 4, 4)
        if self.far and self.d == 0 and len(p) > 12 and np.isscalar(r):
            p = p[np.unique(np.linspace(0, len(p) - 1, int(len(p) * 0.72)).astype(int))]
        if self.d >= 1 and len(p) > 4:
            p = p[np.unique(np.linspace(0, len(p) - 1, max(3, int(len(p) * self.lv((1, 0.6, 0.35, 0.2, 0.1))))).astype(int))] if np.isscalar(r) else p
        rr = np.broadcast_to(r, (len(p),)).astype(float)
        length = np.linalg.norm(np.diff(p, axis=0), axis=1).sum()
        if not self.keep and (self.lv(self.KEEP_LENGTH) > length or self.lv(self.KEEP_WIDTH) > rr.max() * 2.2):
            return
        n = min(seg or 99, self.seg(rr.max(), 5, 24)) if self.d else seg or self.seg(rr.max(), 5, 24)
        d = np.gradient(p, axis=0) if len(p) > 2 else np.repeat([p[1] - p[0]], 2, 0)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        m = frame(p[0], d[0])
        x = m[:3, 0]
        rings = []
        a = np.arange(n) * TAU / n
        for q, t, rad in zip(p, d, rr):
            x = unit(x - t * x.dot(t))
            y = np.cross(t, x)
            rings.append(q + rad * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y))
        g = np.array(rings)
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        u = np.arange(n + 1) / n * max(tile * 0.5, round(TAU * rr.max() / tile * 2) * tile * 0.5)
        uv = np.stack(np.meshgrid(u, ln), -1)
        self.grid(g, uv, None, close_u=True)
        if caps:
            self._cap(g[0], -d[0], None, 50.0)
            self._cap(g[-1], d[-1], None, 50.0)

    def cyl(self, a, b, r, c=0.02, seg=None, r2=None, sup=0.08):
        """Chamfered cylinder between two points."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        ln = np.linalg.norm(b - a)
        r2 = r if r2 is None else r2
        with self.at(frame(a, b - a)):
            self.lathe([(0, 0), (r, 0), (r2, ln), (0, ln)], c, sup, seg)

    def shell(self, f, lu, lv, thick, nu=4, nv=4, c=0.03, sup=0.12, chips=0.0, back=True):
        """Curved armour plate over a surface f(u, v) -> points, u and v in 0..1.
        lu, lv are its rough side lengths in metres. chips roughens the rim."""
        mid = np.asarray(f(np.array([[0.5]]), np.array([[0.5]])), float).reshape(-1, 3)[0]
        self._place(mid)
        if self.d >= 2:
            c, back = 0.0, False
        if self.d >= 1:
            sup, chips = 0.0, 0.0

        def axis(n, length):
            e = [0.0] + ([c / length] if c > 0 else []) + ([(c + sup) / length] if sup > 0 else [])
            n = max(2, int(n * self.lv((1, 0.7, 0.5, 0.34, 0.2)) + 0.5))
            inner = np.linspace(e[-1], 1 - e[-1], n)
            vals = np.unique(np.round(np.concatenate([e, inner, 1 - np.array(e)]), 9))
            return vals
        us, vs = axis(nu, lu), axis(nv, lv)
        if chips > 0:
            # More columns near the rim so bites have room to show.
            us = np.unique(np.concatenate([us, np.linspace(0, 1, max(4, int(lu / 0.7)))]))
            vs = np.unique(np.concatenate([vs, np.linspace(0, 1, max(4, int(lv / 0.7)))]))
        U, V = np.meshgrid(us, vs, indexing="ij")
        if chips > 0:
            def rim(n):
                k = self.rng.random(n) ** 5 * chips
                k[0] += self.rng.random() ** 2 * chips * 0.7
                k[-1] += self.rng.random() ** 2 * chips * 0.7
                return k + self.rng.random(n) * chips * 0.05
            v0, v1 = rim(len(us)) / lv, rim(len(us)) / lv
            u0, u1 = rim(len(vs)) / lu, rim(len(vs)) / lu
            Un = u0[None, :] + (1 - u0 - u1)[None, :] * U
            Vn = v0[:, None] + (1 - v0 - v1)[:, None] * V
            U, V = Un, Vn
        e = 1e-3
        P = f(U, V)
        N = np.cross(f(U + e, V) - f(U - e, V), f(U, V + e) - f(U, V - e))
        N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-12)
        ed = np.zeros(U.shape, bool)
        ed[0], ed[-1], ed[:, 0], ed[:, -1] = True, True, True, True
        h = np.where(ed, thick - c, thick)
        wear = ed.astype(float)
        if c > 0:
            e2 = np.zeros(U.shape, bool)
            e2[1, 1:-1], e2[-2, 1:-1], e2[1:-1, 1], e2[1:-1, -2] = True, True, True, True
            wear = np.maximum(wear, e2)
        O = P + N * h[..., None]
        uv = np.stack([U * lu, V * lv], -1)
        self.grid(O, uv, wear, flip=True)
        if back:  # coarse: only seen past the rim
            U2, V2 = np.meshgrid(np.linspace(0.02, 0.98, 3), np.linspace(0.02, 0.98, max(3, nv // 2)), indexing="ij")
            self.grid(f(U2, V2), np.stack([U2 * lu, V2 * lv], -1), None)
        rim_o = np.concatenate([O[:-1, 0], O[-1, :-1], O[:0:-1, -1], O[0, :0:-1]])
        rim_p = np.concatenate([P[:-1, 0], P[-1, :-1], P[:0:-1, -1], P[0, :0:-1]])
        per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(rim_o, -1, 0) - rim_o, axis=1))])
        g = np.stack([rim_p, rim_o])
        self.grid(g, np.stack(np.meshgrid(per, [0, thick]), -1), np.stack([np.zeros(len(rim_o)), np.ones(len(rim_o))]), close_u=True, flip=False)

    # --- fasteners and small parts -------------------------------------------------
    def bolts(self, pts, normals, r=0.07, h=None, washer=False, least=0):
        """Hexagon heads. Skipped above the detail level `least`."""
        if self.d > least or len(pts) == 0:
            return
        h = h or r * 0.85
        pts = np.asarray(pts, float).reshape(-1, 3)
        self._place(pts.mean(0))
        n = np.broadcast_to(np.asarray(normals, float), (len(pts), 3))
        c = 5 if self.far else 6
        a = np.arange(c) * TAU / c
        hexa = np.stack([np.cos(a), np.sin(a)], 1)
        small = r < (0.1 if self.far else 0.055)
        washer = washer and not (self.far and r < 0.08)
        rows = [np.column_stack([hexa * r, np.zeros(c)]), np.column_stack([hexa * r, np.full(c, h * 0.72)]),
                np.column_stack([hexa * r * 0.8, np.full(c, h)])]
        if small:
            rows = [rows[0], np.column_stack([hexa * r * 0.86, np.full(c, h)])]
        base = np.concatenate(rows)
        t = []
        for k in range(len(rows) - 1):
            for j in range(c):
                a0, a1 = k * c + j, k * c + (j + 1) % c
                t += [(a0, a1, a1 + c), (a0, a1 + c, a0 + c)]
        q = len(base) - c
        t += [(q, q + j, q + j + 1) for j in range(1, c - 1)]
        wear = np.array([0.2] * c + [0.8] * c if small else [0.2] * c + [1.0] * c + [0.7] * c)
        if washer:
            b = np.arange(8) * TAU / 8
            ring = np.stack([np.cos(b), np.sin(b)], 1) * r * 1.65
            off = len(base)
            base = np.concatenate([base, np.column_stack([ring, np.zeros(8)]), np.column_stack([ring * 0.95, np.full(8, h * 0.22)])])
            for j in range(8):
                a0, a1 = off + j, off + (j + 1) % 8
                t += [(a0, a1, a1 + 8), (a0, a1 + 8, a0 + 8)]
            t += [(off + 8, off + 8 + j, off + 9 + j) for j in range(1, 7)]
            wear = np.concatenate([wear, np.full(8, 0.3), np.full(8, 0.8)])
        t = np.array(t)
        vs, ts = [], []
        for i, (p, q) in enumerate(zip(pts, n)):
            m = frame(p, q) @ Rz(self.rng.random() * TAU)
            vs.append(base @ m[:3, :3].T + m[:3, 3])
            ts.append(t + i * len(base))
        v, tt = np.concatenate(vs), np.concatenate(ts)
        uv = np.tile(base[t][:, :, :2], (len(pts), 1, 1))
        self.emit(v, tt, uv, np.tile(wear, len(pts)), 35.0)

    def bolt_circle(self, z, R, n, r=0.07, up=1.0, a0=0.0, arc=TAU, washer=False, least=0):
        a = a0 + np.arange(n) * arc / n
        p = np.stack([R * np.cos(a), R * np.sin(a), np.full(n, z)], 1)
        self.bolts(p, (0, 0, up), r, None, washer, least)

    def bolt_row(self, a, b, n, normal, r=0.07, washer=False, least=0):
        f = np.linspace(0, 1, n)[:, None]
        self.bolts(np.asarray(a, float) * (1 - f) + np.asarray(b, float) * f, normal, r, None, washer, least)

    def rungs(self, a, b, out, width=0.42, reach=0.2, pitch=0.32, r=0.022, across=None):
        """Row of climbing irons between two points. Gives the size away."""
        if self.d > 0:
            return
        a, b, out = np.asarray(a, float), np.asarray(b, float), unit(out)
        side = unit(np.cross(b - a, out)) if across is None else unit(across)
        n = max(1, int(np.linalg.norm(b - a) / pitch))
        for i in range(n):
            p = a + (b - a) * (i + 0.5) / n
            w = side * width / 2
            self.tube([p - w, p - w + out * reach, p + w + out * reach, p + w], r, 5, caps=False)

    def handrail(self, pts, up=(0, 1, 0), h=1.05, r=0.028, posts=1.6):
        if self.d > 0:
            return
        pts = np.asarray(pts, float)
        up = np.asarray(up, float)
        for f in (1.0, 0.52):
            self.tube(pts + up * h * f, r, 5)
        ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        for s in np.linspace(0, ln[-1], max(2, int(ln[-1] / posts) + 1)):
            q = np.array([np.interp(s, ln, pts[:, k]) for k in range(3)])
            self.tube([q, q + up * h], r * 1.15, 5, caps=False)


def tess(loops):
    """Triangulate a CCW outline with holes. Returns (m, 3) CCW indices."""
    n0 = len(loops[0])
    if len(loops) == 1 and n0 <= 4:
        return np.array([(0, 1, 2), (0, 2, 3)][:n0 - 2])
    tri = tessellate_polygon([[Vector((x, y, 0.0)) for x, y in l] for l in loops])
    p = np.concatenate(loops)
    t = np.array([tuple(q) for q in tri], np.int64)
    a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
    cr = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    t[cr < 0] = t[cr < 0][:, ::-1]
    return t[np.abs(cr) > 1e-10]


@numba.njit(cache=True)
def _corner_normals(t, start, order, fn, fa, cos_thr, chunk_of):
    out = np.zeros((t.shape[0], 3, 3))
    for f in range(t.shape[0]):
        ct = cos_thr[chunk_of[f]]
        for k in range(3):
            v = t[f, k]
            x = y = z = 0.0
            for q in range(start[v], start[v + 1]):
                g = order[q]
                d = fn[f, 0] * fn[g, 0] + fn[f, 1] * fn[g, 1] + fn[f, 2] * fn[g, 2]
                if d >= ct:
                    x += fn[g, 0] * fa[g]
                    y += fn[g, 1] * fa[g]
                    z += fn[g, 2] * fa[g]
            l = math.sqrt(x * x + y * y + z * z)
            if l < 1e-12:
                x, y, z, l = fn[f, 0], fn[f, 1], fn[f, 2], 1.0
            out[f, k, 0], out[f, k, 1], out[f, k, 2] = x / l, y / l, z / l
    return out


def finalize(kit, scene=None, ao_rays=48, ao_dist=5.0):
    """Weld and shade. Returns a dict of flat per-vertex arrays; with a scene
    from raycast.py also the occlusion, otherwise 1."""
    ch = kit.chunks
    off, vs, ts, chunk_of = 0, [], [], []
    for i, c in enumerate(ch):
        key = np.round(c["v"] * 2000).astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        c["weld"] = inv.ravel() + off
        vs.append(c["v"][first])
        ts.append(c["weld"][c["t"]])
        chunk_of.append(np.full(len(c["t"]), i))
        off += len(first)
    V, T_, C = np.concatenate(vs), np.concatenate(ts), np.concatenate(chunk_of)
    fn = np.cross(V[T_[:, 1]] - V[T_[:, 0]], V[T_[:, 2]] - V[T_[:, 0]])
    fa = np.linalg.norm(fn, axis=1)
    fn = fn / np.maximum(fa, 1e-15)[:, None]
    flat = T_.ravel()
    order = np.argsort(flat, kind="stable")
    start = np.searchsorted(flat[order], np.arange(len(V) + 1))
    cos_thr = np.array([math.cos(math.radians(c["angle"])) for c in ch])
    cn = _corner_normals(T_, start, order // 3, fn, fa, cos_thr, C)

    uv = np.concatenate([c["uv"] for c in ch])
    def corner(key, scalar=False):
        return np.concatenate([np.full(c["t"].shape, c[key], float) if scalar else np.asarray(c[key], float)[c["t"]] for c in ch])
    wear = corner("wear")
    names = sorted({c["bone"] for c in ch} | {c["bone_b"] for c in ch})
    bid = {n: i for i, n in enumerate(names)}
    ba = np.concatenate([np.full(c["t"].shape, bid[c["bone"]]) for c in ch])
    bb = np.concatenate([np.full(c["t"].shape, bid[c["bone_b"]]) for c in ch])
    wb = corner("wb")
    P = V[T_]
    rec = np.column_stack([
        P.reshape(-1, 3), cn.reshape(-1, 3), uv.reshape(-1, 2), wear.ravel(), corner("mat", True).ravel(), corner("glow", True).ravel(),
        corner("soot", True).ravel(), corner("soil", True).ravel(), corner("seed", True).ravel(), ba.ravel(), bb.ravel(), wb.ravel()])
    q = np.round(rec * np.array([2000] * 3 + [400] * 3 + [2000] * 2 + [64, 1, 1, 64, 64, 1024, 1, 1, 128])).astype(np.int64)
    # Unique rows through a hash: far faster than np.unique(axis=0).
    mix = np.array([73856093, 19349663, 83492791, 2654435761, 1597334677, 3812015801, 958689277, 1181783497, 373587883,
                    2246822519, 3266489917, 668265263, 374761393, 1274126177, 45210137, 971215073, 512927377], np.int64)
    h = np.zeros(len(q), np.int64)
    for k in range(q.shape[1]):
        h = (h ^ (q[:, k] * mix[k])) * np.int64(1099511628211)
        h ^= h >> np.int64(29)
    _, first, inv = np.unique(h, return_index=True, return_inverse=True)
    r = rec[first]
    out = dict(pos=r[:, 0:3], nrm=r[:, 3:6], uv=r[:, 6:8], wear=r[:, 8], mat=r[:, 9], glow=r[:, 10], soot=r[:, 11], soil=r[:, 12],
               seed=r[:, 13], ja=r[:, 14].astype(int), jb=r[:, 15].astype(int), wb=r[:, 16], idx=inv.reshape(-1, 3).astype(np.uint32), bones=names)
    out["chunk"] = C
    out["share"] = {i: c["share"] for i, c in enumerate(ch)}
    out["tan"] = tangents(out)
    out["ao"] = scene.occlusion(out["pos"], out["nrm"], ao_rays, ao_dist) if scene else np.ones(len(r))
    return out


def tangents(m):
    """Tangent (n, 4) along +u; w so that cross(normal, tangent) * w runs along
    -v, the way Godot builds tangents itself."""
    t, p, uv = m["idx"].astype(np.int64), m["pos"], m["uv"]
    e1, e2 = p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]
    d1, d2 = uv[t[:, 1]] - uv[t[:, 0]], uv[t[:, 2]] - uv[t[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    sg = np.where(det < 0, -1.0, 1.0)[:, None]  # area weights: no division
    du = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * sg
    dv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * sg
    T_, B_ = np.zeros_like(p), np.zeros_like(p)
    for c in range(3):
        np.add.at(T_, t[:, c], du)
        np.add.at(B_, t[:, c], dv)
    n = m["nrm"]
    T_ -= n * (T_ * n).sum(1, keepdims=True)
    ln = np.linalg.norm(T_, axis=1, keepdims=True)
    alt = np.cross(n, np.where(np.abs(n[:, 1:2]) < 0.9, (0.0, 1.0, 0.0), (1.0, 0.0, 0.0)))
    T_ = np.where(ln > 1e-9, T_ / np.maximum(ln, 1e-12), alt / np.linalg.norm(alt, axis=1, keepdims=True))
    w = np.where((np.cross(n, T_) * -B_).sum(1) < 0, -1.0, 1.0)
    return np.column_stack([T_, w])
