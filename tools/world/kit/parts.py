"""Joinery and masonry details shared by all buildings: wall panels with openings,
windows, doors, roofs, gutters, chimneys, dormers, bays, porches."""
import numpy as np

from kernel import *

WHITE = (1, 1, 1)


def bars(cols, rows, kind=0):
    """Glazing pattern for the shader, used where bars are not modelled. kind 1: arched."""
    return (cols + rows * 8 + kind * 64) / 255.0


# --- Walls ------------------------------------------------------------------------------------

def panel(k, L, y0, top, holes, code, grid=2.6, bands=(), **kw):
    """Wall in a wall frame (0..L wide) from y0 up to `top`, a height or a polyline of
    (x, y). holes: (x0, x1, y0, y1). All cells share corners, so nothing can crack.
    Where water runs, under the top edge and under sills, red falls below green in the tint:
    the shader draws streaks there."""
    line = [(0.0, top), (L, top)] if np.isscalar(top) else list(top)
    tx, ty = np.array([p[0] for p in line]), np.array([p[1] for p in line])
    hi = lambda x: np.interp(x, tx, ty)
    if k.lod >= 2:
        holes = []
    streaks = k.lod < 2 and code in ("WALL", "WALL2") and "tint" not in kw
    xs = {0.0, L, *tx.tolist()}
    ys = {y0, float(ty.min()), *bands} if k.lod < 2 else {y0, float(ty.min())}
    if streaks and ty.min() - y0 > 4.0:
        ys.add(float(ty.min()) - 1.5)
    for h in holes:
        xs |= {h[0], h[1]}
        ys |= {h[2], h[3]}
    xs, ys = sorted(xs), sorted(y for y in ys if y0 <= y <= ty.max())
    if k.lod == 0:
        def fine(v):
            out = [v[0]]
            for a, b in zip(v[:-1], v[1:]):
                n = max(int(np.ceil((b - a) / grid)), 1)
                out += [a + (b - a) * i / n for i in range(1, n + 1)]
            return out
        xs, ys = fine(xs), fine(ys)
    for xa, xb in zip(xs[:-1], xs[1:]):
        if xb - xa < 1e-6:
            continue
        ta, tb = hi(xa + 1e-7), hi(xb - 1e-7)      # just inside: tops may step
        levels = [y for y in ys if y < max(ta, tb) - 1e-6] + [None]
        for ya, yb in zip(levels[:-1], levels[1:]):
            xm = (xa + xb) / 2
            c = ya + 1e-3
            if any(h[0] - 1e-6 < xm < h[1] + 1e-6 and h[2] - 1e-6 < c < h[3] for h in holes):
                continue
            y2a = ta if yb is None else min(yb, ta)
            y2b = tb if yb is None else min(yb, tb)
            pts = [(xa, min(ya, ta), 0), (xb, min(ya, tb), 0), (xb, y2b, 0), (xa, y2a, 0)]
            clean = [p for i, p in enumerate(pts) if np.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1]) > 1e-5]
            if len(clean) > 2:
                if streaks:
                    sills = [h[2] for h in holes if h[0] - 1e-6 < xm < h[1] + 1e-6 and h[2] > c and h[2] > y0 + 1.0]
                    kw["tint"] = [(1.0 - 0.5 * soaked(y, ta if x == xa else tb, sills), 1.0, 1.0) for x, y, _ in clean]
                k.face(clean, code, **kw)


def soaked(y, top, sills):
    """How wet a place of the wall gets: 1 right below a sill, less under the top edge."""
    return max([0.0, 0.6 * (1.0 - (top - y) / 1.7)] + [1.0 - (s - y) / 1.4 for s in sills if y < s + 1e-6])


def reveal(k, x0, x1, y0, y1, depth, code, sill=True):
    with k.dim(0.85):
        k.face([(x0, y0, 0), (x0, y0, -depth), (x0, y1, -depth), (x0, y1, 0)], code)
        k.face([(x1, y0, 0), (x1, y0, -depth), (x1, y1, -depth), (x1, y1, 0)][::-1], code)
        k.face([(x0, y1, 0), (x1, y1, 0), (x1, y1, -depth), (x0, y1, -depth)][::-1], code)
        if sill:
            k.face([(x0, y0, 0), (x1, y0, 0), (x1, y0, -depth), (x0, y0, -depth)], code)


def glass(k, x0, x1, y0, y1, z, pattern=0.0, room=0, code="GLASS"):
    w, h = x1 - x0, y1 - y0
    k.rect(x0, x1, y0, y1, z, code, uv=[(0, h), (w, h), (w, 0), (0, 0)], tint=(min(w / 6, 1), min(h / 6, 1), pattern), par=room)


STYLES = {  # columns, rows, sliding sash, frame width
    "sash": (2, 2, True, 0.055), "sash6": (3, 4, True, 0.05), "casement": (2, 1, False, 0.055), "cottage": (2, 3, False, 0.05), "triple": (3, 1, False, 0.055), "modern": (2, 1, False, 0.065), "single": (1, 1, False, 0.055),
    "iron": (5, 6, False, 0.03), "iron_small": (4, 4, False, 0.03), "plate": (1, 1, False, 0.05), "slit": (1, 2, False, 0.045), "shopwin": (3, 1, False, 0.06), "transom": (3, 2, False, 0.06), "barred": (4, 2, False, 0.035)}


