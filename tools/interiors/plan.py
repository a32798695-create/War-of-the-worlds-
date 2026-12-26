"""From the outlines of rooms to everything a house needs indoors.

A room is a set of zones: convex outlines in plan (x to the right, z to the back of the house) with a floor height
and a ceiling, flat or under the slopes of the roof. Zones of one `space` that touch are open to each other. The
openings in the outer walls come from the building kit itself, so rooms always fit the windows one sees outside."""
import os
import pickle

import numpy as np

import finishes
import furniture
import furniture_kitchen
import furniture_small
import joinery
import homes
import parts as kit
from kernel import CODE as KIT, UP, Kit, unit
from shapes import CURTAINS, ROOT, Maker

CACHE = os.path.join(ROOT, "tools", "world", "_cache", "kit_homes.pkl")
GROW = 0.01                 # walls, floors and ceilings run this far behind each other: no cracks
_models = {}
_pieces = {}


def record(model):
    """Openings of a kit model: where its windows and doors are."""
    out = []
    def window(k, x, y, w, h, style="sash", depth=0.10, *a, **kw):
        out.append(dict(kind="window", M=k.M[-1].copy(), x=x, y=y, w=w, h=h, style=style, depth=depth, fan=0.0, twin=False))
    def door(k, x, y, w, h, style="panel", depth=0.12, fan=0.0, step=True, *a, **kw):
        out.append(dict(kind="door", M=k.M[-1].copy(), x=x, y=y, w=w, h=h, style=style, depth=depth, fan=fan, twin=kw.get("twin", False), step=step))
    old = kit.window, kit.door, homes.window, homes.door
    kit.window, kit.door, homes.window, homes.door = window, door, window, door
    try:
        homes.ALL[model](Kit(0, 1))
    finally:
        kit.window, kit.door, homes.window, homes.door = old
    for i, o in enumerate(out):
        o["id"] = i
        o["at"] = (o["M"] @ [o["x"] + o["w"] / 2, o["y"], 0, 1])[:3]
        o["t"], o["n"] = o["M"][:3, 0], o["M"][:3, 2]
    return out


def cut(poly, a, b, c, d):
    """Part of a polygon (rows start with x, y, z) where a x + b y + c z <= d, and the rest."""
    s = poly[:, 0] * a + poly[:, 1] * b + poly[:, 2] * c - d
    if (s <= 1e-7).all():
        return poly, None
    if (s >= -1e-7).all():
        return None, poly
    ins, out = [], []
    n = len(poly)
    for i in range(n):
        j = (i + 1) % n
        (ins if s[i] <= 0 else out).append(poly[i])
        if (s[i] <= 0) != (s[j] <= 0):
            m = poly[i] + (poly[j] - poly[i]) * (s[i] / (s[i] - s[j]))
            ins.append(m), out.append(m)
    return (np.array(ins) if len(ins) > 2 else None), (np.array(out) if len(out) > 2 else None)


class Zone:
    def __init__(self, room, poly, y0, planes, storey, floor=True, ceiling=True):
        p = np.asarray(poly, float)
        area = np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1])
        self.poly = p if area > 0 else p[::-1]
        self.room, self.y0, self.planes, self.storey, self.has_floor, self.has_ceiling = room, y0, planes, storey, floor, ceiling
        self.holes = {}                         # edge -> (s0, s1, y0, y1, solid)

    def top(self, x, z):
        return np.min([a * np.asarray(x) + b * np.asarray(z) + c for a, b, c in self.planes], axis=0)

    def edge(self, i):
        return self.poly[i], self.poly[(i + 1) % len(self.poly)]

    def corner_sharp(self, i):
        return True

    def contains(self, x, z, grow=0.0):
        for i in range(len(self.poly)):
            p, q = self.edge(i)
            d = (q - p) / np.linalg.norm(q - p)
            if -(z - p[1]) * d[0] + (x - p[0]) * d[1] > grow:
                return False
        return True


class Room:
    def __init__(self, house, name, kind, space, paper, floor, low=None, ceiling="CEILING", skirting="plain", cove=False):
        self.house, self.name, self.kind, self.space = house, name, kind, space or name
        self.paper, self.floor, self.low, self.ceiling, self.skirting, self.cove = paper, floor, low, ceiling, skirting, cove
        self.zones, self.index = [], 0

    def zone(self, poly, y0=None, top=None, floor=True, ceiling=True, storey=None):
        """poly: outline, or (x0, x1, z0, z1). top: height or planes (a, b, c): y = a x + b z + c."""
        if np.ndim(poly) == 1:
            x0, x1, z0, z1 = poly
            poly = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
        h = self.house
        storey = h.storey if storey is None else storey
        y0 = h.levels[storey][0] if y0 is None else y0
        top = h.levels[storey][1] if top is None else top
        planes = [(0.0, 0.0, top)] if np.isscalar(top) else list(top)
        self.zones.append(Zone(self, poly, y0, planes, storey, floor, ceiling))
        h.zones.append(self.zones[-1])
        return self

    def box(self, storey=None):
        p = np.vstack([z.poly for z in self.zones if storey is None or z.storey == storey])
        return p[:, 0].min(), p[:, 0].max(), p[:, 1].min(), p[:, 1].max()

    def level(self):
        return min(z.y0 for z in self.zones)

    # --- Furnishing -----------------------------------------------------------------------------------

    def on(self, side, at, name, gap=0.0, y=0.0, yaw=0.0, seed=0, **kw):
        """Against a wall: side F, B, L or R of the room, `at` along x or z in the house."""
        x0, x1, z0, z1 = self.box()
        x, z, turn = {"F": (at, z0 + gap, 0.0), "B": (at, z1 - gap, np.pi), "L": (x0 + gap, at, np.pi / 2), "R": (x1 - gap, at, -np.pi / 2)}[side]
        return self.put(name, x, z, turn + yaw, y, seed, **kw)

    def put(self, name, x, z, yaw=0.0, y=0.0, seed=0, **kw):
        return self.house.place(self, name, x, self.level() + y, z, yaw, seed, kw)

    def hang(self, x, z, name="pendant", seed=0, **kw):
        t = max(float(q.top(x, z)) for q in self.zones if q.contains(x, z, 0.01))
        return self.house.place(self, name, x, t, z, 0.0, seed, kw)


