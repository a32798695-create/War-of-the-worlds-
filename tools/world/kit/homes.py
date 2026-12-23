"""Houses. Footprints, heights and doors follow catalogue.py."""
import catalogue as cat
from parts import *
from sidewalls import blank, dress

G0 = -0.55      # walls start below ground so slopes never show a gap


def win(c, y, w, h, style="sash", **kw):
    return ("win", c, y, w, h, style, kw)


def dor(c, w=0.95, h=2.05, style="panel", y=0.0, **kw):
    return ("door", c, y, w, h, style, kw)


FRAMES = {
    "F": (lambda x0, x1, z0, z1: ((x1, z0), (x0, z0)), lambda c, x0, x1, z0, z1: x1 - c), "B": (lambda x0, x1, z0, z1: ((x0, z1), (x1, z1)), lambda c, x0, x1, z0, z1: c - x0),
    "L": (lambda x0, x1, z0, z1: ((x0, z0), (x0, z1)), lambda c, x0, x1, z0, z1: c - z0), "R": (lambda x0, x1, z0, z1: ((x1, z1), (x1, z0)), lambda c, x0, x1, z0, z1: z1 - c)}


def side(k, which, x0, x1, z0, z1, top, items=(), code="WALL", y0=G0, plinth=0.32, plinth_code="WALL2", detail=None, room=0, bands=(), wear=None):
    """One outer wall with its openings. `top`: height, or (eaves, ridge) for a gable. wear:
    what dress() needs for a side wall without openings, `wall` is its number."""
    ends, along = FRAMES[which]
    a, b = ends(x0, x1, z0, z1)
    with k.on_wall(a, b, 0.0) as L:
        line = top if np.isscalar(top) else ([(0, top[0]), (L / 2, top[1]), (L, top[0])] if np.isscalar(top[0]) else list(top))
        holes, todo = [], []
        for kind, c, y, w, h, style, kw in items:
            x = along(c, x0, x1, z0, z1) - w / 2
            fan = kw.get("fan", 0.0) if kind == "door" else 0.0
            holes.append(hole(x, y, w, h, fan))
            todo.append((kind, x, y, w, h, style, kw))
        panel(k, L, y0, line, holes, code, bands=bands, par=blank(wear["wall"], L) if wear else 0.0)
        if wear:
            dress(k, L, line if not np.isscalar(line) else [(0, line), (L, line)], street_left=which != "R", **wear)
        for kind, x, y, w, h, style, kw in todo:
            if kind == "win":
                window(k, x, y, w, h, style, **{"wall": code, "room": room, **kw})
            else:
                door(k, x, y, w, h, style, **{"wall": code, **kw})
        if plinth and k.lod < 2:
            doors = sorted([(q[1], q[1] + q[3]) for q in todo if q[0] == "door"])
            at = 0.0
            for p, q in doors + [(L, L)]:
                if p - at > 0.05:
                    k.box(at - (0.03 if at == 0 else 0), p + (0.03 if p == L else 0), y0, plinth, 0, 0.03, plinth_code, skip="kb")
                at = q
        if detail:
            detail(L)


def shell(k, x0, x1, z0, z1, eaves, rise, F=(), B=(), L=(), R=(), code="WALL", upper=None, split=2.75, axis="x", hip=0.0, over=0.28, verge=0.16, roof="ROOF", pipes=((1, -1), (-1, 1)), plinth=0.32, plinth_code="WALL2", detail=None, gutters=True, skip="", board="TRIM", room=0, y0=G0, wear={}):
    """Four walls and a pitched roof. axis: direction of the ridge. wear: dresses of its blank
    walls by letter. Returns ridge height."""
    gable = lambda w: eaves if hip >= 1 else ((eaves, eaves + rise) if hip == 0 else [(0, eaves), (w / 2 * (1 - hip), eaves + rise * (1 - hip)), (w / 2 * (1 + hip), eaves + rise * (1 - hip)), (w, eaves)])
    w, d = x1 - x0, z1 - z0
    for which, items in (("F", F), ("B", B), ("L", L), ("R", R)):
        if which in skip:
            continue
        along_x = which in "FB"
        is_gable = (axis == "z") == along_x
        top = gable(w if along_x else d) if is_gable else eaves
        if upper is None or k.lod >= 3:
            side(k, which, x0, x1, z0, z1, top, items, code, y0=y0, plinth=plinth, plinth_code=plinth_code, detail=detail if not is_gable else None, room=room, wear=wear.get(which))
        else:
            low = [i for i in items if i[2] < split - 0.2]
            high = [i for i in items if i[2] >= split - 0.2]
            side(k, which, x0, x1, z0, z1, split, low, code, plinth=plinth, plinth_code=plinth_code, room=room)
            side(k, which, x0, x1, z0, z1, top, high, upper, y0=split, plinth=0, detail=detail if not is_gable else None, room=room)
            if k.lod < 2:
                ends = FRAMES[which][0](x0, x1, z0, z1)
                with k.on_wall(*ends) as Lw:
                    k.box(0, Lw, split - 0.06, split + 0.06, 0, 0.035, board, skip="klr")
    if axis == "x":
        return gable_roof(k, x0, x1, z0, z1, eaves, rise, over, verge, roof, board, gutters, pipes, hip=hip)
    with k.at((x0 + x1) / 2, 0, (z0 + z1) / 2, np.pi / 2):
        # Quarter turn: local x runs along -z, local z along +x.
        return gable_roof(k, -d / 2, d / 2, -w / 2, w / 2, eaves, rise, over, verge, roof, board, gutters, pipes, hip=hip)


