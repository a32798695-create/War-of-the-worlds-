"""What is left of a house that has burnt through: its own walls broken off in steps, holes where
the windows were, one end with its chimney still standing, and between them a heap of stone,
charred beams and pieces of roof. Made from the model of the whole house, so that every ruin is
the ruin of that very house.

  python tools/world/kit/fallen.py [name ...]      then tools/world/rebuild.sh models

StructureBuilder puts "<name>_fallen" in the place of a house that has fallen (WorldImpacts).
There are two levels: 0 up to about 100 m, 1 beyond."""
import importlib
import os
import pickle
import sys
import time
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

from kernel import CHOICE, CODE, UP, Kit, bake, planar, unit

FROM = dict(
    homes="cottage_a cottage_b cottage_c terrace_a terrace_b semi_a semi_b villa_a villa_b bungalow_a bungalow_b estate_a estate_b clapboard_a clapboard_b farmhouse_a farmhouse_b".split(),
    shops="shop_a shop_b shop_c shop_d shop_e shop_f shop_g pub_a pub_b chapel surgery".split(),
    farm="barn_a barn_b stable workshop boathouse shed_a shed_b garage_a outhouse".split())
WALLS = {CODE[n] for n in "WALL WALL2 brick_red brick_buff brick_dark rubble ashlar render clapboard planks concrete corrugated plaster".split()}
ROOFS = {CODE[n] for n in "ROOF tiles slate corrugated corrugated_rust felt straw".split()}
THICK = 0.32


def clip(q, axis, at, keep_above):
    """Part of a convex polygon on one side of a plane. q: rows of x y z and what goes with them."""
    return cut(q, (q[:, axis] - at) * (1.0 if keep_above else -1.0))


def cut(q, d):
    """Part of a convex polygon where d, given at its corners, is not negative."""
    out = []
    for i in range(len(q)):
        j = (i + 1) % len(q)
        if d[i] >= 0:
            out.append(q[i])
        if (d[i] > 0) != (d[j] > 0) and abs(d[i] - d[j]) > 1e-12 and d[i] != 0 and d[j] != 0:
            out.append(q[i] + (q[j] - q[i]) * (d[i] / (d[i] - d[j])))
    return np.array(out) if len(out) > 2 else None


def area(q):
    s = sum(np.cross(q[i, :3] - q[0, :3], q[i + 1, :3] - q[0, :3]) for i in range(1, len(q) - 1))
    return float(np.linalg.norm(s)) / 2


class Broken:
    """Height at which the walls have broken off, in square cells of the ground plan."""

    def __init__(self, lo, hi, step, seed, chimney):
        rng = np.random.default_rng(seed)
        self.step, self.top = step, hi[1]
        self.o = np.array([lo[0], lo[2]]) - step * 0.37
        self.waves = rng.uniform(0, 1, (12, 12))
        self.rough = rng.uniform(-1, 1, (80, 80))
        self.base = min(0.40 * self.top, 3.3) if self.top > 4.0 else 0.26 * self.top
        self.corners = [(x, z, rng.uniform(0.0, 1.0)) for x in (lo[0], hi[0]) for z in (lo[2], hi[2])]
        # The end that stays: where along which side.
        long_x = chimney or hi[0] - lo[0] >= hi[2] - lo[2]
        self.end_x = long_x
        self.end = (hi if rng.random() < 0.5 else lo)[0 if long_x else 2]
        a, b = (lo[2], hi[2]) if long_x else (lo[0], hi[0])
        self.mid = a + (b - a) * rng.uniform(0.38, 0.62)
        self.stay = 0.42 * self.top if chimney else 0.2 * self.top
        self.soft = min(3.0, 0.03 * (hi[0] - lo[0]) * (hi[2] - lo[2]))

    def cell(self, x, z):
        return int(np.floor((x - self.o[0]) / self.step)), int(np.floor((z - self.o[1]) / self.step))

    def __call__(self, i, j):
        x, z = self.o[0] + (i + 0.5) * self.step, self.o[1] + (j + 0.5) * self.step
        u, v = (x + 60.0) / 3.7 % 12, (z + 60.0) / 3.7 % 12
        a, b = int(u), int(v)
        fu, fv = u - a, v - b
        fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
        w = self.waves
        n = (w[a % 12, b % 12] * (1 - fu) + w[(a + 1) % 12, b % 12] * fu) * (1 - fv) + (w[a % 12, (b + 1) % 12] * (1 - fu) + w[(a + 1) % 12, (b + 1) % 12] * fu) * fv
        h = self.base * (0.35 + 1.15 * n)
        for cx, cz, much in self.corners:
            h += 0.30 * self.top * much * np.exp(-((x - cx) ** 2 + (z - cz) ** 2) / self.soft)
        off, along = (x - self.end, z) if self.end_x else (z - self.end, x)
        if abs(off) < 1.0:
            h += self.stay * np.exp(-((along - self.mid) / 1.7) ** 2)
        h += 0.34 * self.rough[i % 80, j % 80] * min(self.top / 5.0, 1.0)
        return max(h, 0.30)

    def line(self, i, j, axis):
        """Heights at both ends of a cell along a wall. Masonry breaks in slopes, with a step here
        and there; neighbours agree about where they meet."""
        here = self(i, j)
        k, other = (i, j) if axis == 0 else (j, i)
        ends = []
        for border, beside in ((k, k - 1), (k + 1, k + 1)):
            step = self.rough[(border * 11 + other * 3 + 40) % 80, (other * 7 + axis + 5) % 80]
            ends.append(here if step > 0.25 else (here + (self(beside, j) if axis == 0 else self(i, beside))) / 2)
        return ends


