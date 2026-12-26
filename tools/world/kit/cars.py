"""The cars of the valley: saloon, small hatchback, estate, pickup, van and a square utility car, all
of our own design. A dictionary describes each of them; car() makes the model for the parked ones,
at four levels of detail, and, with `drive` set on the kit, the same body in parts for the one that is
driven (tools/vehicles): then a corner's choice says which part it belongs to."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull

from carbody import Shape
from sheets import Sheet, add_to, along, box, circle, edges, grown, join, rounded, smooth, split, stamp, wall
from kernel import CODE
from sheets import P
from thinning import thin

# Parts of a car that move or light up (shaders/vehicles/car_state.gdshaderinc).
BODY, WHEEL, DOOR_LEFT, DOOR_RIGHT, HEAD, TAIL, REVERSE, LEFT, RIGHT, BLUR, WIPER = 0, 1, 5, 6, 7, 8, 9, 10, 11, 18, 22
FLAT = (6, 7)
BLACK = dict(code="paint_metal", tint=(0.045, 0.045, 0.048))
GREY = dict(code="paint_metal", tint=(0.12, 0.12, 0.125))
SILVER = dict(code="paint_metal", tint=(0.44, 0.45, 0.46))
# Coloured glass of lamps: the dark glass of the windows takes the square of a tint.
RED = dict(code="DARKGLASS", tint=(1.95, 0.32, 0.26))
ORANGE = dict(code="DARKGLASS", tint=(1.99, 1.18, 0.20))
WHITE = dict(code="DARKGLASS", tint=(1.99, 1.98, 1.90))


def put(k, part):
    """Triangles from now on belong to a part, if this is the model for driving."""
    k.choice = part if getattr(k, "drive", False) else 0


# --- Wheels ----------------------------------------------------------------------------------------------

def road_wheel(k, x, z, r, w, style, side, part=0):
    """A wheel with a tyre that has shoulders and a rim one can see through. side: 1 right, -1 left."""
    n = (22, 14, 8, 6)[k.lod]
    o, ri = w / 2, r * (0.66 if style != "steel" else 0.62)
    put(k, part)
    with k.at(x, r, z, 0.0, 0.0, -np.pi / 2 * side):
        if k.lod >= 3:
            a = np.arange(n) / n * 2 * np.pi
            k.face([(r * np.sin(q), o * 0.9, r * np.cos(q)) for q in a], "RUBBER", nrm=[(0, 1, 0)] * n)
        elif k.lod == 2:
            k.lathe([(r, -o * 0.8), (r, o * 0.8), (ri, o)], n, "RUBBER")
            k.lathe([(ri, o), (0.0, o * 0.6)], n, SILVER["code"], tint=SILVER["tint"])
        else:
            tyre = [(ri, -o * 0.94), (r * 0.93, -o), (r, -o * 0.70), (r, o * 0.70), (r * 0.965, o * 0.93), (r * 0.90, o), (ri * 1.03, o * 0.95), (ri, o * 0.84)]
            k.lathe(tyre if k.lod == 0 else [tyre[1], tyre[2], tyre[3], tyre[5], tyre[7]], n, "RUBBER")
            _rim(k, ri, o, style, n)
            if part and getattr(k, "drive", False):
                # What is left of the spokes to the eye when the wheel turns fast.
                put(k, part - WHEEL + BLUR)
                tone = SILVER if style != "steel" else dict(code="paint_metal", tint=(0.20, 0.20, 0.21))
                for r0, h0, r1, h1, share in ((0.935, 0.70, 0.70, 0.80, 0.52), (0.70, 0.80, 0.36, 0.90, 0.68)):
                    k.lathe([(ri * r0, o * h0), (ri * r1, o * h1)], n, tone["code"], tint=tuple(share * np.array(tone["tint"])))
    put(k, 0)


def _rim(k, r, o, style, n):
    tone = SILVER if style != "steel" else dict(code="paint_metal", tint=(0.20, 0.20, 0.21))
    # The lip, then the well with the brake in it.
    k.lathe([(r, o * 0.84), (r * 0.965, o * 0.86), (r * 0.93, o * 0.62)], n, tone["code"], tint=tone["tint"])
    if k.lod == 1:
        _flat_rim(k, r, o, style, tone)
        return
    k.lathe([(r * 0.93, o * 0.62), (r * 0.90, -o * 0.1)], n, tone["code"], tint=tuple(0.35 * np.array(tone["tint"])), ao=0.6)
    k.lathe([(r * 0.92, -o * 0.1), (r * 0.80, -o * 0.1), (r * 0.80, o * 0.06), (r * 0.36, o * 0.06)], 16, ["RUBBER", "RUBBER", "galvanised"], ao=0.55)
    count, wide, thin = {"alloy": (5, 0.40, 0.21), "cap": (9, 0.17, 0.13), "steel": (8, 0.26, 0.30)}[style]
    hub, out = r * (0.34 if style != "steel" else 0.46), r * 0.945
    top, rim_top = o * 0.86, o * 0.66
    for i in range(count):
        a = i / count * 2 * np.pi
        d, e = np.array([np.sin(a), 0, np.cos(a)]), np.array([np.cos(a), 0, -np.sin(a)])
        h0, h1 = hub * wide * 1.15, out * thin
        q = [d * hub * 0.9 - e * h0 + [0, top, 0], d * out - e * h1 + [0, rim_top, 0], d * out + e * h1 + [0, rim_top, 0], d * hub * 0.9 + e * h0 + [0, top, 0]]
        lift = np.array([0, 0.004, 0])
        mid0, mid1 = d * hub * 0.9 + [0, top, 0] + lift, d * out + [0, rim_top, 0] + lift
        k.face([q[0], q[1], mid1, mid0], **tone)
        k.face([mid0, mid1, q[2], q[3]], **tone)
        drop = np.array([0, -o * 0.42, 0])
        dark = dict(code=tone["code"], tint=tuple(0.55 * np.array(tone["tint"])))
        k.face([q[1], q[0], q[0] + drop, q[1] + drop], **dark)
        k.face([q[3], q[2], q[2] + drop, q[3] + drop], **dark)
    k.lathe([(hub, o * 0.55), (hub, top * 0.97), (hub * 0.86, top * 1.02), (hub * 0.55, top * 1.02)], 15, tone["code"], tint=tone["tint"])
    k.lathe([(hub * 0.55, top * 1.02), (hub * 0.50, top * 1.10), (0.0, top * 1.12)], 12, "CHROME" if style == "steel" else BLACK["code"], tint=(1, 1, 1) if style == "steel" else BLACK["tint"])
    if style != "cap":
        for i in range(5):
            a = (i + 0.5) / 5 * 2 * np.pi
            k.lathe([(0.011, top * 1.02), (0.009, top * 1.12), (0.0, top * 1.12)], 5, "CHROME", hub * 0.74 * np.sin(a), hub * 0.74 * np.cos(a))


def _flat_rim(k, r, o, style, tone):
    """The same spokes without their depth, before a dark well."""
    k.lathe([(r * 0.94, o * 0.62), (0.0, o * 0.40)], 10, "RUBBER", ao=0.6)
    count, wide, thin = {"alloy": (5, 0.40, 0.21), "cap": (9, 0.17, 0.13), "steel": (8, 0.26, 0.30)}[style]
    hub, out = r * (0.34 if style != "steel" else 0.46), r * 0.95
    top, low = o * 0.84, o * 0.66
    for i in range(count):
        a = i / count * 2 * np.pi
        d, e = np.array([np.sin(a), 0, np.cos(a)]), np.array([np.cos(a), 0, -np.sin(a)])
        h0, h1 = hub * wide * 1.3, out * thin * 1.1
        k.face([d * hub * 0.85 - e * h0 + [0, top, 0], d * out - e * h1 + [0, low, 0], d * out + e * h1 + [0, low, 0], d * hub * 0.85 + e * h0 + [0, top, 0]], **tone)
    k.lathe([(hub, top * 0.98), (0.0, top * 1.08)], 8, tone["code"], tint=tone["tint"])


# --- Flank ------------------------------------------------------------------------------------------------

def pane(shape, z0, z1, low=0.020, margin=0.032, r=0.030):
    """Outline of a side window. z0, z1: its ends, or None where it follows the pillar."""
    zz = np.linspace(shape.rim[:, 0].min(), shape.rim[:, 0].max(), 800)
    room = shape.top(zz) - margin - (shape.belt_at(np.clip(zz, shape.belt_at.x[0], shape.belt_at.x[-1])) + low)
    ok = zz[room > 0.012]
    a, b = ok.min() + 0.02 if z0 is None else z0, ok.max() - 0.02 if z1 is None else z1
    zs = np.linspace(a, b, (9, 5, 3, 3)[shape.lod])
    pts = np.vstack([np.column_stack([zs[[0, -1]], shape.belt_at(zs[[0, -1]]) + low]), np.column_stack([zs, shape.top(zs) - margin])])
    q = pts[ConvexHull(pts).vertices]
    way = lambda i: q[(i + 1) % len(q)] - q[i]
    turn = [abs(np.arctan2(way(i - 1)[0] * way(i)[1] - way(i - 1)[1] * way(i)[0], way(i - 1) @ way(i))) for i in range(len(q))]
    return rounded(q, [r if t > 0.45 else 0.0 for t in turn], 3 if shape.lod == 0 else 1) if shape.lod < 2 else q


def glazing(sheet, q, ax=(2, 1), where=None, lod=0, trim="black"):
    """A pane in its seal: glass, a black strip, and a bright one on better cars. Returns the sheet
    around it and the pane."""
    if lod < 2:
        rim, sheet = split(sheet, grown(q, 0.021 if lod == 0 else 0.018), ax, where)
        if lod == 0 and trim == "chrome":
            bright, rim = _swap(split(rim, grown(q, 0.013), ax))
            sheet = join(sheet, bright.paint("CHROME"))
        glass, rim = split(rim, q, ax)
        sheet = join(sheet, rim.paint(**dict(code="RUBBER")))
    else:
        glass, sheet = split(sheet, q, ax, where)
    return sheet, glass.paint("DARKGLASS")


def _swap(pair):
    return pair[1], pair[0]


def gap(sheet, q, ax=(2, 1), where=None, wide=0.0065):
    """The dark line between two panels. Returns the sheet and what lies inside the line."""
    a, sheet = split(sheet, grown(q, wide / 2), ax, where)
    inner, line = split(a, grown(q, -wide / 2), ax)
    return join(sheet, line.paint("RUBBER")), inner


def arch(sheet, z, y, r, lod):
    """A wheel arch: the hole, a lip bent outward round it, and the edge turned in."""
    n = (30, 14, 8, 6)[lod]
    a = np.linspace(0, np.pi, n // 2 + 1)
    hole = lambda R: np.vstack([np.column_stack([z + R * np.cos(a), y + R * np.sin(a)]), [(z - R, y - 0.5), (z + R, y - 0.5)]])
    if lod >= 2:
        return split(sheet, hole(r))[1]
    ring, rest = split(sheet, hole(r + 0.034))
    ring = split(ring, hole(r))[1]
    if lod == 0:
        far = np.hypot(ring.v[:, :, 2] - z, np.maximum(ring.v[:, :, 1] - y, 0.0))
        ring.v[:, :, 0] += 0.009 * np.clip((r + 0.034 - far) / 0.034, 0, 1) ** 0.7
        smooth(ring, 50.0)
    lip = wall(edges(ring, hole(r)), along((-0.05, 0.0, 0.0)), "paint_metal", tint=(0.03, 0.03, 0.03))
    return join(rest, ring, lip)


def raised(sheet, q, ax, by, where=None, slope=0.004, **kw):
    """A piece that stands proud of the body: a moulding, a bumper's end. `by`: metres along x."""
    a, rest = split(sheet, q, ax, where)
    if not len(a):
        return rest
    side = wall(edges(a, q, ax), along((by, 0.0, 0.0)), face_out=False, **kw)
    a.v[:, :, 0] += by
    a.paint(**kw)
    return join(rest, a, side)