def size(name):
    b = cat.B[name]
    return -b["w"] / 2, b["w"] / 2, -b["d"] / 2, b["d"] / 2


def cottage_a(k):
    x0, x1, z0, z1 = size("cottage_a")
    e, r = 3.55, 3.05
    F = [win(-3.0, 0.85, 1.15, 1.15, "cottage", depth=0.2), dor(-0.6, 0.92, 2.0, "plank", depth=0.2), win(2.7, 0.85, 1.35, 1.15, "cottage", depth=0.2)]
    B = [dor(2.6, 0.9, 2.0, "plank"), win(-1.0, 1.0, 1.0, 1.0, "cottage", depth=0.2), win(-3.3, 1.0, 0.8, 0.9, "cottage", depth=0.2)]
    S = [win(0.9, 3.9, 0.75, 0.95, "cottage", depth=0.18)]
    top = shell(k, x0, x1, z0, z1, e, r, F, B, S, S, over=0.22, verge=0.05)
    for x in (-2.4, 1.9):
        dormer(k, x, z0 + 0.35, e - 0.15, 1.35, 1.15, 2.0, 0.85, "cottage")
    chimney(k, x0 + 0.45, 0, top - 0.75, top + 0.75, 0.62, 0.95, 2)
    chimney(k, x1 - 0.45, 0, top - 0.75, top + 0.6, 0.62, 0.8, 1)
    porch(k, -0.6, z0, 2.22, 1.5, 0.9, "gable")


def cottage_b(k):
    x0, x1, z0, z1 = size("cottage_b")
    F = [win(-4.0, 0.8, 1.2, 1.1, "cottage", depth=0.22), win(-1.5, 0.8, 1.2, 1.1, "cottage", depth=0.22), dor(1.4, 0.92, 1.95, "plank", depth=0.22), win(3.9, 0.8, 1.2, 1.1, "cottage", depth=0.22)]
    B = [dor(-3.0, 0.9, 1.95, "plank", depth=0.2), win(0.4, 1.0, 0.9, 0.85, "cottage", depth=0.2), win(3.6, 1.0, 0.9, 0.85, "cottage", depth=0.2)]
    top = shell(k, x0, x1, z0, z1, 2.72, 3.05, F, B, [win(0.6, 3.0, 0.7, 0.8, "cottage", depth=0.16)], [win(-0.6, 3.0, 0.7, 0.8, "cottage", depth=0.16)], over=0.25, verge=0.08, hip=0.34)
    chimney(k, x0 + 3.9, 0.0, top - 0.6, top + 0.85, 0.95, 0.62, 2)
    chimney(k, x1 - 1.35, 0.0, top - 0.7, top + 0.6, 0.6, 0.6, 1)
    if k.lod < 2:
        k.box(x1 - 0.02, x1 + 0.0, 0, 0.01, 0, 0.01, "WALL")


def cottage_c(k):
    x0, x1, z0, z1 = size("cottage_c")
    F = [dor(-2.0, 0.95, 2.02, "plank", depth=0.18, fan=0.0), win(1.4, 0.8, 1.7, 1.2, "triple", depth=0.18), win(-2.0, 3.35, 0.95, 1.05, "cottage", depth=0.16), win(1.4, 3.35, 1.3, 1.1, "cottage", depth=0.16)]
    B = [win(-1.6, 0.95, 1.1, 1.05, "cottage", depth=0.16), win(1.6, 0.95, 1.1, 1.05, "cottage", depth=0.16), win(0, 3.5, 1.0, 1.0, "cottage", depth=0.16)]
    S = [win(-2.0, 0.95, 0.9, 1.0, "cottage", depth=0.16)]
    top = shell(k, x0, x1, z0, z1, 3.9, 3.35, F, B, S, S, axis="z", over=0.25, verge=0.2)
    chimney(k, 0, z1 - 1.2, top - 0.6, top + 0.8, 0.62, 0.95, 2)
    porch(k, -2.0, z0, 2.2, 1.5, 0.8, "lean")