def window(k, x, y, w, h, style="sash", depth=0.10, sill="ashlar", head="ashlar", room=0, wall="WALL", trim="TRIM", surround=None):
    """Window in a hole of the wall frame with its lower left corner at (x, y)."""
    cols, rows, sash, f = STYLES[style]
    if k.lod >= 2:
        if h * w > (0.5 if k.lod == 2 else 1.1):
            glass(k, x, x + w, y, y + h, 0.02, bars(cols, rows), room)
        return
    if k.lod == 0 or depth > 0.08:
        reveal(k, x, x + w, y, y + h, depth, wall, sill is None)
    z = -depth
    if sill:
        k.box(x - 0.07, x + w + 0.07, y - 0.075, y, z, 0.055, sill, skip="k" if k.lod == 0 else "kblr")
    if head == "arch":
        k.box(x - 0.06, x + w + 0.06, y + h, y + h + 0.23, -0.01, 0.018, "WALL2", skip="kb", turn=True)
    elif head:
        k.box(x - 0.12, x + w + 0.12, y + h, y + h + 0.17, -0.01, 0.022, head, skip="k" if k.lod == 0 else "kblr")
    if surround:
        for a, b in ((x - 0.14, x), (x + w, x + w + 0.14)):
            k.box(a, b, y, y + h, -0.01, 0.022, surround, skip="ktb")
    if k.lod == 1:
        glass(k, x, x + w, y, y + h, z, bars(cols, rows), room)
        return
    zf = z + 0.045
    glass(k, x, x + w, y, y + h, z, 0.0, room)
    # Outer frame.
    for a, b, c, d, skip in ((x, x + f, y, y + h, "lktb"), (x + w - f, x + w, y, y + h, "rktb"), (x + f, x + w - f, y, y + f * 1.2, "kblr"), (x + f, x + w - f, y + h - f, y + h, "ktlr")):
        k.box(a, b, c, d, z, zf, trim, skip=skip)
    bar = 0.022 if rows * cols > 3 else 0.03
    if sash:
        # The upper sash stands proud of the lower one.
        mid = y + h * 0.5
        for y0, y1, zz in ((y + f, mid + 0.02, z + 0.012), (mid - 0.02, y + h - f, z + 0.03)):
            k.box(x + f, x + w - f, y0 if zz < z + 0.02 else y0, (y0 + 0.045), z, zz + 0.012, trim, skip="kblr")
            k.box(x + f, x + w - f, y1 - 0.04, y1, z, zz + 0.012, trim, skip="klr")
            for i in range(1, cols):
                c = x + f + (w - 2 * f) * i / cols
                k.box(c - bar / 2, c + bar / 2, y0, y1, z, zz + 0.006, trim, skip="ktb")
            r = rows // 2
            for j in range(1, r):
                c = y0 + (y1 - y0) * j / r
                k.box(x + f, x + w - f, c - bar / 2, c + bar / 2, z, zz + 0.004, trim, skip="klr")
    else:
        for i in range(1, cols):
            c = x + f + (w - 2 * f) * i / cols
            t = bar * (2.0 if style in ("casement", "triple", "modern", "cottage") else 1.0)
            k.box(c - t / 2, c + t / 2, y + f, y + h - f, z, z + 0.034, trim, skip="ktb")
        for j in range(1, rows):
            c = y + f + (h - 2 * f) * j / rows
            k.box(x + f, x + w - f, c - bar / 2, c + bar / 2, z, z + 0.026, trim, skip="klr")


def leaf(k, x, y, w, h, z, style, code="DOOR", tint=WHITE):
    """A door leaf with modelled panels."""
    k.rect(x, x + w, y, y + h, z, code, tint=tint)
    if k.lod:
        return
    s = 0.11
    if style in ("garage", "works"):
        # Wide pair of boarded leaves, glazed at the top.
        n = max(int(round(w / 1.25)), 2)
        for i in range(n):
            a, b = x + w * i / n, x + w * (i + 1) / n
            k.box(a + 0.01, a + 0.12, y + 0.02, y + h - 0.02, z, z + 0.03, code, skip="ktb", tint=tint)
            k.box(b - 0.12, b - 0.01, y + 0.02, y + h - 0.02, z, z + 0.03, code, skip="ktb", tint=tint)
            for yy in (0.02, 0.36, 0.70, 0.94):
                k.box(a + 0.12, b - 0.12, y + h * yy, y + h * yy + 0.12, z, z + 0.028, code, skip="klr", tint=tint)
            if style == "garage":
                glass(k, a + 0.12, b - 0.12, y + h * 0.70 + 0.12, y + h * 0.94, z + 0.006, bars(2, 1), 2)
            k.box(a - 0.006, a + 0.006, y, y + h, z, z + 0.034, "RUBBER", skip="ktb")
        return
    if style == "plank":
        for i in range(1, 5):
            k.box(x + w * i / 5 - 0.004, x + w * i / 5 + 0.004, y, y + h, z - 0.01, z + 0.001, "RUBBER", skip="ktblr")
        for yy in (y + 0.25, y + h - 0.4):
            k.box(x + 0.03, x + w - 0.12, yy, yy + 0.05, z, z + 0.012, "RUBBER", skip="k")
    else:
        rows = [(0.12, 0.42), (0.50, 0.93)] if style != "six" else [(0.10, 0.34), (0.40, 0.68), (0.74, 0.93)]
        for a, b in rows:
            for c in (0, 1):
                xa, xb = x + s + c * (w - s) / 2, x + (c + 1) * (w - s) / 2
                ya, yb = y + h * a, y + h * b
                if style == "glazed" and a > 0.45:
                    glass(k, xa, xb, ya, yb, z + 0.004, 0.0, 0, "GLASS")
                    continue
                k.box(xa, xb, ya, yb, z - 0.02, z + 0.004, code, skip="k", ao=0.9)
                k.box(xa + 0.035, xb - 0.035, ya + 0.035, yb - 0.035, z - 0.01, z + 0.012, code, skip="k")
    k.box(x + w - 0.10, x + w - 0.055, y + h * 0.47, y + h * 0.47 + 0.045, z, z + 0.055, "CHROME", skip="k")
    if style in ("panel", "six"):
        k.box(x + w * 0.5 - 0.12, x + w * 0.5 + 0.12, y + h * 0.44, y + h * 0.44 + 0.045, z, z + 0.008, "CHROME", skip="k")


