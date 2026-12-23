"""The ends of the bridges. Carving the river bed also cuts the embankments that carry the roads
to it. Here the ground is raised again until every deck begins on ground as high as its road.
Used by stage 5 after all places are chosen, so that nothing in the valley moves, and before the
ground under the houses is levelled, so that they stand right on the new ground."""
import numpy as np

from common import *
from s3_roads import FLAT, SLOPE

FOOT = {"high_street": 3.0, "street": 2.1}
# Metres before the opening of a bridge at which the full height ends. The ground is a grid of
# 2 m and needs up to 2.8 m to fall from there to the bank: decks reach that far (s3_roads.REACH).
HOLD = dict(river=1.2, stream=1.2, underpass=4.7)
LONG = 110.0
WIDE = 46.0


def batter(o, slope):
    """How far the ground lies below a road, o metres from its shoulder."""
    return np.where(o < 3, o * slope * 0.5, slope * (o - 1.5))


def flank(kind, half):
    """Half width of the bridge itself; beyond it the earth falls round its end."""
    return {"highway": 15.7, "rail": 4.2}.get(kind, half + FOOT.get(kind, 0.0) + 0.5)


def fill(out, water, r, b, side):
    p, s = r["p"], arclength(r["p"])
    edge = b["at"] + side * (b["open"] + HOLD[b["style"]])
    end = edge + side * LONG
    for other in r["bridges"]:
        if other is not b and (other["at"] - b["at"]) * side > 0:
            end = side * min(side * end, side * (other["at"] - side * (other["half"] + 1.0)))
    end = min(max(end, 0.0), s[-1])
    if (end - edge) * side < 3.0:
        return 0.0
    at = np.linspace(edge, end, int(abs(end - edge)) + 1)
    x, z, lv = np.interp(at, s, p[:, 0]), np.interp(at, s, p[:, 1]), np.interp(at, s, r["h"])
    c0, c1 = np.clip([int((x.min() - WIDE + HALF) / CELL), int((x.max() + WIDE + HALF) / CELL) + 2], 0, N)
    r0, r1 = np.clip([int((z.min() - WIDE + HALF) / CELL), int((z.max() + WIDE + HALF) / CELL) + 2], 0, N)
    q = (slice(r0, r1), slice(c0, c1))
    f = PolylineField(WIDE, -HALF + c0 * CELL, -HALF + r0 * CELL, CELL, r1 - r0, c1 - c0)
    f.add(np.column_stack([x, z]))
    kind = r["kind"]
    flat, slope = FLAT[kind], SLOPE[kind]
    crown = np.interp(f.idx, np.arange(len(at)), lv) - 0.02
    if kind in ("country", "main", "lane"):
        crown = crown - 0.10 * smoothstep(r["half"] + 0.4, flat, f.dist)
    if kind in FOOT:
        crown = crown + 0.10 * smoothstep(r["half"] + 0.2, r["half"] + FOOT[kind], f.dist)
    if kind == "highway":
        crown = crown - 0.35 * np.clip(1 - f.dist / 2.6, 0, 1) * smoothstep(2.0, 10.0, f.idx)
    side_ = batter(np.maximum(f.dist - flat, 0), slope)
    # Ground above the road is cut down at the deck itself; further on roads of higher rank and
    # the banks beside them decide how high it lies.
    low, high = crown - side_, crown + side_ + 0.12 * np.maximum(f.idx - 8.0, 0)
    # Past the edge there is no road any more: a rounded slope on both sides of the bridge.
    t = np.array([x[1] - x[0], z[1] - z[0]])
    t /= np.hypot(*t)
    dx = -HALF + np.arange(c0, c1)[None, :] * CELL - x[0]
    dz = -HALF + np.arange(r0, r1)[:, None] * CELL - z[0]
    u, v = dx * t[0] + dz * t[1], np.abs(dx * t[1] - dz * t[0])
    past = (f.idx < 0.01) & (u < -0.01)
    cone = np.where((v > flank(kind, r["half"])) & (b["style"] != "underpass"), lv[0] - 0.10 - 0.8 * np.hypot(np.maximum(v - flat, 0), u), -1e9)
    low, high = np.where(past, cone, low), np.where(past, 1e9, high)
    h = out[q]
    # No earth in the water, except where the road itself runs over it: there its foot is a wall.
    road = (f.dist < flank(kind, r["half"]) + 1.9) & ~past
    dry = (f.dist < WIDE - 0.1) & (road | ~(water[q] > h - 0.10))
    new = np.where(dry, np.minimum(np.maximum(h, low), np.where(f.dist < flat, high, 1e9)), h)
    top = float((new - h).max())
    out[q] = new
    return top