def terrace(k, name, door_x, win_x, up, bayed):
    x0, x1, z0, z1 = size(name)
    zb = z1 - 2.5
    e, r = 5.45, 2.55
    F = [dor(door_x, 0.92, 2.05, "panel", fan=0.42, depth=0.16)]
    if not bayed:
        F.append(win(win_x, 0.78, 1.25, 1.55, "sash", head="arch"))
    F += [win(x, 3.35, 1.0, 1.45, "sash", head="arch") for x in up]
    B = [win(-0.9, 3.45, 1.0, 1.3, "sash"), win(1.35, 3.45, 0.8, 1.1, "sash")]
    stack = [((zb - z0) / 2, 6.6, 1.45)]
    wear = dict(L=dict(wall=0, floors=(3.45,), attic=6.0, stacks=stack if door_x > 0 else ()), R=dict(wall=1, floors=(3.45,), attic=6.0, stacks=stack if door_x < 0 else ()))
    top = shell(k, x0, x1, z0, zb, e, r, F, B, plinth=0.36, over=0.20, verge=0.0, detail=lambda L: dentils(k, L, e - 0.24), pipes=((1, -1), (1, 1)), wear=wear)
    # Kitchen wing at the back, half the plot wide.
    xs = (x0, 0.55) if name == "terrace_b" else (-0.55, x1)
    dx = -1.5 if name == "terrace_b" else 1.3
    with k.dim(1.0):
        items = [dor(dx, 0.85, 2.0, "glazed", depth=0.1), win(dx + (1.35 if name == "terrace_b" else -1.2), 1.05, 0.75, 0.95, "casement")]
        side(k, "B", xs[0], xs[1], zb, z1, 2.55, items)
        side(k, "L", xs[0], xs[1], zb, z1, [(0, 3.7), (z1 - zb, 2.55)])
        side(k, "R", xs[0], xs[1], zb, z1, [(0, 2.55), (z1 - zb, 3.7)])
    lean_to(k, xs[0], xs[1], zb, z1, 3.72, 2.6)
    if bayed:
        bay(k, win_x, z0, G0, 2.62, 2.35, 0.62, storeys=((0.78 - G0, 1.5),))
        with k.at(door_x, 0, z0):
            k.box(-0.72, 0.72, 2.66, 2.76, -0.42, 0, "ashlar", skip="f")
    px = x0 + 0.02 if door_x < 0 else x1 - 0.02
    chimney(k, x1 - 0.42 if door_x < 0 else x0 + 0.42, (z0 + zb) / 2, top - 0.7, top + 0.95, 0.75, 1.25, 1, yaw=0)
    if k.lod == 0:
        with k.on_wall((x1, z0), (x0, z0)) as L:
            k.box(0, L, 3.0, 3.09, 0, 0.03, "WALL2", skip="klr")


def terrace_a(k):
    terrace(k, "terrace_a", -1.55, 0.95, (-1.4, 1.1), False)


def terrace_b(k):
    terrace(k, "terrace_b", 1.75, -0.95, (-1.3, 1.45), True)


def semi_a(k):
    x0, x1, z0, z1 = size("semi_a")
    e = 5.35
    F = [dor(-1.6, 0.95, 2.05, "glazed", depth=0.1), dor(1.6, 0.95, 2.05, "glazed", depth=0.1)] + [win(s * 1.55, 3.55, 0.9, 1.15, "casement") for s in (-1, 1)]
    B = [dor(-4.6, 0.9, 2.05, "glazed", step=True), dor(4.6, 0.9, 2.05, "glazed")] + [win(s * 2.0, 0.9, 1.9, 1.25, "triple") for s in (-1, 1)] + [win(s * 4.4, 3.5, 1.5, 1.2, "casement") for s in (-1, 1)] + [win(s * 1.6, 3.5, 1.2, 1.2, "casement") for s in (-1, 1)]
    S = [win(0.4, 3.7, 0.7, 1.0, "single"), win(-1.8, 1.0, 0.8, 1.0, "single")]
    top = shell(k, x0, x1, z0 + 0.7, z1, e, 2.85, F, B, S, S, upper="render", split=2.8, hip=1.0, over=0.45, axis="x")
    for s in (-1, 1):
        bay(k, s * 4.45, z0 + 0.7, G0, 5.15, 2.9, 0.7, style="triple", roof=False, storeys=((0.75 - G0, 1.35), (3.5 - G0, 1.25)))
        # The bay carries its own small gable.
        w = 3.3
        if k.lod < 3:
            zf = z0 + 0.0
            k.face([(s * 4.45 + w / 2, 5.1, zf), (s * 4.45 - w / 2, 5.1, zf), (s * 4.45, 6.9, zf)], "TRIM" if k.lod > 1 else "timber")
            for q in (-1, 1):
                a, b, c = (s * 4.45 + q * (w / 2 + 0.12), 5.0), (s * 4.45, 6.98), None
                p = [(a[0], a[1], zf - 0.18), (a[0], a[1], zf + 3.0), (b[0], b[1], zf + 3.0), (b[0], b[1], zf - 0.18)]
                slab(k, p if q < 0 else p[::-1], 0.08, "ROOF", edges=(0, 3) if q < 0 else (0, 3))
    chimney(k, 0, 0.6, top - 0.6, top + 1.0, 1.5, 0.62, 4)
    porch(k, 0, z0 + 0.7, 2.35, 4.4, 0.75, "lean", posts=False)


