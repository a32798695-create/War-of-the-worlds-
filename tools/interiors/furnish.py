"""What each kind of room needs, and what makes it look lived in. Every function takes the house, the room and a
seed; arrange.py finds the places. Plans may add things by hand before or after."""
import numpy as np

from arrange import Room, size
from fill import fill

KINDS = ("jug", "bird", "ship", "bowl", "box")


def pick(g, *a):
    return a[int(g.integers(len(a)))]


def small(g, n, avoid=()):
    """Things that stand about on shelves and sideboards."""
    all_ = [("photo", dict(cell=int(g.integers(9))), 0.09), ("photo", dict(cell=int(g.integers(9)), w=0.16, h=0.21), 0.10), ("ornament", dict(kind=pick(g, *KINDS)), 0.09),
            ("ornament", dict(kind=pick(g, *KINDS), code="CHINA_A"), 0.09), ("plant", dict(kind=pick(g, "geranium", "ivy", "cactus")), 0.17), ("candlesticks", {}, 0.11), ("flowers", {}, 0.13),
            ("magazines", {}, 0.18), ("open_book", {}, 0.14), ("radio", {}, 0.16), ("post", {}, 0.12), ("bottles", {}, 0.13), ("mantel_clock", {}, 0.15)]
    all_ = [a for a in all_ if a[0] not in avoid]
    return [all_[i] for i in g.permutation(len(all_))[:n]]


def lights(r, name="pendant", at=None, **kw):
    """The lamp under the ceiling, the switch beside the door, sockets."""
    x, z = at if at is not None else _middle(r)
    r.room.hang(float(x), float(z), name, **kw)
    way = next((w.at((a + b) / 2) for w in r.walls for a, b in w.doors), r.centre)
    r.hang("switch", near=(way, 3.0))


def _middle(r):
    """The point of the room farthest from its walls, near its centre."""
    from scipy import ndimage
    far = ndimage.distance_transform_edt(r.inside & (r.head > r.head.max() - 0.15)) * 0.05
    score = np.minimum(far, 1.6) - 0.25 * np.hypot(r.X - r.centre[0], r.Z - r.centre[1])
    score[~r.inside] = -9
    j, i = np.unravel_index(score.argmax(), score.shape)
    return r.X[j, i], r.Z[j, i]


def sills(r, share=0.7, kinds=("geranium", "cactus", "ivy")):
    """Pots and ornaments on window sills."""
    for w in r.walls:
        for s0, s1, sill, top in w.windows:
            if r.rng.random() > share or sill < 0.45 or s1 - s0 < 0.6:
                continue
            many = 1 if s1 - s0 < 1.0 else int(r.rng.integers(1, 4))
            for i in range(many):
                s = s0 + (s1 - s0) * (i + 0.5 + r.rng.uniform(-0.15, 0.15)) / many
                p = w.at(s, -0.075)
                if r.rng.random() < 0.65:
                    r.room.put("plant", float(p[0]), float(p[1]), float(r.rng.uniform(0, 6)), sill + 0.003, kind=pick(r.rng, *kinds), scale=0.62)
                else:
                    r.room.put("ornament", float(p[0]), float(p[1]), w.yaw, sill + 0.003, kind=pick(r.rng, *KINDS))


def pictures(r, n, sheet=None):
    for i in range(n):
        big = r.rng.random() < 0.35
        r.hang("picture", centre=0.5, cell=int(r.rng.integers(9)) if not big else int(r.rng.integers(4)), **(dict(w=0.58, h=0.44, sheet="PAINTINGS", mount=0) if big else pick(r.rng, dict(w=0.34, h=0.42), dict(w=0.40, h=0.30), dict(w=0.30, h=0.38))))


def heater(r):
    q = r.wall("radiator", clear=0.0, under=1.2, w=0.9, h=0.55, before=True, centre=0.3)
    return q


def rug(r, x, z, yaw, w=1.35, l=1.95, code="RUG_A"):
    m = r._patch(x, z, yaw, -w / 2, w / 2, -l / 2, l / 2)
    if m.sum() * 0.0025 > w * l * 0.96 and not (m & ~r.inside).any():
        r.room.put("rug", float(x), float(z), float(yaw), w=w, l=l, code=code)
        return True
    return False


