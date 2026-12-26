"""Builds the cars one drives, from the same descriptions as the parked ones (tools/world/kit/cars.py).

  /opt/art/bin/python tools/vehicles/build.py [car_a ...]

For every kind: the body with doors, wheels and lamps as parts, the glass one can look through, the
inside, the same with a tenth of the corners for cars some way off, two plain bodies for far away
(afar.py) and the shape that throws the shadow. Written to
models/vehicles/<name>.res by pack.gd, with the measures the game needs in <name>_shape.tres."""
import os
import sys
import time
import zlib

import numpy as np
from numba import njit, prange

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE, os.path.join(ROOT, "tools", "world", "kit"), os.path.join(ROOT, "tools", "world")]

import afar
import cabin
import cars
import meshpack
from cabin import EYES, FINISH, WHEEL
from cars import DOOR_LEFT, on_the_right
from common import cache_path, write_pack
from kernel import CODE, Kit, _hit, _tree, codes, occlude, tints, weld
from sheets import N, P, Q, T, Sheet, add_to, border, box, inward, join, outline, smooth, split, stamp, wall
from thinning import thin


def thickness(shape, c):
    """Doors are thicker than pillars and roof."""
    def go(p):
        belt = shape.belt_at(np.clip(p[..., 2], shape.belt_at.x[0], shape.belt_at.x[-1]))
        t = np.clip((p[..., 1] - belt + 0.05) / 0.06, 0, 1)
        return 0.070 * (1 - t) + 0.034 * t
    return go


def halves(sheet):
    """A right half and its mirror image, parts named for their side."""
    r = sheet.pick(slice(None))
    r.part = on_the_right(r.part)
    return join(r, sheet.mirrored())


def off_middle(e):
    """Edges in the middle plane are no edges: the other half begins there."""
    return e[~((np.abs(e[:, 0, 0]) < 1e-5) & (np.abs(e[:, 1, 0]) < 1e-5))] if len(e) else e


def turned(e):
    return e[:, ::-1].copy()