def semi_b(k):
    x0, x1, z0, z1 = size("semi_b")
    F = [dor(-5.2, 0.95, 2.05, "glazed", depth=0.1), dor(5.2, 0.95, 2.05, "glazed", depth=0.1)]
    for s in (-1, 1):
        F += [win(s * 2.4, 0.75, 2.4, 1.4, "triple"), win(s * 2.4, 3.45, 2.0, 1.25, "triple"), win(s * 5.1, 3.6, 0.9, 1.1, "single")]
    B = [win(s * 2.2, 0.85, 1.8, 1.3, "triple") for s in (-1, 1)] + [win(s * 4.6, 0.95, 1.0, 1.1, "single") for s in (-1, 1)] + [win(s * 2.0, 3.5, 1.5, 1.2, "casement") for s in (-1, 1)] + [win(s * 4.6, 3.5, 1.2, 1.2, "casement") for s in (-1, 1)]
    top = shell(k, x0, x1, z0, z1, 5.4, 2.75, F, B, [win(0.5, 3.6, 0.7, 1.0, "single")], [win(-0.5, 3.6, 0.7, 1.0, "single")], over=0.35, verge=0.2)
    for s in (-1, 1):
        porch(k, s * 5.2, z0, 2.25, 1.55, 0.9, "flat", posts=False)
    chimney(k, 0, 0.4, top - 0.6, top + 0.9, 1.3, 0.6, 4)
    chimney(k, x0 + 0.5, 0.4, top - 0.8, top + 0.5, 0.6, 0.6, 1)
    chimney(k, x1 - 0.5, 0.4, top - 0.8, top + 0.5, 0.6, 0.6, 1)


def villa_a(k):
    x0, x1, z0, z1 = size("villa_a")
    e, zf = 5.75, z0 + 1.5
    F = [dor(0.6, 1.05, 2.15, "six", fan=0.45, depth=0.2, surround="ashlar"), win(3.5, 0.8, 1.2, 1.7, "sash", surround="ashlar"), win(0.9, 3.7, 1.0, 1.5, "sash", surround="ashlar"), win(3.6, 3.7, 1.1, 1.5, "sash", surround="ashlar")]
    B = [dor(3.4, 0.95, 2.05, "glazed"), win(0.4, 0.9, 1.3, 1.6, "sash"), win(-3.4, 0.9, 1.3, 1.6, "sash"), win(-3.4, 3.7, 1.1, 1.4, "sash"), win(0.2, 3.7, 1.1, 1.4, "sash"), win(3.6, 3.7, 1.1, 1.4, "sash")]
    S = [win(-1.4, 0.9, 1.1, 1.6, "sash"), win(1.8, 0.9, 1.1, 1.6, "sash"), win(0.6, 3.7, 1.0, 1.4, "sash")]
    top = shell(k, x0, x1, zf, z1, e, 3.35, F, B, S, S, hip=1.0, over=0.45, plinth=0.45, plinth_code="ashlar")
    # Projecting gabled wing on the left with a stone bay.
    gx0, gx1 = x0, x0 + 4.4
    c = (gx0 + gx1) / 2
    shell(k, gx0, gx1, z0, zf + 0.4, e, 2.5, [win(c, 3.75, 1.2, 1.5, "sash", surround="ashlar"), win(c, 6.4, 0.6, 0.8, "single")], axis="z", over=0.35, verge=0.3, skip="B", plinth=0.45, plinth_code="ashlar", pipes=())
    slab(k, [(gx0 - 0.35, e - 0.31, zf + 0.4), (gx0 - 0.35, e - 0.31, zf + 2.2), (c, e + 2.54, zf + 3.2), (c, e + 2.54, zf + 0.4)], 0.1, "ROOF", edges=())
    slab(k, [(gx1 + 0.35, e - 0.31, zf + 2.2), (gx1 + 0.35, e - 0.31, zf + 0.4), (c, e + 2.54, zf + 0.4), (c, e + 2.54, zf + 3.2)], 0.1, "ROOF", edges=())
    bay(k, c, z0, G0, 2.9, 2.9, 0.0001 + 0.6, base="ashlar", storeys=((0.8 - G0, 1.7),))
    for sx, x in ((-1, x0), (1, x1)):
        quoins(k, x, z0 if sx < 0 else zf, 0.45, e - 0.1, sx, -1)
        quoins(k, x, z1, 0.45, e - 0.1, sx, 1)
    porch(k, 0.6, zf, 2.75, 2.0, 1.25, "gable")
    chimney(k, x1 - 1.9, zf + 2.6, e, top + 0.7, 0.7, 1.4, 3)
    chimney(k, x0 + 1.9, z1 - 2.6, e, top + 0.5, 0.7, 1.2, 2)


