"""What side walls without openings wear. Such a wall gets four dresses; the shader and
StructureBuilder show one of them by the random number of the building (dress_of()), so one
model looks different from street to street. The wall itself carries par = 1 + its number +
length / 100: on it the shader paints creeper (dress 3), bared brick and stains.

Everything is set on the wall, there are no holes behind it. All positions are in the frame of
the wall: x to the right, y up, z outward."""
from parts import *

PAINTED, STACK, PANES, GROWN = range(4)


def blank(wall, L):
    """par of the face of a dressed wall."""
    return 1 + wall + min(round(L), 99) / 100


def lift(k):
    """Distance from the wall that no depth buffer mixes up at the range of a level."""
    return (0.012, 0.03, 0.06, 0.06)[k.lod]


def mural(k, x, y, w):
    """Painted advertisement of 4:3 with its lower left corner at (x, y), on the grid of bricks."""
    x, top = round(x / 0.225) * 0.225, round((y + w * 0.75) / 0.15) * 0.15
    k.rect(x, x + w, top - w * 0.75, top, lift(k), "MURAL", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=w)


def vent(k, x, y, w=0.26, h=0.17):
    """Air brick."""
    if k.lod >= 2:
        return
    k.box(x - w / 2, x + w / 2, y - h / 2, y + h / 2, 0, 0.025, "tiles", skip="k" if k.lod == 0 else "klrtb", tint=(0.55, 0.52, 0.50))
    if k.lod == 0:
        for i in range(3):
            c = y + (i - 1) * h * 0.28
            k.rect(x - w * 0.40, x + w * 0.40, c - h * 0.08, c + h * 0.08, 0.027, "SOOT")


def bricked_up(k, x, y, w, h, code="WALL2"):
    """A window that somebody closed: sill and lintel are still there. x: its middle."""
    a, b, z = x - w / 2, x + w / 2, lift(k)
    k.rect(a, b, y, y + h, z, code, tint=(0.92, 0.88, 0.86), shift=(0.11, 0.03))
    if k.lod >= 2:
        return
    k.rect(a, b, y + h - 0.05, y + h, z + 0.002, code, tint=(0.35, 0.34, 0.33))
    k.box(a - 0.10, b + 0.10, y + h, y + h + 0.18, 0, z + 0.022, "ashlar", skip="k" if k.lod == 0 else "kblrt")
    k.box(a - 0.08, b + 0.08, y - 0.08, y, 0, 0.075, "ashlar", skip="k" if k.lod == 0 else "kblr")


def pane(k, x, y, w, h, style="sash", room=0, rim="ashlar"):
    """A window whose frame stands proud of the wall. x: its middle."""
    a, b, z, t = x - w / 2, x + w / 2, lift(k), 0.11
    cols, rows, _, _ = STYLES[style]
    glass(k, a, b, y, y + h, z, bars(cols, rows), room)
    if k.lod >= 2:
        return
    if k.lod == 1:
        for p, q, r, s in ((a - t, a, y, y + h + t), (b, b + t, y, y + h + t), (a, b, y + h, y + h + t)):
            k.rect(p, q, r, s, z + 0.03, rim)
        k.box(a - t, b + t, y - 0.09, y, 0, 0.10, rim, skip="kblr")
        return
    k.box(a - t, a, y, y + h, 0, 0.055, rim, skip="ktb")
    k.box(b, b + t, y, y + h, 0, 0.055, rim, skip="ktb")
    k.box(a - t - 0.03, b + t + 0.03, y + h, y + h + 0.17, 0, 0.065, rim, skip="k")
    k.box(a - t - 0.03, b + t + 0.03, y - 0.09, y, 0, 0.12, rim, skip="k")


def soil_pipe(k, x, top, into=1, floors=()):
    """Cast iron waste pipe up to the roof, with a branch below every floor. into: +1 or -1,
    the side its branches come from."""
    if k.lod >= 2:
        return
    r, z = 0.052, 0.10
    if k.lod == 1:
        k.box(x - r, x + r, -0.3, top, 0.02, z + r, "TRIM", skip="ktb")
        return
    k.tube([(x, -0.3, z), (x, top, z)], r, 6, "TRIM", caps=True)
    for y in floors:
        k.tube([(x, y - 0.55, z), (x + into * 0.55, y - 0.28, z), (x + into * 0.55, y - 0.28, 0.0)], r * 0.8, 5, "TRIM")
        k.box(x - 0.08, x + 0.08, y - 1.1, y - 1.05, 0.0, z + r + 0.012, "TRIM", skip="k")


def rain_pipe(k, x, top):
    """Lead pipe with a hopper head that drains a roof behind a parapet."""
    if k.lod >= 2:
        return
    k.box(x - 0.16, x + 0.16, top - 0.34, top, 0, 0.24, "TRIM", skip="k" if k.lod == 0 else "ktb")
    if k.lod == 1:
        k.box(x - 0.045, x + 0.045, 0.0, top - 0.34, 0.02, 0.13, "TRIM", skip="ktb")
        return
    k.tube([(x, top - 0.34, 0.09), (x, 0.16, 0.09), (x, 0.03, 0.22)], 0.045, 6, "TRIM")
    for y in np.arange(1.4, top - 0.6, 1.9):
        k.box(x - 0.07, x + 0.07, y, y + 0.05, 0, 0.145, "TRIM", skip="k")


