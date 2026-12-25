"""Sheets of triangles that are cut along outlines. Windows, doors, gaps, lamps and wheel arches of
a car are cut out of its smooth body: nothing lies loosely on top of the paint, and a door can be
taken out as it is. A corner of a triangle holds its place, its normal, its place in the texture and
the point under it on the inside of the body."""
import numpy as np

from kernel import CODE, unit

P, N, T, Q = slice(0, 3), slice(3, 6), slice(6, 8), slice(8, 11)
WIDTH = 11
EPS = 1e-7
KEYS = ("v", "code", "tint", "par", "part", "own", "lane", "metal")


class Sheet:
    """v: triangles x 3 corners x WIDTH. Per triangle: material code, tint, `par`, `part`."""

    def __init__(self, v=None, code=0, tint=(1, 1, 1), par=0.0, part=0):
        self.v = np.zeros((0, 3, WIDTH)) if v is None else np.asarray(v, float)
        n = len(self.v)
        self.code = np.broadcast_to(np.asarray(CODE[code] if isinstance(code, str) else code, int), (n,)).copy()
        self.tint = np.broadcast_to(np.asarray(tint, float), (n, 3)).copy()
        self.par = np.broadcast_to(np.asarray(par, float), (n,)).copy()
        self.part = np.broadcast_to(np.asarray(part, int), (n,)).copy()
        # Which triangle of the sheet it came from, while one is being cut.
        self.own = np.zeros(n, int)
        # Column of the band, counted from the flank; -1 elsewhere.
        self.lane = np.full(n, -1)
        # Whether it is the body itself, with an inside under it.
        self.metal = np.zeros(n, bool)

    def __len__(self):
        return len(self.v)

    def pick(self, which):
        out = Sheet()
        for key in KEYS:
            setattr(out, key, np.array(getattr(self, key)[which]))
        return out

    def paint(self, code, tint=(1, 1, 1), par=0.0):
        self.code[:], self.tint[:], self.par[:] = CODE[code] if isinstance(code, str) else code, tint, par
        return self

    def middle(self):
        return self.v[:, :, P].mean(1)

    def normal(self):
        n = np.cross(self.v[:, 1, P] - self.v[:, 0, P], self.v[:, 2, P] - self.v[:, 0, P])
        return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-15)

    def area(self):
        return 0.5 * np.linalg.norm(np.cross(self.v[:, 1, P] - self.v[:, 0, P], self.v[:, 2, P] - self.v[:, 0, P]), axis=1)

    def mirrored(self):
        """The same on the other side of the car."""
        out = self.pick(slice(None))
        out.v = out.v[:, ::-1].copy()
        out.v[:, :, 0] *= -1
        out.v[:, :, 3] *= -1
        out.v[:, :, 8] *= -1
        return out

    def turned_in(self):
        """The inside of the body: the points under the corners, seen from the other side."""
        out = self.pick(slice(None))
        out.v = out.v[:, ::-1].copy()
        out.v[:, :, P], out.v[:, :, Q] = out.v[:, :, Q].copy(), out.v[:, :, P].copy()
        return out


def join(*sheets):
    sheets = [s for s in sheets if s is not None and len(s)]
    out = Sheet()
    if sheets:
        for key in KEYS:
            setattr(out, key, np.concatenate([getattr(s, key) for s in sheets]))
    return out


def smooth(sheet, angle=36.0):
    """Normals shared by the faces round a corner, unless they stand at an angle."""
    p = sheet.v[:, :, P]
    flat = sheet.normal()
    # The angle of the face at each corner is its weight.
    e1, e2 = np.roll(p, -1, 1) - p, np.roll(p, 1, 1) - p
    w = np.arccos(np.clip((e1 * e2).sum(2) / np.maximum(np.linalg.norm(e1, axis=2) * np.linalg.norm(e2, axis=2), 1e-15), -1, 1))
    _, own = np.unique(np.round(p.reshape(-1, 3) * 20000).astype(np.int64), axis=0, return_inverse=True)
    own = own.reshape(-1)
    order = np.argsort(own, kind="stable")
    start = np.concatenate([[0], np.nonzero(np.diff(own[order]))[0] + 1, [len(order)]])
    out = np.zeros((len(sheet) * 3, 3))
    lim, wide = np.cos(np.radians(angle)), w.reshape(-1)
    for a, b in zip(start[:-1], start[1:]):
        who = order[a:b]
        n = flat[who // 3]
        m = ((n @ n.T) > lim) * wide[who]
        out[who] = m @ n
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)
    sheet.v[:, :, N] = out.reshape(-1, 3, 3)
    return sheet