def recess(band, q, depth, wall_kw, back_kw, ax=FLAT, way=(0.0, 0.0, 1.0)):
    """A piece of the nose or tail set back into the body: grille, lamps."""
    a, rest = split(band, q, ax)
    to = np.array(way) * depth
    walls = wall(edges(a, q, ax), along(to), face_out=False, **wall_kw)
    a.v[:, :, P] += to
    a.paint(**back_kw)
    return join(rest, walls, a), a


def liner(k, x, z, r, yc, low, depth=0.36):
    """The dark well behind a wheel."""
    n = (10, 6, 4, 4)[k.lod]
    a = np.linspace(0, np.pi, n + 1)
    for s in (-1, 1):
        ring = [(z + r * np.cos(q), yc + r * np.sin(q)) for q in a]
        ring = [(z + r, low)] + ring + [(z - r, low)]
        for (z0, y0), (z1, y1) in zip(ring[:-1], ring[1:]):
            q = [(s * x, y0, z0), (s * (x - depth), y0, z0), (s * (x - depth), y1, z1), (s * x, y1, z1)]
            k.face(q if s > 0 else q[::-1], "RUBBER", ao=0.4)
        pts = [(s * (x - depth), y, zz) for zz, y in ring]
        k.face(pts[::-1] if s > 0 else pts, "RUBBER", ao=0.4)


# --- One car ----------------------------------------------------------------------------------------------------

def car(k, s, wheels=True):
    """Builds a car from its description."""
    lod = k.lod
    drive = getattr(k, "drive", False)
    shape = Shape(s["path"], s["width"], s["belt"], s.get("sill", 0.20), s.get("waist", 0.62), s.get("tuck", 0.055), s.get("shoulder", 0.028), s.get("ledge", 0.014), s.get("lean", 0.27), s.get("bend", 0.24), lod)
    k.shape = shape
    flank, band = shape.sheets(getattr(k, "thick", None))
    glass = []
    wr = s["wheel"][0]
    R = wr + s.get("clear", 0.052)
    trim = s.get("trim", "black")
    # Windows first: everything else is cut from what is left.
    # Far away the side windows are one dark band.
    for w in s["windows"] if lod < 3 else [(s["windows"][0][0], s["windows"][-1][1])]:
        q = pane(shape, *w)
        flank, g = glazing(flank, q, lod=lod, trim=trim)
        if lod == 0 and not drive:
            g = _seat(g, q, shape)
        glass.append(g)
    if lod < 3:
        for z in s["axles"]:
            if s.get("flare") and lod < 2:
                flank = stamp(flank, circle(z, wr + 0.012, R + s["flare"], 30 if lod == 0 else 14), **BLACK)
            flank = arch(flank, z, wr + 0.012, R, lod)
    # The lower edge is black plastic or painted dark against stones.
    if lod < 2 and s.get("skirt", 0.075):
        z0, z1 = float(shape.rim[:, 0].min()) - 0.1, float(shape.rim[:, 0].max()) + 0.1
        flank = stamp(flank, box(z0, z1, shape.sill - 0.2, shape.sill + s["skirt"] if s.get("skirt") else shape.sill + 0.075), BLACK["code"], tint=BLACK["tint"])
    band = _face_front(k, shape, band, s, glass)
    band = _face_rear(k, shape, band, s, glass)
    if lod < 2:
        flank = _bumper_ends(shape, flank, s)
        flank = _moulding(shape, flank, s, R)
    flank = _doors(k, shape, flank, s, glass, drive)
    if lod == 0:
        band = _gutter(shape, band, s)
        band = _lids(shape, band, s)
    if s.get("special"):
        band = s["special"](k, shape, band, s, glass)
    skin = join(flank, band, *glass)
    if lod < 3:
        skin = thin(skin, *((0.0011, 8.0, 0.0012), (0.004, 14.0, 0.005), (0.03, 40.0, 0.05))[lod])
        if lod:
            skin = even(skin)
    k.skin = skin
    if not drive:
        add_to(k, skin)
    if lod < 3:
        for z in s["axles"]:
            liner(k, float(shape.flank(z, wr)) - 0.02, z, R + 0.006, wr + 0.012, shape.sill + 0.01, min(0.36, float(shape.flank(z, wr)) - 0.3))
    if lod < 2:
        _small_things(k, shape, s)
    if lod < 2 or drive:
        _underside(k, shape, s, R)
    if wheels:
        for a, z in enumerate(s["axles"]):
            for b, side in enumerate((-1, 1)):
                road_wheel(k, side * wheel_x(shape, s, z), z, wr, s["wheel"][1], s["wheel"][2], side, WHEEL + a * 2 + b)
    if s.get("extra"):
        s["extra"](k, shape, s)