class Placed:
    """A piece where it stands; others can stand on it."""
    def __init__(self, house, room, item, M, piece):
        self.house, self.room, self.item, self.M, self.piece = house, room, item, M, piece

    def on(self, name, dx, dz, yaw=0.0, dy=0.0, seed=0, **kw):
        p = self.M @ np.array([dx, self.piece.top + dy, dz, 1.0])
        turn = float(np.arctan2(self.M[0, 2], self.M[2, 2]))
        return self.house.place(self.room, name, p[0], p[1], p[2], turn + yaw, seed, kw)


class Piece:
    """A piece of furniture once, as arrays; part 0 stands still."""
    def __init__(self, name, seed, kw):
        k = furniture.build(name, seed, **kw)
        P, N, UV, U2, C, I = k.arrays()
        part = np.zeros(len(P), int)
        self.parts = []
        for j, p in enumerate(k.parts):
            a = p["maker"].arrays()
            f = p["frame"]
            I = np.vstack([I, a[5] + len(P)])
            P = np.vstack([P, a[0] @ f[:3, :3].T + f[:3, 3]])
            N, UV, U2, C = np.vstack([N, a[1] @ f[:3, :3].T]), np.vstack([UV, a[2]]), np.vstack([U2, a[3]]), np.vstack([C, a[4]])
            part = np.concatenate([part, np.full(len(a[0]), j + 1)])
            self.parts.append(dict(name=p["name"], pivot=f[:3, 3], turn=p["turn"]))
        self.P, self.N, self.UV, self.code, self.par, self.shade, self.part, self.I = weld(P, N, UV, U2[:, 0], U2[:, 1], C[:, 3], part, I)
        self.solids, self.spots, self.uses, self.lamps, self.screens, self.top = k.solids, k.spots, k.uses, k.lamps, k.screens, k.top


def weld(P, N, UV, code, par, shade, part, I, longest=0.55):
    """Shares equal corners and splits edges longer than `longest`, so that light has somewhere to change."""
    rows = np.column_stack([P, N, UV, code, par, shade, part])
    for _ in range(4):
        e = np.linalg.norm(P[I] - P[np.roll(I, -1, 1)], axis=2)
        bad = e.max(1) > longest
        if not bad.any():
            break
        new, tri = [], [I[~bad]]
        for t, l in zip(I[bad], e[bad]):
            j = int(np.argmax(l))
            a, b, c = t[j], t[(j + 1) % 3], t[(j + 2) % 3]
            m = len(rows) + len(new)
            new.append((rows[a] + rows[b]) / 2)
            tri.append(np.array([[a, m, c], [m, b, c]]))
        rows = np.vstack([rows, new])
        P, I = rows[:, :3], np.vstack(tri)
    n = np.maximum(np.linalg.norm(rows[:, 3:6], axis=1, keepdims=True), 1e-9)
    rows[:, 3:6] /= n
    key = np.round(np.column_stack([rows[:, :3] * 5000, rows[:, 3:6] * 60, rows[:, 6:8] * 2000, rows[:, 8:]]) * 1.0).astype(np.int64)
    _, first, own = np.unique(key, axis=0, return_index=True, return_inverse=True)
    I = own.reshape(-1)[I]
    I = I[(I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 0] != I[:, 2])]
    r = rows[first]
    return r[:, :3], r[:, 3:6], r[:, 6:8], np.round(r[:, 8]).astype(int), np.round(r[:, 9]).astype(int), r[:, 10], np.round(r[:, 11]).astype(int), I