def table_set(r, w=1.4, d=0.80, n=4, style="ladder", wall=False, near=None, round_=False, items=True, legs="turned"):
    """A table with its chairs, free in the room or with one side at a wall."""
    g = r.rng
    deep = 0.57
    def ends(x, z, yaw, against):
        c, s = np.cos(yaw), np.sin(yaw)
        put = lambda u, v, turn: r.put("chair", x + c * u + s * v, z - s * u + c * v, yaw + turn + g.uniform(-0.22, 0.22), solid=r._patch(x + c * u + s * v, z - s * u + c * v, yaw + turn, -0.21, 0.21, -0.08, 0.36), style=style)
        q = r.put("round_table" if round_ else "table", x, z, yaw, solid=r._patch(x, z, yaw, -w / 2, w / 2, -d / 2, d / 2), **(dict(r=w / 2) if round_ else dict(w=w, d=d, legs=legs)))
        q.box, q.at, q.wall, q.yaw = [-w / 2, w / 2, -d / 2, d / 2, 0.75], np.array([x, z]), None, yaw
        sides = [1] if against else [1, -1]
        left = n
        cols = [0.0] if w < 1.05 else ([-w / 4, w / 4] if w < 1.75 else [-w / 3, 0.0, w / 3])
        for v in sides:
            for u in cols:
                if left > 0:
                    put(u, v * (d / 2 + 0.43 + g.uniform(0, 0.10)), np.pi if v > 0 else 0.0)
                    left -= 1
        for u in (1, -1):
            if left > 0:
                # At the short ends.
                a, b = u * (w / 2 + 0.44), 0.0
                px, pz = x + c * a, z - s * a
                m = r._patch(px, pz, yaw - u * np.pi / 2, -0.21, 0.21, -0.1, 0.4)
                if not (m & (~r.inside | r.solid & ~r._patch(x, z, yaw, -w / 2, w / 2, -d / 2, d / 2) | r.keep)).any():
                    put(a, b, -u * np.pi / 2)
                left -= 1
        if items:
            things = [("fruit", {}, 0.15), ("newspaper", {}, 0.16), ("teapot", {}, 0.15), ("flowers", {}, 0.12), ("place_setting", dict(food=True), 0.2), ("magazines", {}, 0.17), ("candlesticks", {}, 0.11), ("tray", {}, 0.22), ("mug", {}, 0.06)]
            r.line(q, [things[i] for i in g.permutation(len(things))[:3]], depth=0.0)
        return q
    if not wall:
        spots = r.spread(0.15)
        if near is not None:
            spots.sort(key=lambda p: np.hypot(p[0] - near[0], p[1] - near[1]))
        for x, z in spots[:120]:
            for yaw in (0.0, np.pi / 2) if g.random() < 0.5 else (np.pi / 2, 0.0):
                if r.test(x, z, yaw, [-w / 2, w / 2, -d / 2 - deep, d / 2 + deep, 0.95], 0.0) is not None:
                    return ends(x, z, yaw, False)
    best = []
    for k in r.walls:
        for s in np.arange(w / 2 + 0.05, k.l - w / 2 - 0.05, 0.1):
            if not k.is_free(s - w / 2, s + w / 2, 0.0, 0.6):
                continue
            p = k.at(s, d / 2 + 0.03)
            best.append((g.random() * 0.4 - (0 if near is None else np.hypot(p[0] - near[0], p[1] - near[1])), p[0], p[1], k.yaw))
    for _, x, z, yaw in sorted(best, reverse=True)[:60]:
        if r.test(x, z, yaw, [-w / 2, w / 2, -d / 2, d / 2 + deep, 0.95], 0.0) is not None:
            return ends(x, z, yaw, True)
    return None


# --- Living rooms --------------------------------------------------------------------------------------------------------