class Model:
    """One kind of car, taken apart."""

    def __init__(self, name):
        self.name = name
        self.s = s = cars.finish_spec(cars.SPECS[name]())
        self.c = c = s["cabin"]
        k = self.k = Kit(0, zlib.crc32(name.encode()))
        k.drive = True
        probe = cars.Shape(s["path"], s["width"], s["belt"], s.get("sill", 0.20), s.get("waist", 0.62), s.get("tuck", 0.055), s.get("shoulder", 0.028), s.get("ledge", 0.014), s.get("lean", 0.27), s.get("bend", 0.24), 0)
        self.thick = thickness(probe, c)
        k.thick = self.thick
        cars.car(k, s)
        self.shape = k.shape
        skin = k.skin
        see = (skin.code == CODE["DARKGLASS"]) & np.isin(skin.part, (0, DOOR_LEFT))
        self.glass, self.shell = skin.pick(see), skin.pick(~see)
        c.setdefault("belt_in", float(self.shape.belt_at(c["seat"][2] - 0.2)))
        c.setdefault("dash_top", float(np.interp(self.shape.over(s["screen"][0]), self.shape.s, self.shape.line[:, 1])) + 0.004)
        c.setdefault("floor", self.shape.sill + 0.055)
        c.setdefault("fire", s["screen"][0] - 0.02)
        c.setdefault("screen_top", s["screen"][1])
        self._edges()
        self._inside()

    # --- Edges of doors and windows -----------------------------------------------------------------------

    def _edges(self):
        door = join(self.shell.pick(self.shell.part == DOOR_LEFT), self.glass.pick(self.glass.part == DOOR_LEFT))
        loop = off_middle(outline(door))
        mine, theirs = wall(loop, inward(None), "PAINT"), wall(turned(loop), inward(None), "PAINT")
        mine.part[:] = DOOR_LEFT
        seals = []
        for part in (0, DOOR_LEFT):
            e = off_middle(outline(self.glass.pick(self.glass.part == part)))
            r = wall(e, inward(None), FINISH["soft"], face_out=False, tint=(0.35, 0.35, 0.36))
            r.part[:] = part
            seals.append(r)
        self.shell = join(self.shell, mine, theirs)
        self.seals = join(*seals)

    # --- Inside ---------------------------------------------------------------------------------------------

    def inner_x(self, y, z):
        x = float(self.shape.flank(z, y))
        return x - float(self.thick(np.array([[x, y, z]]))[0]) * 1.02

    def roof_y(self, x, z):
        s = self.shape.over(z)
        return float(self.shape.at(s, x)[1]) - 0.036

    def _inside(self):
        c, shape = self.c, self.shape
        tone, low, cloth, carpet, lining = (np.array(c[q], float) for q in ("tone", "low_tone", "cloth", "carpet", "lining"))
        metal = self.shell.pick(self.shell.metal)
        room, _ = split(metal, box(c["fire"], c["back"], c["floor"] - 0.05, 9.0), (2, 1))
        inner = room.turned_in()
        inner.metal[:] = False
        inner = smooth(inner, 40.0)
        belt = shape.belt_at(np.clip(inner.middle()[:, 2], shape.belt_at.x[0], shape.belt_at.x[-1]))
        low_side = (inner.lane < 0) & (inner.middle()[:, 1] < belt)
        inner.paint(FINISH["lining"], lining)
        inner.code[low_side], inner.tint[low_side] = FINISH["plastic"], tone
        flank = lambda t: (t.lane < 0) & (t.code == FINISH["plastic"])
        zd = self.k.door[:, 0]
        z0, z1 = zd.min() + 0.10, zd.max() - 0.05
        b = c["belt_in"]
        panel = cars.rounded(box(z0, z1, b - 0.30, b - 0.135), 0.03, 2)
        inner = stamp(inner, cars.grown(panel, 0.006), FINISH["soft"], (2, 1), flank, tint=(0.3, 0.3, 0.3))
        inner = stamp(inner, panel, FINISH["cloth"], (2, 1), lambda t: t.lane < 0, tint=cloth)
        inner = stamp(inner, box(zd.min() - 0.05, zd.max() + 0.6, 0.0, b - 0.40), FINISH["plastic"], (2, 1), flank, tint=low)
        inner = thin(inner, 0.002, 12.0, 0.002)
        half_things = join(inner, self.seals, cabin.door_things(c, self.inner_x, tone, DOOR_LEFT, 1, None))
        seat = np.array(c["seat"])
        other = seat * [-1, 1, 1]
        whole = [cabin.dashboard(c, self.inner_x, tone, low), cabin.tunnel(c, self.inner_x, tone, carpet)[0], cabin.pedals(c)[0], cabin.overhead(c, self.roof_y, lining)]
        self.mirror = np.array([0.0, self.roof_y(0.0, c["screen_top"] + 0.02) - 0.085, c["screen_top"] + 0.075])
        dials, self.needles, self.face = cabin.instruments(c, tone)
        wheel, self.rim, self.axis = cabin.steering(c, tone)
        self.pedal, self.lever = cabin.pedals(c)[1], cabin.tunnel(c, self.inner_x, tone, carpet)[1]
        whole += [dials, wheel]
        if c.get("front_bench"):
            whole.append(cabin.bench(seat, *c["front_bench"]))
        else:
            whole += [cabin.front_seat(p, cloth, low) for p in (seat, other)]
        if c.get("rear"):
            (y, z), half, opts = c["rear"]
            whole.append(cabin.bench((0, y, z), half, cloth, **opts))
        whole += c["more"](self, tone, low, cloth, carpet, lining) if c.get("more") else []
        self.cabin = join(halves(half_things), *whole)
        self.seat = seat


# --- Light ------------------------------------------------------------------------------------------------------

@njit(cache=True, parallel=True)
def _sky(tree, O, E, F, at, n, rays):
    """Share of the sky that reaches each point, brighter from above, and light thrown back from the
    ground outside."""
    out = np.zeros(len(at))
    for i in prange(len(at)):
        got, all_ = 0.0, 0.0
        o = at[i] + n[i] * 0.004
        for j in range(len(rays)):
            d = rays[j]
            c = d[0] * n[i, 0] + d[1] * n[i, 1] + d[2] * n[i, 2]
            if c <= 0.02:
                continue
            w = c * (0.55 + 0.45 * d[1])
            all_ += w
            if _hit(tree, O, E, F, o, d, 6.0) >= 6.0:
                got += w
        out[i] = got / max(all_, 1e-6)
    return out


@njit(cache=True, parallel=True)
def _sun(tree, O, E, F, at, n, rays):
    """For four ways the sun may stand, how much of it gets in: points x 4."""
    out = np.zeros((len(at), rays.shape[0]))
    for i in prange(len(at)):
        o = at[i] + n[i] * 0.004
        for k in range(rays.shape[0]):
            got = 0
            for j in range(rays.shape[1]):
                if _hit(tree, O, E, F, o, rays[k, j], 6.0) >= 6.0:
                    got += 1
            out[i, k] = got / rays.shape[1]
    return out


