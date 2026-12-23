"""Placement primitives: a shared occupancy map, plots along streets, gardens,
fences, props and level pads. Used by s5_places.py."""
import pickle

import numpy as np

import catalogue as cat
from common import *

FREE, BUILT, PLOT, KEEP = 0, 1, 2, 3


def sample(a, x, z, cell=CELL):
    """Bilinear lookup for a handful of points; plain numpy, no thread start-up cost."""
    gx = np.clip((np.asarray(x, float) + HALF) / cell, 0, a.shape[1] - 1.001)
    gz = np.clip((np.asarray(z, float) + HALF) / cell, 0, a.shape[0] - 1.001)
    c, r = gx.astype(int), gz.astype(int)
    fx, fz = gx - c, gz - r
    return (a[r, c] * (1 - fx) + a[r, c + 1] * fx) * (1 - fz) + (a[r + 1, c] * (1 - fx) + a[r + 1, c + 1] * fx) * fz

M = 8192

WALLS = ["brick_red", "brick_buff", "brick_dark", "stone", "stone_dark", "render_white", "render_cream", "render_ochre", "render_grey", "render_rose", "board_white", "board_sage",
         "board_blue", "board_grey", "roughcast"]
ROOFS = ["slate", "clay", "clay_dark", "tile_brown", "tin"]
ZONE_STYLE = {
    "brick": (["brick_red"] * 5 + ["brick_dark"] * 2 + ["brick_buff"], ["slate"] * 4 + ["clay_dark"]),
    "old": (["stone"] * 3 + ["render_white", "render_cream", "brick_red"], ["slate", "slate", "clay", "clay_dark"]),
    "market": (["brick_red", "brick_red", "render_cream", "render_ochre", "render_white", "stone", "brick_buff", "render_grey", "render_rose"], ["slate"] * 3 + ["clay_dark", "clay"]),
    "suburb": (["brick_buff", "brick_red", "render_white", "roughcast", "render_cream", "brick_red"], ["clay", "tile_brown", "tile_brown", "clay_dark", "slate"]),
    "moor": (["stone_dark"] * 3 + ["render_white", "render_white", "stone"], ["slate"] * 4),
    "board": (["board_white"] * 3 + ["board_sage", "board_blue", "board_grey", "brick_red", "render_cream"], ["clay", "tile_brown", "slate", "clay_dark"]),
    "farm": (["stone", "brick_red", "render_white", "stone", "brick_buff"], ["slate", "clay", "clay_dark", "tile_brown"]),
    "works": (["brick_dark", "brick_red", "brick_dark"], ["slate", "tin"]),
}
FOOT = {"high_street": 3.0, "street": 2.1}