def living(h, room, seed=0, fire=None, tv=True, eat=0, lamp="cone", arms="roll", feet="WOOD_A", fire_style=None, coffee="shelf"):
    """fire: (x, z, yaw, width) in front of the chimney breast. eat: chairs of a table in the same room."""
    r = Room(h, room, seed)
    g = r.rng
    f, focus = None, None
    if fire:
        x, z, yaw, w = fire
        style = fire_style or pick(g, "stove", "tiled", "mantel", "wood")
        f = r.free("fireplace", [(x, z, yaw)], clear=0.65, style=style, w=w)
        if f:
            focus = np.array([x, z]) + 0.3 * np.array([np.sin(yaw), np.cos(yaw)])
            r.lean(f)
            r.line(f, small(g, 4, ("magazines", "radio", "post", "bottles", "open_book")), depth=0.09)
            r.hang("picture", above=f, y=0.33, w=0.62, h=0.46, sheet="PAINTINGS", cell=int(g.integers(4)), mount=0) if g.random() < 0.6 else r.hang("wall_mirror", above=f, y=0.30, w=0.60, h=0.48)
            if style in ("stove", "wood"):
                r.wall("log_basket", near=(focus, 1.0), clear=0.0), r.wall("fire_irons", near=(focus, 1.5), clear=0.0)
    table = None
    if eat:
        for w, d, n in ((1.4, 0.80, eat), (1.2, 0.75, min(eat, 4)), (0.95, 0.70, 2)):
            table = table_set(r, w, d, n, pick(g, "ladder", "spindle", "slat"), near=eat_at(r, focus), wall=False)
            if table:
                break
        if table:
            r.room.hang(float(table.at[0]), float(table.at[1]), "pendant", style=pick(g, "enamel", "globe", "cone"), drop=0.55)
    screen = None
    def set_tv():
        t = r.wall("tv_stand", w=pick(g, 0.80, 0.90), high=1.02, corner=0.9, clear=0.8, toward=(r.centre, 0.5), near=(focus, 0.35) if focus is not None else None, code=pick(g, "WOOD_A", "WOOD_C"))
        if t:
            t.on("television", 0.0, 0.02)
        return t
    if tv and focus is None:
        screen = set_tv()
        focus = screen.at if screen else r.centre
    if focus is None:
        focus = r.centre
    away = table.at if table is not None else None
    sofa = None
    for w, seats in ((1.95, 3), (1.72, 2), (1.5, 2)) if r.area > 13 else ((1.72, 2), (1.5, 2)):
        sofa = r.wall("sofa", w=w, seats=seats, arms=arms, throw=bool(g.random() < 0.5), feet=feet, gap=0.05, high=0.80, clear=0.5, toward=(focus, 1.7), under=0.15, reach=True, far=(away, 0.35) if away is not None else None,
                      wish=lambda m, wl, s: -0.45 * abs(np.linalg.norm(m - focus) - 2.5))
        if sofa:
            break
    mid = focus
    if sofa:
        n = np.array([np.sin(sofa.wall.yaw), np.cos(sofa.wall.yaw)])
        front = sofa.at + n * (sofa.box[3] + 0.42)
        mid = front * 0.6 + focus * 0.4
        # Nothing stands between them and what they look at.
        d = focus - sofa.at
        r.front |= r._patch(*sofa.at, float(np.arctan2(d[0], d[1])), -0.45, 0.45, 0.0, float(np.linalg.norm(d)))
    if tv and screen is None:
        screen = set_tv()
    if sofa:
        c = r.free("coffee_table", [(*(front + n * 0.26), sofa.wall.yaw), (*(front + n * 0.32), sofa.wall.yaw)], before=True, style=coffee, w=0.92, d=0.48)
        if c:
            r.line(c, [("magazines", {}, 0.17), ("mug", {}, 0.06), pick(g, ("open_book", {}, 0.14), ("fruit", {}, 0.15), ("candlesticks", {}, 0.11))], depth=0.0)
        rug(r, *(front + n * 0.30), sofa.wall.yaw + np.pi / 2) or rug(r, *(front + n * 0.30), sofa.wall.yaw + np.pi / 2, 1.0, 1.5)
        side = r.wall("side_table", w=0.40, d=0.36, high=1.0, near=(sofa.at + n * 0.3, 2.0), clear=0.0)
        if side:
            side.on("table_lamp", 0.0, 0.18, style=pick(g, "vase", "ball", "wood"))
    for i in range(1 if r.area < 12 else 2):
        name = pick(g, "wingchair", "armchair") if i == 0 else "armchair"
        kw = dict(arms=arms) if name == "armchair" else {}
        places = []
        for a in np.linspace(0, 2 * np.pi, 25)[:-1]:
            for q in (1.25, 1.5, 1.8, 2.1):
                p = mid + q * np.array([np.cos(a), np.sin(a)])
                places.append((g.random() * 0.5 - 0.5 * np.linalg.norm(p - focus) + 0.35 * np.linalg.norm(p - r.centre), p[0], p[1], float(np.arctan2(mid[0] - p[0], mid[1] - p[1]))))
        r.free(name, [p[1:] for p in sorted(places, reverse=True)], clear=0.35, reach=True, **kw)
    r.wall("floor_lamp", corner=0.8, clear=0.0, style="wood") if g.random() < 0.6 else None
    big = [("bookcase", dict(w=0.90, h=1.85), None), ("sideboard", dict(w=1.25, h=0.78, d=0.42), 0.21), ("bookcase", dict(w=0.70, h=1.30, full=0.95), None), ("chest", dict(w=0.80, h=0.86, d=0.42, rows=3), 0.21), ("console", dict(w=0.9), 0.15)]
    for i in g.permutation(len(big))[:2 if r.area < 12 else (3 if r.area < 18 else 4)]:
        name, kw, z = big[i]
        q = r.wall(name, clear=0.45, centre=0.3, corner=0.3, far=(focus, 0.05), **kw)
        if q and z:
            r.line(q, small(g, int(g.integers(3, 5))) + ([("hifi", {}, 0.42)] if name == "sideboard" and g.random() < 0.5 else []), depth=z)
            if g.random() < 0.7:
                r.hang("picture", above=q, w=0.58, h=0.44, sheet="PAINTINGS", cell=int(g.integers(4)), mount=0, y=0.06)
    r.wall("plant", kind=pick(g, "rubber", "fern"), corner=0.9, clear=0.0, under=0.4, high=1.2)
    if sofa:
        r.hang("picture", above=sofa, w=0.50, h=0.38, cell=int(g.integers(9)), y=0.05)
    pictures(r, 2 if r.area < 14 else 3)
    if g.random() < 0.5:
        r.hang("wall_clock", face=int(g.integers(2)))
    heater(r)
    if g.random() < 0.35:
        r.wall("pet_basket", clear=0.0, corner=0.6)
    sills(r)
    r.hang("socket")
    lights(r, "pendant", at=(mid * 0.5 + r.centre * 0.5) if table is None else mid, style=lamp, drop=0.30) if r._cell(r.inside, mid * 0.5 + r.centre * 0.5) else lights(r, "pendant", style=lamp, drop=0.30)
    fill(r, "living", seed)
    return r


