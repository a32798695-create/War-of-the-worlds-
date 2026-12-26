"""Second round through large rooms that still look bare: corners to read in, a small table at the window, one more
chest or shelf, plants, pictures on walls that have none. Rooms with enough in them stay as they are."""
import numpy as np
from scipy import ndimage

from arrange import BODY, STEP

GOAL = 0.30                 # share of the floor something stands on
KINDS = ("jug", "bird", "ship", "bowl", "box")


def covered(r):
    return float((r.solid & r.inside).sum()) / max(float(r.inside.sum()), 1.0)


def mend(r):
    """What a chair pulled out later has cut off does not count any more: otherwise nothing at all would be placed."""
    if r._walkable(r.solid):
        return
    far = ndimage.distance_transform_edt(r.inside & ~r.solid & (r.head > 1.7) | r._thresholds()) * STEP
    parts, _ = ndimage.label(far > BODY)
    of = []
    for p in r.targets:
        v = parts[(np.hypot(r.X - p[0], r.Z - p[1]) < 0.34) & (parts > 0)]
        of.append(int(np.bincount(v).argmax()) if len(v) else 0)
    main = max(set(of) - {0}, key=of.count, default=0)
    r.targets = [p for p, k in zip(r.targets, of) if k == main and k]


def _small(g, n):
    all_ = [("photo", dict(cell=int(g.integers(9))), 0.09), ("ornament", dict(kind=KINDS[int(g.integers(5))]), 0.09), ("plant", dict(kind=("geranium", "ivy", "cactus")[int(g.integers(3))]), 0.17),
            ("candlesticks", {}, 0.11), ("flowers", {}, 0.13), ("open_book", {}, 0.14), ("magazines", {}, 0.18), ("ornament", dict(kind=KINDS[int(g.integers(5))], code="CHINA_A"), 0.09)]
    return [all_[i] for i in g.permutation(len(all_))[:n]]


def corner(r, g):
    """Somewhere to read: a chair out of a corner, a lamp, a table for the cup."""
    name = ("wingchair", "armchair")[int(g.integers(2))]
    places = []
    for w in r.walls:
        for s in np.arange(0.62, w.l - 0.6, 0.12):
            p = w.at(s, 0.66)
            d = r.centre - p
            away = min((np.linalg.norm(q.at - p) for n, q in r.placed if n in ("armchair", "wingchair", "sofa")), default=3.0)
            places.append((min(away, 3.0) * 0.5 + 0.8 * (1.0 - min(min(s, w.l - s) / 1.2, 1.0)) + g.random() * 0.4, p[0], p[1], float(np.arctan2(d[0], d[1])) + float(g.uniform(-0.25, 0.25))))
    q = r.free(name, [v[1:] for v in sorted(places, reverse=True)[:80]], clear=0.45, reach=True)
    if q is None:
        return False
    if g.random() < 0.7:
        r.wall("floor_lamp", near=(q.at, 1.5), clear=0.0, style="wood")
    t = r.wall("side_table", w=0.40, d=0.36, high=0.9, near=(q.at, 1.5), clear=0.0)
    if t:
        t.on("mug", 0.08, 0.20) if g.random() < 0.5 else t.on("open_book", 0.0, 0.18, 0.3)
    return True


def at_window(r, g, chairs=2):
    """A small round table in front of a window."""
    places = []
    for w in r.walls:
        for s0, s1, _, _ in w.windows:
            p = w.at((s0 + s1) / 2, 1.02)
            places.append((s1 - s0 + g.random() * 0.4, p[0], p[1], w.yaw + np.pi / 2))
    for _, x, z, yaw in sorted(places, reverse=True):
        q = r.free("round_table", [(x, z, yaw)], clear=0.0, before=True, grow=0.12, r=0.42)
        if q is None:
            continue
        for turn in (0.0, np.pi)[:chairs]:
            a = yaw + turn
            r.free("chair", [(x + np.sin(a) * d, z + np.cos(a) * d, a + np.pi) for d in (0.80, 0.88)], before=True, style=("spindle", "ladder", "slat")[int(g.integers(3))])
        q.on("flowers", 0.0, 0.0) if g.random() < 0.5 else q.on("newspaper", 0.0, 0.0, 0.4)
        return True
    return False