# --- Outlines: convex, counter-clockwise -----------------------------------------------------------

def ccw(q):
    q = np.asarray(q, float)
    x, y = q[:, 0], q[:, 1]
    return q if (x * np.roll(y, -1) - np.roll(x, -1) * y).sum() > 0 else q[::-1]


def rounded(q, r, n=3):
    """Corners of an outline rounded off. r: one radius or one for each corner."""
    q = np.asarray(q, float)
    r = np.broadcast_to(r, (len(q),))
    out = []
    for i in range(len(q)):
        a, b, c = q[i - 1], q[i], q[(i + 1) % len(q)]
        u, v = a - b, c - b
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        d = min(r[i], lu * 0.48, lv * 0.48)
        if d < 1e-4 or n < 1:
            out.append(b)
            continue
        s, e = b + u / lu * d, b + v / lv * d
        for t in np.linspace(0, 1, n + 1):
            out.append(s * (1 - t) ** 2 + 2 * b * t * (1 - t) + e * t * t)
    return ccw(np.array(out))


def grown(q, by):
    """An outline moved out on all sides by the same width."""
    q = ccw(q)
    e = np.roll(q, -1, 0) - q
    e /= np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-12)
    out = np.column_stack([e[:, 1], -e[:, 0]])
    c = (q * out).sum(1) + by
    r = []
    for i in range(len(q)):
        a, b = out[i - 1], out[i]
        det = a[0] * b[1] - a[1] * b[0]
        r.append(q[i] + b * by if abs(det) < 1e-6 else np.array([c[i - 1] * b[1] - c[i] * a[1], a[0] * c[i] - b[0] * c[i - 1]]) / det)
    return np.array(r)


def circle(x, y, r, n=24, start=0.0):
    a = start + np.arange(n) / n * 2 * np.pi
    return np.column_stack([x + r * np.cos(a), y + r * np.sin(a)])


def box(x0, x1, y0, y1):
    return np.array([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], float)


# --- Cutting --------------------------------------------------------------------------------------------

def _cut(sheet, d):
    """Splits at the zero of d (triangles x 3). Returns the side where d is positive, and the other."""
    d = np.where(np.abs(d) < EPS, 0.0, d)
    pos, neg = (d >= 0).all(1) & (d > 0).any(1), (d <= 0).all(1)
    mix = ~(pos | neg)
    if not mix.any():
        return sheet.pick(pos), sheet.pick(neg)
    s, d = sheet.pick(mix), d[mix]
    # The corner that is alone on its side comes first.
    plus = d >= 0
    lone = np.where(plus.sum(1) == 1, np.argmax(plus, 1), np.argmin(plus, 1))
    turn = (lone[:, None] + np.arange(3)) % 3
    row = np.arange(len(s))[:, None]
    v, d = s.v[row, turn], d[row, turn]

    def between(i, j):
        # Taken from the same end whichever triangle asks: neighbours meet exactly.
        t = d[:, i] / (d[:, i] - d[:, j])
        a, b = v[:, i], v[:, j]
        back = (a[:, 0] > b[:, 0]) | ((a[:, 0] == b[:, 0]) & (a[:, 2] > b[:, 2])) | ((a[:, 0] == b[:, 0]) & (a[:, 2] == b[:, 2]) & (a[:, 1] > b[:, 1]))
        first, last, u = np.where(back[:, None], b, a), np.where(back[:, None], a, b), np.where(back, 1 - t, t)
        return first + (last - first) * u[:, None]
    p, q = between(0, 1), between(0, 2)
    tip = np.stack([v[:, 0], p, q], 1)
    rest1, rest2 = np.stack([p, v[:, 1], v[:, 2]], 1), np.stack([p, v[:, 2], q], 1)
    up = d[:, 0] > 0

    def part(tris, which):
        out = s.pick(which)
        out.v = tris[which]
        return out
    a = join(sheet.pick(pos), part(tip, up), part(rest1, ~up), part(rest2, ~up))
    b = join(sheet.pick(neg), part(tip, ~up), part(rest1, up), part(rest2, up))
    return _whole(a), _whole(b)


def _whole(s):
    return s.pick(s.area() > 2e-9) if len(s) else s


def sides(sheet, q, ax):
    """Distance of every corner from every edge of an outline, inside positive: edges x n x 3."""
    q = ccw(q)
    e = np.roll(q, -1, 0) - q
    e /= np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-12)
    x, y = sheet.v[:, :, ax[0]], sheet.v[:, :, ax[1]]
    return np.stack([-(x - a[0]) * u[1] + (y - a[1]) * u[0] for a, u in zip(q, e)])