def whole(build, name, lod):
    """Faces of the house as it was, in the dress that hides least."""
    k = Kit(lod, zlib.crc32(name.encode()))
    build(k)
    for P, N, UV, U2, C in zip(k.P, k.N, k.UV, k.U2, k.C):
        code, choice = int(round(U2[0, 0])) % CHOICE, int(round(U2[0, 0])) // CHOICE
        if choice and (choice - 1) % 4:
            continue
        yield P, N.mean(0), UV, code, C[:, :3].mean(0)


def covered(faces, x, z, low):
    """Whether something of the roof is over a point."""
    for P in faces:
        if P[:, 0].min() > x or P[:, 0].max() < x or P[:, 2].min() > z or P[:, 2].max() < z:
            continue
        s = [(P[(i + 1) % len(P), 0] - P[i, 0]) * (z - P[i, 2]) - (P[(i + 1) % len(P), 2] - P[i, 2]) * (x - P[i, 0]) for i in range(len(P))]
        if min(s) >= -1e-6 or max(s) <= 1e-6:
            return True
    return False


def pieces(broken, faces, inside):
    """The walls cut into upright strips, each up to where it broke; only what still stands on
    the ground, by itself or through its neighbours."""
    out, at = [], {}
    for P, n, UV, code, tint in faces:
        if code not in WALLS or abs(n[1]) > 0.2:
            continue
        flat = unit(np.array([n[0], 0.0, n[2]]))
        t = np.cross(UP, flat)
        axis = 0 if abs(t[0]) >= abs(t[2]) else 2
        q0 = np.column_stack([P, UV])
        c = P.mean(0)
        skin = np.ptp(P @ t) > 0.27 and inside(c[0] - flat[0] * 0.7, c[2] - flat[2] * 0.7)
        first, last = broken.cell(P[:, 0].min() + 1e-6, P[:, 2].min() + 1e-6)[axis // 2], broken.cell(P[:, 0].max() - 1e-6, P[:, 2].max() - 1e-6)[axis // 2]
        for s in range(first, last + 1):
            a = broken.o[axis // 2] + s * broken.step
            q = clip(q0, axis, a, True)
            q = clip(q, axis, a + broken.step, False) if q is not None else None
            if q is None:
                continue
            m = q.mean(0)
            i, j = broken.cell(m[0], m[2])
            i, j = (s, j) if axis == 0 else (i, s)
            h0, h1 = broken.line(i, j, axis)
            q = cut(q, h0 + (q[:, axis] - a) / broken.step * (h1 - h0) - q[:, 1])
            if q is None or area(q) < 2e-3:
                continue
            at.setdefault((i, j), []).append(len(out))
            out.append((q, flat, code, tint, axis, (i, j), skin, q[:, 1].min(), q[:, 1].max()))
    held = [p[7] < 0.35 for p in out]
    todo = [n for n, h in enumerate(held) if h]
    while todo:
        p = out[todo.pop()]
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                for n in at.get((p[5][0] + i, p[5][1] + j), ()):
                    if not held[n] and out[n][7] < p[8] + 0.03 and out[n][8] > p[7] - 0.03 and out[n][7] < p[8] - (0.12 if i or j else -0.03):
                        held[n] = True
                        todo.append(n)
    return [p for p, h in zip(out, held) if h]


def stand(k, broken, faces, inside, deep):
    """The walls up to where they broke, with an inside and a thickness."""
    feet = []
    for q, flat, code, tint, axis, (i, j), skin, _, _ in pieces(broken, faces, inside):
        (h0, h1), a = broken.line(i, j, axis), broken.o[axis // 2] + (i if axis == 0 else j) * broken.step
        r = q[:, :3]
        edge = np.abs(h0 + (r[:, axis] - a) / broken.step * (h1 - h0) - r[:, 1]) < 1e-4
        k.face(r, code, uv=q[:, 3:5], tint=tint)
        if not skin:
            continue
        back = r - flat * (THICK if deep else 0.02)
        k.face(back[::-1], "plaster" if deep and code not in (CODE["clapboard"], CODE["planks"]) else code, tint=tint * 0.8, uv=q[::-1, 3:5], ao=0.85)
        if q[:, 1].min() < 0.1:
            feet.append((r.mean(0) * np.array([1, 0, 1]), flat, code, tint))
        if not deep:
            continue
        for e in range(len(r)):
            f = (e + 1) % len(r)
            if edge[e] and edge[f]:
                k.face([r[f], r[e], back[e], back[f]], code, tint=tint * 0.9)
                continue
            for border, step in ((a, -1), (a + broken.step, 1)):
                if abs(r[e, axis] - border) < 1e-4 and abs(r[f, axis] - border) < 1e-4:
                    other = (broken.line(i + step, j, axis) if axis == 0 else broken.line(i, j + step, axis))[1 if step < 0 else 0]
                    y0, y1 = sorted((r[e, 1], r[f, 1]))
                    y0 = max(y0, other)
                    if y1 - y0 > 0.02:
                        x = r[e] * np.array([1, 0, 1])
                        w = [x + UP * y0, x + UP * y1, x + UP * y1 - flat * THICK, x + UP * y0 - flat * THICK]
                        k.face(w if np.cross(w[1] - w[0], w[2] - w[0])[axis] * step > 0 else w[::-1], code, tint=tint * 0.9)
    return feet


def heap(k, lo, hi, inside, rng, step, roofed):
    """The floor between the walls: what came down."""
    nx, nz = int(np.ceil((hi[0] - lo[0]) / step)) + 1, int(np.ceil((hi[2] - lo[2]) / step)) + 1
    X, Z = np.linspace(lo[0], hi[0], nx), np.linspace(lo[2], hi[2], nz)
    high = min(0.16 * hi[1], 1.35)
    m = 0.55
    H = np.full((nx, nz), -0.18)
    for i, x in enumerate(X):
        for j, z in enumerate(Z):
            if all(inside(x + a, z + b) for a, b in ((-m, 0), (m, 0), (0, -m), (0, m))):
                H[i, j] = high * (0.25 + 0.95 * rng.random())
    level = lambda x, z: float(H[np.clip(int(round((x - lo[0]) / (X[1] - X[0]))), 0, nx - 1), np.clip(int(round((z - lo[2]) / (Z[1] - Z[0]))), 0, nz - 1)])
    for i in range(nx - 1):
        for j in range(nz - 1):
            q = [(X[a], H[a, b], Z[b]) for a, b in ((i, j + 1), (i + 1, j + 1), (i + 1, j), (i, j))]
            if max(p[1] for p in q) > 0:
                for tri in ((q[0], q[1], q[2]), (q[0], q[2], q[3])) if (i + j) % 2 else ((q[0], q[1], q[3]), (q[1], q[2], q[3])):
                    k.face(tri, "rubble", uv=[(p[0], p[2]) for p in tri], tint=(0.75, 0.70, 0.66))
    return level, [(x, z) for i, x in enumerate(X) for j, z in enumerate(Z) if H[i, j] > 0]


def fallen(k, build, name, hearth):
    near = k.lod == 0
    faces = list(whole(build, name, 1 if near else 2))
    walls = np.vstack([P for P, n, _, code, _ in faces if code in WALLS and abs(n[1]) < 0.2])
    lo, hi = walls.min(0), np.vstack([f[0] for f in faces]).max(0)
    hi = np.array([walls[:, 0].max(), min(hi[1], walls[:, 1].max() + 1.0), walls[:, 2].max()])
    small = hi[1] < 4.0 or (hi[0] - lo[0]) * (hi[2] - lo[2]) < 24.0
    seed = zlib.crc32(name.encode()) & 0xffff
    rng = np.random.default_rng(seed)
    low = 0.5 * hi[1]
    top = [P for P, n, _, code, _ in faces if n[1] > 0.12 and P[:, 1].mean() > low]
    inside = lambda x, z: covered(top, x, z, low)
    step = (0.62 if near else 1.55) * (0.75 if small else 1.0)
    broken = Broken(lo, hi, step, seed, hearth)
    feet = stand(k, broken, faces, inside, near)
    level, spots = heap(k, lo, hi, inside, rng, (0.95 if near else 2.0) * (0.7 if small else 1.0), True)
    if not spots:
        return
    if hearth:
        # The chimney breast holds that end up.
        x, z = (broken.end, broken.mid) if broken.end_x else (broken.mid, broken.end)
        into = -1.0 if broken.end > 0 else 1.0
        y = min(0.70 * hi[1], 6.6)
        a, b = sorted((broken.end + into * 0.05, broken.end + into * 0.75))
        if broken.end_x:
            k.box(a, b, 0.0, y, z - 0.62, z + 0.62, "WALL", skip="b")
            k.box(a + 0.1, b - 0.06, y, y + 0.35, z - 0.62, z + 0.10, "WALL", skip="b")
        else:
            k.box(x - 0.62, x + 0.62, 0.0, y, a, b, "WALL", skip="b")
            k.box(x - 0.62, x + 0.10, y, y + 0.35, a + 0.1, b - 0.06, "WALL", skip="b")
    # Beams of the roof and the floors, one end on the heap, the other against something.
    ground = (hi[0] - lo[0]) * (hi[2] - lo[2])
    for i in range(int(np.clip(ground / (7.0 if near else 16.0), 3, 16))):
        x, z = spots[rng.integers(len(spots))]
        a, l = rng.uniform(0, 2 * np.pi), rng.uniform(1.6, 4.6) * (0.55 if small else 1.0)
        p = np.array([x, level(x, z) - 0.05, z])
        q = np.array([np.clip(x + l * np.cos(a), lo[0] + 0.4, hi[0] - 0.4), 0.0, np.clip(z + l * np.sin(a), lo[2] + 0.4, hi[2] - 0.4)])
        q[1] = max(level(q[0], q[2]), 0.1) + rng.choice([0.15, 0.5, 1.7]) * rng.uniform(0.6, 1.3) * (0.5 if small else 1.0)
        if np.linalg.norm(q - p) > 0.8:
            k.beam(p, q, 0.17, 0.21, "timber", caps=near)
    # Pieces of the roof that came down in one.
    for i in range(int(np.clip(ground / 15.0, 1, 7))):
        x, z = spots[rng.integers(len(spots))]
        w, d = rng.uniform(0.6, 1.5) * (0.6 if small else 1.0), rng.uniform(0.5, 1.1) * (0.6 if small else 1.0)
        with k.at(x, level(x, z) + 0.28, z, rng.uniform(0, 6.28), rng.uniform(-0.5, 0.5), rng.uniform(-0.45, 0.45)):
            q = [(-w, 0, d), (w, 0, d * 0.8), (w * 0.85, 0, -d), (-w * 0.9, 0, -d * 0.85)]
            k.face(q, "ROOF")
            k.face([(p[0], -0.09, p[2]) for p in q[::-1]], "planks", ao=0.7)
    # Stones that fell outward.
    for i in range(min(len(feet) and int(ground / 3.5), 34) if near else 0):
        c, n, code, tint = feet[rng.integers(len(feet))]
        far = 0.25 + 1.9 * rng.random() ** 1.6
        s = rng.uniform(0.09, 0.27) * (0.7 if small else 1.0)
        p = c + n * far
        with k.at(p[0], s * 0.35, p[2], rng.uniform(0, 6), rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4)):
            k.box(-s, s, -s * 0.6, s * 0.6, -s * 0.7, s * 0.7, code, skip="b", tint=tint)


def maker(module, name, hearth):
    return lambda k: fallen(k, module.ALL[name], name, hearth)


ALL = {f"{name}_fallen": maker(importlib.import_module(g), name, g != "farm" and name != "chapel") for g, names in FROM.items() for name in names}


def main():
    from common import cache_path
    store = cache_path("kit_fallen.pkl")
    done = pickle.load(open(store, "rb")) if os.path.exists(store) else {}
    for name in [n if n.endswith("_fallen") else n + "_fallen" for n in sys.argv[1:]] or list(ALL):
        t = time.time()
        m = done[name] = bake(ALL[name], name, (0.05, 0.2), lods=2, rays=20, reach=4.0)
        print(f"{name:22s} tris {m['count']}  {time.time() - t:.1f} s", flush=True)
    pickle.dump({k: v for k, v in done.items() if k in ALL}, open(store, "wb"))


if __name__ == "__main__":
    main()