def door(k, x, y, w, h, style="panel", depth=0.12, fan=0.0, step=True, wall="WALL", head="ashlar", code="DOOR", surround=None, twin=False, tint=WHITE):
    """Door in a hole of the wall frame; `fan` is the height of a light above the leaf."""
    if k.lod >= 2:
        k.rect(x, x + w, y, y + h, 0.02, code, tint=tint)
        return
    reveal(k, x, x + w, y, y + h + fan, depth, wall, False)
    z = -depth
    f = 0.06
    if k.lod == 0:
        k.box(x, x + f, y, y + h + fan, z, z + 0.05, "TRIM", skip="lktb")
        k.box(x + w - f, x + w, y, y + h + fan, z, z + 0.05, "TRIM", skip="rktb")
        k.box(x + f, x + w - f, y + h + fan - f, y + h + fan, z, z + 0.05, "TRIM", skip="ktlr")
        if fan:
            k.box(x + f, x + w - f, y + h - 0.03, y + h + 0.03, z, z + 0.05, "TRIM", skip="klr")
    else:
        f = 0.0
    if fan:
        glass(k, x + f, x + w - f, y + h, y + h + fan - f, z, bars(2, 1), 0)
    n = 2 if twin else 1
    lw = (w - 2 * f) / n
    for i in range(n):
        leaf(k, x + f + i * lw, y, lw, h - (0.03 if fan else f), z + 0.012, style, code, tint)
    if head:
        k.box(x - 0.14, x + w + 0.14, y + h + fan, y + h + fan + 0.18, -0.01, 0.024, head, skip="k")
    if surround:
        for a, b in ((x - 0.16, x), (x + w, x + w + 0.16)):
            k.box(a, b, y, y + h + fan, -0.01, 0.028, surround, skip="kb")
    if step:
        k.box(x - 0.18, x + w + 0.18, y - 0.35, y - 0.005, -0.04, 0.42, "ashlar", skip="kb")
        if k.lod == 0:
            k.box(x - 0.3, x + w + 0.3, y - 0.45, y - 0.15, 0.42, 0.74, "ashlar", skip="kb")


def hole(x, y, w, h, fan=0.0):
    return (x, x + w, y, y + h + fan)


# --- Roofs ---------------------------------------------------------------------------------------------

def slab(k, pts, thick, code, under="timber", edge="TRIM", edges=None, **kw):
    """Roof plane with a little thickness; pts counter-clockwise from above."""
    p = np.asarray(pts, float)
    k.face(p, code, **kw)
    if k.lod >= 2:
        return
    n = unit(np.cross(p[1] - p[0], p[2] - p[0]))
    q = p - UP * thick / max(n[1], 0.3)
    if under:
        k.face(q[::-1], under, ao=0.7)
    for i in range(len(p)):
        if edges is not None and i not in edges:
            continue
        j = (i + 1) % len(p)
        k.face([q[i], q[j], p[j], p[i]], edge)


def ridge_tiles(k, a, b, code="ROOF", r=0.11):
    if k.lod == 0:
        a, b = np.asarray(a, float), np.asarray(b, float)
        l = np.linalg.norm(b - a)
        n = max(int(l / 0.34), 1)
        t = unit(b - a)
        side = unit(np.cross(t, UP))
        prof = [(-1.0, -0.72), (-0.62, 0.10), (0.0, 0.42), (0.62, 0.10), (1.0, -0.72)]
        for i in range(n):
            p, q = a + t * l * i / n, a + t * (l * (i + 1) / n + 0.02)
            for m in range(4):
                (x0, y0), (x1, y1) = prof[m], prof[m + 1]
                g = 1.0 + 0.08
                k.face([p + side * x0 * r * g + UP * y0 * r * g, p + side * x1 * r * g + UP * y1 * r * g, q + side * x1 * r + UP * y1 * r, q + side * x0 * r + UP * y0 * r], code, tint=(0.86, 0.86, 0.86))
    elif k.lod == 1:
        k.beam(a, b, r * 1.7, r * 0.9, code, caps=False, tint=(0.8, 0.8, 0.8))


def gutter(k, a, b, r=0.065, code="TRIM"):
    """Half-round gutter from a to b with brackets."""
    if k.lod >= 2:
        return
    a, b = np.asarray(a, float), np.asarray(b, float)
    if k.lod == 1:
        k.beam(a - UP * r * 0.5, b - UP * r * 0.5, r * 2, r, code, caps=False)
        return
    t = unit(b - a)
    s = unit(np.cross(t, UP))
    ang = np.linspace(0, np.pi, 6)
    ring = [s * np.cos(q) * r - UP * np.sin(q) * r for q in ang]
    for i in range(5):
        k.face([a + ring[i], a + ring[i + 1], b + ring[i + 1], b + ring[i]], code)
        k.face([b + ring[i] * 0.9, b + ring[i + 1] * 0.9, a + ring[i + 1] * 0.9, a + ring[i] * 0.9], code, ao=0.4)


def downpipe(k, x, z, y0, y1, out=(0, -1), code="TRIM", r=0.038):
    if k.lod >= 2:
        return
    o = np.array([out[0], 0, out[1]], float)
    p = np.array([x, 0, z], float) + o * 0.07
    top = p + UP * y1
    k.tube([top + o * 0.22 + UP * 0.0, top + o * 0.18 - UP * 0.12, p + UP * (y1 - 0.42), p + UP * (y0 + 0.12), p + UP * y0 + o * 0.12], r, 6 if k.lod == 0 else 4, code)
    if k.lod == 0:
        for y in np.arange(y0 + 1.2, y1 - 0.5, 1.8):
            k.box(p[0] - 0.055, p[0] + 0.055, y, y + 0.05, p[2] - 0.055, p[2] + 0.055, code, skip="tb")


