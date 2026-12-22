"""Life on the open greens of Fennick: the Market Green, the playing field below Chapel Rise
and the allotments beside its path. Last step of s5_places.py, with dice of its own, so that
nothing else in the valley moves when a bench is added here."""
import numpy as np

import catalogue as cat
from common import *
from places_lib import KEEP, PLOT

# Worn footpaths, 2.5 m wide. They meet where the ground will open.
PATHS = [
    [(-63, 553), (-44, 568), (-22, 588), (-3, 602), (14, 626), (31, 660)],
    [(63, 602), (40, 598), (18, 603), (-3, 602), (-30, 609), (-62, 617)],
    [(3, 539), (4, 560), (0, 584), (-3, 602), (-16, 630), (-35, 659)],
    [(-31, 564), (-33, 572), (-36, 575)],
    [(-148, 475), (-128, 500), (-108, 526), (-90, 553), (-70, 573)],
]
PITCHES = [((27, 571), 0.0, 19.0, 10.0), ((-123, 551), 0.42, 15.0, 9.0)]
PLAYGROUND = ((-139, 516), 0.25, 10.5, 7.5)
# Ground that is mown only once a year.
MEADOWS = [[(-149, 474), (-62, 562), (-72, 576), (-126, 576), (-164, 566), (-158, 515)], [(-229, 434), (-206, 420), (-159, 460), (-166, 508), (-174, 556), (-230, 560)]]

r = np.random.default_rng(4711)


def smooth(points):
    """Rounds the corners of a path."""
    p = np.asarray(points, float)
    for _ in range(3):
        q = np.empty((2 * len(p), 2))
        q[0::2], q[1::2] = p * 0.75 + np.vstack([p[1:], p[-1:]]) * 0.25, p * 0.25 + np.vstack([p[1:], p[-1:]]) * 0.75
        q = np.vstack([p[:1], q[:-2], p[-1:]])
        p = q
    return p


def put(S, name, x, z, yaw, variant=None):
    S.prop(name, x, z, yaw, variant=int(r.integers(0, 256)) if variant is None else variant)


def near_tree(S, x, z, gap):
    t = np.array([q[:2] for q in S.trees])
    return bool((np.hypot(t[:, 0] - x, t[:, 1] - z) < gap).any())


def off_path(x, z):
    """Distance to the nearest path."""
    best = 1e9
    for p in PATHS + [[(-212, 420), (-196, 500), (-168, 560)]]:
        q = resample(smooth(p), 1.0)
        best = min(best, float(np.hypot(q[:, 0] - x, q[:, 1] - z).min()))
    return best


def goals(S, pitch):
    (x, z), yaw, hw, _ = pitch
    for s in (-1, 1):
        put(S, "goal", *S.local(x, z, yaw, s * hw, 0), yaw + s * np.pi / 2)


def market_green(S):
    toward = lambda x, z: float(np.arctan2(x, z - 600))
    goals(S, PITCHES[0])
    x, z = -31.0, 558.5
    S.props = [p for p in S.props if not (np.hypot(p[1] - x, p[2] - z) < 6.5 or (p[0] == "sign_board" and np.hypot(p[1] + 40.5, p[2] - 556.5) < 1))]
    put(S, "sign_board", -45.5, 562.5, toward(-45.5, 562.5) + np.pi)
    put(S, "bandstand", x, z, toward(x, z))
    for a in (101, 112, 123, 145, 156):
        a = np.radians(a)
        d = 51.5 + r.uniform(-0.8, 0.8)
        put(S, "stall", d * np.cos(a), 600 + d * np.sin(a), toward(np.cos(a), 600 + np.sin(a)) + r.normal(0, 0.05))
    for x, z in ((-43.5, 581), (-47.5, 589.5), (-49, 597), (50.5, 612), (47, 621)):
        put(S, "picnic_table", x, z, r.uniform(0, 3.1))
    n = 0
    while n < 7:
        a, d = r.uniform(0, 2 * np.pi), r.uniform(14, 50)
        x, z = d * np.cos(a), 600 + d * np.sin(a)
        if off_path(x, z) > 3.5:
            put(S, "molehills", x, z, r.uniform(0, 6.28))
            n += 1
    # The ring of trees, closed where nothing else stands.
    for k in range(26):
        a = (k + 0.5) / 26 * 2 * np.pi + 0.05
        for d in (59.6, 58.4, 57.2):
            x, z = d * np.cos(a), 600 + d * np.sin(a)
            if sample(S.paved, [x], [z])[0] > 1.1:
                break
        else:
            continue
        clear = min(np.hypot(p[1] - x, p[2] - z) for p in S.props if p[0] not in ("molehills",))
        if clear > (6.5 if k < 0 else 3.0) and off_path(x, z) > 3.0 and not near_tree(S, x, z, 9.0) and np.hypot(x + 31, z - 558.5) > 9:
            S.trees.append((float(x), float(z), str(r.choice(["lime", "maple", "lime", "ash"])), float(r.uniform(0.62, 0.92))))