def eat_at(r, focus):
    """The part of the room farthest from the fire."""
    parts = [z.poly for z in r.zones if np.ptp(z.poly[:, 0]) * np.ptp(z.poly[:, 1]) > 5.0]
    if len(parts) > 1:
        # A room of two parts: one to sit in, one to eat in.
        d = [np.linalg.norm(p.mean(0) - (r.centre if focus is None else focus)) for p in parts]
        return parts[int(np.argmax(d))].mean(0) if focus is not None else min(parts, key=lambda p: np.ptp(p[:, 0]) * np.ptp(p[:, 1])).mean(0)
    if focus is None:
        return r.centre
    d = r.centre - focus
    return r.centre + d * 0.8


def dining(h, room, seed=0, n=4, lamp="cone", fire=None, style=None):
    r = Room(h, room, seed)
    g = r.rng
    if fire:
        f = r.free("fireplace", [fire[:3]], clear=0.6, style=pick(g, "tiled", "mantel"), w=fire[3])
        if f:
            r.lean(f)
            r.line(f, small(g, 3, ("magazines", "radio", "post", "bottles", "open_book")), depth=0.09)
            r.hang("wall_mirror", above=f, y=0.30, w=0.60, h=0.48)
    style = style or pick(g, "ladder", "spindle", "slat")
    t = None
    for w, d, m in ((1.8, 0.88, 6), (1.5, 0.82, 4), (1.2, 0.75, 4), (0.95, 0.70, 2)):
        if m <= max(n, 4) or n >= 6:
            t = table_set(r, w, d, min(m, n), style)
            if t:
                break
    if t:
        rug(r, *t.at, t.yaw + np.pi / 2, 1.6, 2.2) if r.area > 9 else None
        r.room.hang(float(t.at[0]), float(t.at[1]), "pendant", style=lamp, drop=0.55)
    for name, kw, z in (("dresser", dict(w=1.15), None), ("sideboard", dict(w=1.35), 0.22), ("bookcase", dict(w=0.80, h=1.82), None)):
        if g.random() < 0.75:
            q = r.wall(name, clear=0.45, centre=0.6, **kw)
            if q and z:
                r.line(q, small(g, 4), depth=z)
    pictures(r, 3)
    r.hang("wall_clock", face=0) if g.random() < 0.5 else None
    heater(r)
    r.wall("plant", kind="rubber", corner=0.9, clear=0.0, high=1.2)
    sills(r)
    r.hang("socket")
    way = next((w.at((a + b) / 2) for w in r.walls for a, b in w.doors), r.centre)
    r.hang("switch", near=(way, 3.0))
    if t is None:
        lights(r, "pendant", style=lamp, drop=0.3)
    fill(r, "dining", seed)
    return r


# --- Kitchens ----------------------------------------------------------------------------------------------------------------

def _fill(g, length, first=()):
    """Cupboards for a length of wall: (kind, width) that add up to it."""
    out = [k for k in first if k[1] <= length + 0.01]
    length -= sum(k[1] for k in out)
    n = int(np.ceil(length / 0.62)) if length > 0.18 else 0
    for i in range(n):
        out.append((pick(g, "doors", "drawers", "doors", "open_doors") if length / n > 0.38 else "doors", round(length / n, 3)))
    if n == 0 and length > 0.01 and out:
        out[-1] = (out[-1][0], round(out[-1][1] + length, 3))
    return out