def villa_b(k):
    x0, x1, z0, z1 = size("villa_b")
    e, zf = 5.5, z0 + 1.2
    F = [dor(-1.2, 1.05, 2.1, "glazed", fan=0.35, depth=0.16), win(-3.9, 0.8, 1.6, 1.45, "triple"), win(-3.9, 3.5, 1.4, 1.3, "casement"), win(-1.1, 3.6, 0.9, 1.1, "single")]
    B = [win(-3.4, 0.9, 1.6, 1.35, "triple"), dor(0.2, 1.6, 2.1, "glazed", twin=True), win(3.4, 0.9, 1.6, 1.35, "triple"), win(-3.4, 3.5, 1.3, 1.25, "casement"), win(0, 3.6, 0.8, 1.05, "single"), win(3.4, 3.5, 1.3, 1.25, "casement")]
    S = [win(0.4, 0.95, 0.9, 1.2, "single"), win(1.8, 3.55, 1.0, 1.2, "casement")]
    top = shell(k, x0, x1, zf, z1, e, 3.1, F, B, S, S, upper="render", split=2.85, over=0.42, verge=0.3)
    gx0, gx1 = 0.6, x1 - 0.15
    c, w = (gx0 + gx1) / 2, gx1 - gx0
    shell(k, gx0, gx1, z0, zf + 0.3, e, 2.65, [win(c, 0.75, 2.6, 1.5, "triple"), win(c, 3.5, 2.2, 1.3, "triple")], axis="z", over=0.35, verge=0.35, skip="B", upper="render", split=2.85, pipes=())
    slab(k, [(gx0 - 0.35, e - 0.32, zf + 0.3), (gx0 - 0.35, e - 0.32, zf + 1.4), (c, e + 2.69, zf + 3.3), (c, e + 2.69, zf + 0.3)], 0.1, "ROOF", edges=())
    slab(k, [(gx1 + 0.35, e - 0.32, zf + 1.4), (gx1 + 0.35, e - 0.32, zf + 0.3), (c, e + 2.69, zf + 0.3), (c, e + 2.69, zf + 3.3)], 0.1, "ROOF", edges=())
    if k.lod < 2:
        # Dark framing over the render in the gable.
        for t in (-0.62, -0.31, 0.0, 0.31, 0.62):
            x = c + t * w / 2
            hi = e + 2.65 * (1 - abs(t)) - 0.12
            k.box(x - 0.07, x + 0.07, e, hi, z0 - 0.03, z0, "planks", skip="fb")
        k.box(gx0, gx1, e - 0.09, e + 0.09, z0 - 0.04, z0, "planks", skip="f", turn=True)
    porch(k, -1.2, zf, 2.65, 1.9, 1.1, "lean")
    chimney(k, x0 + 0.9, 0.9, top - 1.0, top + 0.9, 0.62, 1.2, 3)


def bungalow_a(k):
    x0, x1, z0, z1 = size("bungalow_a")
    zf = z0 + 0.6
    F = [dor(0.8, 0.98, 2.05, "glazed", depth=0.12), win(2.5, 1.0, 0.8, 1.0, "single")]
    B = [dor(-3.6, 0.9, 2.05, "glazed"), win(-1.0, 0.95, 1.6, 1.2, "triple"), win(3.4, 0.9, 1.8, 1.3, "triple")]
    S = [win(-1.4, 1.0, 1.1, 1.15, "casement"), win(1.8, 1.0, 1.1, 1.15, "casement")]
    top = shell(k, x0, x1, zf, z1, 2.75, 2.65, F, B, S, S, hip=1.0, over=0.5)
    for x in (-3.4, 4.6):
        bay(k, x, zf, G0, 2.55, 2.7, 0.6, style="triple", storeys=((0.8 - G0, 1.4),))
    porch(k, 0.8, zf, 2.25, 1.8, 0.9, "lean", posts=True)
    chimney(k, x0 + 3.9, 0.9, 2.9, top + 0.75, 0.62, 0.95, 2)


def bungalow_b(k):
    x0, x1, z0, z1 = size("bungalow_b")
    zf = z0 + 2.2
    F = [dor(-1.0, 0.98, 2.05, "glazed", depth=0.12), win(0.7, 0.95, 1.2, 1.2, "casement"), win(4.0, 0.75, 2.6, 1.45, "triple")]
    B = [win(-4.2, 0.9, 1.6, 1.25, "triple"), win(-1.0, 1.1, 0.8, 1.0, "single"), dor(1.4, 1.7, 2.05, "glazed", twin=True), win(4.8, 0.9, 1.6, 1.25, "triple")]
    top = shell(k, x0, x1, zf, z1, 2.7, 2.45, F, B, [win(1.2, 1.0, 1.1, 1.1, "casement")], [win(1.2, 1.0, 1.1, 1.1, "casement")], over=0.42, verge=0.25)
    gx0, gx1 = x0 + 0.35, x0 + 5.2
    c = (gx0 + gx1) / 2
    shell(k, gx0, gx1, z0, zf + 0.2, 2.7, 1.75, [win(c, 0.7, 2.7, 1.5, "triple")], axis="z", over=0.35, verge=0.3, skip="B", pipes=())
    slab(k, [(gx0 - 0.35, 2.49, zf + 0.2), (gx0 - 0.35, 2.49, zf + 0.7), (c, 4.49, zf + 2.9), (c, 4.49, zf + 0.2)], 0.1, "ROOF", edges=())
    slab(k, [(gx1 + 0.35, 2.49, zf + 0.7), (gx1 + 0.35, 2.49, zf + 0.2), (c, 4.49, zf + 0.2), (c, 4.49, zf + 2.9)], 0.1, "ROOF", edges=())
    porch(k, -1.0, zf, 2.25, 1.7, 1.0, "flat")
    chimney(k, x1 - 0.5, 1.6, top - 1.1, top + 0.7, 0.62, 1.1, 2)


