"""Small modelling kernel for the building kit: faces with metre UVs, walls with real
openings, windows, doors, roofs, tubes. Everything carries a material code that the
structure shader understands. Right-handed, y up, metres; fronts of models face -Z.

A model function receives a Kit and builds itself at the detail `k.lod`:
0 close up, 1 street distance, 2 block distance, 3 horizon."""
from contextlib import contextmanager

import numpy as np

LAYERS = ["brick_red", "brick_buff", "brick_dark", "rubble", "ashlar", "render", "clapboard", "planks", "tiles", "slate", "corrugated", "corrugated_rust", "concrete", "asphalt", "setts", "flags", "paint_wood", "paint_metal",
          "rust", "galvanised", "timber", "plaster", "floor", "ballast", "canvas", "ivy", "straw", "coal", "felt", "slabs", "leaves", "gravel"]
CODE = {n: i for i, n in enumerate(LAYERS)}
# Slots filled in per building, and special surfaces.
CODE.update(WALL=32, ROOF=33, TRIM=34, DOOR=35, WALL2=36, PAINT=37, ACCENT=38, GLASS=40, LAMP=41, SIGN=42, DARKGLASS=43, CHROME=44, RUBBER=45, REDLAMP=46, SOOT=47, WATER=48, FALL=49, WIRE=50, MESH=51, MURAL=52, PLATE=53, FREIGHT=54)
# Pieces that only some buildings of a model show: code + 64 * (1 + 4 * wall + dress), see
# sidewalls.py and dress_of() in structure_body.gdshaderinc.
CHOICE = 64
UP = np.array([0.0, 1.0, 0.0])


def unit(v):
    return v / max(np.linalg.norm(v), 1e-12)