def chimney(k, x, z, y0, y1, w=0.95, d=0.5, pots=2, code="WALL2", yaw=0.0):
    with k.at(x, 0, z, yaw):
        if k.lod >= 3:
            k.box(-w / 2, w / 2, y0, y1, -d / 2, d / 2, code, skip="b")
            return
        k.box(-w / 2, w / 2, y0, y1 - 0.34, -d / 2, d / 2, code, skip="bt")
        if k.lod < 2:
            for i, g in enumerate((0.035, 0.075)):
                k.box(-w / 2 - g, w / 2 + g, y1 - 0.34 + i * 0.09, y1 - 0.25 + i * 0.09, -d / 2 - g, d / 2 + g, code, skip="")
            k.box(-w / 2 - 0.02, w / 2 + 0.02, y1 - 0.16, y1, -d / 2 - 0.02, d / 2 + 0.02, code, skip="b")
            if k.lod == 0:
                # Lead flashing at the roof line.
                k.box(-w / 2 - 0.012, w / 2 + 0.012, y0, y0 + 0.02, -d / 2 - 0.012, d / 2 + 0.012, "felt", skip="b")
        else:
            k.box(-w / 2 - 0.05, w / 2 + 0.05, y1 - 0.34, y1, -d / 2 - 0.05, d / 2 + 0.05, code, skip="")
        for i in range(pots):
            px = (i - (pots - 1) / 2) * w / max(pots, 1) * 0.86
            if k.lod == 0:
                k.lathe([(0.135, y1), (0.12, y1 + 0.30), (0.145, y1 + 0.33), (0.145, y1 + 0.40), (0.10, y1 + 0.40), (0.09, y1 + 0.1)], 8, "tiles", px, 0, tint=(1.1, 0.95, 0.85))
            else:
                k.box(px - 0.11, px + 0.11, y1, y1 + 0.38, -0.11, 0.11, "tiles", skip="b")


def gable_roof(k, x0, x1, z0, z1, y, rise, over=0.28, verge=0.18, code="ROOF", board="TRIM", gutters=True, pipes=((1, -1), (-1, 1)), base=0.0, ridge=True, thick=0.10, hip=0.0):
    """Ridge along x over the rectangle; y is the wall head. hip: 0 plain gable, 1 fully
    hipped, in between a half hip. Returns the ridge height."""
    half = (z1 - z0) / 2
    zm = (z0 + z1) / 2
    s = rise / half
    ye = y - over * s + 0.04
    yr = y + rise + 0.04
    xa, xb = x0 - verge, x1 + verge
    if hip >= 1.0:
        xa, xb = x0 - over, x1 + over
        run = min(half + over, (xb - xa) / 2)
        r0, r1 = (xa + run, yr, zm), (xb - run, yr, zm)
        c = [(xa, ye, z0 - over), (xb, ye, z0 - over), (xb, ye, z1 + over), (xa, ye, z1 + over)]
        slab(k, [c[1], c[0], r0, r1], thick, code, edges=(0,), edge=board)
        slab(k, [c[3], c[2], r1, r0], thick, code, edges=(0,), edge=board)
        slab(k, [c[0], c[3], r0], thick, code, edges=(0,), edge=board)
        slab(k, [c[2], c[1], r1], thick, code, edges=(0,), edge=board)
        if ridge:
            ridge_tiles(k, r0, r1)
            for p, q in ((c[0], r0), (c[3], r0), (c[1], r1), (c[2], r1)):
                ridge_tiles(k, p, q, r=0.09)
    else:
        cut = rise * hip
        if hip > 0:
            yk = yr - cut
            zk = cut / s
            run = zk * 0.9
            for sx, xe in ((-1, xa), (1, xb)):
                pass
            slab(k, [(xb, ye, z0 - over), (xa, ye, z0 - over), (xa, yk, zm - zk), (xa + run, yr, zm), (xb - run, yr, zm), (xb, yk, zm - zk)], thick, code, edges=(0, 1, 5), edge=board)
            slab(k, [(xa, ye, z1 + over), (xb, ye, z1 + over), (xb, yk, zm + zk), (xb - run, yr, zm), (xa + run, yr, zm), (xa, yk, zm + zk)], thick, code, edges=(0, 1, 5), edge=board)
            slab(k, [(xa, yk, zm - zk), (xa, yk, zm + zk), (xa + run, yr, zm)], thick, code, edges=(0,), edge=board)
            slab(k, [(xb, yk, zm + zk), (xb, yk, zm - zk), (xb - run, yr, zm)], thick, code, edges=(0,), edge=board)
            if ridge:
                ridge_tiles(k, (xa + run, yr, zm), (xb - run, yr, zm))
        else:
            slab(k, [(xb, ye, z0 - over), (xa, ye, z0 - over), (xa, yr, zm), (xb, yr, zm)], thick, code, edges=(0, 1, 3), edge=board)
            slab(k, [(xa, ye, z1 + over), (xb, ye, z1 + over), (xb, yr, zm), (xa, yr, zm)], thick, code, edges=(0, 1, 3), edge=board)
            if ridge:
                ridge_tiles(k, (xa, yr, zm), (xb, yr, zm))
    if gutters and k.lod < 2:
        g = ye - 0.03
        gutter(k, (xb, g, z0 - over - 0.05), (xa, g, z0 - over - 0.05), code=board)
        gutter(k, (xa, g, z1 + over + 0.05), (xb, g, z1 + over + 0.05), code=board)
        for sx, sz in pipes:
            downpipe(k, (x1 - 0.12) if sx > 0 else (x0 + 0.12), z0 if sz < 0 else z1, base, g, (0, sz), code=board)
    return yr