def against(r, g, name, depth=None, over=True, **kw):
    q = r.wall(name, clear=0.45, centre=0.3, **kw)
    if q is None:
        return False
    if depth:
        r.line(q, _small(g, int(g.integers(3, 5))), depth=depth)
        if over and g.random() < 0.7:
            r.hang("picture", above=q, w=0.58, h=0.44, sheet="PAINTINGS", cell=int(g.integers(4)), mount=0, y=0.06)
    return True


THINGS = dict(
    living=[corner, at_window, lambda r, g: against(r, g, "chest", 0.21, w=0.85, h=0.86, d=0.42, rows=3), lambda r, g: against(r, g, "bookcase", w=0.90, h=1.85), corner,
            lambda r, g: against(r, g, "sideboard", 0.21, w=1.25, h=0.78, d=0.42), lambda r, g: against(r, g, "desk", w=1.05, computer=False, under=0.8, high=0.9), lambda r, g: r.wall("plant", kind="rubber", corner=0.9, clear=0.0, high=1.2) is not None],
    dining=[lambda r, g: against(r, g, "sideboard", 0.22, w=1.35), corner, lambda r, g: against(r, g, "dresser", w=1.15), lambda r, g: against(r, g, "bookcase", w=0.80, h=1.82), lambda r, g: against(r, g, "console", 0.15, w=0.90),
            lambda r, g: r.wall("plant", kind="fern", corner=0.9, clear=0.0, high=1.2) is not None, corner],
    study=[corner, lambda r, g: against(r, g, "sofa", w=1.5, seats=2, arms="square", throw=True, gap=0.05, high=0.80, under=0.15), lambda r, g: against(r, g, "bookcase", w=0.90, h=1.85), at_window, lambda r, g: against(r, g, "chest", 0.21, w=0.80, h=0.86, d=0.42, rows=3),
           lambda r, g: r.wall("plant", kind="rubber", corner=0.9, clear=0.0, high=1.2) is not None],
    bedroom=[lambda r, g: against(r, g, "chest", 0.22, w=0.86, h=0.92), corner, lambda r, g: against(r, g, "bookcase", w=0.70, h=1.30, full=0.95), lambda r, g: against(r, g, "wardrobe", over=False, w=0.85, h=1.80, d=0.52, code="WOOD_A"),
             lambda r, g: r.wall("suitcase", clear=0.0, corner=0.5) is not None, lambda r, g: r.wall("plant", kind="fern", corner=0.9, clear=0.0, high=1.2) is not None],
    kitchen=[lambda r, g: against(r, g, "dresser", w=1.15), lambda r, g: against(r, g, "console", 0.15, w=0.90), corner, lambda r, g: against(r, g, "sideboard", 0.22, w=1.25), lambda r, g: r.wall("pet_basket", clear=0.0, corner=0.6) is not None,
             lambda r, g: r.wall("plant", kind="fern", corner=0.9, clear=0.0, high=1.2) is not None],
)


def fill(r, kind, seed=0):
    """Adds things until a large room has enough of them. Returns how many."""
    n = 0
    g = np.random.default_rng([seed, r.room.index, 78])
    if r.area > 11.5:
        mend(r)
        for f in THINGS[kind]:
            if covered(r) >= GOAL or n >= 6:
                break
            n += bool(f(r, g))
    # A long wall with nothing at eye level gets a picture.
    for w in r.walls:
        if w.l > 1.7 and r.area > 7.0 and not any(e < 1.9 and f > 1.2 for _, _, e, f in w.taken):
            big = w.l > 2.6 and g.random() < 0.6
            n += r.hang("picture", centre=0.6, only=lambda k, w=w: k is w, cell=int(g.integers(4 if big else 9)), **(dict(w=0.58, h=0.44, sheet="PAINTINGS", mount=0) if big else dict(w=0.40, h=0.30))) is not None
    return n