class Kit:
    def __init__(self, lod=0, seed=0):
        self.lod = lod
        self.rng = np.random.default_rng(seed)
        self.P, self.N, self.UV, self.U2, self.C, self.I = [], [], [], [], [], []
        self.Q = []               # where occlusion is sampled: corners pulled into the face
        self.count = 0
        self.M = [np.eye(4)]
        self.shade = 1.0          # multiplies occlusion of whatever is added
        self.choice = 0           # which buildings show it, 0: all
        self.loose = []           # triangles that throw no shade on the rest, as (first, end)
        self.ride = 0.0           # how plain surfaces move on a fairground ride, see structure_body.gdshaderinc

    # --- Placement -------------------------------------------------------------------------

    @contextmanager
    def at(self, x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
        c, s = np.cos(yaw), np.sin(yaw)
        ry = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        c, s = np.cos(pitch), np.sin(pitch)
        rx = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
        c, s = np.cos(roll), np.sin(roll)
        rz = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
        m = np.eye(4)
        m[:3, :3] = ry @ rx @ rz * scale
        m[:3, 3] = x, y, z
        self.M.append(self.M[-1] @ m)
        yield self
        self.M.pop()

    @contextmanager
    def on_wall(self, a, b, y=0.0):
        """Local frame of a wall seen from outside: x to the right from a, y up, z outward."""
        a, b = np.array([a[0], y, a[1]], float), np.array([b[0], y, b[1]], float)
        t = unit(b - a)
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = t, UP, np.cross(t, UP), a
        self.M.append(self.M[-1] @ m)
        yield float(np.linalg.norm(b - a))
        self.M.pop()

    @contextmanager
    def worn_by(self, wall, dress):
        """What is added now is seen on that wall of the buildings which wear that dress."""
        self.choice = 1 + 4 * wall + dress
        yield
        self.choice = 0

    @contextmanager
    def dim(self, value):
        old, self.shade = self.shade, self.shade * value
        yield
        self.shade = old

    # --- Faces --------------------------------------------------------------------------------

    def face(self, pts, code, tint=(1, 1, 1), uv=None, turn=False, ao=1.0, par=0.0, nrm=None, shift=(0.0, 0.0)):
        """Convex polygon, counter-clockwise from the front. uv in metres unless given; tint
        for the whole face or for every corner."""
        p = np.asarray(pts, float)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        if np.linalg.norm(n) < 1e-12 and len(p) > 3:
            n = np.cross(p[2] - p[0], p[3] - p[0])
        if np.linalg.norm(n) < 1e-12:
            return
        n = unit(n)
        if uv is None:
            uv = planar(p, n)
            if turn:
                uv = uv[:, ::-1] * np.array([1.0, -1.0])
            uv = uv + np.array(shift)
        m = self.M[-1]
        if self.ride and not isinstance(code, str) or self.ride and CODE[code] < 32:
            par = self.ride
        r = m[:3, :3]
        q = p @ r.T + m[:3, 3]
        scale = np.linalg.norm(r[:, 0])
        k = len(p)
        self.P.append(q)
        inward = q.mean(0) - q
        reach = np.linalg.norm(inward, axis=1, keepdims=True)
        self.Q.append(q + inward * np.minimum(0.5, 1.1 / np.maximum(reach, 1e-6)))
        nn = np.tile(n, (k, 1)) if nrm is None else np.asarray(nrm, float)
        self.N.append(nn @ r.T / scale)
        self.UV.append(np.asarray(uv, float))
        self.U2.append(np.tile([(CODE[code] if isinstance(code, str) else code) + CHOICE * self.choice, par], (k, 1)))
        a = np.broadcast_to(np.asarray(ao, float) * self.shade, (k,))
        self.C.append(np.column_stack([np.broadcast_to(np.asarray(tint, float), (k, 3)), a]))
        self.I.append(np.array([(0, i, i + 1) for i in range(1, k - 1)]) + self.count)
        self.count += k

    @contextmanager
    def shadeless(self):
        """What is added inside throws no occlusion on the rest: small things that would
        darken a whole coarse triangle."""
        first = sum(map(len, self.I))
        yield self
        self.loose.append((first, sum(map(len, self.I))))

    def rect(self, x0, x1, y0, y1, z, code, **kw):
        """Rectangle facing +z of the current frame."""
        self.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], code, **kw)

    def box(self, x0, x1, y0, y1, z0, z1, code, skip="", **kw):
        """Axis-aligned box. skip: any of l r b t k f (x0, x1, bottom, top, z0, z1)."""
        a = dict(l=[(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)], r=[(x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1)], b=[(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
                 t=[(x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0)], k=[(x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)], f=[(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)])
        for key, pts in a.items():
            if key not in skip:
                self.face(pts, code, **kw)

    def beam(self, p, q, w, h, code, caps=True, up=UP, turn=True, **kw):
        """Rectangular bar from p to q, w across and h along `up`."""
        p, q = np.asarray(p, float), np.asarray(q, float)
        t = unit(q - p)
        s = np.cross(t, up)
        s = unit(s) if np.linalg.norm(s) > 1e-6 else np.array([1.0, 0, 0])
        v = np.cross(s, t)
        a = [p - s * w / 2 - v * h / 2, p + s * w / 2 - v * h / 2, p + s * w / 2 + v * h / 2, p - s * w / 2 + v * h / 2]
        b = [x + (q - p) for x in a]
        l = float(np.linalg.norm(q - p))
        for i, width in ((0, w), (1, h), (2, w), (3, h)):
            j = (i + 1) % 4
            uv = [(0, 0), (width, 0), (width, l), (0, l)] if turn else [(0, 0), (0, width), (l, width), (l, 0)]
            self.face([a[j], a[i], b[i], b[j]], code, uv=[uv[1], uv[0], uv[3], uv[2]], **kw)
        if caps:
            self.face(a, code, **kw)
            self.face(b[::-1], code, **kw)

    def tube(self, path, r, sides, code, caps=False, smooth=True, taper=1.0, **kw):
        """Round bar along a path of points; r may be a list."""
        p = np.asarray(path, float)
        n = len(p)
        rad = np.broadcast_to(np.asarray(r, float), (n,)) if np.ndim(r) else np.linspace(r, r * taper, n)
        t = np.gradient(p, axis=0)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        ref = np.array([0.0, 1.0, 0.0]) if abs(t[0][1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        rings, normals = [], []
        x = unit(np.cross(ref, t[0]))
        for i in range(n):
            x = unit(x - t[i] * np.dot(x, t[i]))
            y = np.cross(t[i], x)
            a = np.arange(sides + 1) / sides * 2 * np.pi
            d = np.outer(np.cos(a), x) + np.outer(np.sin(a), y)
            normals.append(d)
            rings.append(p[i] + d * rad[i])
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        for i in range(n - 1):
            for j in range(sides):
                c = 2 * np.pi * max(rad[i], rad[i + 1])
                uv = [(j / sides * c, -s[i]), ((j + 1) / sides * c, -s[i]), ((j + 1) / sides * c, -s[i + 1]), (j / sides * c, -s[i + 1])]
                nn = [normals[i][j], normals[i][j + 1], normals[i + 1][j + 1], normals[i + 1][j]] if smooth else None
                self.face([rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j]], code, uv=uv, nrm=nn, **kw)
        if caps:
            self.face(rings[0][:-1][::-1], code, **kw)
            self.face(rings[-1][:-1], code, **kw)

    def lathe(self, profile, sides, code, x=0.0, z=0.0, smooth=True, arc=(0.0, 1.0), wrap=None, **kw):
        """Surface of revolution about the y axis; profile: (radius, y) from bottom to top."""
        q = np.asarray(profile, float)
        a = np.linspace(arc[0], arc[1], sides + 1) * 2 * np.pi
        # Seen from outside the surface runs clockwise from above.
        d = np.column_stack([np.sin(a), np.zeros(sides + 1), np.cos(a)])
        s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))])
        big = max(q[:, 0].max(), 1e-3)
        codes = code if isinstance(code, (list, tuple)) else [code] * (len(q) - 1)
        for i in range(len(q) - 1):
            (r0, y0), (r1, y1) = q[i], q[i + 1]
            l = np.hypot(r1 - r0, y1 - y0)
            if l < 1e-9:
                continue
            nr, ny = (y1 - y0) / l, -(r1 - r0) / l
            for j in range(sides):
                pts = [d[j] * r0, d[j + 1] * r0, d[j + 1] * r1, d[j] * r1]
                for pt, y in zip(pts, (y0, y0, y1, y1)):
                    pt[1] = y
                    pt[0] += x
                    pt[2] += z
                nn = [d[j] * nr + UP * ny, d[j + 1] * nr + UP * ny, d[j + 1] * nr + UP * ny, d[j] * nr + UP * ny]
                w = 2 * np.pi * (wrap or big) * (arc[1] - arc[0]) / sides
                uv = [(j * w, -s[i]), ((j + 1) * w, -s[i]), ((j + 1) * w, -s[i + 1]), (j * w, -s[i + 1])]
                if r1 < 1e-6:
                    pts, uv, nn = pts[:3], uv[:3], nn[:3]
                elif r0 < 1e-6:
                    pts, uv, nn = [pts[0], pts[2], pts[3]], [uv[0], uv[2], uv[3]], [nn[0], nn[2], nn[3]]
                self.face(pts, codes[i], uv=uv, nrm=nn if smooth else None, **kw)

    def cyl(self, x, z, r, y0, y1, sides, code, top=True, bottom=False, r1=None, **kw):
        prof = [(r, y0), (r if r1 is None else r1, y1)]
        self.lathe(prof, sides, code, x, z, **kw)
        for y, rr, on, flip in ((y1, r if r1 is None else r1, top, False), (y0, r, bottom, True)):
            if on:
                a = np.arange(sides) / sides * 2 * np.pi
                pts = [(x + rr * np.sin(q), y, z + rr * np.cos(q)) for q in a]
                self.face(pts[::-1] if flip else pts, code, **kw)

    # --- Result ----------------------------------------------------------------------------------

    def arrays(self):
        if not self.P:
            z = np.zeros((0, 3))
            return z, z, np.zeros((0, 2)), np.zeros((0, 2)), np.zeros((0, 4)), np.zeros((0, 3), int)
        return np.vstack(self.P), np.vstack(self.N), np.vstack(self.UV), np.vstack(self.U2), np.vstack(self.C), np.vstack(self.I)

    def triangles(self):
        return sum(len(i) for i in self.I)