def even(sheet):
    """Lamps, grilles and seals get one normal each. With so few corners a curved one would show its
    triangles as a zigzag in whatever it mirrors."""
    small = np.isin(sheet.code, [CODE["GLASS"], CODE["RUBBER"]]) | ((sheet.code == CODE["DARKGLASS"]) & (np.ptp(sheet.tint, axis=1) > 0.05))
    who = np.nonzero(small)[0]
    if not len(who):
        return sheet
    look = np.column_stack([sheet.code, np.round(sheet.tint * 100), sheet.part])[who]
    _, finish = np.unique(look, axis=0, return_inverse=True)
    corner = np.column_stack([np.repeat(finish.reshape(-1), 3), np.round(sheet.v[who][:, :, P].reshape(-1, 3) * 2000)])
    _, own = np.unique(corner, axis=0, return_inverse=True)
    tri = own.reshape(-1, 3)
    n = own.max() + 1
    links = coo_matrix((np.ones(len(tri) * 2), (np.concatenate([tri[:, 0], tri[:, 1]]), np.concatenate([tri[:, 1], tri[:, 2]]))), (n, n))
    piece = connected_components(links, directed=False)[1][tri[:, 0]]
    face, area = sheet.normal()[who], sheet.area()[who]
    for i in np.unique(piece):
        its = piece == i
        mean = (face[its] * area[its, None]).sum(0)
        length = np.linalg.norm(mean)
        if length > 1e-9 and (face[its] @ (mean / length)).min() > 0.80:
            sheet.v[np.ix_(who[its], range(3), range(3, 6))] = mean / length
    return sheet


def wheel_x(shape, s, z):
    """Middle of the tyre: just inside of the body."""
    return float(shape.flank(z, s["wheel"][0] + 0.1)) - 0.012 - s["wheel"][1] / 2


def on_the_right(part):
    """Indicators and doors carry another number on the right."""
    return np.where(part == LEFT, RIGHT, np.where(part == DOOR_LEFT, DOOR_RIGHT, part))


def _seat(g, q, shape):
    """What one sees of the seats through the dark glass."""
    z0, z1 = q[:, 0].min(), q[:, 0].max()
    if z1 - z0 < 0.45:
        return g
    z, y0, y1 = z1 - 0.25, q[:, 1].min() - 0.05, q[:, 1].max() - 0.035
    for form in ([(0.17, 0.0), (0.155, 0.60), (0.10, 0.70), (-0.03, 0.70), (-0.11, 0.60), (-0.16, 0.0)], [(0.115, 0.76), (0.10, 0.98), (0.02, 1.0), (-0.02, 0.97), (-0.025, 0.76)]):
        g = stamp(g, rounded([(z + a, y0 + b * (y1 - y0)) for a, b in form], 0.02, 1), "DARKGLASS", tint=(1.7, 1.6, 1.5))
    return g


def _doors(k, shape, flank, s, glass, drive):
    """Gaps round the doors; for the car one drives the front door is a part of its own."""
    if k.lod:
        return flank
    done = []
    for i, d in enumerate(s["doors"]):
        z0, z1, low = d[:3]
        back = d[3] if len(d) > 3 else 0.0
        z2 = z1 + back * (1.2 - low)
        q = rounded([(z0, low), (z1, low), (z2, 1.2), (z2, 9.0), (z0, 9.0)], [0.05, 0.05, 0, 0, 0], 3)
        flank, inner = gap(flank, q)
        if i == 0 and drive:
            k.door = grown(q, -0.00325)
            inner.part[:] = DOOR_LEFT
            a, rest = split(glass[0], k.door)
            a.part[:] = DOOR_LEFT
            glass[0] = join(a, rest)
        done.append(inner)
    return join(flank, *done)


def _bumper_ends(shape, flank, s):
    """The bumpers reach round the corners as far as the wheels."""
    b = s["bumper"]
    R = s["wheel"][0] + s.get("clear", 0.052)
    for z, end, top in ((s["axles"][0], -1, shape.nose(b["front"][1])), (s["axles"][1], 1, shape.tail(b["rear"][1]))):
        y = float(np.interp(top, shape.s, shape.rim[:, 1]))
        z0, z1 = z + end * (R + 0.075), end * 9.0
        q = box(min(z0, z1), max(z0, z1), y - 1.0, y)
        flank = stamp(flank, q, **b["finish"])
        if shape.lod == 0:
            flank = stamp(flank, box(*sorted((z0, z0 - end * 0.006)), y - 1.0, y), "RUBBER")
    return flank


def _moulding(shape, flank, s, R):
    m = s.get("moulding")
    if not m:
        return flank
    y, h, finish = m
    f, r = s["axles"]
    z0, z1 = f + R + 0.05, r - R - 0.05
    return raised(flank, rounded(box(z0, z1, y - h / 2, y + h / 2), 0.012, 1), (2, 1), 0.007, **finish)


# --- Nose and tail -----------------------------------------------------------------------------------------------

def _slab(shape, s0, s1, x0, x1, r=0.0, n=2):
    q = box(x0, x1, min(s0, s1), max(s0, s1))
    return rounded(q, r, n) if r else q


def _screen(shape, s0, s1, pillar, r, bow, n):
    """Outline of a screen on the band: its lower edge follows the bow of the body."""
    a, b = float(shape.edge_x(s0)) - pillar, float(shape.edge_x(s1)) - pillar
    return rounded([(-a, s0), (a, s0), (b, s1), (-b, s1)] if s0 < s1 else [(-b, s1), (b, s1), (a, s0), (-a, s0)], r, n)