def kitchen(h, room, seed=0, style="panel", handle="knob", table=4, chairs=None, range_=False, lamp="enamel", most=3.4):
    r = Room(h, room, seed)
    g = r.rng
    best = []
    for w in r.walls:
        for a, b in r.strip(w):
            win = [q for q in w.windows if q[0] > a - 0.2 and q[1] < b + 0.2]
            if any(q[2] < 0.70 for q in win):
                continue
            best.append((min(b - a, 3.0) + (1.6 if win else 0.0) + g.random() * 0.4 - (3.0 if b - a < 1.55 else 0.0), r.walls.index(w), a, b, win))
    best.sort(key=lambda v: v[0], reverse=True)
    things = []
    ends = []
    def run(w, a, units, splash, left, right):
        p = w.at(a)
        total = sum(u[1] for u in units)
        m = r._patch(p[0], p[1], w.yaw, 0.0, total, 0.0, 0.62)
        r.put("run", p[0], p[1], w.yaw, solid=m, units=tuple(units), style=style, handle=handle, splash=splash, left=left, right=right)
        r.front |= r._patch(p[0], p[1], w.yaw, 0.05, total - 0.05, 0.6, 1.25)
        w.taken.append((a, a + total, 0.0, 1.40))
        x = a
        for kind, width in units:
            if kind in ("doors", "drawers", "washer", "open_doors", "corner") and width > 0.34:
                things.append((w, x + width / 2))
            if kind == "sink":
                r.put("draining_rack", *w.at(x + width * 0.78, 0.30), w.yaw, 0.905)
            if kind == "cooker":
                r.cooker = (w, x, x + width)
            x += width
        ends.extend([w.at(a, 0.3), w.at(a + total, 0.3)])
    r.cooker = None
    for _, k, a, b, win in best:
        w = r.walls[k]
        # Which end goes round the corner.
        other = {}
        for v in r.walls:
            if a < 0.03 and np.linalg.norm(v.q - w.p) < 0.02 and abs(v.t @ w.t) < 0.1:
                s = [q for q in r.strip(v) if q[1] > v.l - 0.03]
                if s:
                    other[-1] = (v, s[0])
            if b > w.l - 0.03 and np.linalg.norm(v.p - w.q) < 0.02 and abs(v.t @ w.t) < 0.1:
                s = [q for q in r.strip(v) if q[0] < 0.03]
                if s:
                    other[1] = (v, s[0])
        def length(e):
            v, (c, d) = other[e]
            low = [q for q in v.windows if q[2] < 0.70]
            for q in low:
                c, d = (max(c, q[1] + 0.05), d) if e < 0 else (c, min(d, q[0] - 0.05))
            return d - c
        turn = max(other, key=lambda e: length(e) + g.random() * 0.6) if other else 0
        legs = turn != 0 and length(turn) > 1.25
        a2, b2 = (a + 0.61 if legs and turn < 0 else a), (b - 0.61 if legs and turn > 0 else b)
        if b2 - a2 < 1.0:
            legs, a2, b2 = False, a, b
        mid = np.clip((win[0][0] + win[0][1]) / 2 if win else (a2 + b2) / 2, a2 + 0.5, b2 - 0.5)
        if b2 - a2 > most:
            a2 = max(a2, mid - most / 2) if not (legs and turn < 0) else a2
            b2 = min(b2, a2 + most) if not (legs and turn > 0) else b2
            a2 = max(a2, b2 - most) if not (legs and turn < 0) else a2
        cook = [("cooker", 0.6)] if not legs else []
        wash = [("washer", 0.6)]
        left, right = mid - 0.5 - a2, b2 - mid - 0.5
        if left > right:
            L, R = _fill(g, left, (wash if left > 1.1 or not cook else []) + (cook if left > 1.1 or not wash else [])), _fill(g, right)
        else:
            L, R = _fill(g, left), _fill(g, right, (wash if right > 1.1 or not cook else []) + (cook if right > 1.1 or not wash else []))
        if cook and not any(u[0] == "cooker" for u in L + R):
            if max(left, right) >= 0.6:
                if left > right:
                    L = _fill(g, left, cook)
                else:
                    R = _fill(g, right, cook)
        if left > right:
            L = L[::-1]
        for q in (L, R):
            if not q and 0.01 < (left if q is L else right):
                pass
        sink = 1.0 + (left if not L else 0.0) + (right if not R else 0.0)
        units = L + [("sink", round(sink, 3))] + R
        run(w, a2, units, None if win and win[0][2] < 1.36 else 0.46, not (legs and turn < 0), not (legs and turn > 0))
        if legs:
            v, _ = other[turn]
            l = min(length(turn), 2.75)
            body = [("cooker", 0.6)] + ([] if l < 1.9 else [])
            rest = _fill(g, l - 0.61 - 0.6)
            half = len(rest) // 2 + len(rest) % 2
            if turn > 0:
                run(v, 0.0, [("corner", 0.61)] + rest[:half] + body + rest[half:], 0.46, False, True)
            else:
                run(v, v.l - l, rest[half:] + body + rest[:half] + [("corner", 0.61)], 0.46, True, False)
        break
    if r.cooker:
        w, a, b = r.cooker
        if w.is_free(a, b, 1.5, 2.3):
            p = w.at((a + b) / 2)
            r.put("hood", p[0], p[1], w.yaw)
            w.taken.append((a - 0.01, b + 0.01, 1.4, 2.4))
    end = ends[int(g.integers(len(ends)))] if ends else r.centre
    r.wall("fridge", h=pick(g, 1.45, 1.70), near=(end, 0.7), corner=0.5, clear=0.45)
    # Cupboards on the wall over the worktop.
    for w in r.walls:
        for a, b, y0, y1 in [t for t in w.taken if t[2] == 0.0 and t[3] == 1.40]:
            x = a + 0.05
            while x < b - 0.42:
                l = min(b - x, 0.9)
                while l > 0.4 and not w.is_free(x, x + l, 1.42, 2.1):
                    l -= 0.1
                if l > 0.4 and r.head[r._patch(*w.at(x + l / 2, 0.17), w.yaw, -0.1, 0.1, -0.1, 0.1)].min(initial=9) > 2.2:
                    p = w.at(x)
                    r.put("wall_units", p[0], p[1], w.yaw, units=(round(l / 2, 2), round(l / 2, 2)) if l > 0.7 else (round(l, 2),), style=style, handle=handle)
                    w.taken.append((x, x + l, 1.40, 2.2))
                    x += l + 0.02
                else:
                    x += 0.1
    stuff = [("kettle_electric", {}), ("toaster", {}), ("bread_bin", {}), ("fruit", {}), ("loaf", {}), ("bottles", {}), ("teapot", {}), ("scales", {}), ("mug", {}), ("tray", {}), ("radio", {})]
    order = [stuff[0], stuff[1]] + [stuff[i] for i in 2 + g.permutation(len(stuff) - 2)]
    for (w, s), (name, kw) in zip([things[i] for i in g.permutation(len(things))], order):
        r.put(name, *w.at(s + g.uniform(-0.06, 0.06), 0.27 + g.uniform(-0.03, 0.05)), w.yaw + g.uniform(-0.3, 0.3), 0.905, **kw)
    chairs = chairs or pick(g, "ladder", "spindle", "slat")
    t = None
    if table:
        for w, d, n in ((1.25, 0.78, table), (1.0, 0.70, 2), (0.8, 0.62, 2)):
            t = table_set(r, w, d, n, chairs, wall=w < 1.2 and g.random() < 0.6)
            if t:
                break
    if t:
        r.room.hang(float(t.at[0]), float(t.at[1]), "pendant", style=lamp, drop=0.55)
    if r.area > 11:
        r.wall("dresser", w=1.15, clear=0.5, centre=0.3)
    elif g.random() < 0.6:
        r.wall("bookcase", w=0.70, h=1.30, full=0.6, clear=0.4)
    r.wall("bin_", clear=0.0, corner=0.3, near=(end, 0.2))
    for name, kw, share in (("wall_clock", dict(face=1), 0.9), ("calendar", {}, 0.8), ("pinboard", {}, 0.6), ("shelf", dict(w=0.75, seed=int(g.integers(3)), deep=True), 0.7), ("plates_on_wall", {}, 0.4), ("broom", {}, 0.5)):
        if g.random() < share:
            r.hang(name, **kw)
    heater(r)
    if g.random() < 0.3:
        r.wall("pet_basket", clear=0.0, corner=0.6)
    sills(r, 0.5)
    lights(r, "ceiling_light", style=pick(g, "tube", "dish", "spots"))
    fill(r, "kitchen", seed)
    return r