class Site:
    """Everything known about the ground, plus what has been placed so far."""

    def __init__(self):
        self.look_at(plan=True)
        self.occ = np.zeros((M, M), np.uint8)
        self.buildings, self.props, self.trees, self.fences, self.patches, self.pads, self.plots = [], [], [], [], [], [], []
        self.drives = []
        self.rng = np.random.default_rng(20)

    def look_at(self, plan):
        """The land of the first plan while places are chosen, then the finished one."""
        self.h = load("s3_height", plan)
        self.water = load("s3_water", plan)
        self.net = pickle.load(open(cache_path("s3_network.pkl", plan), "rb"))
        self.roads = {r["name"]: r for r in self.net["roads"]}
        self.paved, self.soft, self.rail, self.wet = (load("s4_" + k, plan) for k in ("paved", "soft", "rail", "wet"))
        self.land = load("s4_land", plan)

    # --- Occupancy ---------------------------------------------------------------------------

    def _cells(self, x, z):
        return np.clip((np.asarray(z) + HALF).astype(int), 0, M - 1), np.clip((np.asarray(x) + HALF).astype(int), 0, M - 1)

    def rect(self, x, z, yaw, hw, hd, step=1.0):
        """Sample points inside an oriented rectangle, edges included."""
        u = np.linspace(-hw, hw, max(int(np.ceil(2 * hw / step)) + 1, 2))
        v = np.linspace(-hd, hd, max(int(np.ceil(2 * hd / step)) + 1, 2))
        u, v = np.meshgrid(u, v)
        c, s = np.cos(yaw), np.sin(yaw)
        return (x + u * c + v * s).ravel(), (z - u * s + v * c).ravel()

    def free(self, x, z, yaw, hw, hd, road=0.05, ignore=(), wet=5.0, relief=2.2, soft=0.4):
        px, pz = self.rect(x, z, yaw, hw, hd)
        r, c = self._cells(px, pz)
        o = self.occ[r, c]
        if np.any((o != FREE) & ~np.isin(o, ignore)):
            return False
        if sample(self.paved, px, pz).min() < road or sample(self.soft, px, pz).min() < soft:
            return False
        if sample(self.rail, px, pz).min() < 6.5 or sample(self.wet, px, pz).min() < wet:
            return False
        q = sample(self.h, px, pz)
        return q.max() - q.min() < relief

    def claim(self, x, z, yaw, hw, hd, code, only_free=False):
        px, pz = self.rect(x, z, yaw, hw, hd, 0.5)
        r, c = self._cells(px, pz)
        if only_free:
            m = self.occ[r, c] == FREE
            r, c = r[m], c[m]
        self.occ[r, c] = code

    def keep_circle(self, x, z, radius, code=KEEP):
        k = int(radius) + 1
        r0, c0 = int(z + HALF), int(x + HALF)
        yy, xx = np.mgrid[-k:k + 1, -k:k + 1]
        m = xx * xx + yy * yy <= radius * radius
        r, c = np.clip(r0 + yy[m], 0, M - 1), np.clip(c0 + xx[m], 0, M - 1)
        self.occ[r, c] = np.where(self.occ[r, c] == FREE, code, self.occ[r, c])

    def height(self, x, z):
        return float(sample(self.h, np.array([x]), np.array([z]))[0])

    # --- Placing -------------------------------------------------------------------------------

    def style(self, zone):
        walls, roofs = ZONE_STYLE[zone]
        r = self.rng
        return dict(wall=str(r.choice(walls)), roof=str(r.choice(roofs)), trim=int(r.integers(0, 8)), door=int(r.integers(0, 12)))

    def put(self, name, x, z, yaw, zone="suburb", style=None, place="", check=True, level=None, road=0.05, margin=0.3, relief=2.2, ignore=(), wet=5.0, soft=0.4, skin=0.4):
        """Place a building if there is room. Returns its record or None."""
        b = cat.B[name]
        if check and not self.free(x, z, yaw, b["w"] / 2 + margin, b["d"] / 2 + margin, road, ignore, wet, relief, soft):
            return None
        self.claim(x, z, yaw, b["w"] / 2 + skin, b["d"] / 2 + skin, BUILT)
        rec = dict(type=name, x=float(x), z=float(z), yaw=float(yaw), place=place, seed=int(self.rng.integers(0, 255)), level=level, **(style or self.style(zone)))
        self.buildings.append(rec)
        return rec

    def prop(self, name, x, z, yaw=0.0, variant=None, lift=0.0, ground="terrain"):
        self.props.append((name, float(x), float(z), float(yaw), int(self.rng.integers(0, 256)) if variant is None else int(variant), float(lift), ground))

    def tree(self, x, z, kind, size=1.0, gap=1.0):
        r, c = self._cells([x], [z])
        if self.occ[r[0], c[0]] in (BUILT, KEEP) or sample(self.paved, [x], [z])[0] < gap or sample(self.wet, [x], [z])[0] < 1.0:
            return False
        self.trees.append((float(x), float(z), kind, float(size)))
        return True

    def fence(self, kind, points):
        """A fence, wall or hedge along points; parts on roads or in buildings are dropped."""
        p = np.asarray(points, float)
        if len(p) < 2 or arclength(p)[-1] < 0.8:
            return
        q = resample(p, 0.5)
        r, c = self._cells(q[:, 0], q[:, 1])
        ok = (self.occ[r, c] != BUILT) & (sample(self.paved, q[:, 0], q[:, 1]) > 0.12) & (sample(self.soft, q[:, 0], q[:, 1]) > 0.2) & (sample(self.wet, q[:, 0], q[:, 1]) > 1.5)
        s = arclength(q)
        start = None
        runs = []
        for i in range(len(q)):
            if ok[i] and start is None:
                start = i
            if start is not None and (not ok[i] or i == len(q) - 1):
                end = i if ok[i] else i - 1
                if s[end] - s[start] > 0.9:
                    runs.append((s[start], s[end]))
                start = None
        total = arclength(p)
        for a, b in runs:
            mid = [k for k in range(len(p)) if a + 0.2 < total[k] < b - 0.2]
            pts = [_at(p, total, a)] + [p[k] for k in mid] + [_at(p, total, b)]
            self.fences.append((kind, np.array(pts, np.float32)))

    def patch(self, kind, x, z, yaw, hw, hd):
        """A flat paved rectangle laid on the ground."""
        self.patches.append((kind, float(x), float(z), float(yaw), float(hw), float(hd)))

    def local(self, x, z, yaw, u, v):
        c, s = np.cos(yaw), np.sin(yaw)
        return x + u * c + v * s, z - u * s + v * c


def _at(p, total, s):
    return np.array([np.interp(s, total, p[:, 0]), np.interp(s, total, p[:, 1])])


def frame(road, s, side):
    """Point, tangent and outward normal on one side of a road at arc length s."""
    p, l = road["p"], road["_s"]
    q = _at(p, l, s)
    a, b = _at(p, l, max(s - 3, 0)), _at(p, l, min(s + 3, l[-1]))
    t = (b - a) / max(np.hypot(*(b - a)), 1e-6)
    return q, t, side * np.array([-t[1], t[0]])


def side_of(road, toward, s=None):
    """+1 or -1: the side of the road that faces a compass vector or 'in'/'out' of a point."""
    s = road["_s"][-1] / 2 if s is None else s
    q, t, n = frame(road, s, 1)
    v = np.asarray(toward, float) if not callable(toward) else toward(q)
    return 1 if n @ v > 0 else -1


COMPASS = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0), "NE": (1, -1), "NW": (-1, -1), "SE": (1, 1), "SW": (-1, 1)}