def _face_front(k, shape, band, s, glass):
    lod = k.lod
    b, f = s["bumper"], s["front"]
    n = (3, 1, 0, 0)[lod]
    trim = s.get("trim", "black")
    s0, s1 = shape.over(s["screen"][0]), shape.over(s["screen"][1])
    q = _screen(shape, s0, s1, s.get("pillar", 0.030), 0.07, 0.0, n)
    band, g = glazing(band, q, FLAT, lod=lod, trim=trim)
    glass.append(g)
    if lod == 0:
        # The grey strip between bonnet and screen, where the wipers live.
        band = stamp(band, _slab(shape, s0 - 0.095, s0 - 0.018, -9, 9), ax=FLAT, where=lambda t: t.code == 37, **BLACK)
    if lod >= 3:
        return band
    top = shape.nose(b["front"][1])
    if lod < 3:
        band = stamp(band, _slab(shape, -1.0, top, -9, 9), ax=FLAT, **b["finish"])
        if b.get("lip") and lod < 2:
            band = stamp(band, _slab(shape, top - 0.012, top, -9, 9), ax=FLAT, **BLACK)
    y0, y1 = f["band"]
    lo, hi = shape.nose(y0), shape.nose(y1)
    if f.get("grille"):
        w, finish, bars = f["grille"]
        q = _slab(shape, lo + 0.004, hi - 0.004, -w, w, 0.012, n)
        if lod == 0:
            band, back = recess(band, q, 0.035, BLACK, dict(code="RUBBER"))
            _slats(k, shape, lo, hi, w, bars, finish)
        else:
            band = stamp(band, q, "RUBBER", FLAT)
    for x0, x1, kind in f["lamps"]:
        q = _slab(shape, lo + 0.004, hi - 0.004, x0, x1, 0.014 if x1 < 2 else 0.0, n)
        if kind == "head":
            if lod == 0:
                band, _ = recess(band, q, 0.040, SILVER, dict(code="paint_metal", tint=(0.20, 0.20, 0.21)))
                _bowls(k, shape, lo, hi, x0, x1, f.get("bowls", 1))
            else:
                band = stamp(band, q, "GLASS", FLAT, tint=(0.05, 0.05, 0.0), par=9)
        else:
            band = _lamp(band, q, ORANGE, LEFT, k)
    # Lower grille and fog lamps in the bumper.
    if lod == 0:
        for x0, x1, a, c in f.get("mouths", ()):
            band, _ = recess(band, _slab(shape, shape.nose(a), shape.nose(c), x0, x1, 0.02, 2), 0.05, BLACK, dict(code="RUBBER"))
    return band


def _lamp(band, q, finish, part, k):
    a, rest = split(band, q, FLAT)
    a.paint(**finish)
    if getattr(k, "drive", False):
        a.part[:] = part
    return join(a, rest)


def _slats(k, shape, lo, hi, w, bars, finish):
    for i in range(bars):
        t = lo + (hi - lo) * (i + 1) / (bars + 1)
        pts = [shape.at(t, x, -0.008) for x in np.linspace(-w, w, 7)]
        for a, b in zip(pts[:-1], pts[1:]):
            k.beam(a, b, 0.012, 0.010, caps=False, **finish)
    for x in (-0.34 * w, 0.34 * w):
        k.beam(shape.at(lo, x, -0.016), shape.at(hi, x, -0.016), 0.012, 0.010, caps=False, up=np.array([0, 0, 1.0]), **BLACK)


def _bowls(k, shape, lo, hi, x0, x1, count):
    """Reflectors behind the glass of a head lamp."""
    r = (hi - lo) * 0.40
    drive = getattr(k, "drive", False)
    for i in range(count):
        x = x0 + (x1 - x0) * (i + 0.5) / count
        for side in (-1, 1):
            p = shape.at((lo + hi) / 2, x)
            with k.at(side * p[0], p[1], p[2] + 0.034, 0, -np.pi / 2, 0):
                put(k, HEAD)
                k.lathe([(r * 1.12, 0.0), (r * 1.06, 0.026), (r, 0.022), (r * 0.70, 0.006), (r * 0.36, 0.002)], 16, "CHROME")
                k.lathe([(r * 0.36, 0.002), (r * 0.30, 0.018), (0.0, 0.026)], 10, "GLASS", tint=(0.05, 0.05, 0.0), par=9)
                put(k, 0)


def _face_rear(k, shape, band, s, glass):
    lod = k.lod
    b, t = s["bumper"], s["tail"]
    n = (3, 1, 0, 0)[lod]
    if s.get("rear"):
        s0, s1 = shape.over(s["rear"][0]), (shape.over(s["rear"][1]) if s["rear"][1] < 1.9 or not t.get("steep") else shape.tail(t["steep"]))
        q = _screen(shape, s1, s0, s.get("rear_pillar", 0.05), 0.06, 0.0, n)
        band, g = glazing(band, q, FLAT, lod=lod, trim=s.get("trim", "black"))
        glass.append(g)
    if lod >= 3:
        return band
    low = shape.tail(b["rear"][1])
    band = stamp(band, _slab(shape, low, 99.0, -9, 9), ax=FLAT, **b["finish"])
    y0, y1 = t["band"]
    hi, lo = shape.tail(y1), shape.tail(y0)
    if t.get("lamps"):
        x0 = min(a for a, _, _ in t["lamps"])
        if lod == 0:
            band = stamp(band, _slab(shape, hi, lo, x0 - 0.004, 9.0, 0.0), "RUBBER", FLAT)
        for a, c, kind in t["lamps"]:
            finish, part = {"tail": (RED, TAIL), "reverse": (WHITE, REVERSE), "turn": (ORANGE, LEFT)}[kind]
            e = 0.004 if lod == 0 else 0.0
            band = _lamp(band, _slab(shape, hi + e, lo - e, a + e, c - e, 0.0), finish, part, k)
        for a, c, y0, y1, kind in t.get("more", ()):
            finish, part = {"reverse": (WHITE, REVERSE), "turn": (ORANGE, LEFT)}[kind]
            band = _lamp(band, _slab(shape, shape.tail(y1), shape.tail(y0), a + 0.004, c - 0.004, 0.0), finish, part, k)
    return band


def _gutter(shape, band, s):
    """Where roof and side windows meet runs a dark seal, down both pillars."""
    s0, s1 = shape.over(s["screen"][0] + 0.02), shape.over(s["gutter"]) if "gutter" in s else shape.over(s["rear"][1] - 0.04)
    a, rest = split(band, _slab(shape, s0, s1, -9, 9), FLAT, lambda t: t.lane == 0)
    return join(a.paint("RUBBER"), rest)


def _lids(shape, band, s):
    """Gaps round bonnet and boot lid."""
    for lid in s.get("lids", ()):
        s0, s1, m = lid
        ss = np.linspace(s0, s1, 7)
        x = shape.edge_x(ss) - m
        pts = np.vstack([np.column_stack([x, ss]), np.column_stack([-x, ss])])
        q = pts[ConvexHull(pts).vertices]
        band, inner = gap(band, rounded(q, 0.05, 2), FLAT, wide=0.007)
        band = join(band, inner)
    return band


# --- Loose parts ---------------------------------------------------------------------------------------------------

