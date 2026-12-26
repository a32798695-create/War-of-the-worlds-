"""Last touches to a furnished plan: people stand where there is room for them, and doors swing to the side where
they are in nobody's way.

  /opt/art/bin/python tools/interiors/settle.py [layout...]        prints what it would change"""
import glob
import os
import pickle
import sys

import numpy as np
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "plans")]
import walkable

STEP = walkable.STEP
ROUND = 0.29                # somebody who stands: 0.26, and some air
TALL = {"window": 1.72, "stand": 1.72, "work": 1.72, "hide": 1.15}
FAR = 1.25                  # a place is not moved farther than this
APART = 0.62                # between two people who stand
WIDE = 1.55                 # radians of an open door
BACK = (WIDE, 2.0, 2.4, 2.8)    # a leaf that would be in the way may lie back against the wall
LEAST = 1.30                # a leaf that opens less than this is no way through
LEAF = 0.024                # half of its thickness, and some air
NOBODY = ("bathroom", "toilet", "store", "utility", "stairs")


def _boxes(h, X, Z, low, high):
    """Cells under solids between two heights."""
    out = np.zeros(X.shape, bool)
    for x, y, z, hx, hy, hz, yaw, _ in h.solids:
        if y + hy < low or y - hy > high:
            continue
        c, n = np.cos(yaw), np.sin(yaw)
        u, v = (X - x) * c - (Z - z) * n, (X - x) * n + (Z - z) * c
        out |= (np.abs(u) < hx) & (np.abs(v) < hz)
    return out


def _inside(z, X, Z):
    out = np.ones(X.shape, bool)
    for i in range(len(z.poly)):
        a, b = z.edge(i)
        d = (b - a) / np.linalg.norm(b - a)
        out &= -(Z - a[1]) * d[0] + (X - a[0]) * d[1] < 0.0
    return out


def spots(h):
    """Places for people. Whoever stands gets a place with room for shoulders, as near as there is one, or none."""
    out, moved, lost = [], 0, 0
    for s, (y0, *_) in enumerate(h.levels):
        X, Z, *_ = walkable.field(h, s)
        zones = [z for z in h.zones if z.storey == s]
        free = {}
        for high in set(TALL.values()):
            blocked = _boxes(h, X, Z, y0 + 0.03, y0 + high)
            floor = np.zeros(X.shape, bool)
            for z in zones:
                floor |= _inside(z, X, Z) & (z.top(X, Z) - y0 > high + 0.03) & (abs(z.y0 - y0) < 0.02) & z.has_floor
            for f in h.flights:
                q = np.stack([X, np.full(X.shape, y0), Z, np.ones(X.shape)], -1) @ f["M"].T
                blocked |= (q[..., 0] > -0.05) & (q[..., 0] < f["width"] + 0.05) & (q[..., 2] < 0.05) & (q[..., 2] > -f["going"] * f["n"] - 0.05)
            free[high] = ndimage.distance_transform_edt(floor & ~blocked) * STEP > ROUND
        here = [v for v in h.spots if h.rooms[v[5]].level() == y0 or abs(v[2] - y0) < 0.6]
        taken = []
        for kind, x, y, z, yaw, room in here:
            if kind == "sit":
                out.append((kind, x, y, z, yaw, room))
                continue
            if kind == "window" and h.rooms[room].kind in NOBODY:
                continue
            ok = free[TALL[kind]].copy()
            mine = np.zeros(X.shape, bool)
            for q in zones:
                if q.room.index == room:
                    mine |= _inside(q, X, Z)
            ok &= mine
            for a, b in taken:
                ok &= np.hypot(X - a, Z - b) > APART
            ahead = np.array([np.sin(yaw), np.cos(yaw)])
            along = (X - x) * -ahead[0] + (Z - z) * -ahead[1]              # metres back from what one looks at
            aside = np.abs((X - x) * ahead[1] - (Z - z) * ahead[0])
            cost = np.where(ok, np.hypot(along, aside * 1.5), np.inf)
            j = np.unravel_index(cost.argmin(), cost.shape)
            if not cost[j] < FAR:
                lost += 1
                continue
            a, b = float(X[j]), float(Z[j])
            if cost[j] > STEP * 1.5:
                moved += 1
                if kind == "window":
                    # Still looks out of the same window.
                    to = np.array([x, z]) + ahead * 0.6 - (a, b)
                    yaw = float(np.arctan2(to[0], to[1]))
            taken.append((a, b))
            out.append((kind, a, y0, b, yaw, room))
    return out, moved, lost