# --- Bathrooms -----------------------------------------------------------------------------------------------------------------

def bathroom(h, room, seed=0, bath=True, low=True, cabinet=None):
    r = Room(h, room, seed)
    g = r.rng
    done = None
    if bath:
        for l in (1.70, 1.55):
            for kw, high in ((dict(shower=True, curtain=True), 2.05), (dict(shower=False, curtain=False), 0.62)):
                done = r.wall("bath", l=l, w=0.70, high=high, corner=1.0, clear=0.45, under=0.4, gap=0.0, **kw)
                if done:
                    break
            if done:
                break
    if not done:
        # A shower in a corner: walls behind and at the left of it.
        for w in sorted(r.walls, key=lambda v: g.random()):
            before = next((v for v in r.walls if np.linalg.norm(v.q - w.p) < 0.02), None)
            if before is None or w.l < 0.85 or before.l < 0.85 or not w.is_free(0.0, 0.8, 0.1, 2.0) or not before.is_free(before.l - 0.8, before.l, 0.1, 2.0):
                continue
            p = w.at(0.0)
            m = r.test(p[0], p[1], w.yaw, [0.0, 0.8, 0.0, 0.8, 2.06], 0.4)
            if m is not None:
                r.put("shower", p[0], p[1], w.yaw, solid=m, w=0.8)
                w.taken.append((0.0, 0.85, 0.0, 2.1)), before.taken.append((before.l - 0.85, before.l, 0.0, 2.1))
                break
    t = r.wall("toilet", low=low, high=1.0 if low else 2.1, clear=0.45, gap=0.0, corner=0.3, under=0.3, reach=True)
    b = r.wall("basin", cabinet=bool(g.random() < 0.4) if cabinet is None else cabinet, high=0.90, clear=0.5, gap=0.0, centre=0.3, reach=True)
    if b:
        (r.hang("bath_cabinet", above=b) if g.random() < 0.5 else None) or r.hang("wall_mirror", above=b, w=0.40, h=0.50)
    r.hang("towel_rail", w=0.45 if r.area < 5 else 0.60) if g.random() < 0.8 else None
    if done:
        n = np.array([np.sin(done.wall.yaw), np.cos(done.wall.yaw)])
        r.room.put("bathmat", *(done.at + n * 1.02).tolist(), done.wall.yaw)
    if r.area > 4.5:
        r.wall("laundry", clear=0.0, corner=0.8)
        r.wall("chest", w=0.60, h=0.80, d=0.36, rows=4, clear=0.35) if g.random() < 0.4 else None
    if r.area > 6:
        r.wall("chair", style="spindle", code="WOOD_B", clear=0.0, corner=0.4)
    r.wall("scales", clear=0.0, before=True, corner=0.3) if g.random() < 0.5 else None
    r.hang("airing_cupboard") if r.area > 5 and g.random() < 0.4 else None
    heater(r) if r.area > 5 else None
    sills(r, 0.5, ("cactus", "ivy"))
    lights(r, "ceiling_light", style=pick(g, "dish", "globe") if False else "dish")
    return r


# --- Bedrooms ------------------------------------------------------------------------------------------------------------------------