def _triangles(*sheets):
    p = np.concatenate([s.v[:, :, P] for s in sheets])
    a, b, c = p[:, 0], p[:, 1], p[:, 2]
    return _tree(np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c), (a + b + c) / 3), np.ascontiguousarray(a), np.ascontiguousarray(b - a), np.ascontiguousarray(c - a)


def light(sheet, *others):
    """Light at the corners of what is inside: sky, and sun from front, right, behind and left."""
    blockers = _triangles(sheet, *others)
    at = sheet.v[:, :, P].reshape(-1, 3)
    n = sheet.v[:, :, N].reshape(-1, 3)
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    middle = np.repeat(sheet.middle(), 3, 0)
    at = at + (middle - at) * 0.06
    key = np.round(np.column_stack([sheet.v[:, :, P].reshape(-1, 3) * 1000, n * 20])).astype(np.int64)
    _, first, own = np.unique(key, axis=0, return_index=True, return_inverse=True)
    own = own.reshape(-1)
    m = 220
    i = np.arange(m) + 0.5
    phi, y = np.pi * (1 + 5 ** 0.5) * i, 1 - 2 * i / m
    rays = np.column_stack([np.sqrt(1 - y * y) * np.cos(phi), y, np.sqrt(1 - y * y) * np.sin(phi)])
    sky = _sky(*blockers, np.ascontiguousarray(at[first]), np.ascontiguousarray(n[first]), rays)
    suns = []
    for turn in (0.0, 0.5 * np.pi, np.pi, 1.5 * np.pi):
        way = []
        for h in np.radians([18, 30, 42, 54]):
            for off in np.radians([-20, -7, 7, 20]):
                a = turn + off
                way.append((np.sin(a) * np.cos(h), np.sin(h), -np.cos(a) * np.cos(h)))
        suns.append(way)
    sun = _sun(*blockers, np.ascontiguousarray(at[first]), np.ascontiguousarray(n[first]), np.array(suns))
    return sky[own], sun[own]


# --- Hand-over ----------------------------------------------------------------------------------------------------

def surface(sheet, shade, extra=None):
    """Arrays of a sheet for pack.gd, shared corners welded."""
    n = len(sheet) * 3
    v = sheet.v.reshape(-1, 11)
    u2 = np.column_stack([np.repeat(sheet.code + 64 * sheet.part, 3), np.repeat(sheet.par, 3)]).astype(float)
    tint = np.repeat(sheet.tint, 3, 0)
    nn = v[:, N] / np.maximum(np.linalg.norm(v[:, N], axis=1, keepdims=True), 1e-9)
    cols = np.column_stack([tint, shade])
    more = np.zeros((n, 4)) if extra is None else extra
    key = np.round(np.column_stack([v[:, P] * 5000, nn * 200, v[:, T] * 2000, u2 * 10, cols * 255, more * 255]))
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    idx = inv.reshape(-1, 3)[:, ::-1]
    out = meshpack.surface(v[first][:, P], idx, nn[first], v[first][:, T], u2[first], np.clip(np.column_stack([cols[:, :3] * 127.5, cols[:, 3] * 255])[first] + 0.5, 0, 255).astype(np.uint8))
    if extra is not None:
        out["cust"] = np.clip(extra[first] * 255 + 0.5, 0, 255).astype(np.uint8)
    return out


def from_kit(k):
    """What a kit holds, as a sheet."""
    p, n, uv, u2, c, i = k.arrays()
    v = np.zeros((len(i), 3, 11))
    v[:, :, P], v[:, :, N], v[:, :, T] = p[i], n[i], uv[i]
    code = np.round(u2[i[:, 0], 0]).astype(int)
    s = Sheet(v, 0)
    s.code, s.part, s.par, s.tint = code % 64, code // 64, u2[i[:, 0], 1], c[i[:, 0], :3]
    return s, c[i][:, :, 3].reshape(-1)


def shade_of(sheet, others=()):
    """Light on the outside, as the parked cars have it."""
    whole = join(sheet, *others)
    p, n = whole.v[:, :, P].reshape(-1, 3), whole.v[:, :, N].reshape(-1, 3)
    i = np.arange(len(p)).reshape(-1, 3)
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    mid = np.repeat(whole.middle(), 3, 0)
    way = mid - p
    l = np.linalg.norm(way, axis=1, keepdims=True)
    at = p + way * np.minimum(0.5, 0.0733 / np.maximum(l, 1e-6))
    return np.clip(occlude(p, n, i, np.ones(len(i), bool), at, 28, 5.0, True), 0.05, 1)[:len(sheet) * 3]