def _leaf(d, side, turn, X, Z, grow=0.0):
    """Cells under a leaf that has turned towards side * normal."""
    p = np.asarray(d["pivot"])[[0, 2]]
    m = np.asarray(d["middle"])[[0, 2]]
    t = (m - p) / np.linalg.norm(m - p)
    n = np.asarray(d["normal"])[[0, 2]] * side
    t2 = t * np.cos(turn) + n * np.sin(turn)
    n2 = np.array([-t2[1], t2[0]])
    u, v = (X - p[0]) * t2[0] + (Z - p[1]) * t2[1], (X - p[0]) * n2[0] + (Z - p[1]) * n2[1]
    return (u > 0.03) & (u < d["width"] + grow) & (np.abs(v) < LEAF + grow)


def swings(h, tell=False):
    """For every door how far it opens to either side (towards +normal, towards -normal) and the side it should take:
    1, -1, or 0 when both are fine."""
    out = []
    for s in range(len(h.levels)):
        X, Z, wall, free, solid = walkable.field(h, s)
        y0 = h.levels[s][0]
        things = _boxes(h, X, Z, y0 + 0.05, y0 + 1.78)
        r = int(np.ceil(walkable.BODY / STEP))
        yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
        body = (xx ** 2 + yy ** 2) * STEP ** 2 < walkable.BODY ** 2
        parts, _ = ndimage.label(free)
        at = lambda x, z: (np.clip(int(round((z - Z[0, 0]) / STEP)), 0, X.shape[0] - 1), np.clip(int(round((x - X[0, 0]) / STEP)), 0, X.shape[1] - 1))
        for d in h.doors:
            if d["storey"] != s:
                continue
            most, open_, name = [], [], "%s %s-%s" % (d["name"], h.rooms[d["a"]].name, h.rooms[d["b"]].name if d["b"] >= 0 else "out")
            m = np.asarray(d["middle"])
            p = np.asarray(d["pivot"])[[0, 2]]
            # The first hand's breadth beside the hinge runs along the lining of the doorway.
            near = things & (np.hypot(X - p[0], Z - p[1]) > 0.16)
            old = parts[at(m[0], m[2])]
            before = (parts == old).sum() if old else 1
            for side in (1, -1):
                turn = 0.0
                for q in np.arange(0.25, BACK[-1] + 0.01, 0.05):
                    if (_leaf(d, side, q, X, Z) & near).sum() * STEP ** 2 > 0.004:
                        break
                    turn = float(q)
                best = (min(turn, WIDE), 0.0)
                for q in BACK:
                    if q > turn + 0.051:
                        break
                    # How much of the floor one still gets to from the doorway with the leaf standing open.
                    shut = ndimage.binary_dilation(wall | _leaf(d, side, q, X, Z), body)
                    left, _ = ndimage.label(~shut)
                    here = left[at(m[0], m[2])]
                    share = float((left == here).sum() / before) if here and old else 0.0
                    if share > best[1] + 0.02:
                        best = (q, share)
                    if share > 0.90:
                        break
                most.append(best[0])
                open_.append(best[1])
            fine = [t >= LEAST and o > 0.90 for t, o in zip(most, open_)]
            if d["outer"] is not None:
                n = np.asarray(d["normal"]) * (-1 if np.dot(d["normal"], d["middle"]) > 0 else 1)
                inward = 1 if np.dot(n, d["normal"]) > 0 else -1
                way = inward if fine[0 if inward > 0 else 1] else 0
            elif fine[0] and fine[1]:
                way = 0
            elif fine[0] or fine[1]:
                way = 1 if fine[0] else -1
            else:
                way = 1 if min(most[0], LEAST) * open_[0] > min(most[1], LEAST) * open_[1] else -1
            if tell:
                print("  %-26s turns %.2f %.2f  floor %.2f %.2f  -> %d%s" % (name, *most, *open_, way, "" if fine[0] or fine[1] else "  !! in the way on both sides"))
            out.append(dict(turns=most, way=way))
    # Doors come storey by storey above; put them back into the order of the plan.
    order = [i for s in range(len(h.levels)) for i, d in enumerate(h.doors) if d["storey"] == s]
    return [out[order.index(i)] for i in range(len(h.doors))]


if __name__ == "__main__":
    names = sys.argv[1:]
    for f in sorted(glob.glob(os.path.join(HERE, "_cache", "*.pkl"))):
        name = os.path.basename(f)[:-4]
        if names and name not in names:
            continue
        h = pickle.load(open(f, "rb"))["house"]
        kept, moved, lost = spots(h)
        count = {}
        for v in kept:
            count[v[0]] = count.get(v[0], 0) + 1
        print("%s: %d spots moved, %d dropped, left %s" % (name, moved, lost, count))
        swings(h, True)
