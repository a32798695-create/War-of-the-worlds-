"""What carpenters leave behind indoors: windows from the inside, doors with their frames, skirting, stairs."""
import numpy as np

import parts as kit                              # tools/world/kit
from furniture import pull

LEAF = 0.040                                     # thickness of an inner door


# --- Windows -----------------------------------------------------------------------------------------------

def window_inside(k, x0, x1, y0, y1, z, style, code="JOINERY"):
    """Frame and bars of a window of the building kit seen from the room. Wall frame of the room, z is the
    plane of the pane (behind the wall, so negative)."""
    cols, rows, sash, f = kit.STYLES[style]
    t = 0.050
    k.box(x0, x0 + f, y0, y1, z, z + t, code, skip="lktb")
    k.box(x1 - f, x1, y0, y1, z, z + t, code, skip="rktb")
    k.box(x0 + f, x1 - f, y0, y0 + f * 1.2, z, z + t, code, skip="kblr")
    k.box(x0 + f, x1 - f, y1 - f, y1, z, z + t, code, skip="ktlr")
    a, b, c, d = x0 + f, x1 - f, y0 + f, y1 - f
    bar = 0.022 if rows * cols > 3 else 0.03
    if sash:
        mid = (y0 + y1) / 2
        # From inside the lower sash is the nearer one.
        for lo, hi, zz in ((c, mid + 0.02, z + 0.040), (mid - 0.02, d, z + 0.022)):
            k.box(a, b, lo, lo + 0.055, z, zz, code, skip="kblr"), k.box(a, b, hi - 0.040, hi, z, zz, code, skip="klr")
            for s0, s1, skip in ((a, a + 0.030, "lktb"), (b - 0.030, b, "rktb")):
                k.box(s0, s1, lo, hi, z, zz, code, skip=skip)
            for i in range(1, cols):
                m = a + (b - a) * i / cols
                k.box(m - bar / 2, m + bar / 2, lo, hi, z, zz - 0.006, code, skip="ktb")
            for j in range(1, rows // 2):
                m = lo + (hi - lo) * j / (rows // 2)
                k.box(a, b, m - bar / 2, m + bar / 2, z, zz - 0.008, code, skip="klr")
        k.rbox((a + b) / 2 - 0.03, (a + b) / 2 + 0.03, mid + 0.005, mid + 0.022, z + 0.02, z + 0.052, "BRASS", 0.004)
        return
    wide = bar * (2.0 if style in ("casement", "triple", "modern", "cottage") else 1.0)
    for i in range(1, cols):
        m = a + (b - a) * i / cols
        k.box(m - wide / 2, m + wide / 2, c, d, z, z + 0.040, code, skip="ktb")
    for j in range(1, rows):
        m = c + (d - c) * j / rows
        k.box(a, b, m - bar / 2, m + bar / 2, z, z + 0.030, code, skip="klr")
    # Casement frames, a stay on the bar at the bottom, a fastener half way up.
    n = max(cols, 1)
    for i in range(n):
        p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        if style in ("casement", "modern", "cottage", "triple", "single"):
            k.tube([(p + 0.05, c + 0.012, z + 0.052), (min(q - 0.05, p + 0.24), c + 0.014, z + 0.052)], 0.005, 5, "BRASS")
            if cols > 1:
                e = q - 0.018 if i % 2 == 0 else p + 0.018
                k.rbox(e - 0.010, e + 0.010, (c + d) / 2 - 0.045, (c + d) / 2 + 0.02, z + 0.034, z + 0.056, "BRASS", 0.004)


def window_board(k, x0, x1, y, z, code="JOINERY", out=0.035, ears=0.045):
    """Board below a window from the frame at z to a little in front of the wall."""
    k.rbox(x0 - ears, x1 + ears, y - 0.026, y, 0.0, out, code, 0.008, skip="k")
    k.face([(x0, y, 0.0), (x1, y, 0.0), (x1, y, z), (x0, y, z)], code)


# --- Doors ------------------------------------------------------------------------------------------------------

def leaf(k, w, h, style, code="DOORS", flip=False, handles=True, knob_code="BRASS", outer=False):
    """Door leaf hung at x = 0, reaching to x = w, faces at z = 0 and z = LEAF (seen side). flip mirrors it.
    outer: the side at z = 0 is drawn by somebody else."""
    t = LEAF
    s = -1.0 if flip else 1.0
    X = lambda a, b: (a, b) if not flip else (-b, -a)
    # Edges.
    a, b = X(0.0, w)
    k.box(a, b, 0.0, h, 0.0, t, code, skip="kf" if style not in ("flush",) else "k" if outer else "", g="y")
    faces = [(t, 1.0)] if outer else [(t, 1.0), (0.0, -1.0)]
    if style in ("four", "six", "glazed", "half"):
        rows = {"four": [(0.0, 0.40), (0.40, 1.0)], "six": [(0.0, 0.36), (0.36, 0.78), (0.78, 1.0)], "glazed": [(0.0, 0.40), (0.40, 1.0)], "half": [(0.0, 0.42), (0.42, 1.0)]}[style]
        stile, rail, low = 0.105, 0.10, 0.20
        ys = []
        inner = h - low - rail - rail * (len(rows) - 1)
        y = low
        for p, q in rows:
            e = y + (q - p) * inner
            ys.append((y, e))
            y = e + rail
        ncol = 1 if style in ("glazed", "half") else 2
        mid = 0.0 if ncol == 1 else 0.09
        cw = (w - 2 * stile - mid) / ncol
        holes = []
        for i, (p, q) in enumerate(ys):
            for c in range(ncol):
                m = stile + c * (cw + mid)
                holes.append((m, m + cw, p, q, style in ("glazed", "half") and i == 1))
        for z, n in faces:
            with side(k, z, n):
                # Frame round the panels: stiles full height, rails between.
                for p, q in ((0.0, stile), (w - stile, w)):
                    k.rect(*X2(p, q, s, n), 0.0, h, 0.0, code, g="y")
                for p, q in [(0.0, low)] + [(ys[i][1], ys[i + 1][0]) for i in range(len(ys) - 1)] + [(ys[-1][1], h)]:
                    k.rect(*X2(stile, w - stile, s, n), p, q, 0.0, code, g="x")
                if ncol == 2:
                    for p, q in ys:
                        k.rect(*X2(stile + cw, stile + cw + mid, s, n), p, q, 0.0, code, g="y")
                for m0, m1, p, q, glass in holes:
                    e, f = X2(m0, m1, s, n)
                    sunk(k, e, f, p, q, code, glass)
        for m0, m1, p, q, glass in holes:
            if glass:
                e, f = X(m0, m1)
                k.screens.append(("frost" if style == "glazed" else "glass", [list(k._place(*v)) for v in ((e, p, t / 2), (f, p, t / 2), (f, q, t / 2), (e, q, t / 2))]))
                if style == "half":
                    for v in (0.33, 0.67):
                        yy = p + (q - p) * v
                        k.box(e, f, yy - 0.012, yy + 0.012, t / 2 - 0.012, t / 2 + 0.012, code, skip="lr")
                    k.box((e + f) / 2 - 0.012, (e + f) / 2 + 0.012, p, q, t / 2 - 0.012, t / 2 + 0.012, code, skip="tb")
    elif style == "plank":
        n = 5
        for z, nn in faces:
            with side(k, z, nn):
                for i in range(n):
                    p, q = w * i / n, w * (i + 1) / n
                    e, f = X2(p, q, s, nn)
                    g = 0.006
                    k.rect(e + g, f - g, 0.0, h, 0.0, code, g="y", shift=(0.19 * i, 0.31 * i))
                    k.face([(e, 0, -0.004), (e + g, 0, 0), (e + g, h, 0), (e, h, -0.004)], code, ao=0.6)
                    k.face([(f - g, 0, 0), (f, 0, -0.004), (f, h, -0.004), (f - g, h, 0)], code, ao=0.6)
        # Ledges and braces on the side it opens to.
        with side(k, t, 1.0):
            for y in (0.22, h * 0.5 - 0.06, h - 0.34):
                e, f = X2(0.03, w - 0.03, s, 1.0)
                k.rbox(e, f, y, y + 0.12, 0.0, 0.022, code, 0.005, skip="k", g="x")
    elif style == "flush":
        pass
    if style == "flush":
        pass
    # Hinges and handles.
    for y in (0.22, h - 0.24):
        k.tube([(s * -0.002, y, t + 0.004), (s * -0.002, y + 0.085, t + 0.004)], 0.006, 6, knob_code)
    if handles:
        hx = s * (w - 0.055)
        for z, n in faces:
            with side(k, z, n):
                lever(k, hx * n, h * 0.505, -s * n, knob_code, "ring" if style == "plank" else "lever")


def side(k, z, n):
    """Frame of one face of a leaf: x runs right for whoever looks at it."""
    return k.at(0, 0, z, 0.0 if n > 0 else np.pi)


def X2(p, q, s, n):
    a, b = p * s * n, q * s * n
    return (a, b) if a < b else (b, a)


def sunk(k, a, b, c, d, code, glass=False):
    """Panel set back in its frame."""
    deep, s = 0.011, 0.014
    if glass:
        s = 0.004
        deep = LEAF / 2
    for pts in ([(a, c, 0), (b, c, 0), (b - s, c + s, -deep), (a + s, c + s, -deep)], [(b, d, 0), (a, d, 0), (a + s, d - s, -deep), (b - s, d - s, -deep)],
                [(a, d, 0), (a, c, 0), (a + s, c + s, -deep), (a + s, d - s, -deep)], [(b, c, 0), (b, d, 0), (b - s, d - s, -deep), (b - s, c + s, -deep)]):
        k.face(pts, code, ao=0.78)
    if not glass:
        k.rect(a + s, b - s, c + s, d - s, -deep, code, ao=0.93, g="y")


def lever(k, x, y, way, code="BRASS", style="lever"):
    if style == "ring":
        k.rbox(x - 0.016, x + 0.016, y - 0.07, y + 0.07, 0.0, 0.006, "IRON", 0.003, skip="k")
        k.tube([(x, y + 0.045, 0.006), (x, y + 0.045, 0.040), (x, y - 0.045, 0.040), (x, y - 0.045, 0.006)], 0.007, 6, "IRON")
        k.rbox(x - 0.012, x + 0.012, y + 0.075, y + 0.090, 0.0, 0.03, "IRON", 0.004, skip="k")
        return
    k.rbox(x - 0.020, x + 0.020, y - 0.085, y + 0.055, 0.0, 0.007, code, 0.004, skip="k")
    k.tube([(x, y, 0.006), (x, y, 0.045), (x + way * 0.02, y, 0.052), (x + way * 0.105, y + 0.002, 0.050)], [0.010, 0.009, 0.009, 0.007], 8, code)
    k.box(x - 0.003, x + 0.003, y - 0.060, y - 0.040, 0.0071, 0.0075, "BLACK", skip="k")


def casing(k, x0, x1, y0, y1, code="JOINERY", wide=0.068, thick=0.020, sill=False):
    """Architrave round an opening on the face of a wall."""
    prof = [(0.0, 0.0), (0.0, thick * 0.62), (wide * 0.16, thick * 0.78), (wide * 0.55, thick * 0.62), (wide * 0.72, thick), (wide, thick), (wide, 0.0)]
    for i in range(len(prof) - 1):
        (a, p), (b, q) = prof[i], prof[i + 1]
        L = lambda d: (x0 - d)
        R = lambda d: (x1 + d)
        T = lambda d: (y1 + d)
        k.face([(L(b), y0, q), (L(a), y0, p), (L(a), T(a), p), (L(b), T(b), q)], code)
        k.face([(R(a), y0, p), (R(b), y0, q), (R(b), T(b), q), (R(a), T(a), p)], code)
        k.face([(L(a), T(a), p), (R(a), T(a), p), (R(b), T(b), q), (L(b), T(b), q)], code)


def lining(k, x0, x1, y0, y1, z0, z1, code="JOINERY", stop=None, floor=None):
    """Boards round the inside of an opening through a wall from z0 to z1 (z1 the seen side)."""
    k.face([(x0, y0, z1), (x0, y0, z0), (x0, y1, z0), (x0, y1, z1)], code)
    k.face([(x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0)], code)
    k.face([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], code)
    if floor:
        k.face([(x0, y0 + 0.002, z1), (x1, y0 + 0.002, z1), (x1, y0 + 0.002, z0), (x0, y0 + 0.002, z0)], floor)
    if stop is not None:
        a, b = stop
        k.box(x0, x0 + 0.012, y0, y1, a, b, code, skip="ltb"), k.box(x1 - 0.012, x1, y0, y1, a, b, code, skip="rtb")
        k.box(x0 + 0.012, x1 - 0.012, y1 - 0.012, y1, a, b, code, skip="tlr")


SKIRTINGS = {"plain": [(0.014, 0.0), (0.014, 0.088), (0.006, 0.100), (0.0, 0.100)], "ogee": [(0.018, 0.0), (0.018, 0.105), (0.011, 0.122), (0.012, 0.136), (0.005, 0.150), (0.0, 0.150)], "tile": [(0.009, 0.0), (0.009, 0.096), (0.005, 0.100), (0.0, 0.100)]}


def skirting(k, a, b, y, style="plain", code="JOINERY", end_a=False, end_b=False):
    """Along a wall frame from x = a to b. end_*: that end stands out into the room (corner of a breast)."""
    prof = SKIRTINGS[style]
    n = max(int(np.ceil((b - a) / 0.7)), 1)
    out = prof[0][0]
    xs = np.linspace(a - (out if end_a else 0.0), b + (out if end_b else 0.0), n + 1)
    for (p, q), (r, s) in zip(prof[:-1], prof[1:]):
        for x, v in zip(xs[:-1], xs[1:]):
            k.face([(x, y + q, p), (v, y + q, p), (v, y + s, r), (x, y + s, r)], code)
    for on, x, w in ((end_a, xs[0], -1), (end_b, xs[-1], 1)):
        if on:
            pts = [(x, y, 0.0)] + [(x, y + q, p) for p, q in prof]
            k.face(pts if w < 0 else pts[::-1], code)


def coving(k, a, b, y, code="CEILING", size=0.075):
    """Quarter round between wall and ceiling."""
    t = np.linspace(0, np.pi / 2, 4)
    prof = [(size - np.cos(q) * size, y - size + np.sin(q) * size) for q in t]
    n = max(int(np.ceil((b - a) / 0.8)), 1)
    xs = np.linspace(a, b, n + 1)
    nn = [np.array([0, -np.sin(q), np.cos(q)]) for q in t]
    for i in range(3):
        for x, v in zip(xs[:-1], xs[1:]):
            (z0, y0), (z1, y1) = prof[i], prof[i + 1]
            k.face([(x, y0, z0), (v, y0, z0), (v, y1, z1), (x, y1, z1)], code, nrm=[nn[i], nn[i], nn[i + 1], nn[i + 1]])


# --- Stairs --------------------------------------------------------------------------------------------------------

def stairs(k, width, going, rise, n, left="wall", right="open", runner=True, code="WOOD_B", side_code="JOINERY", rail="turned", wall_rail=True, top_rail=0.0):
    """Straight flight in its own frame: first riser at z = 0, climbs towards -z, x from 0 to width; n risers,
    the last one meets the upper floor. left, right: "wall" or "open" (closed panel below the string, and a
    balustrade). Returns nothing; the solids are the plan's business."""
    edge = 0.045
    for i in range(n):
        y0, y1, z = i * rise, (i + 1) * rise, -i * going
        # Riser, tread with a rounded nosing.
        k.rect(0.0, width, y0, y1 - 0.02, z, side_code, ao=0.9)
        if i < n - 1:
            k.rbox(0.0, width, y1 - 0.030, y1, z - going - 0.004, z + 0.022, code, 0.010, skip="kblr", g="x")
        else:
            k.rbox(0.0, width, y1 - 0.030, y1, z - 0.10, z + 0.022, code, 0.010, skip="kblr", g="x")
        if runner:
            a, b = 0.11, width - 0.11
            end = z - going if i < n - 1 else z - 0.02
            k.rect(a, b, y0 + 0.004, y1 - 0.004, z + 0.0045 if i == 0 else z + 0.0045, "STAIR")
            k.face([(a, y1 - 0.004, z + 0.0045), (b, y1 - 0.004, z + 0.0045), (b, y1 - 0.004, z + 0.026), (a, y1 - 0.004, z + 0.026)][::-1], "STAIR")
            k.face([(a, y1 - 0.030, z + 0.0262), (b, y1 - 0.030, z + 0.0262), (b, y1 + 0.004, z + 0.0262), (a, y1 + 0.004, z + 0.0262)], "STAIR")
            k.face([(a, y1 + 0.0045, z + 0.0262), (b, y1 + 0.0045, z + 0.0262), (b, y1 + 0.0045, end), (a, y1 + 0.0045, end)], "STAIR")
            for e in (a, b):
                q = [(e, y1 - 0.004, z + 0.0262), (e, y1 - 0.004, end), (e, y1 + 0.0045, end), (e, y1 + 0.0045, z + 0.0262)]
                k.face(q if e == b else q[::-1], "STAIR")
    length, height = going * (n - 1), rise * n
    slope = rise / going
    for x, kind, s in ((0.0, left, -1), (width, right, 1)):
        if kind == "none":
            continue
        # String: a board that follows the flight, on the open side with a panel down to the floor.
        up, down = 0.10 + rise, -0.12
        inner = x - s * 0.0
        a0, a1 = (0.045, up), (-length, up + length * slope)
        q = [(inner, max(0.0, down), 0.045), (inner, up - 0.045 * slope, 0.045), (inner, height + 0.10, -length - (rise * 0 + 0.0)), (inner, height + down, -length - 0.0)]
        if kind == "wall":
            t = 0.022
            p = [(x - s * t, 0.0, 0.05), (x - s * t, rise + 0.06, 0.05), (x - s * t, height + 0.12, -length + 0.02), (x - s * t, height + 0.12, -length - 0.10), (x - s * t, height - 0.10, -length - 0.10), (x - s * t, 0.0, -going * 0.3)]
            k.face(p if s > 0 else p[::-1], side_code)
            e = [(x, rise + 0.06, 0.05), (x, height + 0.12, -length + 0.02)]
            v = [(x - s * t, rise + 0.06, 0.05), (x - s * t, height + 0.12, -length + 0.02)]
            top = [v[0], e[0], e[1], v[1]]
            k.face(top if s > 0 else top[::-1], side_code)
            f = [(x - s * t, 0.0, 0.05), (x, 0.0, 0.05), (x, rise + 0.06, 0.05), (x - s * t, rise + 0.06, 0.05)]
            k.face(f if s > 0 else f[::-1], side_code)
            if wall_rail:
                h = 0.88
                k.tube([(x - s * 0.065, rise + h, 0.02), (x - s * 0.065, height + h, -length + going)], 0.022, 8, code, caps=True)
                for v in (0.08, 0.5, 0.92):
                    zz, yy = 0.02 - (length - going) * v, rise + h + (height - rise) * v
                    k.tube([(x, yy - 0.05, zz), (x - s * 0.06, yy - 0.05, zz), (x - s * 0.065, yy - 0.015, zz)], 0.006, 5, "BRASS")
        else:
            t = 0.032
            o, i_ = x + s * 0.004, x - s * (t - 0.004)
            line = lambda z: rise + 0.055 - z * slope         # upper edge of the string
            z0, z1 = 0.05, -length
            outer = [(o, 0.0, z0), (o, 0.0, z1 - 0.10), (o, line(z1) - 0.002, z1 - 0.10), (o, line(z1), z1), (o, line(z0), z0)]
            k.face(outer if s < 0 else outer[::-1], side_code)
            # Sunk panels in the closed side, as cupboards under stairs have.
            m = 0.10
            for j in range(2):
                za, zb = z0 - 0.30 - j * (length * 0.5), z0 - 0.30 - (j + 1) * (length * 0.5) + 0.14
                zb = max(zb, z1 + 0.02)
                ya, yb = line(za) - 0.22, line(zb) - 0.22
                if ya < 0.30:
                    za -= (0.30 - ya) / slope
                    ya = line(za) - 0.22
                pan = [(o + s * 0.002, 0.14, za), (o + s * 0.002, 0.14, zb), (o + s * 0.002, yb, zb), (o + s * 0.002, ya, za)]
                mould(k, pan if s < 0 else pan[::-1], np.array([s, 0, 0.0]), side_code)
            inside = [(i_, line(z0) - rise - 0.06, z0), (i_, line(z0), z0), (i_, line(z1), z1), (i_, line(z1) - 0.30, z1)]
            k.face(inside if s < 0 else inside[::-1], side_code)
            cap = [(i_, line(z0), z0), (o, line(z0), z0), (o, line(z1), z1), (i_, line(z1), z1)]
            k.face(cap if s > 0 else cap[::-1], side_code)
            endcap = [(i_, 0.0, z0), (o, 0.0, z0), (o, line(z0), z0), (i_, line(z0), z0)]
            k.face(endcap if s > 0 else endcap[::-1], side_code)
            c = (o + i_) / 2
            newel(k, c, 0.02, 0.0, line(0.0) + 0.93, code)
            newel(k, c, z1 - 0.03, height - 0.25, height + 1.02, code)
            hand(k, (c, line(0.0) + 0.80, 0.02), (c, height + 0.86 + 0.055 * 0, z1 - 0.03), code)
            m = int(length / (0.125 if rail == "turned" else 0.11))
            y_top = lambda z: line(0.0) + 0.80 + (height + 0.86 - line(0.0) - 0.80) * (0.02 - z) / (0.02 - z1 + 0.03)
            for j in range(1, m + 1):
                z = 0.02 - (length + 0.05) * j / (m + 1)
                baluster(k, c, z, line(z), y_top(z) - 0.025, code if rail != "white" else side_code, rail)


def mould(k, pan, n, code, wide=0.030):
    """A flat moulding along the edges of a panel."""
    p = np.asarray(pan, float)
    c = p.mean(0)
    m = len(p)
    ins = []
    for i in range(m):
        e0, e1 = p[i] - p[i - 1], p[(i + 1) % m] - p[i]
        d0, d1 = np.cross(n, e0 / np.linalg.norm(e0)), np.cross(n, e1 / np.linalg.norm(e1))
        d = d0 + d1
        if np.dot(d, c - p[i]) < 0:
            d = -d
        ins.append(p[i] + d / max(np.dot(d, d) / 2, 0.3) * wide)
    lift = n * 0.010
    for i in range(m):
        j = (i + 1) % m
        a = [p[i], p[j], ins[j], ins[i]]
        mid = [(p[i] + ins[i]) / 2 + lift, (p[j] + ins[j]) / 2 + lift]
        for q in ([p[i], p[j], mid[1], mid[0]], [mid[0], mid[1], ins[j], ins[i]]):
            f = np.cross(q[1] - q[0], q[2] - q[0])
            k.face(q if np.dot(f, n) > 0 else q[::-1], code)


def newel(k, x, z, y0, y1, code):
    w = 0.040
    k.rbox(x - w, x + w, y0, y1 - 0.05, z - w, z + w, code, 0.006, skip="b", g="y")
    k.rbox(x - w - 0.012, x + w + 0.012, y1 - 0.05, y1 - 0.03, z - w - 0.012, z + w + 0.012, code, 0.006, g="x")
    k.lathe([(0.030, y1 - 0.03), (0.022, y1 - 0.02), (0.040, y1 + 0.01), (0.040, y1 + 0.03), (0.022, y1 + 0.055), (0.0, y1 + 0.060)], 10, code, x, z)


def hand(k, a, b, code):
    """Handrail with a rounded top."""
    prof = [(0.028, -0.020), (0.032, 0.0), (0.024, 0.016), (0.0, 0.022), (-0.024, 0.016), (-0.032, 0.0), (-0.028, -0.020), (0.028, -0.020)]
    k.sweep(prof[::-1], [a, b], code, flip=True)


def baluster(k, x, z, y0, y1, code, style="turned"):
    if style == "turned":
        h = y1 - y0
        k.lathe([(0.016, y0), (0.016, y0 + h * 0.16), (0.009, y0 + h * 0.20), (0.017, y0 + h * 0.36), (0.010, y0 + h * 0.62), (0.014, y0 + h * 0.80), (0.012, y1)], 6, code, x, z)
    else:
        k.box(x - 0.013, x + 0.013, y0, y1, z - 0.013, z + 0.013, code, skip="tb")


def balustrade(k, a, b, y, code="WOOD_B", rail="turned", ends=(True, True), base="JOINERY"):
    """Along the edge of a landing, from a to b (x, z)."""
    a3, b3 = np.array([a[0], y, a[1]]), np.array([b[0], y, b[1]])
    l = float(np.linalg.norm(b3 - a3))
    d = (b3 - a3) / l
    h = 0.92
    for on, p in zip(ends, (a3, b3)):
        if on:
            newel(k, p[0], p[2], y, y + 1.02, code)
    hand(k, tuple(a3 + (0, h - 0.02, 0)), tuple(b3 + (0, h - 0.02, 0)), code)
    k.beam(a3 + (0, 0.03, 0), b3 + (0, 0.03, 0), 0.05, 0.06, base)
    n = int(l / 0.125)
    for i in range(1, n + 1):
        p = a3 + d * l * i / (n + 1)
        baluster(k, p[0], p[2], y + 0.05, y + h - 0.035, code if rail != "white" else base, rail)


def beams(k, x0, x1, z0, z1, y, n, along="x", w=0.13, h=0.15, code="BEAMS"):
    """Ceiling beams across a room."""
    for i in range(n):
        t = (i + 0.5) / n
        if along == "x":
            z = z0 + (z1 - z0) * t
            k.rbox(x0, x1, y - h, y + 0.01, z - w / 2, z + w / 2, code, 0.012, skip="tlr", g="x")
        else:
            x = x0 + (x1 - x0) * t
            k.rbox(x - w / 2, x + w / 2, y - h, y + 0.01, z0, z1, code, 0.012, skip="tkf", g="z")