def estate_a(k):
    x0, x1, z0, z1 = size("estate_a")
    F = [dor(-2.6, 0.98, 2.05, "glazed", depth=0.08), win(-0.6, 0.55, 1.9, 1.75, "modern"), win(-2.4, 3.35, 1.4, 1.2, "modern"), win(0.2, 3.35, 1.4, 1.2, "modern"), win(2.8, 3.35, 1.7, 1.2, "modern"), ("door", 2.95, 0.0, 2.5, 2.12, "garage", dict(depth=0.08, step=False, head=None, code="TRIM"))]
    B = [dor(2.4, 0.9, 2.05, "glazed"), win(-2.2, 0.4, 2.3, 1.9, "modern"), win(0.5, 1.05, 1.1, 1.1, "modern"), win(-2.4, 3.4, 1.7, 1.15, "modern"), win(0.4, 3.5, 0.7, 0.95, "single"), win(2.6, 3.4, 1.5, 1.15, "modern")]
    top = shell(k, x0, x1, z0, z1, 5.0, 2.2, F, B, [win(0.2, 3.6, 0.6, 0.9, "single")], (), over=0.3, verge=0.22, plinth=0.18, wear=dict(R=dict(wall=0, floors=(3.45,), advert=False, style="single", pane_size=(0.7, 0.95), stacks=[(0.8 - z0, 5.6, 1.2)])))
    lean_to(k, x0 + 0.5, x1 - 0.1, z0, z0 - 0.75, 2.72, 2.38, 0.1, 0.08)
    if k.lod < 2:
        k.box(x0 + 1.05, x0 + 3.6, 2.55, 3.25, z0 - 0.02, z0, "clapboard", skip="f")
    chimney(k, x1 - 0.8, 0.8, top - 0.9, top + 0.6, 0.6, 0.6, 1)


def estate_b(k):
    x0, x1, z0, z1 = size("estate_b")
    F = [dor(2.4, 0.98, 2.05, "glazed", depth=0.08), win(-1.3, 0.55, 2.6, 1.7, "modern"), win(-1.9, 3.3, 1.6, 1.25, "modern"), win(1.6, 3.3, 1.6, 1.25, "modern")]
    B = [win(-1.8, 0.4, 2.2, 1.85, "modern"), dor(1.8, 0.9, 2.05, "glazed"), win(-1.8, 3.4, 1.6, 1.15, "modern"), win(1.8, 3.4, 1.2, 1.15, "modern")]
    top = shell(k, x0, x1, z0, z1, 4.9, 2.55, F, B, [win(-0.5, 3.6, 0.7, 0.95, "single")], [win(1.6, 1.0, 0.9, 1.0, "single")], axis="z", over=0.3, verge=0.3, upper="clapboard", split=2.75, plinth=0.18)
    porch(k, 2.4, z0, 2.2, 1.7, 0.95, "flat", posts=True)
    chimney(k, 1.2, 1.2, top - 1.0, top + 0.55, 0.6, 0.6, 1)


def veranda(k, x0, x1, z, y=2.65, out=1.9, bays=4, facing=-1, rail=True, door_x=None):
    """Roofed timber porch across a front."""
    with k.at(0, 0, z, 0.0 if facing < 0 else np.pi):
        lean_to(k, x0, x1, 0.0, -out, y + 0.65, y + 0.12, 0.2, 0.15)
        k.box(x0, x1, G0, -0.02, -out, 0.0, "timber", skip="bf")
        if k.lod < 2:
            k.box(x0, x1, y - 0.08, y + 0.14, -out, -out + 0.12, "TRIM", skip="")
            for i in range(bays + 1):
                x = x0 + 0.08 + (x1 - x0 - 0.16) * i / bays
                k.beam((x, 0, -out + 0.07), (x, y, -out + 0.07), 0.12, 0.12, "TRIM", up=np.array([0, 0, 1.0]), caps=False)
                if i < bays and rail:
                    xb = x0 + 0.08 + (x1 - x0 - 0.16) * (i + 1) / bays
                    if door_x is not None and x < door_x < xb:
                        k.box(x + 0.1, xb - 0.1, G0, -0.18, -out - 0.35, -out, "timber", skip="fb")
                        k.box(x + 0.1, xb - 0.1, G0, -0.34, -out - 0.7, -out - 0.35, "timber", skip="fb")
                        continue
                    k.beam((x, 0.92, -out + 0.07), (xb, 0.92, -out + 0.07), 0.08, 0.06, "TRIM", caps=False)
                    k.beam((x, 0.14, -out + 0.07), (xb, 0.14, -out + 0.07), 0.06, 0.06, "TRIM", caps=False)
                    if k.lod == 0:
                        n = int((xb - x) / 0.13)
                        for j in range(1, n):
                            q = x + (xb - x) * j / n
                            k.box(q - 0.018, q + 0.018, 0.16, 0.90, -out + 0.05, -out + 0.09, "TRIM", skip="tb")