def bedroom(h, room, seed=0, w=1.40, style=None, duvet="DUVET_A", lamp="cone", work=False, unmade=None, rug_code="RUG_B"):
    r = Room(h, room, seed)
    g = r.rng
    style = style or pick(g, "slat", "iron", "padded", "divan")
    unmade = bool(g.random() < 0.3) if unmade is None else unmade
    bed = None
    for width in ((w, 1.35, 0.92) if w > 1.0 else (w, 0.85)):
        for near in ((0.50, 0.50), (0.50, 0.0), (0.0, 0.50), (0.0, 0.0)) if width > 1.0 else ((0.0, 0.45), (0.45, 0.0), (0.0, 0.0)):
            bed = r.wall("bed", w=width, style=style, duvet=duvet, unmade=unmade, clear=0.45 if width > 1 else 0.25, extra=near, centre=0.7 if width > 1 else 0.0, corner=0.0 if width > 1 else 0.6, high=0.98, gap=0.02, reach=(width / 2 + 0.40 if near[1] > 0.3 else -width / 2 - 0.40, 1.15) if max(near) > 0.3 else True)
            if bed:
                break
        if bed:
            break
    if bed:
        half = -bed.box[0]
        for s in (1, -1):
            q = r.wall("bedside", clear=0.0, before=True, near=(bed.wall.at(bed.s + s * (half + 0.24), 0.2), 6.0), only=lambda k: k is bed.wall, where=lambda m, w, at: abs(at - bed.s - s * (half + 0.24)) < 0.10)
            if q:
                q.on("table_lamp", 0.0, 0.2, style=pick(g, "ball", "wood", "vase"))
                if s < 0 or width < 1:
                    q.on("alarm_clock", 0.12, 0.30, 0.2)
                else:
                    q.on("open_book", -0.06, 0.30, 0.3) if g.random() < 0.5 else q.on("mug", 0.12, 0.30)
            if width < 1.0:
                break
        n = np.array([np.sin(bed.wall.yaw), np.cos(bed.wall.yaw)])
        t = bed.wall.t
        for s in (1, -1):
            p = bed.at + n * 1.2 + t * s * (half + 0.55)
            if rug(r, *p, bed.wall.yaw, 0.8, 1.4, rug_code):
                r.room.put("slippers", *(bed.at + n * 1.55 + t * s * (half + 0.30)).tolist(), bed.wall.yaw + s * 1.4)
                break
        r.hang("picture", above=bed, w=0.50, h=0.38, cell=int(g.integers(9)), y=0.06)
    r.wall("wardrobe", clear=0.55, corner=0.7, code=pick(g, "WOOD_A", "WOOD_B"), mirror=bool(g.random() < 0.5), **(dict(w=1.0, h=1.88, d=0.54) if r.area > 9 else dict(w=0.85, h=1.80, d=0.52)))
    if work:
        q = r.wall("desk", w=1.10, clear=0.6, under=0.8, computer=bool(g.random() < 0.7), high=0.80 if False else 1.0)
        if q:
            n = np.array([np.sin(q.wall.yaw), np.cos(q.wall.yaw)])
            r.free("chair", [(*(q.at + n * 1.06), q.wall.yaw + np.pi), (*(q.at + n * 1.12), q.wall.yaw + np.pi + 0.4)], before=True, style="slat", code="WOOD_B")
        r.wall("bookcase", w=0.70, h=1.30, full=0.95, clear=0.35)
    else:
        q = r.wall("chest", w=0.86, h=0.92, clear=0.5, centre=0.3)
        if q:
            r.line(q, small(g, 3, ("radio", "bottles", "post", "magazines")), depth=0.22)
            r.hang("wall_mirror", above=q, w=0.42, h=0.56, y=0.08)
        if r.area > 10:
            d = r.wall("dressing_table", w=1.0, clear=0.55, under=0.0, centre=0.3)
            if d:
                n = np.array([np.sin(d.wall.yaw), np.cos(d.wall.yaw)])
                r.free("stool", [(*(d.at + n * 0.62), d.wall.yaw)], before=True, h=0.45, r=0.19)
        c = r.wall("chair", style="spindle", code="WOOD_B", clear=0.0, corner=0.4)
        if c:
            c.on("clothes", 0.0, 0.20, 0.3, 0.46)
    if r.area > 13:
        r.wall("bookcase", w=0.80, h=1.10, clear=0.35)
        r.wall("wingchair", clear=0.3, corner=0.5) if g.random() < 0.5 else None
    r.wall("laundry" if g.random() < 0.4 else "waste_basket", clear=0.0, corner=0.7)
    r.wall("suitcase", clear=0.0, corner=0.5) if g.random() < 0.3 else None
    pictures(r, 2)
    heater(r)
    sills(r, 0.5)
    r.hang("socket")
    lights(r, "pendant", style=lamp, drop=0.26)
    fill(r, "bedroom", seed)
    return r


# --- Halls and the rest ----------------------------------------------------------------------------------------------------------------