def _meets(sheet, q, ax):
    """Which edges of an outline pass through which triangles: edges x n."""
    q = ccw(q)
    e = np.roll(q, -1, 0) - q
    t = sheet.v[:, :, list(ax)]
    f = np.roll(t, -1, 1) - t
    turn = np.sign(f[:, 0, 0] * f[:, 1, 1] - f[:, 0, 1] * f[:, 1, 0])
    out = np.zeros((len(q), len(sheet)), bool)
    size = np.maximum(np.linalg.norm(f, axis=2), 1e-12)
    for k in range(len(q)):
        # The edge cut off at each side of the triangle in turn.
        first, last = np.zeros(len(t)), np.ones(len(t))
        for i in range(3):
            n = np.stack([-f[:, i, 1], f[:, i, 0]], 1) * (turn / size[:, i])[:, None]
            d0 = ((q[k] - t[:, i]) * n).sum(1) + 1e-7
            d1 = ((q[k] + e[k] - t[:, i]) * n).sum(1) + 1e-7
            gone = (d0 < 0) & (d1 < 0)
            with np.errstate(divide="ignore", invalid="ignore"):
                at = np.where(d0 != d1, d0 / (d0 - d1), 0.0)
            first = np.where((d0 < 0) & (d1 >= 0), np.maximum(first, at), first)
            last = np.where((d0 >= 0) & (d1 < 0), np.minimum(last, at), last)
            last = np.where(gone, -1.0, last)
        out[k] = last - first > -1e-9
    return out


def split(sheet, q, ax=(2, 1), where=None):
    """What lies inside an outline, and the rest. ax: the two axes the outline is drawn on.
    where(sheet) -> which triangles are asked at all. Only triangles that the outline passes through
    are cut, and only by the edges that do so."""
    if not len(sheet):
        return sheet, sheet
    q = ccw(q)
    aside = None
    if where is not None:
        which = where(sheet)
        aside, sheet = sheet.pick(~which), sheet.pick(which)
    lo, hi = q.min(0) - 1e-6, q.max(0) + 1e-6
    t = sheet.v[:, :, list(ax)]
    near = (t.min(1) <= hi).all(1) & (t.max(1) >= lo).all(1)
    out = [aside, sheet.pick(~near)]
    sheet = sheet.pick(near)
    if not len(sheet):
        return sheet, join(*out)
    meets = _meets(sheet, q, ax)
    free = ~meets.any(0)
    middle = sheet.pick(slice(None))
    middle.v = np.repeat(sheet.v.mean(1, keepdims=True), 3, 1)
    core = (sides(middle, q, ax)[:, :, 0] > 0).all(0)
    done = [sheet.pick(free & core)]
    out.append(sheet.pick(free & ~core))
    todo = sheet.pick(~free)
    todo.own = np.nonzero(~free)[0]
    for k in range(len(q)):
        if not len(todo):
            break
        asked = meets[k][todo.own]
        rest, todo = todo.pick(~asked), todo.pick(asked)
        if len(todo):
            a, b = _cut(todo, sides(todo, q, ax)[k])
            out.append(b)
            todo = join(rest, a)
        else:
            todo = rest
    return join(*done, todo), join(*out)


def stamp(sheet, q, code, ax=(2, 1), where=None, tint=(1, 1, 1), par=0.0):
    """Another finish inside an outline."""
    a, b = split(sheet, q, ax, where)
    if callable(code):
        code(a)
    else:
        a.paint(code, tint, par)
    return join(a, b)


def edges(sheet, q=None, ax=(2, 1), tol=1e-5):
    """Edges of triangles that lie on an outline: m x 2 x WIDTH, the sheet to their left."""
    if not len(sheet):
        return np.zeros((0, 2, WIDTH))
    d = np.abs(sides(sheet, q, ax)) < tol
    out = []
    for i in range(3):
        j = (i + 1) % 3
        on = (d[:, :, i] & d[:, :, j]).any(0)
        out.append(np.stack([sheet.v[on, i], sheet.v[on, j]], 1))
    e = np.concatenate(out)
    return e[np.linalg.norm(e[:, 0, P] - e[:, 1, P], axis=1) > 1e-6]