def codes(u2):
    """Material codes of vertices, without the choice."""
    return np.round(u2[:, 0]).astype(int) % CHOICE


def planar(p, n):
    """Metre UVs: u along the level direction (to the viewer's right), v down the surface."""
    if abs(n[1]) > 0.97:
        return np.column_stack([p[:, 0], p[:, 2] * np.sign(n[1])])
    u = unit(np.cross(UP, n))
    w = np.cross(n, u)
    return np.column_stack([p @ u, -(p @ w)])


def occlude(P, N, I, rays=28, reach=5.0, floor=True, seed=1, at=None):
    """Vertex occlusion by ray casting against the model itself and the ground, sampled at
    the points `at`. Outside surfaces stay fairly light, enclosed ones go dark."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([tuple(v) for v in P], [tuple(int(q) for q in t) for t in I])
    rng = np.random.default_rng(seed)
    u, w = rng.random(rays), (np.arange(rays) + 0.5) / rays
    phi = 2 * np.pi * (np.arange(rays) * 0.6180339 + u * 0.2)
    r = np.sqrt(w)
    local = np.column_stack([r * np.cos(phi), r * np.sin(phi), np.sqrt(1 - w)])
    out = np.ones(len(P))
    key, inv = np.unique(np.round(np.column_stack([P if at is None else at, N]), 3), axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    val = np.ones(len(key))
    for i, k in enumerate(key):
        p, n = k[:3], unit(k[3:])
        t = unit(np.cross(n, UP if abs(n[1]) < 0.9 else np.array([1.0, 0, 0])))
        b = np.cross(n, t)
        d = local[:, 0:1] * t + local[:, 1:2] * b + local[:, 2:3] * n
        o = Vector(p + n * 0.012)
        s = 0.0
        for q in d:
            hit = tree.ray_cast(o, Vector(q), reach)
            if hit[0] is not None:
                s += 1.0 - 0.75 * (hit[3] / reach) ** 1.5
            elif floor and q[1] < 0 and p[1] / max(-q[1], 1e-6) < reach * 0.5:
                s += 0.55
        val[i] = 1.0 - s / rays
    soft = np.clip((val - 0.08) / 0.32, 0, 1)
    val = val + (1.0 - 0.55 * (1.0 - val) - val) * soft * soft * (3 - 2 * soft)
    return val[inv]


def weld(P, N, UV, U2, C, I):
    """Shared vertices for a compact mesh."""
    key = np.round(np.column_stack([P * 2000, N * 200, UV * 1000, U2 * 100, C * 255]))
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    return P[first], N[first], UV[first], U2[first], C[first], inv[I]


def bake(build, name, lod_error=(0.045, 0.14, 0.42), lods=3, ao=True, rays=28, reach=5.0, floor=True):
    """Build all detail levels of a model into one surface with switchable index lists."""
    import zlib
    parts, lists, base, count = [], [], 0, []
    for lod in range(lods):
        k = Kit(lod, zlib.crc32(name.encode()))
        build(k)
        P, N, UV, U2, C, I = k.arrays()
        if ao and len(P):
            C = C.copy()
            # Pieces that are not always there throw no shade.
            solid = U2[I[:, 0], 0] < CHOICE
            for first, end in k.loose:
                solid[first:end] = False
            C[:, 3] *= np.clip(occlude(P, N, I[solid], rays if lod == 0 else 16, reach, floor, at=np.vstack(k.Q)), 0.03, 1)
        P, N, UV, U2, C, I = weld(P, N, UV, U2, C, I)
        parts.append((P, N, UV, U2, C))
        # Godot's front faces are clockwise.
        lists.append((I[:, ::-1] + base).astype(np.int32))
        base += len(P)
        count.append(len(I))
    cols = [np.vstack([p[i] for p in parts]) for i in range(5)]
    return dict(P=cols[0], N=cols[1], UV=cols[2], U2=cols[3], C=cols[4], lists=lists, errors=lod_error, count=count)


def to_surface(m, material=0):
    import sys
    sys.path.insert(0, __file__.rsplit("/kit/", 1)[0])
    import meshpack
    # A level that saves nothing over the one before is left out.
    coarser, last = [], len(m["lists"][0])
    for e, l in zip(m["errors"], m["lists"][1:]):
        if len(l) < last * 0.85:
            coarser.append((e, l))
            last = len(l)
    # Tints may be brighter than white; the shader doubles them.
    c = np.clip(np.column_stack([m["C"][:, :3] * 127.5, m["C"][:, 3] * 255]) + 0.5, 0, 255)
    glassy = codes(m["U2"]) == CODE["GLASS"]
    c[glassy, :3] = np.clip(m["C"][glassy, :3] * 255 + 0.5, 0, 255)
    return meshpack.surface(m["P"], m["lists"][0], m["N"], m["UV"], m["U2"], c.astype(np.uint8), coarser, material)