def lean_to(k, x0, x1, z_wall, z_out, y_wall, y_out, over=0.18, side=0.12, code="ROOF", board="TRIM", gut=True):
    """Single slope from a wall outward."""
    s = np.sign(z_out - z_wall)
    drop = (y_wall - y_out) / abs(z_out - z_wall)
    zo, yo = z_out + s * over, y_out - over * drop
    a, b = (x1 + side, x0 - side) if s < 0 else (x0 - side, x1 + side)
    slab(k, [(a, yo, zo), (b, yo, zo), (b, y_wall, z_wall), (a, y_wall, z_wall)], 0.08, code, edges=(0, 1, 3), edge=board)
    if gut and k.lod < 2:
        gutter(k, (a, yo - 0.02, zo + s * 0.05), (b, yo - 0.02, zo + s * 0.05), r=0.05, code=board)


def dormer(k, x, z_front, y_sill, w=1.5, h=1.25, depth=2.2, pitch=0.75, style="casement", facing=-1, cheek="tiles", hipped=False):
    """Roof dormer looking along facing * z; its body runs back into the slope."""
    with k.at(x, 0, z_front, 0.0 if facing < 0 else np.pi):
        if k.lod >= 3:
            return
        with k.on_wall((w / 2, 0), (-w / 2, 0), y_sill) as L:
            f = 0.12
            panel(k, L, 0, h, [(f, L - f, 0.12, h - 0.06)], "TRIM")
            window(k, f, 0.12, L - 2 * f, h - 0.18, style, 0.05, sill=None, head=None, wall="TRIM")
        top = y_sill + h
        back = depth
        for sx in (-1, 1):
            pts = [(sx * w / 2, y_sill, 0), (sx * w / 2, y_sill, back), (sx * w / 2, top, back), (sx * w / 2, top, 0)]
            k.face(pts if sx < 0 else pts[::-1], cheek)
        rise = w / 2 * pitch
        o = 0.12
        if hipped:
            slab(k, [(w / 2 + o, top - o * pitch, -o), (-w / 2 - o, top - o * pitch, -o), (0, top + rise, w / 2)], 0.06, "ROOF", edges=(0,))
            slab(k, [(-w / 2 - o, top - o * pitch, -o), (-w / 2 - o, top - o * pitch, back + 0.8), (0, top + rise, back + 0.8), (0, top + rise, w / 2)], 0.06, "ROOF", edges=(0,))
            slab(k, [(w / 2 + o, top - o * pitch, back + 0.8), (w / 2 + o, top - o * pitch, -o), (0, top + rise, w / 2), (0, top + rise, back + 0.8)], 0.06, "ROOF", edges=(0,))
        else:
            k.face([(w / 2, top, 0), (-w / 2, top, 0), (0, top + rise, 0)], "TRIM")
            slab(k, [(-w / 2 - o, top - o * pitch, -o), (-w / 2 - o, top - o * pitch, back + 0.8), (0, top + rise, back + 0.8), (0, top + rise, -o)], 0.06, "ROOF", edges=(0, 3))
            slab(k, [(w / 2 + o, top - o * pitch, back + 0.8), (w / 2 + o, top - o * pitch, -o), (0, top + rise, -o), (0, top + rise, back + 0.8)], 0.06, "ROOF", edges=(0, 1))


def bay(k, x, z_wall, y0, y1, w=2.3, out=0.7, facing=-1, style="sash", base="WALL", roof=True, storeys=((0.75, 1.55),)):
    """Canted bay window standing out from a wall."""
    with k.at(x, 0, z_wall, 0.0 if facing < 0 else np.pi):
        c = out * 0.85
        pts = [(w / 2, 0.0), (w / 2 - c * 0.7, -out), (-w / 2 + c * 0.7, -out), (-w / 2, 0.0)]
        for a, b in zip(pts[:-1], pts[1:]):
            with k.on_wall(a, b, 0.0) as L:
                m = 0.10
                if k.lod < 3:
                    panel(k, L, y0, y1, [(m, L - m, y0 + s, y0 + s + h) for s, h in storeys], base)
                    for s, h in storeys:
                        window(k, m, y0 + s, L - 2 * m, h, style if L > 1.1 else "single", 0.07, head=None)
                else:
                    panel(k, L, y0, y1, [], base)
        if roof:
            top = y1 + out * 0.75
            q = [(p[0] * 1.06, y1 - 0.02, p[1] - 0.10 if p[1] < 0 else 0.0) for p in pts]
            r = [(w / 2 * 0.72, top, 0.0), (-w / 2 * 0.72, top, 0.0)]
            k.face([q[0], q[1], r[0]], "ROOF")
            k.face([q[1], q[2], r[1], r[0]], "ROOF")
            k.face([q[2], q[3], r[1]], "ROOF")
            if k.lod < 2:
                for a, b in zip(q[:-1], q[1:]):
                    gutter(k, a, b, 0.05)