def border(sheet, others=None):
    """Edges with no neighbour in the sheet itself: m x 2 x WIDTH; `others`: only those that border
    on this sheet."""
    def keys(s):
        k = np.round(s.v[:, :, P] * 20000).astype(np.int64)
        a, b = k.reshape(-1, 3), np.roll(k, -1, 1).reshape(-1, 3)
        return [(*x, *y) for x, y in zip(a.tolist(), b.tolist())]
    mine = keys(sheet)
    have = set(mine)
    near = set(keys(others)) if others is not None else None
    out = []
    for n, k in enumerate(mine):
        back = k[3:] + k[:3]
        if back in have or (near is not None and back not in near):
            continue
        t, i = divmod(n, 3)
        out.append((sheet.v[t, i], sheet.v[t, (i + 1) % 3]))
    return np.array(out).reshape(-1, 2, WIDTH)


def outline(sheet, tol=0.0025, least=0.0008):
    """The border of a sheet without its seams: where one triangle has a corner on the edge of another,
    both have an edge without a neighbour, though nothing ends there. What runs back along another
    edge is taken away, by length."""
    e = border(sheet)
    if not len(e):
        return e
    a, b = e[:, 0, P], e[:, 1, P]
    way = b - a
    size = np.linalg.norm(way, axis=1)
    way = way / np.maximum(size, 1e-12)[:, None]
    out = []
    for i in range(len(e)):
        t0, t1 = (a - a[i]) @ way[i], (b - a[i]) @ way[i]
        lo, hi = np.minimum(t0, t1), np.maximum(t0, t1)
        beside = (way @ way[i] < -0.9) & (hi > 1e-6) & (lo < size[i] - 1e-6)
        beside[i] = False
        free = [(0.0, size[i])]
        for j in np.nonzero(beside)[0]:
            # How far apart they are where they lie side by side.
            c0, c1 = max(lo[j], 0.0), min(hi[j], size[i])
            far = 0.0
            for t in (c0, c1):
                u = (t - t0[j]) / (t1[j] - t0[j]) if abs(t1[j] - t0[j]) > 1e-9 else 0.0
                far = max(far, np.linalg.norm(a[j] + (b[j] - a[j]) * u - (a[i] + way[i] * t)))
            if far > tol:
                continue
            rest = []
            for f0, f1 in free:
                if c0 > f0 + least:
                    rest.append((f0, min(c0, f1)))
                if c1 < f1 - least:
                    rest.append((max(c1, f0), f1))
                if c1 <= f0 or c0 >= f1:
                    rest = [r for r in rest if r != (f0, f1)] + [(f0, f1)]
            free = [r for r in rest if r[1] - r[0] > least]
        for f0, f1 in free:
            u0, u1 = f0 / size[i], f1 / size[i]
            out.append(np.stack([e[i, 0] * (1 - u0) + e[i, 1] * u0, e[i, 0] * (1 - u1) + e[i, 1] * u1]))
    return np.array(out).reshape(-1, 2, WIDTH)


def wall(e, to, code, face_out=True, **kw):
    """A strip from edges to where `to` moves their corners: the reveal of an opening, the edge of a
    door, the lip of a wheel arch. face_out: seen from beyond the edge of the sheet, otherwise from
    inside of it."""
    if not len(e):
        return Sheet()
    a, b = e[:, 0], e[:, 1]
    c, d = b.copy(), a.copy()
    c[:, P], d[:, P] = to(b), to(a)
    quads = np.stack([b, a, d, c], 1) if face_out else np.stack([a, b, c, d], 1)
    n = np.cross(quads[:, 1, P] - quads[:, 0, P], quads[:, 3, P] - quads[:, 0, P])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    quads[:, :, N] = n[:, None]
    # Metres along the edge and into the depth.
    l, h = np.linalg.norm(a[:, P] - b[:, P], axis=1), np.linalg.norm(c[:, P] - b[:, P], axis=1)
    zero = np.zeros_like(l)
    quads[:, :, T] = np.stack([np.stack([zero, zero], 1), np.stack([l, zero], 1), np.stack([l, h], 1), np.stack([zero, h], 1)], 1)
    return _whole(Sheet(np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]]), code, **kw))


def inward(depth):
    """Along the way to the inside of the body, as far as `depth`; None: all the way."""
    def go(c):
        way = c[:, Q] - c[:, P]
        if depth is None:
            return c[:, Q]
        return c[:, P] + way / np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9) * depth
    return go


def along(way):
    return lambda c: c[:, P] + np.asarray(way, float)


def add_to(k, sheet, mirror=True):
    """Hands a sheet to the kit, both sides of the car. Parts go into the choice of a corner."""
    for s in (sheet, sheet.mirrored()) if mirror else (sheet,):
        for i in range(len(s)):
            k.choice = int(s.part[i])
            k.face(s.v[i, :, P], int(s.code[i]), tint=s.tint[i], uv=s.v[i, :, T], par=float(s.par[i]), nrm=[unit(n) for n in s.v[i, :, N]])
    k.choice = 0