def breast(k, x, top, w=1.5, out=0.36, shoulders=((3.0, 0.24),), code="WALL2"):
    """Chimney breast on the outside of a wall, stepped in above each shoulder (height, how
    much on each side) and closed with a slope at the top. x: its middle."""
    half, y = w / 2, -0.55
    for h, cut in tuple(shoulders) + ((top, None),):
        k.rect(x - half, x + half, y, h, out, code)
        with k.dim(0.72):
            k.face([(x + half, y, out), (x + half, y, 0), (x + half, h, 0), (x + half, h, out)], code)
            k.face([(x - half, y, 0), (x - half, y, out), (x - half, h, out), (x - half, h, 0)], code)
        rise = 0.45 if cut is None else cut * 1.5
        if cut is None:
            k.face([(x - half, h, out), (x + half, h, out), (x + half, h + rise, 0), (x - half, h + rise, 0)], "tiles", tint=(0.8, 0.8, 0.8))
            for s in (-1, 1):
                p = [(x + s * half, h, out), (x + s * half, h, 0), (x + s * half, h + rise, 0)]
                k.face(p if s > 0 else p[::-1], code, ao=0.86)
            return
        k.face([(x - half, h, out), (x + half, h, out), (x + half - cut, h + rise, out), (x - half + cut, h + rise, out)], code)
        for s in (-1, 1):
            p = [(x + s * half, h, out), (x + s * half, h, 0), (x + s * (half - cut), h + rise, 0), (x + s * (half - cut), h + rise, out)]
            k.face(p if s > 0 else p[::-1], "tiles", tint=(0.8, 0.8, 0.8))
        half, y = half - cut, h + rise


def dress(k, L, line, wall, street_left=True, stacks=(), floors=(3.5,), attic=None, advert=True, parapet=False, pane_size=(0.75, 1.15), style="sash"):
    """The four dresses of a wall of length L with the polyline `line` as its top. stacks: chimneys
    standing on it as (distance from the street, top, width); floors: heights of the sills;
    attic: sill of a small window in the middle of a gable."""
    if k.lod >= 3:
        return
    tx, ty = np.array([p[0] for p in line]), np.array([p[1] for p in line])
    roof = lambda x: float(np.interp(x, tx, ty))
    at = (lambda t: t) if street_left else (lambda t: L - t)
    back = -1 if street_left else 1
    pw, ph = pane_size

    def drain(t):
        x = at(L - t)
        if parapet:
            rain_pipe(k, x, roof(x) - 0.75)
        else:
            soil_pipe(k, x, roof(x) + 0.35, back, floors)
    with k.worn_by(wall, PAINTED):
        w = min(0.62 * L, 5.4)
        ceiling = lambda w: min(roof(at(L * 0.46) - w / 2), roof(at(L * 0.46) + w / 2)) - 0.4
        w = min(w, (ceiling(w) - 1.7) / 0.75)
        if advert and w > 2.2:
            room = ceiling(w) - 0.75 * w
            mural(k, at(L * 0.46) - w / 2, min(max(2.4, room * 0.72), room), w)
        else:
            for y in floors:
                pane(k, at(L * 0.40), y, pw, ph, style)
        vent(k, at(L * 0.30), 0.42)
        vent(k, at(L * 0.72), 0.42)
        drain(0.5)
    with k.worn_by(wall, STACK):
        if stacks:
            for t, top, w in stacks:
                breast(k, at(t), top, w, shoulders=((3.0, 0.22), (6.3, 0.16)) if top > 8.0 else ((3.0, 0.24),))
            free = max(range(1, 10), key=lambda i: min([abs(L * i / 10 - t) for t, _, _ in stacks] + [L * i / 10, L - L * i / 10 - 0.3]))
            pane(k, at(L * free / 10), floors[-1] if floors else 1.2, pw, ph, style)
        else:
            for i, y in enumerate((0.95,) + tuple(floors)):
                bricked_up(k, at(L * (0.34 if i % 2 == 0 else 0.62)), y, pw * 1.2, ph * 1.1)
            drain(0.6)
        vent(k, at(L * 0.86), 0.42)
    with k.worn_by(wall, PANES):
        for i, y in enumerate(floors):
            pane(k, at(L * 0.27), y, pw, ph, style)
            (bricked_up if i % 2 == 0 else pane)(k, at(L * 0.70), y, pw, ph)
        pane(k, at(L * 0.74), 1.15, 0.8, 0.8, "barred")
        if attic:
            pane(k, L / 2, attic, 0.6, 0.75, "cottage")
        vent(k, at(L * 0.45), 0.42)
        drain(0.35)
    with k.worn_by(wall, GROWN):
        if floors:
            bricked_up(k, at(L * 0.60), floors[0], pw * 1.1, ph * 1.1)
        if attic:
            pane(k, L / 2, attic, 0.6, 0.75, "cottage")
        vent(k, at(L * 0.20), 0.42)
        drain(0.4)