def trench(out, net, r, b):
    """The lane below the trunk road crosses it at an angle. Stage 3 leaves a square hole in the
    embankment; here it is closed again up to a trench that follows the lane. Its steep sides
    stand behind the walls of the bridge model (kit/bridges.py, Passage)."""
    s = arclength(r["p"])
    c = np.array([np.interp(b["at"], s, r["p"][:, k]) for k in (0, 1)])
    t = np.array([np.interp(b["at"] + 3, s, r["p"][:, k]) - np.interp(b["at"] - 3, s, r["p"][:, k]) for k in (0, 1)])
    t /= np.hypot(*t)
    lane = next(q for q in net["roads"] if q["name"] == b["over"])
    R = 76.0
    c0, r0 = int((c[0] - R + HALF) / CELL), int((c[1] - R + HALF) / CELL)
    n = int(2 * R / CELL)
    q = (slice(r0, r0 + n), slice(c0, c0 + n))
    x, z = -HALF + (c0 + np.arange(n))[None, :] * CELL, -HALF + (r0 + np.arange(n))[:, None] * CELL
    u, v = (x - c[0]) * t[0] + (z - c[1]) * t[1], (z - c[1]) * t[0] - (x - c[0]) * t[1]
    span = 10.0
    ends = [sample(out, (c[0] + t[0] * e - t[1] * v).ravel(), (c[1] + t[1] * e + t[0] * v).ravel()).reshape(n, n) for e in (-span, span)]
    bank = np.where(np.abs(u) < span, ends[0] + (ends[1] - ends[0]) * (u + span) / (2 * span), out[q])
    near = np.hypot(*(lane["p"][:, :2] - c).T) < R + 20
    f = PolylineField(20.0, -HALF + c0 * CELL, -HALF + r0 * CELL, CELL, n, n)
    f.add(lane["p"][near][:, :2])
    flat, slope = FLAT[lane["kind"]], SLOPE[lane["kind"]]
    level = np.interp(f.idx, np.arange(near.sum()), lane["h"][near]) - 0.02 - 0.10 * smoothstep(lane["half"] + 0.4, flat, f.dist)
    side = batter(np.maximum(f.dist - flat, 0), slope)
    new = np.where(f.dist < 8.0, np.clip(bank, level - side, level + side), bank)
    k = smoothstep(62.0, 48.0, np.abs(v)) * ((np.abs(u) < span) | (f.dist < 8.0))
    out[q] = out[q] + (new - out[q]) * k


def raise_approaches(h, water, net):
    out = h.copy()
    for r in net["roads"]:
        if r["kind"] not in FLAT:
            continue
        for b in r["bridges"]:
            if b["style"] in HOLD:
                top = [fill(out, water, r, b, side) for side in (-1, 1)]
                log("  ends of the bridge of %s over %s raised by up to %.1f and %.1f m" % (r["name"], b["over"], *top))
            if b["style"] == "underpass":
                trench(out, net, r, b)
    log("ground raised at the ends of bridges:", int((out - h > 0.02).sum()), "cells of 2 m")
    return out.astype(np.float32)