def playing_field(S):
    goals(S, PITCHES[1])
    (x, z), yaw, hw, hd = PLAYGROUND
    at = lambda u, v: S.local(x, z, yaw, u, v)
    for name, u, v, t in (("swings", -6.5, 2.5, 0.0), ("slide", 0.5, 2.0, 1.4), ("climbing_dome", 6.8, 2.6, 0.2), ("roundabout", 2.5, -3.6, 0.0), ("bench", -4.0, -5.6, np.pi), ("bench", 7.6, -5.4, np.pi), ("litter_bin", -2.0, -6.2, 0.0)):
        put(S, name, *at(u, v), yaw + t)
    S.fence("railing", [at(1.3, -hd), at(hw, -hd), at(hw, hd), at(-hw, hd), at(-hw, -hd), at(-0.6, -hd)])
    S.claim(x, z, yaw, hw, hd, PLOT)
    for u, v in ((-97, 526), (-79, 545)):
        put(S, "bench", u, v, -0.72)
    put(S, "litter_bin", -95.0, 527.6, 0.0)
    for u, v in ((-101, 557), (-151, 531)):
        put(S, "picnic_table", u, v, r.uniform(0, 3.1))
    for u, v in ((-120, 566), (-118, 530), (-150, 500), (-92, 563)):
        put(S, "molehills", u, v, r.uniform(0, 6.28))
    for u, v, kind, size in ((-140, 484, "lime", 0.85), (-96, 520, "maple", 0.8), (-83, 536, "lime", 0.75), (-70, 551, "birch", 0.8), (-155, 540, "beech", 0.7), (-112, 571, "lime", 0.7)):
        if sample(S.paved, [u], [v])[0] > 1.2 and off_path(u, v) > 2.5 and not near_tree(S, u, v, 5.0):
            S.trees.append((float(u), float(v), kind, float(size)))


def allotments(S):
    """Plots on both sides of the Allotment Path."""
    p = resample(smooth([(-212, 420), (-196, 500), (-168, 560)]), 1.0)
    s = arclength(p)
    k = 0
    for i, at in enumerate(np.arange(26, 112, 7.6)):
        j = int(np.searchsorted(s, at))
        t = p[min(j + 2, len(p) - 1)] - p[max(j - 2, 0)]
        t /= np.linalg.norm(t)
        for side in (-1, 1):
            n = np.array([-t[1], t[0]]) * side
            c = p[j] + n * (6.9 + 0.3 * (i % 3))
            # Local +Z, the gardener's end, away from the path.
            yaw = float(np.arctan2(n[0], n[1]))
            # The east side lies in the view from the start over the town: nothing tall there.
            if near_tree(S, *c, 3.4) or (side < 0 and at < 38) or not S.free(c[0], c[1], yaw, 3.6, 5.2, relief=2.6, soft=-1.0, ignore=(KEEP,)):
                continue
            put(S, ("allotment_a", "allotment_b", "allotment_c")[(k * 2 + k // 3) % 3], c[0], c[1], yaw)
            S.claim(c[0], c[1], yaw, 3.6, 5.2, PLOT)
            k += 1
            e = c + n * 7.4
            u = r.random()
            if u < 0.62 and S.free(e[0], e[1], yaw, 1.7, 1.6, relief=1.5):
                S.put(str(r.choice(["shed_a", "shed_b", "greenhouse_a", "shed_a"])), e[0], e[1], yaw, style=dict(wall=str(r.choice(["board_grey", "board_sage", "board_white"])), roof="tin", trim=int(r.integers(0, 8)), door=int(r.integers(0, 12))), check=False, place="Fennick")
            elif u < 0.85:
                put(S, "barrels", *(c + n * 6.2 + t * 1.5), yaw)
    log("  allotments:", k)


def dress(S):
    state = S.rng.bit_generator.state
    market_green(S)
    playing_field(S)
    allotments(S)
    S.paths = [smooth(p) for p in PATHS]
    S.rng.bit_generator.state = state


def in_polygon(px, pz, ring):
    inside = np.zeros(px.shape, bool)
    q = np.asarray(ring, float)
    for (x0, z0), (x1, z1) in zip(q, np.roll(q, -1, 0)):
        inside ^= ((z0 > pz) != (z1 > pz)) & (px < (x1 - x0) * (pz - z0) / (z1 - z0 + 1e-12) + x0)
    return inside


def mow(land, lawn, meadow):
    """Tall grass on the greens, short on pitch and playground."""
    for ring in MEADOWS:
        q = np.asarray(ring)
        c0, r0 = ((q.min(0) + HALF) / CELL).astype(int)
        c1, r1 = ((q.max(0) + HALF) / CELL).astype(int) + 2
        px, pz = np.meshgrid(-HALF + np.arange(c0, c1) * CELL, -HALF + np.arange(r0, r1) * CELL)
        m = in_polygon(px, pz, ring) & (land[r0:r1, c0:c1] == lawn)
        for (x, z), yaw, hw, hd in (PITCHES[1], PLAYGROUND):
            c, s = np.cos(yaw), np.sin(yaw)
            u, v = (px - x) * c - (pz - z) * s, (px - x) * s + (pz - z) * c
            m &= ~((np.abs(u) < hw + 3) & (np.abs(v) < hd + 2))
        land[r0:r1, c0:c1][m] = meadow