def hall(h, room, seed=0, lamp="dish", meter=True):
    r = Room(h, room, seed)
    g = r.rng
    way = next((d["middle"] for d in h.doors if d["outer"] is not None and room.index in (d["a"], d["b"]) and d["name"] == "front"), None)
    if way is not None:
        d = next(d for d in h.doors if d["outer"] is not None and room.index in (d["a"], d["b"]) and d["name"] == "front")
        n = np.array([d["normal"][0], d["normal"][2]])
        r.room.put("doormat", *(np.array([way[0], way[2]]) + n * 0.42).tolist(), float(np.arctan2(n[0], n[1])))
    at = np.array([way[0], way[2]]) if way is not None else r.centre
    c = r.hang("coats", near=(at, 0.6), w=0.80, n=3, deep=True) or r.hang("coats", near=(at, 0.6), w=0.55, n=2, deep=True)
    if c:
        r.wall("boots", clear=0.0, near=(c.at, 3.0))
    for w, d in ((0.80, 0.28), (0.60, 0.24)):
        q = r.wall("console", w=w, d=d, h=0.76, clear=0.0, centre=0.2)
        if q:
            r.line(q, [("telephone", {}, 0.15), ("keys", {}, 0.08)] + ([("flowers", {}, 0.11)] if w > 0.7 else []), depth=d / 2)
            r.hang("wall_mirror", above=q, w=0.40, h=0.52, y=0.05)
            break
    r.wall("umbrella_stand", clear=0.0, near=(at, 0.8), corner=0.5)
    r.hang("meter_box", near=(at, 1.0)) if meter else None
    pictures(r, 2 if r.area < 6 else 4)
    if r.area > 7:
        r.wall("chair", style="spindle", clear=0.0), r.wall("wall_clock") if False else r.hang("wall_clock", face=0)
        heater(r)
    r.hang("thermostat")
    sills(r)
    lights(r, "ceiling_light" if lamp == "dish" else "pendant", style=lamp)
    return r


def landing(h, room, seed=0, lamp="cone"):
    r = Room(h, room, seed)
    g = r.rng
    q = r.wall("chest", w=0.72, h=0.80, d=0.36, rows=3, clear=0.0) or r.wall("bookcase", w=0.70, h=1.10, clear=0.0) or r.wall("console", w=0.60, d=0.24, clear=0.0)
    if q and q.box[4] < 1.0:
        r.line(q, small(g, 2, ("radio", "bottles", "magazines")), depth=0.17)
    r.hang("airing_cupboard") if g.random() < 0.6 else None
    pictures(r, 3)
    sills(r)
    lights(r, "pendant", style=lamp, drop=0.28)
    return r


def store(h, room, seed=0, washer=False):
    """Box room, larder or scullery."""
    r = Room(h, room, seed)
    g = r.rng
    if washer:
        for w in sorted(r.walls, key=lambda v: -v.l):
            for a, b in r.strip(w):
                l = min(b - a, 1.8)
                p = w.at(a)
                if l >= 1.2 and r.test(p[0], p[1], w.yaw, [0.0, l, 0.0, 0.62, 0.95], 0.5) is not None:
                    r.put("run", p[0], p[1], w.yaw, solid=r._patch(p[0], p[1], w.yaw, 0, l, 0, 0.62), units=(("washer", 0.6), ("sink", round(l - 0.6, 2))) if l < 1.7 else (("washer", 0.6), ("doors", round(l - 1.6, 2)), ("sink", 1.0)), splash=None)
                    w.taken.append((a, a + l, 0.0, 1.4))
                    washer = False
                    break
            if not washer:
                break
    for name, kw in (("bookcase", dict(w=0.80, h=1.85, full=0.5)), ("boxes", {}), ("ironing_board", {}), ("suitcase", {}), ("bucket", {}), ("broom", {}), ("laundry", {})):
        if g.random() < 0.8:
            r.hang(name, **kw) if name in ("broom", "ironing_board") else r.wall(name, clear=0.0, corner=0.4, **kw)
    r.hang("shelf", w=0.9, seed=1, deep=True)
    r.hang("boiler") if g.random() < 0.5 else None
    lights(r, "pendant", style="bulb", drop=0.25)
    return r


def study(h, room, seed=0, lamp="globe"):
    r = Room(h, room, seed)
    g = r.rng
    q = r.wall("desk", w=1.15, clear=0.6, under=0.6, computer=bool(g.random() < 0.6), high=0.8)
    if q:
        n = np.array([np.sin(q.wall.yaw), np.cos(q.wall.yaw)])
        r.free("chair", [(*(q.at + n * 1.06), q.wall.yaw + np.pi)], before=True, style="slat")
    for i in range(3 if r.area > 8 else 2):
        r.wall("bookcase", w=0.90, h=1.85, clear=0.4)
    r.wall("wingchair", clear=0.35, corner=0.5, reach=True) if r.area > 7 else None
    r.wall("chest", w=0.72, h=0.90, d=0.42, clear=0.35)
    rug(r, *_middle(r), 0.0, 1.2, 1.7)
    r.wall("waste_basket", clear=0.0), r.wall("plant", kind="fern", corner=0.6, clear=0.0)
    pictures(r, 3), heater(r), sills(r), r.hang("wall_clock", face=1), r.hang("socket")
    lights(r, "pendant", style=lamp, drop=0.28)
    fill(r, "study", seed)
    return r