def porch(k, x, z_wall, y, w=1.7, out=0.95, style="gable", posts=True, facing=-1):
    """Canopy over a door at height y."""
    if k.lod >= 3:
        return
    with k.at(x, 0, z_wall, 0.0 if facing < 0 else np.pi):
        if style == "flat":
            k.box(-w / 2, w / 2, y, y + 0.13, -out, 0.0, "TRIM")
            if k.lod == 0:
                k.box(-w / 2 - 0.03, w / 2 + 0.03, y + 0.13, y + 0.17, -out - 0.03, 0.0, "felt", skip="b")
                for s in (-1, 1):
                    k.beam((s * (w / 2 - 0.08), y, -out + 0.1), (s * (w / 2 - 0.08), y - 0.55, -0.03), 0.06, 0.08, "TRIM")
            return
        if style == "lean":
            lean_to(k, -w / 2, w / 2, 0.0, -out, y + 0.62, y + 0.12, 0.05, 0.06, gut=k.lod == 0)
        else:
            r = w / 2 * 0.72
            slab(k, [(-w / 2 - 0.1, y - 0.05, -out - 0.1), (-w / 2 - 0.1, y - 0.05, 0.0), (0, y + r, 0.0), (0, y + r, -out - 0.1)], 0.07, "ROOF", edges=(0, 3))
            slab(k, [(w / 2 + 0.1, y - 0.05, 0.0), (w / 2 + 0.1, y - 0.05, -out - 0.1), (0, y + r, -out - 0.1), (0, y + r, 0.0)], 0.07, "ROOF", edges=(0, 1))
            k.face([(w / 2, y, -out), (-w / 2, y, -out), (0, y + r - 0.06, -out)], "TRIM")
        if posts and k.lod < 2:
            for s in (-1, 1):
                p = s * (w / 2 - 0.07)
                k.beam((p, 0.0, -out + 0.08), (p, y + 0.02, -out + 0.08), 0.10, 0.10, "TRIM", up=np.array([0, 0, 1.0]), caps=False)
                if k.lod == 0:
                    k.beam((p, y - 0.42, -out + 0.08), (p - s * 0.36, y + 0.02, -out + 0.08), 0.05, 0.07, "TRIM", up=np.array([0, 0, 1.0]))


def dentils(k, L, y, size=0.105, gap=0.235, code="WALL2"):
    """Projecting bricks under the eaves, in a wall frame."""
    if k.lod == 0:
        k.box(0, L, y + size, y + size + 0.075, 0, 0.05, code, skip="k")
        for i in range(int(L / gap)):
            c = (i + 0.5) * gap + (L - int(L / gap) * gap) / 2
            k.box(c - size / 2, c + size / 2, y, y + size, 0, 0.045, code, skip="kt")
    elif k.lod == 1:
        k.box(0, L, y, y + size + 0.075, 0, 0.045, code, skip="k")


def quoins(k, x, z, y0, y1, sx, sz, code="ashlar"):
    """Alternating corner stones; sx, sz point out of the corner."""
    if k.lod >= 2:
        return
    if k.lod == 1:
        k.box(x - (0.32 if sx > 0 else -0.022), x + (0.022 if sx > 0 else 0.32), y0, y1, z - (0.32 if sz > 0 else 0.022), z + (0.022 if sz > 0 else 0.32), code, skip="tb")
        return
    y, i = y0, 0
    while y < y1 - 0.1:
        h = min(0.31, y1 - y)
        a, b = (0.42, 0.24) if i % 2 else (0.24, 0.42)
        k.box(min(x + sx * 0.022, x - sx * a), max(x + sx * 0.022, x - sx * a), y + 0.008, y + h - 0.008, min(z + sz * 0.022, z - sz * b), max(z + sz * 0.022, z - sz * b), code, skip="")
        y += h
        i += 1