def _small_things(k, shape, s):
    lod = k.lod
    b = s["bumper"]
    # Number plates.
    for side, at in ((-1, s["plates"][0]), (1, s["plates"][1])):
        c = shape.at(at, 0.0, 0.006)
        m = np.array([0.0, np.interp(at, shape.s, shape.out[:, 1]), np.interp(at, shape.s, shape.out[:, 0])])
        m = m / np.linalg.norm(m)
        up = np.cross(np.array([1.0, 0, 0]), m)
        up = up if up[1] > 0 else -up
        w, h = np.array([0.26 * -side * -1, 0, 0]), up * 0.057
        w = np.array([0.26, 0, 0]) * (1 if side > 0 else -1)
        q = [c - w - h, c + w - h, c + w + h, c - w + h]
        k.face(q, "PLATE", uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
        if lod == 0:
            for a, d in zip(q, q[1:] + q[:1]):
                k.face([d, a, a - m * 0.03, d - m * 0.03], **BLACK)
    # Mirrors on the front doors.
    z = s.get("mirror", s["screen"][0] + 0.32)
    y = float(shape.belt_at(z)) + 0.075
    x = float(shape.flank(z, y - 0.05))
    for side in (-1, 1):
        put(k, DOOR_LEFT if side < 0 else DOOR_RIGHT)
        _mirror(k, side, x, y, z, s.get("mirror_finish", BLACK))
        put(k, 0)
    if lod:
        return
    # Handles.
    for i, d in enumerate(s["doors"]):
        z1 = d[1] + (d[3] if len(d) > 3 else 0.0) * 0.5
        zc = z1 - 0.115
        yb = float(shape.belt_at(zc)) - 0.095
        for side in (-1, 1):
            if i == 0:
                put(k, DOOR_LEFT if side < 0 else DOOR_RIGHT)
            x = float(shape.flank(zc, yb))
            f = s.get("handle", BLACK)
            pts = [(x - 0.004, yb - 0.016, zc - 0.075), (x + 0.020, yb - 0.010, zc - 0.066), (x + 0.020, yb + 0.012, zc - 0.066), (x - 0.004, yb + 0.018, zc - 0.075)]
            end = [(p[0], p[1], 2 * zc - p[2]) for p in pts]
            for a in range(3):
                q = [pts[a], end[a], end[a + 1], pts[a + 1]]
                q = [(side * p[0], p[1], p[2]) for p in q]
                k.face(q[::-1] if side > 0 else q, **f)
            for e in (pts, end[::-1]):
                q = [(side * p[0], p[1], p[2]) for p in e]
                k.face(q[::-1] if side < 0 else q, **f)
            put(k, 0)
    # Wipers, aerial, exhaust.
    s0 = shape.over(s["screen"][0])
    k.wipers = []
    for i, (x, l) in enumerate(((-0.50, 0.46), (0.06, 0.44))):
        a, c = shape.at(s0 - 0.035, x, 0.018), shape.at(s0 + 0.035, x + l * 0.45, 0.014)
        e, g = shape.at(s0 + 0.012, x + 0.10, 0.013), shape.at(s0 + 0.045, x + l + 0.06, 0.013)
        put(k, WIPER + i)
        k.beam(a, c, 0.016, 0.010, caps=False, **BLACK)
        k.beam(e, g, 0.012, 0.014, "RUBBER", caps=False)
        put(k, 0)
        k.wipers.append(a)
    if s.get("exhaust"):
        x, y = s["exhaust"]
        z = float(shape.line[-1, 0])
        k.tube([(x, y, z - 0.25), (x, y, z + 0.10)], 0.024, 8, "galvanised", tint=(0.45, 0.44, 0.42))
        k.face([(x + 0.021 * np.cos(a), y + 0.021 * np.sin(a), z + 0.099) for a in np.arange(8) / 8 * 2 * np.pi], "RUBBER")


def _mirror(k, side, x, y, z, finish):
    """Housing with a rounded front and the glass behind."""
    f = lambda px, py, pz: (side * (x + px), y + py, z + pz)
    if k.lod:
        k.box(min(side * x, side * (x + 0.19)), max(side * x, side * (x + 0.19)), y - 0.055, y + 0.06, z - 0.07, z + 0.02, **finish)
        return
    k.beam(f(-0.03, -0.035, -0.02), f(0.06, -0.02, -0.02), 0.055, 0.035, caps=False, **finish)
    ring = [(0.035, -0.055), (0.165, -0.050), (0.190, -0.030), (0.195, 0.035), (0.175, 0.060), (0.045, 0.062), (0.030, 0.045), (0.028, -0.040)]
    c = np.mean(ring, 0)
    rows = []
    for t, pz in ((1.0, 0.030), (1.03, 0.0), (0.92, -0.045), (0.58, -0.078)):
        rows.append([f(*(c + (np.array(q) - c) * t), pz + 0.02 * (q[0] - 0.03) / 0.16) for q in ring])
    for a, b in zip(rows[:-1], rows[1:]):
        for i in range(8):
            j = (i + 1) % 8
            q = [a[i], a[j], b[j], b[i]]
            k.face(q[::-1] if side > 0 else q, **finish)
    k.face(rows[-1] if side < 0 else rows[-1][::-1], **finish)
    edge = [f(*(c + (np.array(q) - c) * 0.90), 0.031 + 0.02 * (q[0] - 0.03) / 0.16) for q in ring]
    for i in range(8):
        j = (i + 1) % 8
        q = [rows[0][i], edge[i], edge[j], rows[0][j]]
        k.face(q[::-1] if side > 0 else q, "RUBBER")
    k.face(edge[::-1] if side < 0 else edge, "CHROME")


def _underside(k, shape, s, R):
    """A closed bottom: a car can end on its roof."""
    y = shape.sill + 0.03
    z = sorted([float(shape.rim[0, 0]), s["axles"][0] - R, s["axles"][0] + R, s["axles"][1] - R, s["axles"][1] + R, float(shape.rim[-1, 0])])
    for a, b in ((z[0], z[1]), (z[1], z[2]), (z[2], z[3]), (z[3], z[4]), (z[4], z[5])):
        well = (a, b) in ((z[1], z[2]), (z[3], z[4]))
        x = [float(shape.flank(q, y)) - 0.012 for q in (a, b)]
        if well:
            x = [min(q, wheel_x(shape, s, (a + b) / 2) - s["wheel"][1] / 2 - 0.06) for q in x]
        k.face([(-x[0], y, a), (x[0], y, a), (x[1], y, b), (-x[1], y, b)], "RUBBER", ao=0.5)
    if k.lod == 0 and getattr(k, "drive", False):
        # Exhaust, sills and the tank, for whoever turns it over.
        k.tube([(0.18, y - 0.03, z[1]), (0.18, y - 0.04, z[2] + 0.2), (0.24, y - 0.04, z[3]), (s["exhaust"][0] if s.get("exhaust") else 0.24, y - 0.02, z[5] - 0.1)], 0.028, 6, "rust")
        k.box(-0.14, 0.14, y - 0.06, y, z[3] - 0.45, z[3] - 0.05, "galvanised", skip="t", tint=(0.4, 0.4, 0.4))


# --- The kinds -----------------------------------------------------------------------------------------------------

def saloon():
    """A plain four-door saloon of the early nineties."""
    path = [(-2.03, 0.215, 0.0, 0.05, 0.05), (-2.135, 0.255, 0.05, 0.05, 0.07), (-2.175, 0.475, 0.03, 0.045, 0.075), (-2.105, 0.505, 0.015, 0.045, 0.075), (-2.075, 0.695, 0.05, 0.05, 0.065, 0.018),
            (-1.03, 0.915, 0.07, 0.045, 0.055), (-0.30, 1.375, 0.15, 0.040, 0.040, 0.030), (0.66, 1.375, 0.18, 0.045, 0.030, 0.006), (1.30, 0.985, 0.10, 0.050, 0.040, 0.010), (2.03, 0.945, 0.05, 0.050, 0.045),
            (2.10, 0.545, 0.02, 0.050, 0.060), (2.165, 0.520, 0.025, 0.045, 0.065), (2.15, 0.275, 0.06, 0.050, 0.060), (2.03, 0.225, 0.0, 0.05, 0.05)]
    s = dict(path=path, width=[(-2.20, 0.735), (-2.05, 0.785), (-1.70, 0.838), (-0.9, 0.860), (0.7, 0.860), (1.6, 0.840), (2.0, 0.800), (2.20, 0.750)], belt=[(-2.2, 0.90), (-1.0, 0.900), (0.2, 0.930), (1.3, 0.950), (2.2, 0.950)],
             axles=(-1.36, 1.28), wheel=(0.31, 0.19, "cap"), windows=[(None, 0.105), (0.195, None)], doors=[(-0.90, 0.15, 0.285), (0.15, 0.885, 0.285, 0.10)], screen=(-1.00, -0.335), rear=(0.72, 1.285), trim="chrome",
             bumper=dict(front=(0.24, 0.492), rear=(0.26, 0.532), finish=GREY), front=dict(band=(0.525, 0.665), grille=(0.33, dict(code="CHROME"), 4), lamps=[(0.375, 0.665, "head"), (0.675, 9.0, "turn")], bowls=2, mouths=[(-0.40, 0.40, 0.29, 0.36)]),
             tail=dict(band=(0.665, 0.855), lamps=[(0.40, 0.475, "reverse"), (0.475, 0.56, "turn"), (0.56, 9.0, "tail")]), moulding=(0.545, 0.045, GREY), exhaust=(0.45, 0.235))
    s["boot"] = (1.40, 0.575)
    s["cabin"] = dict(seat=(-0.36, 0.50, 0.02), back=1.22, floor_end=0.62, rear=((0.475, 0.80), 0.66, dict(back=0.46)), tone=(0.115, 0.115, 0.125), low_tone=(0.075, 0.075, 0.08), cloth=(0.16, 0.165, 0.19), carpet=(0.085, 0.085, 0.095), lining=(0.50, 0.49, 0.46))
    return s


def hatchback():
    """A small three-door car, tall for its length."""
    path = [(-1.72, 0.215, 0.0, 0.05, 0.05), (-1.825, 0.255, 0.05, 0.05, 0.08), (-1.865, 0.470, 0.03, 0.045, 0.085), (-1.800, 0.500, 0.015, 0.045, 0.085), (-1.765, 0.700, 0.06, 0.05, 0.075, 0.016),
            (-0.955, 0.940, 0.07, 0.045, 0.055), (-0.275, 1.415, 0.15, 0.040, 0.040, 0.026), (1.02, 1.415, 0.12, 0.045, 0.030, 0.010), (1.545, 0.955, 0.06, 0.050, 0.045, 0.016),
            (1.700, 0.560, 0.03, 0.050, 0.065, 0.010), (1.790, 0.530, 0.03, 0.045, 0.075), (1.785, 0.275, 0.06, 0.050, 0.070), (1.67, 0.225, 0.0, 0.05, 0.05)]
    s = dict(path=path, width=[(-1.90, 0.700), (-1.75, 0.752), (-1.40, 0.808), (-0.7, 0.830), (0.7, 0.830), (1.3, 0.812), (1.65, 0.775), (1.82, 0.720)], belt=[(-1.9, 0.90), (-0.9, 0.915), (0.3, 0.945), (1.2, 0.985), (1.82, 0.985)],
             axles=(-1.18, 1.14), wheel=(0.29, 0.175, "steel"), windows=[(None, 0.30), (0.40, None)], doors=[(-0.83, 0.345, 0.285)], screen=(-0.925, -0.305), rear=(1.075, 1.505), rear_pillar=0.07, trim="black",
             bumper=dict(front=(0.24, 0.487), rear=(0.26, 0.545), finish=BLACK), front=dict(band=(0.525, 0.672), grille=(0.27, BLACK, 3), lamps=[(0.33, 0.585, "head"), (0.595, 9.0, "turn")], bowls=1, mouths=[(-0.34, 0.34, 0.285, 0.355)]),
             tail=dict(band=(0.615, 0.875), lamps=[(0.49, 9.0, "tail")], more=[(0.49, 9.0, 0.735, 0.79, "turn"), (0.49, 0.60, 0.615, 0.665, "reverse")]), moulding=(0.545, 0.05, BLACK), exhaust=(-0.42, 0.235), mirror=-0.60)
    s["boot"] = (1.045, 0.60)
    s["cabin"] = dict(seat=(-0.34, 0.545, -0.02), back=1.50, floor_end=0.62, rear=((0.52, 0.72), 0.62, dict(back=0.44)), tone=(0.10, 0.10, 0.105), low_tone=(0.13, 0.13, 0.14), cloth=(0.13, 0.15, 0.22), carpet=(0.07, 0.07, 0.075), lining=(0.52, 0.51, 0.48))
    return s


def estate():
    """A long family estate with rails on its roof."""
    path = [(-2.10, 0.225, 0.0, 0.05, 0.05), (-2.21, 0.265, 0.05, 0.05, 0.075), (-2.255, 0.490, 0.03, 0.045, 0.080), (-2.185, 0.520, 0.015, 0.045, 0.080), (-2.150, 0.710, 0.05, 0.05, 0.070, 0.018),
            (-1.05, 0.930, 0.07, 0.045, 0.055), (-0.33, 1.425, 0.15, 0.040, 0.040, 0.030), (1.80, 1.440, 0.12, 0.045, 0.030, 0.010), (2.115, 0.985, 0.05, 0.050, 0.045, 0.012),
            (2.155, 0.565, 0.02, 0.050, 0.060), (2.250, 0.535, 0.03, 0.045, 0.070), (2.240, 0.285, 0.06, 0.050, 0.065), (2.12, 0.235, 0.0, 0.05, 0.05)]
    s = dict(path=path, width=[(-2.28, 0.745), (-2.12, 0.796), (-1.75, 0.850), (-0.9, 0.875), (0.9, 0.875), (1.7, 0.860), (2.1, 0.820), (2.28, 0.765)], belt=[(-2.3, 0.915), (-1.0, 0.915), (0.2, 0.940), (1.4, 0.965), (2.3, 0.965)],
             axles=(-1.40, 1.36), wheel=(0.315, 0.195, "alloy"), windows=[(None, 0.095), (0.185, 0.865), (0.955, None)], doors=[(-0.93, 0.14, 0.295), (0.14, 0.905, 0.295, 0.10)], screen=(-1.02, -0.365), rear=(1.845, 2.085), rear_pillar=0.075, trim="chrome",
             bumper=dict(front=(0.25, 0.507), rear=(0.27, 0.550), finish=GREY), front=dict(band=(0.540, 0.682), grille=(0.33, dict(code="CHROME"), 3), lamps=[(0.375, 0.690, "head"), (0.700, 9.0, "turn")], bowls=2, mouths=[(-0.42, 0.42, 0.30, 0.37)]),
             tail=dict(band=(0.600, 0.940), lamps=[(0.62, 9.0, "tail")], more=[(0.62, 9.0, 0.775, 0.835, "turn"), (0.62, 9.0, 0.60, 0.655, "reverse")]), moulding=(0.56, 0.045, GREY), exhaust=(0.47, 0.245))
    s["boot"] = (1.80, 0.62)
    s["extra"] = _rails
    s["cabin"] = dict(seat=(-0.37, 0.52, 0.0), back=2.06, floor_end=0.62, rear=((0.50, 0.80), 0.68, dict(back=0.47)), tone=(0.20, 0.185, 0.16), low_tone=(0.10, 0.095, 0.085), cloth=(0.26, 0.235, 0.20), carpet=(0.10, 0.09, 0.08), lining=(0.54, 0.51, 0.46))
    return s


def _rails(k, shape, s):
    """Two rails along the roof, on feet."""
    if k.lod > 1:
        return
    z0, z1 = s["screen"][1] + 0.28, s["rear"][0] - 0.16
    for side in (-1, 1):
        pts = []
        for z in np.linspace(z0, z1, 5 if k.lod == 0 else 2):
            t = shape.over(z)
            p = shape.at(t, float(shape.edge_x(t)) - 0.045, 0.052)
            pts.append(p * [side, 1, 1])
        ends = [np.array(pts[0]) + [0, -0.055, -0.07], *pts, np.array(pts[-1]) + [0, -0.055, 0.07]]
        k.tube(ends, 0.0125, 6 if k.lod == 0 else 4, "paint_metal", tint=BLACK["tint"])
        if k.lod == 0:
            for p in pts[1:-1]:
                k.beam(p, np.array(p) - [0, 0.055, 0], 0.02, 0.05, caps=False, **BLACK)


def pickup():
    """A plain work truck: two seats, an open bed with a tailgate."""
    path = [(-2.30, 0.345, 0.0, 0.05, 0.05), (-2.42, 0.385, 0.05, 0.05, 0.065), (-2.455, 0.630, 0.03, 0.045, 0.070), (-2.390, 0.655, 0.015, 0.045, 0.070), (-2.360, 0.905, 0.06, 0.05, 0.060, 0.012),
            (-1.08, 1.080, 0.07, 0.045, 0.050), (-0.505, 1.640, 0.13, 0.040, 0.040, 0.020), (0.280, 1.655, 0.11, 0.045, 0.030, 0.008), (0.405, 1.060, 0.02, 0.030, 0.0),
            (2.390, 1.060, 0.02, 0.030, 0.0), (2.415, 0.675, 0.015, 0.040, 0.004), (2.480, 0.655, 0.02, 0.045, 0.050), (2.470, 0.405, 0.05, 0.050, 0.050), (2.35, 0.350, 0.0, 0.05, 0.05)]
    s = dict(path=path, width=[(-2.5, 0.770), (-2.35, 0.835), (-1.9, 0.898), (-1.0, 0.920), (1.0, 0.920), (2.2, 0.916), (2.5, 0.895)], belt=[(-2.5, 1.045), (-1.0, 1.055), (0.28, 1.085), (0.45, 1.40), (2.5, 1.40)], sill=0.35, waist=0.80,
             axles=(-1.55, 1.42), wheel=(0.37, 0.23, "steel"), clear=0.068, windows=[(None, 0.185)], doors=[(-0.985, 0.245, 0.405)], screen=(-1.045, -0.540), rear=(0.318, 0.380), rear_pillar=0.10, trim="black", gutter=0.36,
             bumper=dict(front=(0.375, 0.647), rear=(0.395, 0.665), finish=GREY), front=dict(band=(0.675, 0.870), grille=(0.36, GREY, 3), lamps=[(0.42, 0.66, "head"), (0.672, 9.0, "turn")], bowls=1, mouths=[(-0.38, 0.38, 0.43, 0.51)]),
             tail=dict(band=(0.695, 0.990), lamps=[(0.80, 9.0, "tail")], more=[(0.80, 9.0, 0.815, 0.875, "turn"), (0.80, 9.0, 0.695, 0.750, "reverse")]), moulding=(0.68, 0.06, BLACK), exhaust=(0.45, 0.34), gate=(1.030, 0.690, 0.085))
    s["special"] = _bed
    s["cabin"] = dict(seat=(-0.38, 0.72, -0.16), floor=0.42, back=0.30, floor_end=0.24, tone=(0.12, 0.12, 0.125), low_tone=(0.10, 0.10, 0.105), cloth=(0.17, 0.17, 0.18), carpet=(0.06, 0.06, 0.065), lining=(0.44, 0.43, 0.41))
    return s


def _bed(k, shape, band, s, glass):
    """The open box behind the cab, with a cap on its rim, ribs and boxes over the wheels."""
    z0, z1, deep = 0.470, 2.335, 0.42
    s0, s1 = shape.over(z0), shape.over(z1)
    w = float(shape.edge_x((s0 + s1) / 2)) - 0.035
    if k.lod < 2:
        band = stamp(band, _slab(shape, shape.over(0.415), shape.over(2.38), -9, 9), ax=FLAT, where=lambda t: t.code == 37, **BLACK)
    q = _slab(shape, s0, s1, -w, w, 0.03 if k.lod == 0 else 0.0)
    a, rest = split(band, q, FLAT)
    walls = wall(edges(a, q, FLAT), along((0.0, -deep, 0.0)), "paint_metal", face_out=False, tint=(0.13, 0.13, 0.135))
    a.v[:, :, 1] -= deep
    a.paint("paint_metal", tint=(0.095, 0.095, 0.10))
    if k.lod < 2:
        y = 1.060 - deep
        for side in (-1, 1):
            x = sorted((side * (w - 0.20), side * (w + 0.01)))
            k.box(x[0], x[1], y - 0.02, y + 0.20, s["axles"][1] - 0.42, s["axles"][1] + 0.42, "paint_metal", tint=(0.12, 0.12, 0.125))
    if k.lod == 0:
        for x in np.linspace(-0.45, 0.45, 5):
            k.box(x - 0.02, x + 0.02, 1.060 - deep - 0.01, 1.060 - deep + 0.012, z0 + 0.02, z1 - 0.02, "paint_metal", tint=(0.125, 0.125, 0.13))
    return join(rest, walls, a)


def van():
    """A delivery van with a short nose, a sliding door and two doors behind."""
    path = [(-2.28, 0.265, 0.0, 0.05, 0.05), (-2.40, 0.305, 0.05, 0.05, 0.080), (-2.455, 0.560, 0.03, 0.045, 0.085), (-2.395, 0.588, 0.015, 0.045, 0.085), (-2.340, 0.810, 0.07, 0.05, 0.070, 0.014),
            (-1.80, 1.120, 0.10, 0.050, 0.055, 0.020), (-0.98, 2.035, 0.26, 0.055, 0.045, 0.030), (2.235, 2.110, 0.12, 0.055, 0.035, 0.012), (2.390, 1.10, 0.30, 0.050, 0.020), (2.420, 0.605, 0.015, 0.045, 0.015),
            (2.475, 0.585, 0.02, 0.045, 0.045), (2.465, 0.330, 0.05, 0.050, 0.045), (2.35, 0.280, 0.0, 0.05, 0.05)]
    s = dict(path=path, width=[(-2.5, 0.735), (-2.35, 0.805), (-1.95, 0.885), (-1.4, 0.932), (-0.6, 0.950), (2.1, 0.950), (2.45, 0.930)], belt=[(-2.5, 1.10), (-1.7, 1.135), (-0.4, 1.170), (2.5, 1.170)], sill=0.27, waist=0.75, tuck=0.045, shoulder=0.018, lean=0.045, bend=0.075,
             axles=(-1.60, 1.42), wheel=(0.34, 0.205, "steel"), windows=[(None, -0.475)], doors=[(-1.395, -0.405, 0.345), (-0.405, 0.98, 0.345)], screen=(-1.755, -1.055), pillar=0.035, trim="black", gutter=2.18,
             bumper=dict(front=(0.29, 0.578), rear=(0.31, 0.595), finish=BLACK), front=dict(band=(0.612, 0.782), grille=(0.33, BLACK, 2), lamps=[(0.40, 0.655, "head"), (0.667, 9.0, "turn")], bowls=1, mouths=[(-0.40, 0.40, 0.335, 0.425)]),
             tail=dict(band=(0.690, 1.100), lamps=[(0.835, 9.0, "tail")], more=[(0.835, 9.0, 0.925, 1.000, "turn"), (0.835, 9.0, 0.690, 0.760, "reverse")]), moulding=(0.60, 0.07, BLACK), exhaust=(-0.55, 0.285), mirror=-1.20)
    s["special"] = _van_doors
    s["cabin"] = dict(seat=(-0.42, 0.96, -0.78), floor=0.71, back=-0.34, floor_end=-0.38, tone=(0.12, 0.12, 0.13), low_tone=(0.09, 0.09, 0.095), cloth=(0.13, 0.14, 0.17), carpet=(0.055, 0.055, 0.06), lining=(0.48, 0.47, 0.44))
    return s


def _van_doors(k, shape, band, s, glass):
    """Two doors behind, each with a window, and hinges at the corners."""
    n = (3, 1, 0, 0)[k.lod]
    q = _slab(shape, shape.tail(1.80), shape.tail(1.235), 0.085, 0.655, 0.06 if k.lod < 2 else 0.0, max(n, 1))
    band, g = glazing(band, q, FLAT, lod=k.lod, trim="black")
    glass.append(g)
    if k.lod == 0:
        band, inner = gap(band, _slab(shape, shape.tail(2.00), shape.tail(0.635), -0.785, 0.785, 0.04), FLAT, wide=0.008)
        band = join(band, stamp(inner, _slab(shape, shape.tail(2.05), shape.tail(0.60), -0.004, 0.004), "RUBBER", FLAT))
        for y in (0.86, 1.72):
            for side in (-1, 1):
                p = shape.at(shape.tail(y), 0.79, 0.004)
                k.box(*sorted((side * (p[0] - 0.045), side * (p[0] + 0.02))), p[1] - 0.045, p[1] + 0.045, p[2] - 0.02, p[2] + 0.012, **BLACK)
        p = shape.at(shape.tail(1.06), 0.09, 0.004)
        k.box(0.03, 0.15, p[1] - 0.022, p[1] + 0.022, p[2] - 0.01, p[2] + 0.02, **BLACK)
    return band


def utility():
    """A square four-wheel drive for farm and forest: high, upright, spare wheel behind, rack on top."""
    path = [(-1.90, 0.465, 0.0, 0.04, 0.03), (-2.03, 0.490, 0.03, 0.04, 0.035), (-2.050, 0.670, 0.02, 0.040, 0.040), (-1.985, 0.690, 0.010, 0.035, 0.025), (-1.960, 1.060, 0.05, 0.045, 0.025, 0.006),
            (-1.000, 1.150, 0.05, 0.040, 0.030), (-0.715, 1.790, 0.09, 0.035, 0.025, 0.010), (1.770, 1.850, 0.09, 0.045, 0.020, 0.008), (1.905, 1.120, 0.08, 0.040, 0.012), (1.930, 0.715, 0.015, 0.040, 0.012),
            (2.020, 0.695, 0.02, 0.040, 0.030), (2.010, 0.490, 0.03, 0.040, 0.030), (1.90, 0.460, 0.0, 0.04, 0.03)]
    s = dict(path=path, width=[(-2.1, 0.812), (-1.95, 0.850), (-1.5, 0.888), (-0.9, 0.900), (1.7, 0.900), (2.05, 0.880)], belt=[(-2.1, 1.125), (-1.0, 1.135), (2.05, 1.175)], sill=0.465, waist=0.86, tuck=0.035, shoulder=0.016, lean=0.115, bend=0.05,
             axles=(-1.32, 1.30), wheel=(0.385, 0.240, "steel"), clear=0.088, flare=0.052, windows=[(None, 0.015), (0.115, 0.860), (0.950, None)], doors=[(-0.905, 0.065, 0.525), (0.065, 0.905, 0.525, 0.16)], screen=(-0.985, -0.742), rear=(1.812, 1.880), rear_pillar=0.10, trim="black",
             bumper=dict(front=(0.48, 0.682), rear=(0.48, 0.705), finish=GREY), front=dict(band=(0.725, 1.000), grille=(0.40, BLACK, 5), lamps=[(0.465, 0.705, "head"), (0.725, 9.0, "turn")], bowls=1, mouths=()),
             tail=dict(band=(0.745, 1.080), lamps=[(0.775, 9.0, "tail")], more=[(0.775, 9.0, 0.885, 0.950, "turn"), (0.775, 9.0, 0.745, 0.810, "reverse")]), moulding=(0.83, 0.07, BLACK), exhaust=(0.52, 0.475))
    s["extra"] = _outfit
    # How far rack and spare wheel stand over roof and tail.
    s["proud"] = (0.148, 0.174)
    s["cabin"] = dict(seat=(-0.38, 0.84, -0.02), floor=0.56, back=1.74, floor_end=0.60, rear=((0.84, 0.80), 0.66, dict(back=0.46)), tone=(0.13, 0.135, 0.125), low_tone=(0.10, 0.10, 0.095), cloth=(0.19, 0.20, 0.17), carpet=(0.06, 0.06, 0.055), lining=(0.46, 0.45, 0.41))
    return s


def _outfit(k, shape, s):
    """Spare wheel, and a rack of tubes on the roof."""
    r, w, style = s["wheel"]
    y, x = 1.005, -0.20
    z = float(shape.at(shape.tail(y), 0.2)[2]) + 0.055
    n = (22, 14, 8, 6)[k.lod]
    with k.at(x, y, z + w / 2, 0.0, np.pi / 2, 0.0):
        o, ri = w / 2, r * 0.62
        if k.lod < 2:
            k.lathe([(ri, -o * 0.94), (r * 0.93, -o), (r, -o * 0.70), (r, o * 0.70), (r * 0.90, o), (ri, o * 0.84)], n, "RUBBER")
            _rim(k, ri, o, style, n)
        else:
            k.lathe([(r, -o), (r, o * 0.8), (ri, o)], n, "RUBBER")
            k.lathe([(ri, o), (0.0, o * 0.6)], n, "paint_metal", tint=(0.20, 0.20, 0.21))
    if k.lod > 1:
        return
    z0, z1 = -0.52, 1.58
    top = lambda zz, xx: shape.at(shape.over(zz), xx)[1]
    edge = float(shape.edge_x(shape.over(0.5))) - 0.05
    up, rim = 0.075, 0.150
    sides = 6 if k.lod == 0 else 4
    for h in (up, rim) if k.lod == 0 else (rim,):
        ring = [(-edge, h, z0 + 0.10), (-edge + 0.10, h, z0), (edge - 0.10, h, z0), (edge, h, z0 + 0.10), (edge, h, z1 - 0.10), (edge - 0.10, h, z1), (-edge + 0.10, h, z1), (-edge, h, z1 - 0.10)]
        ring = [(px, top(np.clip(pz, z0 + 0.05, z1 - 0.05), abs(px)) + ph, pz) for px, ph, pz in ring]
        k.tube(ring + ring[:1], 0.013, sides, "paint_metal", tint=BLACK["tint"])
    for zz in np.linspace(z0 + 0.12, z1 - 0.12, 7 if k.lod == 0 else 3):
        k.tube([(-edge, top(zz, edge) + up, zz), (edge, top(zz, edge) + up, zz)], 0.010, 4, "paint_metal", tint=BLACK["tint"])
    if k.lod == 0:
        for side in (-1, 1):
            for zz in np.linspace(z0 + 0.12, z1 - 0.12, 4):
                k.beam((side * edge, top(zz, edge) - 0.01, zz), (side * edge, top(zz, edge) + rim, zz), 0.022, 0.022, caps=False, **BLACK)


def finish_spec(s, lod=0):
    """Fills in what is measured along the outline."""
    shape = Shape(s["path"], s["width"], s["belt"], s.get("sill", 0.20), s.get("waist", 0.62), s.get("tuck", 0.055), s.get("shoulder", 0.028), s.get("ledge", 0.014), s.get("lean", 0.27), s.get("bend", 0.24), lod)
    b = s["bumper"]
    if "plates" not in s:
        s["plates"] = (shape.nose(sum(b["front"]) / 2 + 0.03), shape.tail(s["tail"].get("plate", sum(b["rear"]) / 2 + 0.02)))
    if "lids" not in s:
        s["lids"] = [(shape.nose(s["front"]["band"][1]) + 0.012, shape.over(s["screen"][0]) - 0.10, 0.055)]
        if s.get("boot"):
            s["lids"].append((shape.over(s["boot"][0]), shape.tail(s["boot"][1]), 0.05))
        if s.get("gate"):
            s["lids"].append((shape.tail(s["gate"][0]), shape.tail(s["gate"][1]), s["gate"][2]))
    return s


SPECS = {"car_a": saloon, "car_b": hatchback, "car_c": estate, "pickup": pickup, "van": van, "utility": utility}


def model(name):
    def build(k, wheels=True):
        car(k, finish_spec(SPECS[name](), k.lod), wheels)
    return build