def plain(name):
    """The shape that throws the shadow: the body from afar, with holes where its windows are."""
    s = cars.finish_spec(cars.SPECS[name](), 1)
    k = Kit(2, 7)
    k.drive = True
    cars.car(k, s)
    skin = k.skin.pick(k.skin.code != CODE["DARKGLASS"])
    loose, _ = from_kit(k)
    whole = join(halves(skin), loose)
    whole.part[(whole.part > 4)] = 0
    whole.paint("RUBBER", (1, 1, 1))
    return whole


# --- Measures ------------------------------------------------------------------------------------------------------

def hull(shape, s):
    """Two solid shapes with few corners: the body up to the windows, and the cabin on it."""
    z0, z1 = float(shape.line[:, 0].min()), float(shape.line[:, 0].max())
    low = []
    top_front, top_rear = s["screen"][0], (s["rear"][1] if s.get("rear") else z1 - 0.05)
    height = lambda z: float(np.interp(shape.over(z), shape.s, shape.line[:, 1]))
    for z in (z0 + 0.03, z0 + 0.30, z0 + 0.85, 0.0, z1 - 0.85, z1 - 0.30, z1 - 0.03):
        end = min(z - z0, z1 - z) < 0.1
        ys = (shape.sill + (0.14 if end else 0.02), 0.5 * (shape.sill + height(z))) + ((min(height(z), float(shape.belt_at(z)) + 0.02),) if not end else (0.62,))
        for y in ys:
            x = float(shape.flank(z, min(y, float(shape.belt_at(z)))))
            low += [(x, y, z), (-x, y, z)]
    high = []
    roof = [z for z in np.linspace(s["screen"][1], s["rear"][0] if s.get("rear") else z1 - 0.12, 3)]
    for z in roof:
        y = height(z)
        x = float(shape.edge_x(shape.over(z)))
        high += [(x, y - 0.05, z), (-x, y - 0.05, z), (x * 0.6, y, z), (-x * 0.6, y, z)]
    for z in (top_front + 0.02, top_rear - 0.02):
        y = float(shape.belt_at(z)) - 0.05
        x = float(shape.flank(z, y)) - 0.02
        high += [(x, y, z), (-x, y, z)]
    if s.get("proud"):
        # A spare wheel behind.
        low += [(x, y, z1 + s["proud"][1] - 0.02) for x in (-0.45, 0.05) for y in (0.76, 1.25)]
    return np.array(low), np.array(high)


def measures(m):
    """What the game must know of the model (CarShape)."""
    s, shape, c = m.s, m.shape, m.c
    half = [cars.wheel_x(shape, s, z) for z in s["axles"]]
    belt = float(shape.belt_at(s["doors"][0][0]))
    z = s["doors"][0][0] - 0.012
    line = lambda y: (-(float(shape.flank(z, y)) - 0.030), y, z)
    y0, y1 = s["front"]["band"]
    lamps = [q for q in s["front"]["lamps"] if q[2] == "head"][0]
    head = shape.at(0.5 * (shape.nose(y0) + shape.nose(y1)), 0.5 * (lamps[0] + min(lamps[1], 0.9)))
    y0, y1 = s["tail"]["band"]
    red = [q for q in s["tail"]["lamps"] if q[2] == "tail"][0]
    tail = shape.at(0.5 * (shape.tail(y0) + shape.tail(y1)), red[0] + 0.08)
    s0, s1 = shape.over(s["screen"][0]), shape.over(s["screen"][1])
    a, b = shape.at(s0, 0.0), shape.at(s1, 0.0)
    up = (b - a) / np.linalg.norm(b - a)
    screen = np.cross(up, (1.0, 0, 0))
    screen = screen if screen[1] > 0 else -screen
    low, high = hull(shape, s)
    whole = np.concatenate([m.shell.v[:, :, P].reshape(-1, 3)])
    over, behind = s.get("proud", (0.0, 0.0))
    size = (2 * whole[:, 0].max(), whole[:, 1].max() + over, whole[:, 2].max() - whole[:, 2].min() + behind)
    exhaust = s.get("exhaust") or (0.45, 0.25)
    bonnet = shape.at(0.5 * (shape.nose(s["front"]["band"][1]) + s0), 0.0)
    return dict(
        model=m.name, size=size, front_axle=s["axles"][0], rear_axle=s["axles"][1], front_half=half[0], rear_half=half[1], wheel_radius=s["wheel"][0], wheel_width=s["wheel"][1],
        hull_low=low, hull_high=high, seat=m.seat, hinge_low=line(shape.sill + 0.16), hinge_top=line(belt - 0.12), door_length=s["doors"][0][1] - s["doors"][0][0],
        head_lamp=head, tail_lamp=tail, exhaust=(exhaust[0], exhaust[1], whole[:, 2].max() + 0.02), bonnet=bonnet, mirror=m.mirror,
        rim=m.rim, rim_axis=m.axis, speed_dial=m.needles[0], revs_dial=m.needles[1] if m.needles[1] is not None else (0, -5, 0), dial_axis=m.face, pedals=m.pedal, lever=m.lever,
        wipers=np.array(m.k.wipers), screen_axis=screen)