def clapboard_a(k):
    x0, x1, z0, z1 = size("clapboard_a")
    zf = z0 + 1.9
    F = [dor(-1.7, 0.95, 2.05, "glazed", step=False), win(-3.9, 0.75, 1.05, 1.5, "sash", head=None), win(1.0, 0.75, 1.05, 1.5, "sash", head=None), win(3.6, 0.75, 1.05, 1.5, "sash", head=None)] + [win(x, 3.45, 1.0, 1.4, "sash", head=None) for x in (-3.4, 0.0, 3.4)]
    B = [dor(3.0, 0.9, 2.05, "glazed"), win(-3.0, 0.9, 1.05, 1.35, "sash", head=None), win(0.4, 0.9, 1.05, 1.35, "sash", head=None), win(-3.0, 3.5, 1.0, 1.35, "sash", head=None), win(3.0, 3.5, 1.0, 1.35, "sash", head=None)]
    S = [win(-0.4, 0.85, 1.0, 1.4, "sash", head=None), win(2.6, 0.85, 1.0, 1.4, "sash", head=None), win(1.1, 3.5, 1.0, 1.35, "sash", head=None), win(1.0, 6.1, 0.7, 0.8, "single", head=None)]
    top = shell(k, x0, x1, zf, z1, 5.3, 2.75, F, B, S, S, over=0.35, verge=0.3, plinth_code="WALL2")
    veranda(k, x0, x1, zf, 2.65, 1.85, 4, door_x=-1.7)
    chimney(k, x1 - 1.6, 1.0, top - 0.7, top + 0.9, 0.7, 0.7, 1, code="brick_red")


def clapboard_b(k):
    x0, x1, z0, z1 = size("clapboard_b")
    zf = z0 + 1.7
    F = [dor(2.2, 0.95, 2.05, "glazed", step=False), win(-1.7, 0.7, 1.05, 1.55, "sash", head=None), win(-0.4, 0.7, 1.05, 1.55, "sash", head=None), win(-1.8, 3.45, 1.0, 1.4, "sash", head=None), win(1.8, 3.45, 1.0, 1.4, "sash", head=None), win(0.0, 6.0, 0.8, 1.1, "sash", head=None)]
    B = [win(-1.8, 0.9, 1.05, 1.35, "sash", head=None), dor(1.6, 0.9, 2.05, "glazed"), win(-1.8, 3.5, 1.0, 1.35, "sash", head=None), win(1.8, 3.5, 1.0, 1.35, "sash", head=None)]
    S = [win(-1.6, 0.85, 1.0, 1.4, "sash", head=None), win(1.8, 0.85, 1.0, 1.4, "sash", head=None), win(-0.6, 3.5, 1.0, 1.35, "sash", head=None), win(3.0, 3.5, 1.0, 1.35, "sash", head=None)]
    top = shell(k, x0, x1, zf, z1, 5.2, 3.1, F, B, S, S, axis="z", over=0.35, verge=0.35)
    veranda(k, x0, x1, zf, 2.6, 1.65, 3, door_x=2.2)
    chimney(k, -1.2, 2.6, top - 1.2, top + 0.7, 0.7, 0.7, 1, code="brick_red")


def farmhouse_a(k):
    x0, x1, z0, z1 = size("farmhouse_a")
    F = [dor(0, 1.05, 2.12, "six", fan=0.4, depth=0.2, surround="ashlar")] + [win(x, 0.85, 1.1, 1.55, "sash6", depth=0.16) for x in (-5.0, -2.6, 2.6, 5.0)] + [win(x, 3.5, 1.05, 1.4, "sash6", depth=0.16) for x in (-5.0, -2.6, 0.0, 2.6, 5.0)]
    B = [dor(4.4, 0.95, 2.05, "plank", depth=0.18), win(1.6, 0.95, 1.05, 1.35, "sash6", depth=0.16), win(-1.6, 0.95, 1.05, 1.35, "sash6", depth=0.16), win(-4.8, 0.95, 1.05, 1.35, "sash6", depth=0.16), win(-4.6, 3.55, 1.0, 1.3, "sash6", depth=0.16), win(0, 3.55, 1.0, 1.3, "sash6", depth=0.16), win(4.6, 3.55, 1.0, 1.3, "sash6", depth=0.16)]
    S = [win(0.0, 5.7, 0.7, 0.9, "cottage", depth=0.14)]
    top = shell(k, x0, x1, z0, z1, 5.3, 2.95, F, B, S, S, over=0.28, verge=0.05)
    chimney(k, x0 + 0.5, 0, top - 0.8, top + 1.0, 0.72, 1.5, 3)
    chimney(k, x1 - 0.5, 0, top - 0.8, top + 1.0, 0.72, 1.5, 3)
    for sx, x in ((-1, x0), (1, x1)):
        quoins(k, x, z0, 0.32, 5.2, sx, -1)
    porch(k, 0, z0, 2.75, 2.0, 1.1, "gable")