class House:
    def __init__(self, model, wall=0.30, levels=((0.0, 2.42),), splay=0.0, skirting="plain"):
        self.model, self.wall, self.levels, self.splay = model, wall, levels, splay
        self.open = record(model)
        self.rooms, self.zones, self.storey = [], [], 0
        self.library, self.pieces, self.names, self.placed = {}, [], [], []
        self.fit = [Maker() for _ in levels]     # joinery of each storey
        self.doors, self.movers, self.solids, self.prisms, self.uses, self.lamps, self.spots, self.panes = [], [], [], [], [], [], [], []
        self.charts, self.flights, self.curtains, self.dark = [], [], [], []
        self.passages = []                       # middle, normal, width, room, room: openings without a door

    def room(self, name, kind, paper, floor, space=None, **kw):
        r = Room(self, name, kind, space, paper, floor, **kw)
        r.index = len(self.rooms)
        self.rooms.append(r)
        return r

    # --- Things ---------------------------------------------------------------------------------------------

    def place(self, room, name, x, y, z, yaw, seed, kw):
        key = (name, seed, tuple(sorted(kw.items())))
        if key not in self.library:
            self.library[key] = len(self.pieces)
            if key not in _pieces:
                _pieces[key] = Piece(name, seed, kw)
            self.pieces.append(_pieces[key])
            self.names.append(name)
        item = self.library[key]
        piece = self.pieces[item]
        c, s = np.cos(yaw), np.sin(yaw)
        M = np.array([[c, 0, s, x], [0, 1, 0, y], [-s, 0, c, z], [0, 0, 0, 1.0]])
        storey = max(q.storey for q in room.zones if abs(q.y0 - room.level()) < 0.01)
        first = len(self.movers)
        for p in piece.parts:
            self.movers.append(dict(kind=p["name"], pivot=(M @ [*p["pivot"], 1])[:3], turn=p["turn"], room=room.index, storey=storey))
        self.placed.append(dict(item=item, room=room.index, storey=storey, M=M, first=first, yaw=yaw))
        to = lambda v: (M @ [v[0], v[1], v[2], 1])[:3]
        for v in piece.solids:
            self.solids.append((*to(v), v[3], v[4], v[5], v[6] + yaw, 1 if v[7] else 0))
        for v in piece.spots:
            self.spots.append((v[0], *to(v[1:4]), v[4] + yaw, room.index))
        for i, v in enumerate(piece.uses):
            mover = next((first + j for j, p in enumerate(piece.parts) if p["name"] == v[0]), -1)
            self.uses.append(dict(kind=v[0], at=to(v[1:4]), yaw=v[4] + yaw, room=room.index, mover=mover))
        for v in piece.lamps:
            self.lamps.append(dict(group=v[0], at=to(v[1:4]), power=v[4], radius=v[5], up=v[6], down=v[7], side=v[8], room=room.index))
        for v in piece.screens:
            kind, pts = v if isinstance(v, tuple) else ("tv", v)
            self.panes.append(dict(kind=kind, pts=[to(q) for q in pts], room=room.index, storey=storey, n=None))
        return Placed(self, room, item, M, piece)

    def find_edges(self, at, n, reach, y, width=0.0):
        """Wall pieces (zone, edge, place along it, distance) close to a point, facing along n."""
        out = []
        for z in self.zones:
            if y < z.y0 - 0.6:
                continue
            for i in range(len(z.poly)):
                p, q = z.edge(i)
                l = np.linalg.norm(q - p)
                t = (q - p) / l
                m = np.array([-t[1], t[0]])
                if m @ n < 0.98:
                    continue
                s = (np.asarray(at) - p) @ t
                d = (np.asarray(at) - p) @ m
                if -reach <= d <= reach and width / 2 - 0.02 <= s <= l - width / 2 + 0.02:
                    here = p + t * s
                    if y < float(np.max(z.top(here[:1], here[1:]))):
                        out.append((z, i, s, d))
        return sorted(out, key=lambda e: abs(e[3]))

    def frame(self, k, z, i, y=0.0):
        p, q = z.edge(i)
        return k.on_wall(p, q, y)

    def door(self, a, b, x, z, along, w=0.76, h=1.98, style="four", hinge=1, name="door"):
        """Between rooms a and b at a point of the wall between them, which runs along "x" or "z"."""
        n = np.array([0.0, 1.0]) if along == "x" else np.array([1.0, 0.0])
        y = max(a.level(), b.level())
        x, z = self._fit_way(a, b, x, z, n, y, w)
        def pick(room, face):
            e = [v for v in self.find_edges((x, z), face, 0.45, y + 0.5, w) if v[0].room is room]
            if not e:
                raise ValueError(f"no wall of {room.name} at {x}, {z}")
            return e[0]
        fa, fb = pick(a, n if self._side(a, x, z, n) else -n), pick(b, n if self._side(b, x, z, n) else -n)
        thick = abs(fa[3]) + abs(fb[3])
        for zz, i, s, d in (fa, fb):
            zz.holes.setdefault(i, []).append((s - w / 2, s + w / 2, y, y + h, False))
        zone, i, s, d = fa
        k = self.fit[zone.storey]
        with self.frame(k, zone, i, y) as L:
            joinery.casing(k, s - w / 2, s + w / 2, 0.0, h)
            joinery.lining(k, s - w / 2, s + w / 2, 0.0, h, -thick, 0.0, floor="WOOD_B")
            self._leaf(k, s, w, h, style, hinge, -thick / 2 - joinery.LEAF / 2, a, b, zone.storey, name)
        zb, ib, sb, _ = fb
        with self.frame(self.fit[zb.storey], zb, ib, y) as L:
            joinery.casing(self.fit[zb.storey], sb - w / 2, sb + w / 2, 0.0, h)

    def _fit_way(self, a, b, x, z, n, y, w):
        """The nearest place where a doorway fits into one stretch of wall on both sides."""
        t = np.array([n[1], n[0]])
        spans = []
        for room in (a, b):
            face = n if self._side(room, x, z, n) else -n
            found = []
            for q in room.zones:
                if not q.y0 - 0.6 < y + 0.5 < float(np.max(q.top(q.poly[:, 0], q.poly[:, 1]))):
                    continue
                for i in range(len(q.poly)):
                    p0, p1 = q.edge(i)
                    d = (p1 - p0) / np.linalg.norm(p1 - p0)
                    if np.array([-d[1], d[0]]) @ face > 0.98 and abs((p0 - (x, z)) @ n) < 0.45:
                        found.append(sorted((p0 @ t, p1 @ t)))
            spans.append(found)
        here = np.array([x, z]) @ t
        best = None
        for p in spans[0]:
            for q in spans[1]:
                lo, hi = max(p[0], q[0]) + w / 2 + 0.005, min(p[1], q[1]) - w / 2 - 0.005
                if hi >= lo:
                    s = float(np.clip(here, lo, hi))
                    if best is None or abs(s - here) < abs(best - here):
                        best = s
        if best is None or abs(best - here) > 0.7:
            raise ValueError(f"no room for a way between {a.name} and {b.name} at {x}, {z}: {best}")
        return tuple(np.array([x, z]) + t * (best - here))

    def passage(self, a, b, x, z, along, w=1.0, h=2.05, code=None):
        """An opening without a door."""
        n = np.array([0.0, 1.0]) if along == "x" else np.array([1.0, 0.0])
        y = max(a.level(), b.level())
        x, z = self._fit_way(a, b, x, z, n, y, w)
        self.passages.append((np.array([x, y + 1.0, z]), np.array([n[0], 0.0, n[1]]), w, a.index, b.index))
        e = []
        for room in (a, b):
            face = n if self._side(room, x, z, n) else -n
            e.append([v for v in self.find_edges((x, z), face, 0.45, y + 0.5, w) if v[0].room is room][0])
        thick = abs(e[0][3]) + abs(e[1][3])
        for zz, i, s, d in e:
            zz.holes.setdefault(i, []).append((s - w / 2, s + w / 2, y, y + h, False))
            with self.frame(self.fit[zz.storey], zz, i, y):
                joinery.casing(self.fit[zz.storey], s - w / 2, s + w / 2, 0.0, h)
        with self.frame(self.fit[e[0][0].storey], e[0][0], e[0][1], y):
            joinery.lining(self.fit[e[0][0].storey], e[0][2] - w / 2, e[0][2] + w / 2, 0.0, h, -thick, 0.0, floor="WOOD_B")

    def _side(self, room, x, z, n):
        """Whether the room lies on the side of the point that n points to."""
        for d in (0.15, 0.25, 0.40):
            on = [any(q.contains(x + n[0] * d * v, z + n[1] * d * v) for q in room.zones) for v in (1, -1)]
            if on[0] != on[1]:
                return on[0]
        near = min((q for q in room.zones), key=lambda q: np.linalg.norm(q.poly.mean(0) - (x, z)))
        return (near.poly.mean(0) - (x, z)) @ n > 0

    def _leaf(self, k, s, w, h, style, hinge, z, a, b, storey, name, outer=None):
        """The leaf itself; in the frame of a wall. Its axis is the middle of its hinged edge."""
        m = Maker()
        gap = 0.004
        joinery.leaf(m, w - 2 * gap, h - 0.012, style, flip=hinge > 0, outer=outer is not None)
        x = s + hinge * (w / 2 - gap)
        M = k.M[-1] @ np.array([[1, 0, 0, x], [0, 1, 0, 0.008], [0, 0, 1, z], [0, 0, 0, 1.0]])
        pivot = (M @ [0, 0, joinery.LEAF / 2, 1])[:3]
        n = M[:3, 2]
        c = (M @ [-hinge * (w / 2 - gap), h / 2, joinery.LEAF / 2, 1])[:3]
        self.doors.append(dict(name=name, mover=len(self.movers), pivot=pivot, width=w - 2 * gap, height=h, middle=c, normal=n, hinge=hinge, a=a.index, b=b.index if b else -1, storey=storey, handle=(M @ [-hinge * (w - 0.06), h * 0.5, joinery.LEAF / 2, 1])[:3], outer=outer))
        self.movers.append(dict(kind="door", pivot=pivot, turn=1.6, room=a.index, storey=storey, maker=m, frame=M, door=len(self.doors) - 1))
        for v in m.screens:
            self.panes.append(dict(kind=v[0], pts=[(M @ [*q, 1])[:3] for q in v[1]], room=a.index, storey=storey, n=None, mover=len(self.movers) - 1))

    # --- Openings in the outer walls ----------------------------------------------------------------------------

    def fit_openings(self, hinges=None):
        """hinges: opening number -> 1 or -1, the side a front or back door hangs on. Finds the room behind every window and door of the shell and trims it. What has no room behind
        it stays shut."""
        for o in self.open:
            y = o["y"] + 0.4
            n = -np.array([o["n"][0], o["n"][2]])
            e = [v for v in self.find_edges((o["at"][0], o["at"][2]), n, 0.75, o["at"][1] + 0.4, o["w"] * 0.9) if v[3] <= 0.02]
            o["room"] = None
            if not e:
                continue
            zone, i, s, d = e[0]
            t = -d                                 # from the outer face to ours
            o["room"], o["thick"], zoneroom = zone.room, t, zone.room
            y0 = float(o["at"][1])
            w, h = o["w"], o["h"] + o["fan"]
            k = self.fit[zone.storey]
            door = o["kind"] == "door"
            f = 0.055 if not door else 0.0
            sp = 0.0 if door else self.splay
            a, b = s - w / 2, s + w / 2
            zf = -(t - o["depth"])                 # plane of the pane in our frame
            zone.holes.setdefault(i, []).append((a - sp, b + sp, y0, y0 + h + sp * 0.5, not door))
            paper = zone.room.paper
            with self.frame(k, zone, i, 0.0) as L:
                z1 = zf if door else zf + 0.0
                if door:
                    # What one walks on between the room and the garden: the sill and the steps of the kit.
                    M = k.M[-1]
                    for x0_, x1_, z0_, z1_, top in [(a, b, -t, 0.0, y0)] + ([(a - 0.12, b + 0.12, -t - 0.42, -t, y0 - 0.005), (a - 0.12, b + 0.12, -t - 0.74, -t, y0 - 0.15)] if o["step"] else []):
                        self.prisms.append(([(M @ [q, w_, r, 1])[:3] for q in (x0_, x1_) for w_ in (top - 0.6, top) for r in (z0_, z1_)], 0))
                    joinery.lining(k, a, b, y0, y0 + h, zf - 0.02, 0.0, code=paper, floor="WOOD_B")
                    k.box(a, a + 0.06, y0, y0 + h, zf + 0.0, zf + 0.05, "JOINERY", skip="lktb"), k.box(b - 0.06, b, y0, y0 + h, zf, zf + 0.05, "JOINERY", skip="rktb")
                    k.box(a + 0.06, b - 0.06, y0 + h - 0.06, y0 + h, zf, zf + 0.05, "JOINERY", skip="ktlr")
                    if o["fan"]:
                        k.box(a + 0.06, b - 0.06, y0 + o["h"] - 0.03, y0 + o["h"] + 0.03, zf - 0.04, zf + 0.05, "JOINERY", skip="klr")
                        self._pane(k, a + 0.06, b - 0.06, y0 + o["h"] + 0.03, y0 + h - 0.06, zf, zone, "pane", o)
                    joinery.casing(k, a, b, y0, y0 + h)
                    n_ = 2 if o["twin"] else 1
                    lw = (w - 0.12) / n_
                    top = o["h"] - (0.03 if o["fan"] else 0.06)
                    for j in range(n_):
                        c = a + 0.06 + lw * (j + 0.5)
                        with k.at(0, y0, 0):
                            style = {"plank": "plank", "glazed": "half", "panel": "four", "six": "six"}.get(o["style"], "four")
                            self._leaf(k, c, lw, top, style, (hinges or {}).get(o["id"], 1 if o["at"][0] < 0 else -1) if n_ == 1 else (-1 if j == 0 else 1), zf - 0.012, zone.room, None, zone.storey, "front" if o["n"][2] < 0 else "back", outer=o["id"])
                else:
                    y1 = y0 + h
                    for q in ([(a - sp, y0, 0), (a, y0, zf), (a, y1, zf), (a - sp, y1 + sp * 0.5, 0)], [(b, y0, zf), (b + sp, y0, 0), (b + sp, y1 + sp * 0.5, 0), (b, y1, zf)], [(a, y1, zf), (b, y1, zf), (b + sp, y1 + sp * 0.5, 0), (a - sp, y1 + sp * 0.5, 0)]):
                        k.face(q, paper)
                    joinery.window_inside(k, a, b, y0, y1, zf, o["style"])
                    k.rbox(a - sp - 0.04, b + sp + 0.04, y0 - 0.024, y0 + 0.002, 0.0, 0.035, "JOINERY", 0.008, skip="k")
                    k.face([(a - sp, y0 + 0.002, 0), (b + sp, y0 + 0.002, 0), (b, y0 + 0.002, zf), (a, y0 + 0.002, zf)], "JOINERY")
                    self._pane(k, a, b, y0, y1, zf, zone, "pane", o)
                    o["face"] = (zone, i, a - sp, b + sp, y0, y1 + sp * 0.5)
                    M = k.M[-1]
                    p = (M @ [s, 0, 0.45, 1])[:3]
                    self.spots.append(("window", p[0], zone.y0, p[2], float(np.arctan2(-M[0, 2], -M[2, 2])), zone.room.index))

    def _pane(self, k, x0, x1, y0, y1, z, zone, kind, o):
        M = k.M[-1]
        pts = [(M @ [*q, 1])[:3] for q in ((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z))]
        self.panes.append(dict(kind=kind, pts=pts, room=zone.room.index, storey=zone.storey, n=M[:3, 2].copy(), opening=o["id"]))

    def curtain(self, room, code="CURTAIN_A", drop=None, open_=True, only=None, rail="WOOD_A", wide=0.22):
        """A pair at every window of a room. The shader draws them apart or together."""
        for o in self.open:
            if o["room"] is not room or "face" not in o or (only is not None and o["id"] not in only):
                continue
            zone, i, a, b, y0, y1 = o["face"]
            L = np.linalg.norm(np.subtract(*zone.edge(i)))
            wa, wb = min(wide, a - 0.03), min(wide, L - b - 0.03)
            number = len(self.curtains)
            k = self.fit[zone.storey]
            low = y0 - 0.16 if drop is None else zone.y0 + drop
            with self.frame(k, zone, i, 0.0):
                top = y1 + 0.09
                ends = [(0.0, top, 0.06)]
                k.tube([(a - wa - 0.03, top + 0.02, 0.075), (b + wb + 0.03, top + 0.02, 0.075)], 0.011, 7, rail, caps=True)
                for x in (a - wa - 0.04, b + wb + 0.04):
                    k.lathe([(0.0, -0.02), (0.018, -0.008), (0.018, 0.008), (0.0, 0.02)], 8, rail, x, 0.075) if False else k.rbox(x - 0.018, x + 0.018, top + 0.002, top + 0.038, 0.057, 0.093, rail, 0.012)
                for x in (a - wa * 0.8, b + wb * 0.8):
                    k.box(x - 0.008, x + 0.008, top + 0.012, top + 0.028, 0.0, 0.07, rail, skip="k")
                mid = (a + b) / 2
                half = mid - (a - wa) + 0.02
                m = Maker(number)
                for e, (p, q) in enumerate(((a - wa, mid + 0.02), (mid - 0.02, b + wb))):
                    m.curtain(p, q, low, top + 0.012, 0.075, code, folds=max(int((q - p) / 0.085), 4), depth=0.026, seed=number * 2 + e, edge=e, rows=4)
                # Vertices keep the way to the side they hang on in par: see interior.gdshaderinc.
                self.curtains.append(dict(maker=m, frame=k.M[-1].copy(), zone=zone, a=a - wa, b=b + wb, room=room.index, storey=zone.storey, code=code, number=number))
                p = (k.M[-1] @ [a - wa * 0.5, max(zone.y0 + 1.25, y0 + 0.2), 0.10, 1])[:3]
                self.uses.append(dict(kind="curtain", at=p, yaw=0.0, room=room.index, mover=number))

    # --- Stairs ------------------------------------------------------------------------------------------------------

    def stairs(self, room, x, z, yaw, width, going, rise, n, storey=0, **kw):
        """First riser at (x, z) with the flight climbing along the turned -z axis; x at its left side."""
        k = self.fit[storey]
        y = self.levels[storey][0]
        with k.at(x, y, z, yaw):
            joinery.stairs(k, width, going, rise, n, **kw)
            M = k.M[-1]
            top, back = rise * n, going * (n - 1)
            foot = 0.30 * going / rise * 0
            # Ramp from the edge of the first step to the upper floor.
            r = [(0, 0, 0.30), (width, 0, 0.30), (0, 0, -back - 0.02), (width, 0, -back - 0.02), (0, top, -back), (width, top, -back), (0, top, -back - 0.02), (width, top, -back - 0.02)]
            self.prisms.append(([(M @ [*p, 1])[:3] for p in r], 0))
            for sx, kind in ((0.0, kw.get("left", "wall")), (width, kw.get("right", "open"))):
                if kind == "open":
                    q = [(sx + e, yy, zz) for e in (-0.03, 0.03) for yy, zz in ((0.0, 0.06), (rise + 0.9, 0.06), (top + 0.95, -back), (top - 0.3, -back), (0.0, -back))]
                    self.prisms.append(([(M @ [*p, 1])[:3] for p in q], 1))
            self.flights.append(dict(M=np.linalg.inv(M), width=width, going=going, rise=rise, n=n, y=y))

    def beams(self, room, n, along="z", **kw):
        """Beams under the ceiling of a room, across it."""
        for z in room.zones:
            x0, z0 = z.poly.min(0)
            x1, z1 = z.poly.max(0)
            m = max(int(round(n * (z1 - z0) / (room.box()[3] - room.box()[2]))), 1) if along == "x" else n
            joinery.beams(self.fit[z.storey], x0, x1, z0, z1, float(z.top(*z.poly.mean(0))), m, along, **kw)

    def rail(self, a, b, storey, **kw):
        """Balustrade at the edge of a landing."""
        y = self.levels[storey][0]
        joinery.balustrade(self.fit[storey], a, b, y, **kw)
        d = np.subtract(b, a)
        self.solids.append(((a[0] + b[0]) / 2, y + 0.5, (a[1] + b[1]) / 2, 0.03, 0.5, np.linalg.norm(d) / 2, float(np.arctan2(d[0], d[1])), 0))

    # --- Walls, floors, ceilings ------------------------------------------------------------------------------------------

    def build(self):
        """After everything has been placed: surfaces with their charts, skirting, solids."""
        for z in self.zones:
            self._level_faces(z)
            for i in range(len(z.poly)):
                self._wall(z, i)
        self.shell = self._shell()
        return self

    def _chart(self, origin, ds, dv, n, polys, room, codes, storey):
        """polys: lists of (s, v); a chart is the rectangle round them."""
        self.charts.append(dict(o=np.asarray(origin, float), ds=np.asarray(ds, float), dv=np.asarray(dv, float), n=np.asarray(n, float), polys=[np.asarray(p, float) for p in polys], room=room, codes=codes, storey=storey))

    def _grown(self, z, poly):
        """The outline a little larger where walls stand, exact where it is open."""
        out = []
        n = len(z.poly)
        shift = []
        for i in range(n):
            p, q = z.edge(i)
            t = (q - p) / np.linalg.norm(q - p)
            shift.append((np.array([-t[1], t[0]]), 0.0 if self._gaps(z, i) else GROW))
        for i in range(n):
            (n0, d0), (n1, d1) = shift[i - 1], shift[i]
            A = np.array([n0, n1])
            out.append(z.poly[i] - np.linalg.solve(A, [d0, d1]) if abs(np.linalg.det(A)) > 1e-3 else z.poly[i])
        return np.array(out)

    def _level_faces(self, z):
        g = self._grown(z, z.poly)
        if z.has_floor:
            g2 = z.poly.copy()
            self._chart((0, z.y0, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0), [g[::-1]], z.room.index, [z.room.floor], z.storey)
            under = max((w.top(*w.poly.mean(0)) for w in self.zones if w.y0 < z.y0 - 1 and w.contains(*z.poly.mean(0), 0.2)), default=z.y0 - 0.33)
            self.prisms.append(([(p[0], y, p[1]) for p in z.poly for y in (float(under), z.y0)], 0))
        if not z.has_ceiling:
            return
        for i, (a, b, c) in enumerate(z.planes):
            p = np.column_stack([g[:, 0], np.zeros(len(g)), g[:, 1]])
            for j, (d, e, f) in enumerate(z.planes):
                if j != i and p is not None:
                    p = cut(p, a - d, 0.0, b - e, f - c)[0]
            if p is None:
                continue
            n = unit(np.array([a, -1.0, b]))
            self._chart((0, c, 0), (1, a, 0), (0, b, 1), n, [p[:, [0, 2]]], z.room.index, [z.room.ceiling], z.storey)
            self.prisms.append(([(q[0], a * q[0] + b * q[2] + c + up, q[2]) for q in p for up in (0.0, 0.12)], 0))

    def _gaps(self, z, i):
        """Where the edge is open to another zone: (s0, s1, zone)."""
        p, q = z.edge(i)
        l = np.linalg.norm(q - p)
        t = (q - p) / l
        n = np.array([-t[1], t[0]])
        out = []
        for w in self.zones:
            if w is z or w.room.space != z.room.space:
                continue
            for j in range(len(w.poly)):
                a, b = w.edge(j)
                if (b - a) @ t > -0.99 * np.linalg.norm(b - a) or abs((a - p) @ n) > 2e-3 or abs((b - p) @ n) > 2e-3:
                    continue
                s0, s1 = max((b - p) @ t, 0.0), min((a - p) @ t, l)
                if s1 - s0 > 1e-3:
                    out.append((s0, s1, w))
        return out

    def _strips(self, z, i, doors_only=False, levels=()):
        """Upright strips of wall that are left: (s0, s1, (y at s0 below, above), (y at s1 below, above))."""
        p, q = z.edge(i)
        l = np.linalg.norm(q - p)
        t = (q - p) / l
        at = lambda w, s: w.top(p[0] + t[0] * s, p[1] + t[1] * s)
        gaps = [(s0, s1, (lambda s, w=w: w.y0 + 0.0 * s), (lambda s, w=w: at(w, s))) for s0, s1, w in self._gaps(z, i)]
        gaps += [(a, b, (lambda s, v=c: v + 0.0 * s), (lambda s, v=d: v + 0.0 * s)) for a, b, c, d, solid in z.holes.get(i, []) if not (doors_only and solid)]
        lo, hi = (lambda s: z.y0 + 0.0 * s), (lambda s: at(z, s))
        xs = {0.0, float(l)}
        for g in gaps:
            xs |= {float(g[0]), float(g[1])}
        lines = [lo, hi] + [f for g in gaps for f in g[2:]]
        fine = np.linspace(0, l, 241)
        vals = np.array([np.broadcast_to(f(fine), fine.shape) for f in lines])
        for v in vals:                          # corners of polylines
            bend = np.abs(np.diff(v, 2)) > 1e-6
            for j in np.nonzero(bend)[0]:
                s0, s1 = fine[max(j - 1, 0)], fine[min(j + 3, 240)]
                f = lines[[k for k in range(len(vals)) if vals[k] is v or np.array_equal(vals[k], v)][0]]
                xs.add(_bend(f, s0, s1))
        for a in range(len(lines)):
            for b in range(a + 1, len(lines)):
                d = vals[a] - vals[b]
                for j in np.nonzero(d[:-1] * d[1:] < 0)[0]:
                    s = fine[j] + (fine[j + 1] - fine[j]) * d[j] / (d[j] - d[j + 1])
                    xs.add(float(s))
        xs = sorted(xs)
        xs = [x for j, x in enumerate(xs) if j == 0 or x - xs[j - 1] > 1e-4]
        out = []
        for a, b in zip(xs[:-1], xs[1:]):
            m, e = (a + b) / 2, min(1e-6, (b - a) / 4)
            f2 = lambda f: (float(f(a + e)), float(f(b - e)), float(f(m)))
            cur, end = f2(lo), f2(hi)
            for g in sorted((g for g in gaps if g[0] - 1e-6 < m < g[1] + 1e-6), key=lambda g: float(g[2](m))):
                g0, g1 = f2(g[2]), f2(g[3])
                if g0[2] > cur[2] + 1e-4:
                    top = g0 if g0[2] < end[2] else end
                    out.append((a, b, cur, top))
                if g1[2] > cur[2]:
                    cur = g1
                if cur[2] > end[2]:
                    break
            if end[2] > cur[2] + 1e-4:
                out.append((a, b, cur, end))
        final = []
        for a, b, u, v in out:
            for y in levels:
                if u[2] + 1e-4 < y < v[2] - 1e-4 and max(u[:2]) <= y <= min(v[:2]):
                    final.append((a, b, u, (y, y, y)))
                    u = (y, y, y)
            final.append((a, b, u, v))
        return final, l

    def _wall(self, z, i):
        room = z.room
        levels = [z.y0 + room.low[1]] if room.low else []
        strips, l = self._strips(z, i, levels=levels)
        if not strips:
            return
        p, q = z.edge(i)
        t = (q - p) / l
        open_ = self._gaps(z, i)
        sharp = [not any(g[0] < 1e-3 for g in open_), not any(g[1] > l - 1e-3 for g in open_)]
        # Neighbouring strips share corners.
        ys = {}
        for a, b, u, v in strips:
            ys.setdefault(round(a, 4), set()).update((round(u[0], 5), round(v[0], 5)))
            ys.setdefault(round(b, 4), set()).update((round(u[1], 5), round(v[1], 5)))
        polys, codes = [], []
        for a, b, u, v in strips:
            left = [y for y in sorted(ys[round(a, 4)]) if u[0] + 1e-4 < y < v[0] - 1e-4]
            right = [y for y in sorted(ys[round(b, 4)]) if u[1] + 1e-4 < y < v[1] - 1e-4]
            a2, b2 = a - (GROW if a < 1e-4 and sharp[0] else 0), b + (GROW if b > l - 1e-4 and sharp[1] else 0)
            down = GROW if abs(u[2] - z.y0) < 1e-3 else 0.0
            mid = (a + b) / 2
            up = GROW if abs(v[2] - float(z.top(*(p + t * mid)))) < 1e-3 else 0.0
            polys.append([(a2, u[0] - down)] + [(b2, u[1] - down)] + [(b2, y) for y in right] + [(b2, v[1] + up)] + [(a2, v[0] + up)] + [(a2, y) for y in left[::-1]])
            codes.append(room.low[0] if room.low and v[2] <= z.y0 + room.low[1] + 1e-3 else room.paper)
        n = np.array([-t[1], 0, t[0]])
        self._chart((p[0], 0, p[1]), (t[0], 0, t[1]), (0, 1, 0), n, polys, room.index, codes, z.storey)
        # Skirting where the wall meets the floor.
        k = self.fit[z.storey]
        runs = []
        for a, b, u, v in strips:
            if abs(u[2] - z.y0) < 1e-3 and v[2] - u[2] > 0.3:
                if runs and abs(runs[-1][1] - a) < 1e-3:
                    runs[-1][1] = b
                else:
                    runs.append([a, b])
        if z.has_floor and room.skirting:
            with self.frame(k, z, i, 0.0):
                for a, b in runs:
                    doors = [h for h in z.holes.get(i, []) if not h[4]]
                    a2 = a + (0.068 if any(abs(h[1] - a) < 1e-3 for h in doors) else 0)
                    b2 = b - (0.068 if any(abs(h[0] - b) < 1e-3 for h in doors) else 0)
                    if b2 - a2 > 0.03:
                        joinery.skirting(k, a2, b2, z.y0, room.skirting, "JOINERY", a < 1e-3 and not sharp[0], b > l - 1e-3 and not sharp[1])
        if room.low:
            with self.frame(k, z, i, 0.0):
                y = z.y0 + room.low[1]
                for a, b, u, v in strips:
                    if abs(v[2] - y) < 1e-3:
                        k.box(a, b, y - 0.004, y + 0.008, 0.0, 0.012, room.low[0], skip="kblr")
        # What one bumps into; panes count as wall.
        solid, _ = self._strips(z, i, doors_only=True)
        thick = self._thickness(z, i)
        with_ = []
        for a, b, u, v in solid:
            if with_ and abs(with_[-1][1] - a) < 1e-3 and abs(with_[-1][2][2] - u[2]) < 1e-3 and abs(u[0] - u[1]) + abs(v[0] - v[1]) < 1e-3 and abs(with_[-1][3][2] - v[2]) < 1e-3:
                with_[-1][1] = b
            else:
                with_.append([a, b, u, v])
        for a, b, u, v in with_:
            a2, b2 = a - (thick if a < 1e-4 and sharp[0] else 0), b + (thick if b > l - 1e-4 and sharp[1] else 0)
            if abs(u[0] - u[1]) + abs(v[0] - v[1]) < 1e-3:
                c = p + t * (a2 + b2) / 2 - n[[0, 2]] * thick / 2
                self.solids.append((c[0], (u[2] + v[2]) / 2 - 0.007, c[1], (b2 - a2) / 2, (v[2] - u[2]) / 2 + 0.002, thick / 2, float(np.arctan2(n[0], n[2])), 1))
            else:
                pts = []
                for s, y0, y1 in ((a2, u[0], v[0]), (b2, u[1], v[1])):
                    for back in (0.0, thick):
                        g = p + t * s - n[[0, 2]] * back
                        pts += [(g[0], y0, g[1]), (g[0], y1 + 0.02, g[1])]
                self.prisms.append((pts, 0))

    def _thickness(self, z, i):
        """Half of a wall between rooms, all of an outer one."""
        p, q = z.edge(i)
        t = (q - p) / np.linalg.norm(q - p)
        n = np.array([-t[1], t[0]])
        m = (p + q) / 2 - n * 0.16
        return 0.05 if any(w.contains(*m) and w.storey == z.storey for w in self.zones if w is not z) else 0.22

    # --- The house itself ------------------------------------------------------------------------------------------------------

    def _shell(self):
        """The finished model of the kit without its panes, its door leaves, and whatever stands in rooms."""
        if not _models:
            _models.update(pickle.load(open(CACHE, "rb")))
        m = _models[self.model]
        T = np.asarray(m["lists"][0]).reshape(-1, 3)
        code = np.round(m["U2"][:, 0]).astype(int) % 64
        mid, tc = m["P"][T].mean(1), code[T[:, 0]]
        keep = np.ones(len(T), bool)
        self.leaves = {}
        loose = np.isin(tc, [KIT[c] for c in ("GLASS", "DOOR", "CHROME", "RUBBER")])
        for o in self.open:
            q = np.column_stack([mid, np.ones(len(mid))]) @ np.linalg.inv(o["M"]).T
            inside = (q[:, 0] > o["x"] - 0.01) & (q[:, 0] < o["x"] + o["w"] + 0.01) & (q[:, 1] > o["y"] - 0.02) & (q[:, 1] < o["y"] + o["h"] + o["fan"] + 0.01) & (q[:, 2] > -o["depth"] - 0.06) & (q[:, 2] < 0.03) & loose
            if o["room"] is None:
                continue
            keep &= ~inside
            if o["kind"] == "door":
                self.leaves[o["id"]] = inside & (q[:, 1] < o["y"] + o["h"] - 0.02)
        rows = np.column_stack([m["P"], m["N"], m["UV"], m["U2"], m["C"]])
        def arrays(tris):
            use, at = np.unique(tris, return_inverse=True)
            return rows[use], at.reshape(-1, 3)
        leaves = {}
        for key, sel in self.leaves.items():
            leaves[key] = arrays(T[sel])
        self.leaves = leaves
        # Cut the rooms out of it.
        polys = [rows[t] for t in T[keep]]
        for z in self.zones:
            c = z.poly.mean(0)
            planes = [(0, -1, 0, -(z.y0 - 0.01))] + [(-a, 1, -b, d + 0.012) for a, b, d in z.planes]
            for i in range(len(z.poly)):
                p, q = z.edge(i)
                t = (q - p) / np.linalg.norm(q - p)
                planes.append((t[1], 0, -t[0], t[1] * p[0] - t[0] * p[1] + 0.012))
            lo, hi = z.poly.min(0) - 0.02, z.poly.max(0) + 0.02
            out = []
            for g in polys:
                a, b = g[:, :3].min(0), g[:, :3].max(0)
                if b[0] < lo[0] or a[0] > hi[0] or b[2] < lo[1] or a[2] > hi[1] or b[1] < z.y0:
                    out.append(g)
                    continue
                rest, pieces = g, []
                for pl in planes:
                    rest, away = cut(rest, *pl)
                    if away is not None:
                        pieces.append(away)
                    if rest is None:
                        break
                out += [g] if rest is None else pieces
            polys = out
        V, F = [], []
        n = 0
        for g in polys:
            V.append(g)
            F += [(n, n + j, n + j + 1) for j in range(1, len(g) - 1)]
            n += len(g)
        V = np.vstack(V)
        key = np.round(V * 4000).astype(np.int64)
        _, first, own = np.unique(key, axis=0, return_index=True, return_inverse=True)
        return V[first], own.reshape(-1)[np.array(F)]


def _bend(f, a, b):
    """Where a line with one corner has it."""
    fa, fb = float(f(a)), float(f(b))
    h = (b - a) * 1e-3
    ka, kb = (float(f(a + h)) - fa) / h, (fb - float(f(b - h))) / h
    if abs(ka - kb) < 1e-9:
        return (a + b) / 2
    return float(np.clip((fb - fa + ka * a - kb * b) / (ka - kb), a, b))