def write_measures(name, values):
    def text(v):
        if isinstance(v, str):
            return '&"%s"' % v
        v = np.asarray(v, float)
        if v.ndim == 0:
            return "%.5g" % v
        if v.ndim == 1:
            return "Vector3(%s)" % ", ".join("%.5g" % q for q in v)
        return "PackedVector3Array(%s)" % ", ".join("%.5g" % q for q in v.ravel())
    lines = ["%s = %s" % (k, text(v)) for k, v in values.items()]
    path = os.path.join(ROOT, "models/vehicles", name + "_shape.tres")
    old = open(path).read().split("\n", 1)[0] if os.path.exists(path) else '[gd_resource type="Resource" script_class="CarShape" load_steps=2 format=3]'
    open(path, "w").write(old + '\n\n[ext_resource type="Script" path="res://scripts/vehicles/car_shape.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\n' + "\n".join(lines) + "\n")


def build(name):
    t = time.time()
    m = Model(name)
    loose, _ = from_kit(m.k)
    shell = halves(m.shell)
    body = join(shell, loose)
    glass = halves(m.glass)
    body_shade = shade_of(body, (glass,))
    see_through = body.pick(~np.isin(body.code, [CODE["WIRE"]]))
    sky, sun = light(m.cabin, see_through)
    sky = np.clip(0.10 + 1.05 * sky, 0, 1)
    shadow = plain(name)
    out = {"car": [surface(body, body_shade), surface(m.cabin, sky, sun), surface(glass, np.ones(len(glass) * 3))], "shadow": [surface(shadow, np.ones(len(shadow) * 3))]}
    body2, inside2, glass2 = afar.middle(m, from_kit, halves, off_middle, turned)
    sky, sun = light(inside2, body2.pick(~np.isin(body2.code, [CODE["WIRE"]])))
    out["middle"] = [surface(body2, shade_of(body2, (glass2,))), surface(inside2, np.clip(0.10 + 1.05 * sky, 0, 1), sun), surface(glass2, np.ones(len(glass2) * 3))]
    still, speck = afar.still(name, 1, from_kit), afar.still(name, 2, from_kit)
    out["still"], out["speck"] = [surface(still, shade_of(still))], [surface(speck, shade_of(speck))]
    count = lambda *q: "+".join(str(len(x)) for x in q)
    print(f"{name:8s} near {count(body, m.cabin, glass)}, middle {count(body2, inside2, glass2)}, still {len(still)}, speck {len(speck)}, shadow {len(shadow)} triangles, {time.time() - t:.1f} s", flush=True)
    return m, out


def write(name, meshes, target):
    """meshes: {key: [surface, ...]}, corners may carry four more bytes (`cust`)."""
    arrays, index, at = {}, [], {}
    cols = {k: [] for k in ("pos", "nrm", "uv", "uv2", "col", "cust", "idx")}
    for key, surfaces in meshes.items():
        entry = []
        for s in surfaces:
            rec = {}
            for k in cols:
                a = s.get(k)
                if a is None:
                    continue
                rec[k] = [at.get(k, 0), a.size]
                at[k] = at.get(k, 0) + a.size
                cols[k].append(a.ravel())
            rec["lods"] = []
            for e, i in s["lods"]:
                rec["lods"].append([e, at["idx"], i.size])
                at["idx"] += i.size
                cols["idx"].append(i)
            entry.append(rec)
        index.append([key, entry])
    for k, v in cols.items():
        if v:
            arrays[k] = np.concatenate(v)
    write_pack(cache_path("vehicle_" + name + ".pack"), arrays, dict(meshes=index, target=target), level=3)
    import subprocess
    r = subprocess.run(["godot", "--headless", "--path", ROOT, "-s", "res://tools/vehicles/pack.gd", "--", "vehicle_" + name], capture_output=True, text=True, timeout=600)
    for line in (r.stdout + r.stderr).splitlines():
        if "PACK" in line or "rror:" in line:
            print(line)


def main():
    for name in sys.argv[1:] or cars.SPECS:
        m, meshes = build(name)
        write_measures(name, measures(m))
        write(name, meshes, f"res://models/vehicles/{name}.res")


if __name__ == "__main__":
    main()