def farmhouse_b(k):
    x0, x1, z0, z1 = size("farmhouse_b")
    zf = z0 + 2.6
    F = [dor(-2.0, 1.0, 2.05, "plank", depth=0.2), win(-4.6, 0.85, 1.3, 1.25, "cottage", depth=0.18), win(-4.6, 3.35, 1.2, 1.15, "cottage", depth=0.18), win(-1.9, 3.35, 1.0, 1.15, "cottage", depth=0.18)]
    B = [dor(3.4, 0.95, 2.05, "plank", depth=0.18), win(0.6, 0.95, 1.2, 1.15, "cottage", depth=0.18), win(-3.4, 0.95, 1.2, 1.15, "cottage", depth=0.18), win(-3.4, 3.4, 1.1, 1.1, "cottage", depth=0.18), win(1.6, 3.4, 1.1, 1.1, "cottage", depth=0.18)]
    top = shell(k, x0, x1, zf, z1, 4.85, 2.85, F, B, [win(0.6, 3.4, 1.0, 1.1, "cottage", depth=0.16)], [win(1.6, 0.95, 1.0, 1.1, "cottage", depth=0.16)], over=0.28, verge=0.06)
    gx0, gx1 = 0.9, x1 - 0.2
    c = (gx0 + gx1) / 2
    shell(k, gx0, gx1, z0, zf + 0.2, 4.85, 2.55, [win(c, 0.8, 1.9, 1.35, "triple", depth=0.18), win(c, 3.35, 1.5, 1.2, "cottage", depth=0.18), win(c, 5.6, 0.55, 0.7, "single", depth=0.14)], (), [win((z0 + zf) / 2, 0.95, 0.9, 1.1, "cottage", depth=0.16)], [win((z0 + zf) / 2, 0.95, 0.9, 1.1, "cottage", depth=0.16)], axis="z", over=0.25, verge=0.08, skip="B", pipes=())
    slab(k, [(gx0 - 0.25, 4.63, zf + 0.2), (gx0 - 0.25, 4.63, zf + 0.9), (c, 7.44, zf + 3.0), (c, 7.44, zf + 0.2)], 0.1, "ROOF", edges=())
    slab(k, [(gx1 + 0.25, 4.63, zf + 0.9), (gx1 + 0.25, 4.63, zf + 0.2), (c, 7.44, zf + 0.2), (c, 7.44, zf + 3.0)], 0.1, "ROOF", edges=())
    chimney(k, x0 + 0.5, (zf + z1) / 2, top - 0.8, top + 0.95, 0.72, 1.4, 3)
    chimney(k, x1 - 0.6, (zf + z1) / 2, top - 0.8, top + 0.8, 0.7, 1.0, 2)
    lean_to(k, -3.0, 0.7, zf, zf - 1.25, 2.95, 2.4, 0.1, 0.1)
    if k.lod < 2:
        for x in (-2.95, 0.6):
            k.beam((x, 0, zf - 1.2), (x, 2.4, zf - 1.2), 0.14, 0.14, "timber", up=np.array([0, 0, 1.0]), caps=False)


def flats_a(k):
    x0, x1, z0, z1 = size("flats_a")
    F, B = [dor(-4.6, 1.5, 2.1, "glazed", twin=True), dor(4.6, 1.5, 2.1, "glazed", twin=True)], []
    for f in range(3):
        y = 0.85 + 2.75 * f
        for x in (-8.0, -1.6, 1.6, 8.0) if f == 0 else (-8.0, -4.6, -1.6, 1.6, 4.6, 8.0):
            F.append(win(x, y, 1.7 if abs(x) != 4.6 else 1.1, 1.35, "triple" if abs(x) != 4.6 else "single"))
        for x in (-8, -5, -2, 2, 5, 8):
            B.append(win(x, y, 1.4, 1.25, "casement"))
    S = dict(floors=(3.7, 6.45), pane_size=(0.8, 1.05), style="casement")
    shell(k, x0, x1, z0, z1, 8.75, 2.5, F, B, hip=1.0, over=0.45, wear=dict(L=dict(wall=0, **S), R=dict(wall=1, **S)))


ALL = dict(cottage_a=cottage_a, cottage_b=cottage_b, cottage_c=cottage_c, terrace_a=terrace_a, terrace_b=terrace_b, semi_a=semi_a, semi_b=semi_b, villa_a=villa_a, villa_b=villa_b, bungalow_a=bungalow_a, bungalow_b=bungalow_b,
           estate_a=estate_a, estate_b=estate_b, clapboard_a=clapboard_a, clapboard_b=clapboard_b, farmhouse_a=farmhouse_a, farmhouse_b=farmhouse_b, flats_a=flats_a)
