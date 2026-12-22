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
    (x, y). holes: (x0, x1, y0, y1). All cells share corners, so nothing can crack."""
    line = [(0.0, top), (L, top)] if np.isscalar(top) else list(top)
    tx, ty = np.array([p[0] for p in line]), np.array([p[1] for p in line])
    hi = lambda x: np.interp(x, tx, ty)
    if k.lod >= 2:
        holes = []
    xs = {0.0, L, *tx.tolist()}
    ys = {y0, float(ty.min()), *bands} if k.lod < 2 else {y0, float(ty.min())}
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
        ta, tb = hi(xa), hi(xb)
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
                k.face(clean, code, **kw)


def reveal(k, x0, x1, y0, y1, depth, code, sill=True):
    with k.dim(0.85):
        k.face([(x0, y0, 0), (x0, y0, -depth), (x0, y1, -depth), (x0, y1, 0)][::-1], code)
        k.face([(x1, y0, 0), (x1, y0, -depth), (x1, y1, -depth), (x1, y1, 0)], code)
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


def leaf(k, x, y, w, h, z, style, code="DOOR"):
    """A door leaf with modelled panels."""
    k.rect(x, x + w, y, y + h, z, code)
    if k.lod:
        return
    s = 0.11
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


def door(k, x, y, w, h, style="panel", depth=0.12, fan=0.0, step=True, wall="WALL", head="ashlar", code="DOOR", surround=None, twin=False):
    """Door in a hole of the wall frame; `fan` is the height of a light above the leaf."""
    if k.lod >= 2:
        k.rect(x, x + w, y, y + h, 0.02, code)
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
        leaf(k, x + f + i * lw, y, lw, h - (0.03 if fan else f), z + 0.012, style, code)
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
                k.face([p + side * x1 * r * g + UP * y1 * r * g, p + side * x0 * r * g + UP * y0 * r * g, q + side * x0 * r + UP * y0 * r, q + side * x1 * r + UP * y1 * r], code, tint=(0.86, 0.86, 0.86))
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