def sign_board(k, x0, x1, y0, y1, z, slot, depth=0.05, frame="TRIM"):
    """Lettered board; slot 0..63 picks a strip of the sign sheet (chosen per building)."""
    k.box(x0, x1, y0, y1, z, z + depth, frame, skip="kf")
    k.rect(x0, x1, y0, y1, z + depth, "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)


# --- Walls seen from both sides, arches, shopfronts ---------------------------------------------------------

def thick(k, a, b, y0, top, holes=(), t=0.25, out="WALL", inn="planks", cap=None, open_dark=True):
    """Wall with an inside: both faces, jambs through its thickness, and a cap when its top is
    exposed. Holes are plain openings."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    with k.on_wall(a, b, 0.0) as L:
        panel(k, L, y0, top, holes, out)
        if k.lod >= 2:
            for h in holes:
                if open_dark:
                    k.rect(h[0], h[1], max(h[2], y0), h[3], 0.02, "SOOT")
        else:
            for h in holes:
                reveal(k, h[0], h[1], max(h[2], y0), h[3], t, out, h[2] > y0 + 0.01)
        line = [(0.0, top), (L, top)] if np.isscalar(top) else list(top)
        if cap:
            for (xa, ya), (xb, yb) in zip(line[:-1], line[1:]):
                if xb - xa > 1e-6:
                    k.face([(xa, ya, 0), (xb, yb, 0), (xb, yb, -t), (xa, ya, -t)], cap)
                elif abs(yb - ya) > 1e-6:
                    q = [(xa, ya, 0), (xa, yb, 0), (xa, yb, -t), (xa, ya, -t)]
                    k.face(q if yb > ya else q[::-1], cap)
    if inn and k.lod < 3:
        d = unit(np.array([b[0] - a[0], 0, b[1] - a[1]]))
        n = np.cross(d, UP)
        off = np.array([n[0], n[2]]) * t
        with k.on_wall(b - off, a - off, 0.0) as L:
            back = top if np.isscalar(top) else [(L - x, y) for x, y in list(top)[::-1]]
            panel(k, L, y0, back, [(L - h[1], L - h[0], h[2], h[3]) for h in holes], inn)


def arch_points(x, y, w, h, n, pointed=True):
    """Outline of an opening from the left spring over the top to the right one."""
    if pointed:
        ys = y + h - w * 0.866
        left = [(x + w + w * np.cos(q), ys + w * np.sin(q)) for q in np.linspace(np.pi, np.pi * 2 / 3, n + 1)]
        return left + [(2 * x + w - p[0], p[1]) for p in left[::-1][1:]]
    ys = y + h - w / 2
    return [(x + w / 2 - w / 2 * np.cos(q), ys + w / 2 * np.sin(q)) for q in np.linspace(0, np.pi, 2 * n + 1)]


def arched(k, x, y, w, h, depth=0.3, code="WALL", fill="GLASS", room=3, pointed=True, mullions=1, frame="ashlar", inner=None):
    """Arched opening inside a rectangular hole (x..x+w, y..y+h): spandrels, jambs, glazing."""
    if k.lod >= 2:
        if fill:
            p = arch_points(x, y, w, h, 1, pointed)
            pts = [(x, y), (x + w, y)] + p[::-1]
            k.face([(a, b, 0.02) for a, b in pts], fill, uv=[(a - x, y + h - b) for a, b in pts], tint=(min(w / 6, 1), min(h / 6, 1), 0.0) if fill == "GLASS" else WHITE, par=room)
        return
    p = arch_points(x, y, w, h, 5 if k.lod == 0 else 2, pointed)
    mid = len(p) // 2
    for i in range(mid):
        k.face([(x, y + h, 0), (p[i][0], p[i][1], 0), (p[i + 1][0], p[i + 1][1], 0)], code)
        j = len(p) - 1 - i
        k.face([(x + w, y + h, 0), (p[j - 1][0], p[j - 1][1], 0), (p[j][0], p[j][1], 0)], code)
    out = [(x, y)] + p + [(x + w, y)]
    with k.dim(0.85):
        for (xa, ya), (xb, yb) in zip(out[:-1], out[1:]):
            if abs(xa - xb) + abs(ya - yb) > 1e-6:
                k.face([(xa, ya, 0), (xa, ya, -depth), (xb, yb, -depth), (xb, yb, 0)], frame)
        if y > 0.05:
            k.face([(x, y, 0), (x + w, y, 0), (x + w, y, -depth), (x, y, -depth)], frame)
    if k.lod == 0 and frame:
        # Dressed stone round the edge.
        g = 0.13
        cx, cy = x + w / 2, y + h * 0.45
        for (xa, ya), (xb, yb) in zip(out[:-1], out[1:]):
            grow = lambda q: (cx + (q[0] - cx) * (1 + 2 * g / w), q[1] + (g if q[1] > cy else 0) * (q[1] - cy) / max(y + h - cy, 1e-3))
            c, d = grow((xa, ya)), grow((xb, yb))
            k.face([(xa, ya, 0.025), (xb, yb, 0.025), (d[0], d[1], 0.025), (c[0], c[1], 0.025)][::-1], frame)
    if not fill:
        return
    pts = [(x, y), (x + w, y)] + p[::-1]
    pts = [q for i, q in enumerate(pts) if abs(q[0] - pts[i - 1][0]) + abs(q[1] - pts[i - 1][1]) > 1e-6]
    k.face([(a, b, -depth) for a, b in pts], fill, uv=[(a - x, y + h - b) for a, b in pts], tint=(min(w / 6, 1), min(h / 6, 1), 0.0) if fill == "GLASS" else WHITE, par=room)
    if k.lod == 0 and mullions:
        for i in range(1, mullions + 1):
            c = x + w * i / (mullions + 1)
            hi = np.interp(c, [q[0] for q in p], [q[1] for q in p])
            k.box(c - 0.045, c + 0.045, y, hi - 0.02, -depth, -depth + 0.09, frame or "TRIM", skip="ktb")


def shopfront(k, a, b, H, door, door_w=1.0, recess=0.75, slot=100, awning=False, code="ACCENT", sign=True, fascia=0.74):
    """Shop window with recessed door, stall risers, pilasters and a painted fascia, in a wall
    frame whose hole is (a, b, 0, H). door: left edge of the door."""
    L0, L1 = a - 0.30, b + 0.30
    if k.lod >= 2:
        glass(k, a, b, 0.5, H, 0.02, bars(4, 1), 1)
        k.rect(a, b, 0.0, 0.5, 0.02, code)
        k.rect(L0, L1, H, H + fascia, 0.05, code)
    else:
        z = -0.10
        reveal(k, a, b, 0.0, H, 0.10, code, False)
        d0, d1 = door, door + door_w
        for x0, x1 in ((a, d0), (d1, b)):
            if x1 - x0 < 0.25:
                if x1 - x0 > 0.01:
                    k.box(x0, x1, 0.0, H, z, z + 0.05, code, skip="kb")
                continue
            k.box(x0, x1, -0.3, 0.50, z, z + 0.05, code, skip="kblr")
            glass(k, x0, x1, 0.5, H, z, 0.0, 1)
            n = max(int(round((x1 - x0) / 1.35)), 1)
            for i in range(n + 1):
                c = x0 + 0.03 + (x1 - x0 - 0.06) * i / n
                k.box(c - 0.03, c + 0.03, 0.5, H, z, z + 0.06, code, skip="kbt")
            if k.lod == 0:
                k.box(x0, x1, H - 0.62, H - 0.57, z, z + 0.05, code, skip="klr")
                k.box(x0, x1, 0.50, 0.56, z, z + 0.09, code, skip="kblr")
                for i in range(n):
                    p, q = x0 + 0.10 + (x1 - x0 - 0.06) * i / n, x0 - 0.04 + (x1 - x0 - 0.06) * (i + 1) / n
                    k.box(p, q, 0.08, 0.42, z + 0.03, z + 0.066, code, skip="k", ao=0.9)
        # Recess: tiled floor, ceiling, glazed sides, door at the back.
        zb = z - recess
        k.face([(d0, 0.01, 0.0), (d1, 0.01, 0.0), (d1, 0.01, zb), (d0, 0.01, zb)], "flags")
        k.face([(d0, H, zb), (d1, H, zb), (d1, H, z), (d0, H, z)], code, ao=0.5)
        k.face([(d0, 0.0, z), (d0, 0.0, zb), (d0, H, zb), (d0, H, z)], code, ao=0.7)
        k.face([(d1, 0.0, zb), (d1, 0.0, z), (d1, H, z), (d1, H, zb)], code, ao=0.7)
        glass(k, d0, d1, 2.15, H, zb, bars(1, 1), 1)
        k.rect(d0, d1, 0.0, 2.15, zb, "DOOR")
        if k.lod == 0:
            glass(k, d0 + 0.14, d1 - 0.14, 0.75, 2.0, zb + 0.012, 0.0, 1)
            k.box(d1 - 0.13, d1 - 0.09, 0.95, 1.35, zb, zb + 0.06, "CHROME", skip="k")
            k.box(d0 + 0.14, d1 - 0.14, 0.12, 0.30, zb, zb + 0.008, "CHROME", skip="k")
        for x0, x1 in ((L0, a), (b, L1)):
            k.box(x0, x1, -0.4, H + 0.02, -0.02, 0.07, code, skip="kb")
            if k.lod == 0:
                k.box(x0 - 0.02, x1 + 0.02, -0.4, 0.22, -0.02, 0.10, code, skip="kb")
                k.box(x0 - 0.02, x1 + 0.02, H - 0.14, H + 0.02, -0.02, 0.11, code, skip="kb")
        k.box(L0, L1, H, H + fascia, -0.02, 0.10, code, skip="kt")
        k.box(L0 - 0.05, L1 + 0.05, H + fascia, H + fascia + 0.09, -0.02, 0.22, code, skip="k")
    if sign:
        w = min((L1 - L0) * 0.86, (fascia - 0.10) * 4.0)
        c = (L0 + L1) / 2
        z = 0.107 if k.lod < 2 else 0.06
        hh = w / 4
        k.rect(c - w / 2, c + w / 2, H + fascia / 2 - hh / 2, H + fascia / 2 + hh / 2, z, "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)
    if awning and k.lod < 3:
        n = 14 if k.lod == 0 else 1
        ya, yo, out = H + 0.02, H - 0.62, 1.25
        for i in range(n):
            x0, x1 = L0 + (L1 - L0) * i / n, L0 + (L1 - L0) * (i + 1) / n
            c = code if i % 2 else "canvas"
            k.face([(x0, yo, out), (x1, yo, out), (x1, ya, 0.1), (x0, ya, 0.1)], c)
            k.face([(x0, ya - 0.01, 0.1), (x1, ya - 0.01, 0.1), (x1, yo - 0.01, out), (x0, yo - 0.01, out)], c, ao=0.6)
            k.rect(x0, x1, yo - 0.2, yo, out, c)
            k.face([(x1, yo - 0.2, out - 0.005), (x0, yo - 0.2, out - 0.005), (x0, yo, out - 0.005), (x1, yo, out - 0.005)], c, ao=0.6)


def flat_roof(k, x0, x1, z0, z1, y, parapet=0.6, t=0.25, code="WALL", cope="ashlar", deck="felt"):
    """Flat roof behind a parapet; outer faces belong to the walls below."""
    k.face([(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)], deck)
    if k.lod >= 3:
        return
    top = y + parapet
    for a, b in (((x1, z0), (x0, z0)), ((x0, z1), (x1, z1)), ((x0, z0), (x0, z1)), ((x1, z1), (x1, z0))):
        with k.on_wall(a, b, 0.0) as L:
            if parapet > 0.05:
                k.face([(L, y, -t), (0, y, -t), (0, top, -t), (L, top, -t)], code, ao=0.8)
            k.box(-0.05, L + 0.05, top, top + 0.09, -t - 0.05, 0.05, cope, skip="b" if k.lod else "")


def lantern(k, x, y, z, s=1.0, bracket=True):
    """Small lamp on a bracket, in a wall frame."""
    if k.lod >= 2:
        return
    if bracket:
        k.beam((x, y + 0.36 * s, z), (x, y + 0.36 * s, z + 0.32 * s), 0.025, 0.03, "RUBBER")
    c = z + 0.30 * s
    k.box(x - 0.07 * s, x + 0.07 * s, y, y + 0.24 * s, c - 0.07 * s, c + 0.07 * s, "LAMP", par=0.9)
    k.box(x - 0.10 * s, x + 0.10 * s, y + 0.24 * s, y + 0.29 * s, c - 0.10 * s, c + 0.10 * s, "RUBBER")
    k.box(x - 0.08 * s, x + 0.08 * s, y - 0.03 * s, y, c - 0.08 * s, c + 0.08 * s, "RUBBER")


def hanging_sign(k, x, y, slot, z=0.0, w=1.1):
    """Inn sign on an iron bracket, broadside to the street, in a wall frame."""
    if k.lod >= 3:
        return
    h = w * 0.62
    k.beam((x, y + 0.1, z), (x, y + 0.1, z + w + 0.35), 0.05, 0.05, "RUBBER")
    if k.lod == 0:
        k.beam((x, y - 0.5, z), (x, y + 0.08, z + 0.7), 0.03, 0.03, "RUBBER")
    a, b = z + 0.22, z + 0.22 + w
    k.box(x - 0.03, x + 0.03, y - 0.05 - h, y - 0.02, a, b, "planks")
    q = w / 4 * 1.0
    m = y - 0.035 - h / 2
    k.face([(x + 0.034, m - q / 2, b - 0.03), (x + 0.034, m - q / 2, a + 0.03), (x + 0.034, m + q / 2, a + 0.03), (x + 0.034, m + q / 2, b - 0.03)], "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)
    k.face([(x - 0.034, m - q / 2, a + 0.03), (x - 0.034, m - q / 2, b - 0.03), (x - 0.034, m + q / 2, b - 0.03), (x - 0.034, m + q / 2, a + 0.03)], "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)


def sign_flat(k, x, y, w, slot, z=0.03, h=None):
    """Board with lettering flat on a wall frame, centred at (x, y)."""
    if k.lod >= 3:
        return
    h = h or w / 4
    if k.lod < 2:
        k.box(x - w / 2 - 0.04, x + w / 2 + 0.04, y - h / 2 - 0.04, y + h / 2 + 0.04, 0, z, "TRIM", skip="k")
    k.rect(x - w / 2, x + w / 2, y - h / 2, y + h / 2, z + 0.006, "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=slot)
