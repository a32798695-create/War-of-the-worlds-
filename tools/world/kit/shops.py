"""Shops, inns, church and public buildings. Footprints and doors follow catalogue.py."""
from homes import *
from sidewalls import pane


def rowwin(n, x0, x1, y, w, h, style="sash", **kw):
    """n windows evenly spread between x0 and x1."""
    return [win(x0 + (x1 - x0) * (i + 0.5) / n, y, w, h, style, **kw) for i in range(n)]


def shop_wall(k, x0, x1, z, top, units, upper, code="WALL", detail=None, H=2.72, y0=G0):
    """Street wall with shopfronts. units: (left x, right x, door x, sign slot, awning)."""
    with k.on_wall((x1, z), (x0, z), 0.0) as L:
        holes, todo = [], []
        for ua, ub, dc, slot, awn in units:
            a, b = x1 - ub + 0.34, x1 - ua - 0.34
            holes.append((a, b, 0.0, H))
            todo.append((a, b, x1 - dc - 0.5, slot, awn))
        wins = []
        for kind, c, y, w, h, style, kw in upper:
            x = x1 - c - w / 2
            holes.append(hole(x, y, w, h))
            wins.append((kind, x, y, w, h, style, kw))
        panel(k, L, y0, top, holes, code)
        for kind, x, y, w, h, style, kw in wins:
            if kind == "win":
                window(k, x, y, w, h, style, **{"wall": code, **kw})
            else:
                door(k, x, y, w, h, style, **{"wall": code, **kw})
        for a, b, d, slot, awn in todo:
            shopfront(k, a, b, H, max(min(d, b - 1.0), a), slot=slot, awning=awn)
        if detail:
            detail(L)


def back_annexe(k, x0, x1, z0, z1, h=2.9, door_x=None):
    """Single storey kitchen or store behind a shop."""
    dx = (x0 + x1) / 2 if door_x is None else door_x
    side(k, "B", x0, x1, z0, z1, h, [dor(dx, 0.9, 2.05, "plank"), win(dx + (1.6 if dx < (x0 + x1) / 2 + 0.1 else -1.6), 1.2, 0.8, 0.8, "casement")])
    side(k, "L", x0, x1, z0, z1, [(0, h + 1.0), (z1 - z0, h)])
    side(k, "R", x0, x1, z0, z1, [(0, h), (z1 - z0, h + 1.0)])
    lean_to(k, x0, x1, z0, z1, h + 1.02, h + 0.05)


def shop_a(k):
    x0, x1, z0, z1 = size("shop_a")
    zb, e = z1 - 2.8, 6.55
    top = shell(k, x0, x1, z0, zb, e, 2.75, (), rowwin(2, x0, x1, 3.95, 1.0, 1.35), over=0.2, verge=0.0, skip="F", pipes=((1, 1),),
                wear=dict(L=dict(wall=0, floors=(3.95,), attic=7.0), R=dict(wall=1, floors=(3.95,), attic=7.0, stacks=[((zb - z0) / 2, 7.7, 1.55)])))
    shop_wall(k, x0, x1, z0, e, [(x0, x1, -1.9, 100, False)], rowwin(2, x0 + 0.3, x1 - 0.3, 4.15, 1.1, 1.65, head="arch"), detail=lambda L: dentils(k, L, e - 0.24))
    back_annexe(k, x0, x1 - 1.6, zb, z1)
    chimney(k, x1 - 0.42, (z0 + zb) / 2, top - 0.9, top + 0.9, 0.75, 1.3, 1)
    dormer(k, 0, z0 + 0.6, e + 0.2, 1.3, 1.1, 1.8, 0.8, "sash")


def shop_b(k):
    x0, x1, z0, z1 = size("shop_b")
    zb, e = z1 - 2.6, 9.95
    up = rowwin(3, x0 + 0.2, x1 - 0.2, 4.1, 1.05, 1.75, surround="ashlar") + rowwin(3, x0 + 0.2, x1 - 0.2, 7.05, 1.05, 1.45, surround="ashlar")
    blind = dict(floors=(4.1, 7.0), parapet=True, pane_size=(0.85, 1.3))
    side(k, "L", x0, x1, z0, zb, e, wear=dict(wall=0, stacks=[(2.2, 8.9, 1.5), (zb - 1.0 - z0, 8.9, 1.5)], **blind))
    side(k, "R", x0, x1, z0, zb, e, wear=dict(wall=1, **blind))
    side(k, "B", x0, x1, z0, zb, e, rowwin(2, x0, x1, 4.0, 1.0, 1.4) + rowwin(2, x0, x1, 6.9, 1.0, 1.3))

    def cornice(L):
        if k.lod < 3:
            k.box(-0.02, L + 0.02, e - 0.95, e - 0.80, 0, 0.14, "ashlar", skip="k")
            k.box(-0.02, L + 0.02, e - 0.80, e - 0.62, 0, 0.32, "ashlar", skip="k")
        if k.lod == 0:
            for i in range(int(L / 0.62)):
                x = 0.25 + i * 0.62
                k.box(x, x + 0.14, e - 1.15, e - 0.80, 0, 0.22, "ashlar", skip="k")
        if k.lod < 2:
            k.box(0, L, 3.62, 3.78, 0, 0.06, "ashlar", skip="klr")
    shop_wall(k, x0, x1, z0, e, [(x0, x1, 0.0, 101, True)], up, detail=cornice)
    flat_roof(k, x0, x1, z0, zb, e - 0.6, 0.6)
    back_annexe(k, x0, x1 - 2.0, zb, z1)
    for z in (z0 + 2.2, zb - 1.0):
        chimney(k, x0 + 0.5, z, e - 0.7, e + 1.15, 0.7, 1.2, 1)


def shop_c(k):
    """Two shops under a jettied, timber-framed upper floor with twin gables."""
    x0, x1, z0, z1 = size("shop_c")
    zb, e, j = z1 - 2.6, 6.1, 0.42
    zf = z0 + j
    low = dict(floors=(1.15,), pane_size=(0.8, 1.0), style="casement")
    side(k, "L", x0, x1, zf, zb, 3.45, wear=dict(wall=0, **low))
    side(k, "R", x0, x1, zf, zb, 3.45, wear=dict(wall=1, **low))
    side(k, "B", x0, x1, zf, zb, 3.45, [win(x, 1.0, 1.1, 1.2, "casement") for x in (3.6,)])
    shop_wall(k, x0, x1, zf, 3.45, [(x0, 0.4, -2.8, 100, False), (0.4, x1, 3.6, 102, True)], ())
    w = (x1 - x0) / 2
    for s in (0, 1):
        a, b = x0 + s * w, x0 + (s + 1) * w
        c = (a + b) / 2
        shell(k, a, b, z0, zb, e, 3.45, [win(c, 4.2, 2.1, 1.25, "triple", head=None, sill="planks"), win(c, 6.6, 0.8, 0.9, "cottage", head=None, sill="planks")], [win(c, 4.2, 1.2, 1.2, "casement")], axis="z", over=0.25, verge=0.3, code="render", plinth=0, skip="L" if s else "R", pipes=((1, -1),) if s else ((-1, -1),), y0=3.45)
        if k.lod < 2:
            with k.on_wall((b, z0), (a, z0), 0.0) as L:
                t = 0.085 if k.lod == 0 else 0.12
                k.box(0, L, 3.42, 3.62, -0.02, 0.06, "timber", skip="k", turn=True)
                k.box(0, L, e - 0.1, e + 0.08, -0.02, 0.05, "timber", skip="k", turn=True)
                k.box(0, L, 4.0, 4.14, -0.02, 0.045, "timber", skip="klr", turn=True)
                for x in (0.07, 0.62, 1.35, L - 1.35, L - 0.62, L - 0.07):
                    k.box(x - t, x + t, 3.5, e, -0.02, 0.05, "timber", skip="kbt")
                for g in (-0.55, -0.2, 0.2, 0.55):
                    x = L / 2 + g * L / 2
                    hi = e + 3.45 * (1 - abs(g)) - 0.2
                    if abs(g) > 0.21 or k.lod == 0:
                        k.box(x - t, x + t, e, hi if abs(g) > 0.3 else 6.5, -0.02, 0.045, "timber", skip="kbt")
        if k.lod < 2:
            k.face([(a, 3.45, z0), (b, 3.45, z0), (b, 3.45, zf), (a, 3.45, zf)], "timber", ao=0.5)
            # The frame goes round the corner: posts, a rail and a window in the side.
            with k.on_wall(*(((b, zb), (b, z0)) if s else ((a, z0), (a, zb))), 0.0) as L:
                for y in (3.52, 4.75, e - 0.02):
                    k.box(0, L, y - 0.08, y + 0.08, 0, 0.045, "timber", skip="k" if k.lod == 0 else "klrtb", turn=True)
                for i in range(6):
                    x = 0.09 + i * (L - 0.18) / 5
                    k.box(x - t, x + t, 3.6, e - 0.1, 0, 0.05, "timber", skip="kbt")
                pane(k, L * (0.3 if s == 0 else 0.7), 4.9, 0.8, 0.95, "cottage", rim="timber")
    if k.lod == 0:
        for i in range(17):
            x = x0 + 0.2 + i * (x1 - x0 - 0.4) / 16
            k.box(x - 0.06, x + 0.06, 3.28, 3.45, z0 + 0.03, zf, "timber", skip="tf")
    back_annexe(k, x0 + 1.0, x1 - 3.0, zb, z1)
    chimney(k, 0, 0.8, 6.0, 9.9, 1.2, 0.7, 3)


def shop_d(k):
    """Stepped gable to the street."""
    x0, x1, z0, z1 = size("shop_d")
    e, r = 5.6, 2.45
    steps = [(0.0, e + 0.3), (0.95, e + 0.3), (0.95, e + 1.05), (1.9, e + 1.05), (1.9, e + 1.85), (2.95, e + 1.85), (2.95, e + 2.6)]
    L = x1 - x0
    line = steps + [(L - x, y) for x, y in steps[::-1]]
    shell(k, x0, x1, z0 + 0.12, z1, e, r, (), [dor(-1.6, 0.9, 2.05, "plank"), win(1.2, 1.1, 1.2, 1.2, "casement"), win(0, 3.9, 1.1, 1.3)], axis="z", over=0.2, verge=0.0, skip="F",
          wear=dict(L=dict(wall=0, floors=(3.6,)), R=dict(wall=1, floors=(3.6,))))

    def trim(L):
        if k.lod < 2:
            for (xa, ya), (xb, yb) in zip(line[:-1], line[1:]):
                if xb - xa > 0.01:
                    k.box(xa - 0.05, xb + 0.05, ya, ya + 0.09, -0.32, 0.05, "ashlar")
    # The gable stands as a wall of its own with a back.
    shop_wall(k, x0, x1, z0, line, [(x0, x1, 2.2, 101, False)], [win(-1.9, 4.05, 1.1, 1.6), win(0.0, 4.05, 1.1, 1.6), win(1.9, 4.05, 1.1, 1.6), win(0, 6.35, 0.75, 1.0, "single", head="arch")], detail=trim)
    if k.lod < 3:
        with k.on_wall((x0, z0 + 0.3), (x1, z0 + 0.3), 0.0) as L:
            panel(k, L, e - 0.2, line, [], "WALL", ao=0.8)
        for x, y0, y1 in ((x0, e - 1, e + 0.3), (x1, e - 1, e + 0.3)):
            k.box(min(x, x), max(x, x) + 1e-3, y0, y1, z0, z0 + 0.3, "WALL", skip="tbkf")
    chimney(k, x0 + 1.6, 1.8, e + 0.3, e + r + 0.9, 0.7, 0.7, 2)


def shop_e(k):
    """Stone bank with giant pilasters and a pedimented door."""
    x0, x1, z0, z1 = size("shop_e")
    e = 11.3
    S = [win(-2.5, 0.95, 1.1, 1.9), win(1.0, 0.95, 1.1, 1.9)] + [win(z, y, 1.05, h) for z in (-3.6, -0.6, 2.4) for y, h in ((4.6, 1.8), (8.1, 1.4))]
    F = [dor(0, 1.5, 2.35, "six", fan=0.6, depth=0.3, twin=True, surround="ashlar"), win(-3.0, 0.95, 1.5, 2.2, "plate", surround="ashlar", depth=0.2), win(3.0, 0.95, 1.5, 2.2, "plate", surround="ashlar", depth=0.2)] + [win(x, 4.6, 1.25, 1.95, surround="ashlar", depth=0.16) for x in (-3.0, 0, 3.0)] + [win(x, 8.1, 1.2, 1.5, surround="ashlar", depth=0.16) for x in (-3.0, 0, 3.0)]
    side(k, "F", x0, x1, z0, z1, e, F, "ashlar", plinth=0.6)
    side(k, "L", x0, x1, z0, z1, e, S[2:], "WALL", plinth=0.6)
    side(k, "R", x0, x1, z0, z1, e, S[2:], "WALL", plinth=0.6)
    side(k, "B", x0, x1, z0, z1, e, [dor(2.0, 0.95, 2.05, "plank"), win(-2.4, 1.2, 1.1, 1.4, "barred")] + rowwin(3, x0, x1, 4.6, 1.0, 1.5) + rowwin(3, x0, x1, 8.1, 1.0, 1.3), "WALL", plinth=0.6)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        if k.lod < 3:
            k.box(-0.1, L + 0.1, 3.85, 4.1, 0, 0.22, "ashlar", skip="k")
            k.box(-0.25, L + 0.25, 10.2, 10.75, 0, 0.45, "ashlar", skip="k")
            k.box(-0.12, L + 0.12, 9.85, 10.2, 0, 0.18, "ashlar", skip="k")
            for x in (0.35, L / 2 - 1.55, L / 2 + 1.55, L - 0.35):
                k.box(x - 0.28, x + 0.28, 4.1, 9.85, 0, 0.16, "ashlar", skip="k")
                if k.lod == 0:
                    k.box(x - 0.36, x + 0.36, 9.5, 9.85, 0, 0.24, "ashlar", skip="k")
                    k.box(x - 0.36, x + 0.36, 4.1, 4.4, 0, 0.24, "ashlar", skip="k")
            if k.lod < 2:
                c = L / 2
                k.face([(c - 1.35, 3.05, 0.34), (c + 1.35, 3.05, 0.34), (c, 3.72, 0.34)], "ashlar")
                for s in (-1, 1):
                    k.beam((c + s * 1.4, 3.05, 0.2), (c, 3.78, 0.2), 0.4, 0.09, "ashlar", up=np.array([0, 1.0, 0]))
                k.box(c - 1.35, c + 1.35, 2.98, 3.1, 0, 0.36, "ashlar", skip="k")
        sign_flat(k, L / 2, 7.4, 2.8, 19, 0.05)
    flat_roof(k, x0, x1, z0, z1, e - 0.7, 0.7)
    for x in (x0 + 0.6, x1 - 0.6):
        chimney(k, x, 1.0, e - 0.8, e + 1.1, 0.8, 1.6, 3, "ashlar")


def shop_f(k):
    """Wide market store from the thirties, brick with long windows."""
    x0, x1, z0, z1 = size("shop_f")
    e, zb = 6.6, z1 - 3.0
    shell(k, x0, x1, z0, zb, e, 1.75, (), rowwin(5, x0, x1, 4.0, 1.8, 1.4, "iron") + [dor(4, 1.6, 2.2, "plank", twin=True)], rowwin(3, z0, zb, 4.0, 1.8, 1.4, "iron"), rowwin(3, z0, zb, 4.0, 1.8, 1.4, "iron"), hip=1.0, over=0.35, skip="F", split=3.6)

    def bandwork(L):
        if k.lod < 2:
            k.box(0, L, 3.62, 3.80, 0, 0.07, "ashlar", skip="klr")
            k.box(0, L, 6.0, 6.2, 0, 0.07, "ashlar", skip="klr")
        for i in range(5 if k.lod < 3 else 0):
            x = L * i / 4
            k.box(max(x - 0.3, 0), min(x + 0.3, L), G0, e, 0, 0.12, "WALL2", skip="kb")
    third = (x1 - x0) / 4
    units = [(x0 + 0.05, x0 + third, x0 + third / 2 - 0.5, 103, False), (x0 + third, x0 + 3 * third, 0.0, 100, False), (x0 + 3 * third, x1 - 0.05, x1 - third / 2, 104, False)]
    shop_wall(k, x0, x1, z0, e, units, rowwin(8, x0 + 0.3, x1 - 0.3, 4.15, 1.35, 1.5, "iron"), detail=bandwork)
    side(k, "B", x0 + 3, x1 - 3, zb, z1, 3.4, [("door", -2, 0.0, 2.8, 2.7, "garage", dict(depth=0.1, step=False, head=None, code="TRIM")), dor(2.5, 0.95, 2.05, "plank")])
    side(k, "L", x0 + 3, x1 - 3, zb, z1, 3.4)
    side(k, "R", x0 + 3, x1 - 3, zb, z1, 3.4)
    flat_roof(k, x0 + 3, x1 - 3, zb, z1, 3.1, 0.3)


def shop_g(k):
    """Corner shop: door on the cut corner, windows along both streets, a small turret."""
    x0, x1, z0, z1 = size("shop_g")
    e, c = 6.4, 2.1
    # Corner cut at (x0, z0).
    p, q = (x0 + c, z0), (x0, z0 + c)
    up = lambda n, L, y, h: [(L * (i + 0.5) / n - 0.55, y, 1.1, h) for i in range(n)]
    for a, b, shopw, n in (((x1, z0), p, True, 3), (p, q, False, 1), (q, (x0, z1), True, 3), ((x0, z1), (x1, z1), False, 3), ((x1, z1), (x1, z0), False, 0)):
        with k.on_wall(a, b, 0.0) as L:
            holes = [hole(*w) for w in up(n, L, 4.1, 1.55)] if n else []
            if shopw:
                holes.append((0.34, L - 0.34, 0.0, 2.72))
            if n == 1:
                holes.append(hole(L / 2 - 0.6, 0.0, 1.2, 2.72))
            back = a == (x0, z1)
            if back:
                holes += [hole(1.2, 0.0, 0.95, 2.05), hole(4.0, 1.1, 1.3, 1.2)]
            panel(k, L, G0, e, holes, "WALL", par=0.0 if n else blank(0, L))
            if not n:
                dress(k, L, [(0, e), (L, e)], 0, False, stacks=[(1.0 - z0, 5.5, 1.6)], floors=(3.8,))
            for w in up(n, L, 4.1, 1.55) if n else []:
                window(k, *w, "sash", head="arch")
            if shopw:
                shopfront(k, 0.34, L - 0.34, 2.72, L - 0.36 - 0.02 if False else 0.34, door_w=0.02, recess=0.02, slot=100, awning=a == (x1, z0))
            if n == 1:
                door(k, L / 2 - 0.6, 0.0, 1.2, 2.2, "glazed", depth=0.25, fan=0.5, head="ashlar")
                k.box(0, L, 2.74, 3.5, 0, 0.08, "ACCENT", skip="k")
            if back:
                door(k, 1.2, 0.0, 0.95, 2.05, "plank")
                window(k, 4.0, 1.1, 1.3, 1.2, "casement")
            if k.lod < 2:
                dentils(k, L, e - 0.24)
    # Roof: hipped, the turret covers the cut corner.
    gable_roof(k, x0, x1, z0, z1, e, 3.1, 0.3, 0.3, hip=1.0, pipes=((1, -1), (1, 1)))
    if k.lod < 3:
        tx, tz, r = x0 + 1.15, z0 + 1.15, 1.35
        n = 8
        k.lathe([(r, 3.6), (r, 8.0)], n, "WALL", tx, tz, smooth=False)
        k.lathe([(r + 0.18, 7.95), (r + 0.18, 8.1), (0.0, 11.0)], n, ["TRIM", "ROOF"], tx, tz, smooth=False)
        if k.lod < 2:
            for i in range(3, 8):
                a = (i + 0.5) / n * 2 * np.pi
                with k.at(tx, 0, tz, a):
                    window(k, -0.35, 6.75, 0.7, 1.0, "single", 0.0, head=None)
                    glass(k, -0.33, 0.33, 6.78, 7.7, r * np.cos(np.pi / n) + 0.012, bars(1, 2), 0)
            k.cyl(tx, tz, 0.03, 10.9, 11.7, 5, "RUBBER")
    chimney(k, x1 - 0.6, 1.0, e, e + 3.9, 0.75, 1.3, 3)


def filling_station(k):
    """Kiosk and workshop with a canopy over two pump islands."""
    x0, x1, z0, z1 = size("filling_station")
    kx0, kx1, kz0, kz1 = -7.0, 7.0, 1.0, 8.2
    F = [win(-5.4, 0.7, 1.9, 1.8, "plate", room=1), dor(-3.0, 1.0, 2.1, "glazed", depth=0.06), win(-1.0, 0.7, 2.0, 1.8, "plate", room=1), ("door", 3.6, 0.0, 3.4, 2.9, "garage", dict(depth=0.12, step=False, head=None, code="TRIM"))]
    side(k, "F", kx0, kx1, kz0, kz1, 3.7, F, "render", plinth=0.25)
    side(k, "L", kx0, kx1, kz0, kz1, 3.7, [win(4.0, 1.1, 1.2, 1.1, "casement")], "render", plinth=0.25)
    side(k, "R", kx0, kx1, kz0, kz1, 3.7, [win(4.0, 1.6, 2.4, 1.0, "iron", room=2)], "render", plinth=0.25)
    side(k, "B", kx0, kx1, kz0, kz1, 3.7, [dor(-2.0, 0.95, 2.05, "plank"), win(1.0, 1.6, 1.4, 0.9, "casement"), win(4.5, 1.6, 1.4, 0.9, "casement")], "render", plinth=0.25)
    flat_roof(k, kx0, kx1, kz0, kz1, 3.5, 0.22, cope="PAINT")
    with k.on_wall((kx1, kz0), (kx0, kz0), 0.0) as L:
        k.box(0, L, 3.2, 3.66, 0, 0.05, "PAINT", skip="k")
        sign_flat(k, L - 4.0, 3.42, 1.7, 45, 0.06, 0.42)
    # Canopy.
    cx0, cx1, cz0, cz1, cy = -7.5, 7.5, -7.6, 0.6, 4.55
    k.box(cx0, cx1, cy, cy + 0.62, cz0, cz1, "PAINT", skip="bt")
    k.face([(cx0, cy + 0.6, cz1), (cx1, cy + 0.6, cz1), (cx1, cy + 0.6, cz0), (cx0, cy + 0.6, cz0)], "felt")
    k.face([(cx0, cy, cz0), (cx1, cy, cz0), (cx1, cy, cz1), (cx0, cy, cz1)], "corrugated", ao=0.75)
    with k.on_wall((cx1, cz0), (cx0, cz0), 0.0) as L:
        sign_flat(k, L / 2, cy + 0.31, 2.2, 45, 0.012, 0.55)
        if k.lod < 2:
            k.box(0.02, L - 0.02, cy - 0.02, cy + 0.06, 0.0, 0.03, "TRIM", skip="k")
    for x in (-4.6, 4.6):
        k.box(x - 0.16, x + 0.16, G0, cy, -3.7, -3.4, "PAINT", skip="tb")
        if k.lod < 3:
            k.box(x - 0.6, x + 0.6, -0.3, 0.16, -6.2, -0.9, "concrete", skip="b")
            for z in (-5.2, -1.9):
                pump(k, x, z)
        if k.lod < 2:
            for z in (-5.6, -1.5):
                k.box(x - 0.55, x + 0.55, cy - 0.05, cy - 0.005, z - 0.14, z + 0.14, "LAMP", skip="t", par=1.0)
    # Price board by the road.
    if k.lod < 3:
        for sx in (-0.85, 0.85):
            k.box(-11.2 + sx - 0.05, -11.2 + sx + 0.05, -0.4, 3.6, -7.05, -6.95, "TRIM", skip="tb")
        with k.on_wall((-10.2, -7.08), (-12.2, -7.08), 0.0) as L:
            sign_flat(k, L / 2, 3.2, 2.0, 45, 0.02)
            sign_flat(k, L / 2, 2.6, 2.0, 46, 0.02)
        with k.on_wall((-12.2, -6.92), (-10.2, -6.92), 0.0) as L:
            sign_flat(k, L / 2, 3.2, 2.0, 45, 0.02)
            sign_flat(k, L / 2, 2.6, 2.0, 46, 0.02)


def pump(k, x, z):
    k.box(x - 0.24, x + 0.24, 0.16, 1.55, z - 0.36, z + 0.36, "PAINT", skip="b")
    if k.lod < 2:
        k.box(x - 0.27, x + 0.27, 1.55, 1.95, z - 0.30, z + 0.30, "TRIM")
        for s in (-1, 1):
            f = "lkftb" if s > 0 else "rkftb"
            k.box(x - 0.246 if s < 0 else x, x if s < 0 else x + 0.246, 1.0, 1.42, z - 0.24, z + 0.24, "DARKGLASS", skip=f)
    if k.lod == 0:
        k.tube([(x + 0.18, 1.2, z + 0.37), (x + 0.32, 0.9, z + 0.52), (x + 0.30, 0.45, z + 0.55), (x + 0.22, 0.55, z + 0.45), (x + 0.2, 1.0, z + 0.40)], 0.017, 5, "RUBBER")
        k.box(x + 0.13, x + 0.23, 1.0, 1.24, z + 0.36, z + 0.43, "RUBBER")


def pub_a(k):
    """Whitewashed roadside inn."""
    x0, x1, z0, z1 = size("pub_a")
    e = 5.35
    F = [dor(-1.4, 1.1, 2.1, "six", depth=0.2), dor(4.6, 0.95, 2.05, "plank", depth=0.18), win(-5.0, 0.8, 2.1, 1.3, "triple", depth=0.18), win(1.7, 0.8, 2.1, 1.3, "triple", depth=0.18)] + rowwin(4, x0 + 0.4, x1 - 0.4, 3.35, 1.15, 1.25, "cottage", depth=0.16)
    B = [dor(3.0, 0.95, 2.05, "plank"), win(-0.4, 1.0, 1.2, 1.1, "cottage"), win(-4.4, 1.0, 1.2, 1.1, "cottage")] + rowwin(4, x0, x1, 3.45, 1.0, 1.15, "cottage")
    S = [win(-1.0, 1.0, 1.1, 1.2, "cottage"), win(0.5, 5.5, 0.8, 0.9, "cottage")]
    top = shell(k, x0, x1, z0, z1, e, 3.2, F, B, S, S, over=0.3, verge=0.06)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L / 2 + 0.6, 2.85, 2.6, 34, 0.04)
        hanging_sign(k, L - 0.5, 4.6, 34)
        for x in (3.3 - 0.9, 8.4 - 0.95, 8.4 + 0.95):
            lantern(k, x, 2.05, 0.0)
        if k.lod < 2:
            for x in (L - 5.0 + 0.0, L / 2 - 1.7):
                flower_box(k, x - 1.0, 0.72, 2.0)
    chimney(k, x0 + 0.5, 0, top - 0.8, top + 1.0, 0.72, 1.5, 3)
    chimney(k, x1 - 4.4, 0, top - 0.8, top + 0.9, 0.95, 0.72, 2)
    porch(k, -1.4, z0, 2.4, 1.9, 1.0, "gable")


def flower_box(k, x, y, w):
    """Planted trough under a window, in a wall frame."""
    k.box(x, x + w, y - 0.24, y - 0.04, 0.03, 0.24, "planks", skip="k")
    if k.lod == 0:
        for i in range(int(w / 0.09)):
            c = x + 0.05 + i * 0.09
            h = k.rng.uniform(0.06, 0.2)
            t = (0.9, 0.35, 0.25) if k.rng.random() < 0.4 else (0.5, 0.6, 0.3)
            k.face([(c - 0.09, y - 0.05, 0.08 + 0.05 * (i % 3)), (c + 0.09, y - 0.05, 0.10 + 0.05 * (i % 3)), (c + 0.04, y + h, 0.16)], "leaves", tint=t)


def pub_b(k):
    """Coaching inn: stone ground floor, timber-framed storey, archway on the right."""
    x0, x1, z0, z1 = size("pub_b")
    e = 6.3
    F = [win(-7.0, 0.8, 1.7, 1.5, "cottage", depth=0.2), dor(-4.4, 1.1, 2.15, "six", depth=0.25), win(-1.5, 0.8, 1.9, 1.5, "cottage", depth=0.2), dor(3.8, 1.1, 2.15, "six", depth=0.25), win(1.3, 0.8, 1.7, 1.5, "cottage", depth=0.2), win(6.6, 0.8, 1.9, 1.5, "cottage", depth=0.2)] + rowwin(6, x0 + 0.2, x1 - 0.2, 3.9, 1.35, 1.35, "cottage", head=None, sill="planks", depth=0.08)
    B = [dor(-3.0, 1.0, 2.05, "plank"), dor(5.0, 1.0, 2.05, "plank"), win(1.0, 1.0, 1.4, 1.2, "cottage"), win(-6.0, 1.0, 1.4, 1.2, "cottage")] + rowwin(5, x0, x1, 4.0, 1.1, 1.2, "cottage", head=None, sill="planks")
    S = [win(-2.0, 1.0, 1.1, 1.3, "cottage"), win(1.8, 4.0, 1.1, 1.2, "cottage", head=None), win(0.2, 6.9, 0.9, 1.0, "cottage", head=None)]
    top = shell(k, x0, x1, z0, z1, e, 3.9, F, B, S, S, code="rubble", upper="render", split=3.25, over=0.38, verge=0.28, board="TRIM")
    if k.lod < 2:
        t = 0.08 if k.lod == 0 else 0.11
        for a, b in (((x1, z0), (x0, z0)), ((x0, z1), (x1, z1))):
            with k.on_wall(a, b, 0.0) as L:
                for y in (3.28, 5.42, 6.14):
                    k.box(0, L, y - 0.09, y + 0.09, -0.01, 0.045, "timber", skip="k", turn=True)
                n = 6 if a == (x1, z0) else 5
                for i in range(n + 1):
                    x = min(max((x1 - x0) * i / n, t), L - t)
                    k.box(x - t, x + t, 3.3, 6.2, -0.01, 0.05, "timber", skip="kbt")
                if k.lod == 0:
                    for i in range(n):
                        for g in (0.12, 0.88):
                            x = (x1 - x0) * (i + g) / n
                            k.box(x - 0.05, x + 0.05, 3.3, 6.2, -0.01, 0.04, "timber", skip="kbt")
    for x in (-5.4, 0.0, 5.4):
        dormer(k, x, z0 + 0.7, e + 0.25, 1.5, 1.25, 2.3, 0.85, "cottage")
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L / 2, 2.92, 3.4, 32, 0.05, 0.62)
        hanging_sign(k, 0.45, 5.0, 32, w=1.3)
        for x in (x1 - 3.8 - 1.0, x1 - 3.8 + 1.0, x1 + 4.4 - 1.0, x1 + 4.4 + 1.0):
            lantern(k, x, 2.1, 0.0)
    for x in (x0 + 0.6, 1.8, x1 - 0.6):
        chimney(k, x, 0.3, top - 0.9, top + 1.0, 0.75, 1.5, 3, "brick_red")


def clock_face(k, r, y, z=0.0):
    """Lit dial on a wall frame, centred on x = 0."""
    n = 20 if k.lod == 0 else 10
    a = np.arange(n) / n * 2 * np.pi
    k.face([(r * np.sin(-q), y + r * np.cos(-q), z + 0.04) for q in a], "LAMP", par=0.12)
    if k.lod < 2:
        for q in a:
            p0, p1 = np.array([np.sin(q), np.cos(q)]), np.array([np.sin(q + 2 * np.pi / n), np.cos(q + 2 * np.pi / n)])
            f = lambda p, s, zz: (p[0] * r * s, y + p[1] * r * s, z + zz)
            k.face([f(p0, 1.0, 0.09), f(p0, 1.13, 0.09), f(p1, 1.13, 0.09), f(p1, 1.0, 0.09)][::-1], "ashlar")
        for q, l, w in ((2 * np.pi * 0.14, 0.78, 0.045), (2 * np.pi * 0.80, 0.52, 0.065)):
            d, s = np.array([np.sin(q), np.cos(q)]), np.array([np.cos(q), -np.sin(q)])
            pts = [-d * 0.12 * r - s * w, -d * 0.12 * r + s * w, d * l * r + s * w * 0.4, d * l * r - s * w * 0.4]
            k.face([(p[0], y + p[1], z + 0.06) for p in pts], "RUBBER")
        if k.lod == 0:
            for i in range(12):
                q = i / 12 * 2 * np.pi
                d = np.array([np.sin(q), np.cos(q)])
                s = np.array([d[1], -d[0]])
                pts = [d * r * 0.82 - s * 0.03, d * r * 0.82 + s * 0.03, d * r * 0.95 + s * 0.03, d * r * 0.95 - s * 0.03]
                k.face([(p[0], y + p[1], z + 0.055) for p in pts], "RUBBER")


def column(k, x, z, y0, y1, r=0.34, code="ashlar"):
    s = {0: 14, 1: 8, 2: 5}.get(k.lod, 4)
    h = y1 - y0
    k.lathe([(r, y0 + 0.3), (r * 1.0, y0 + h * 0.35), (r * 0.84, y1 - 0.42)] if k.lod < 2 else [(r, y0), (r * 0.86, y1)], s, code, x, z)
    if k.lod < 2:
        k.box(x - r * 1.35, x + r * 1.35, y0, y0 + 0.16, z - r * 1.35, z + r * 1.35, code, skip="b")
        k.lathe([(r * 1.25, y0 + 0.16), (r * 1.25, y0 + 0.24), (r, y0 + 0.32)], s, code, x, z)
        k.lathe([(r * 0.84, y1 - 0.42), (r * 1.15, y1 - 0.22), (r * 1.15, y1 - 0.16)], s, code, x, z)
        k.box(x - r * 1.3, x + r * 1.3, y1 - 0.16, y1, z - r * 1.3, z + r * 1.3, code, skip="t")


def town_hall(k):
    x0, x1, z0, z1 = size("town_hall")
    zf, e = z0 + 2.6, 9.4
    st = dict(surround="ashlar", depth=0.2)
    F = [dor(0, 1.9, 2.7, "six", fan=0.9, twin=True, depth=0.35, surround="ashlar", step=False)] + [win(x, 1.2, 1.35, 2.2, "sash6", **st) for x in (-9.9, -7.0, 7.0, 9.9)] + [win(x, 1.2, 1.2, 2.2, "sash6", **st) for x in (-3.3, 3.3)] + [win(x, 5.6, 1.35, 2.5, "sash6", **st) for x in (-9.9, -7.0, -3.3, 0, 3.3, 7.0, 9.9)]
    B = rowwin(7, x0, x1, 5.6, 1.25, 2.3, "sash6", **st) + [dor(5.2, 1.2, 2.2, "plank")] + [win(x, 1.3, 1.25, 1.9, "sash6", **st) for x in (-10.3, -6.9, -3.4, 0.0, 10.3)]
    S = [win(z, y, 1.25, h, "sash6", **st) for z in (-2.9, 0.6, 4.1) for y, h in ((1.2, 2.1), (5.6, 2.3))]

    def cornice(L):
        if k.lod < 3:
            k.box(-0.35, L + 0.35, e - 0.55, e - 0.18, 0, 0.42, "ashlar", skip="k")
            k.box(-0.12, L + 0.12, e - 1.0, e - 0.55, 0, 0.14, "ashlar", skip="k")
            k.box(-0.1, L + 0.1, 4.55, 4.85, 0, 0.12, "ashlar", skip="k")
        if k.lod == 0:
            dentils(k, L, e - 0.75, 0.16, 0.36, "ashlar")
    for w, items in (("F", F), ("B", B), ("L", S), ("R", S)):
        side(k, w, x0, x1, zf, z1, e, items, "WALL", plinth=0.8, plinth_code="ashlar", detail=cornice)
    top = gable_roof(k, x0, x1, zf, z1, e, 3.5, 0.42, 0.42, hip=1.0, pipes=())
    for sx, x in ((-1, x0), (1, x1)):
        quoins(k, x, zf, 0.8, e - 1.0, sx, -1)
        quoins(k, x, z1, 0.8, e - 1.0, sx, 1)
    # Portico: steps, four columns, pediment.
    pz = z0 + 0.35
    for i in range(4 if k.lod < 2 else 1):
        k.box(-5.4 - i * 0.32, 5.4 + i * 0.32, G0, 0.72 - i * 0.18 if k.lod < 2 else 0.4, pz - 0.35 - i * 0.32, zf, "ashlar", skip="bk" if False else "b")
    for x in (-4.6, -1.65, 1.65, 4.6):
        column(k, x, pz + 0.25, 0.72, 8.35, 0.42)
    k.box(-5.3, 5.3, 8.35, 9.15, pz - 0.25, zf, "ashlar", skip="f")
    k.box(-5.6, 5.6, 9.15, 9.4, pz - 0.55, zf, "ashlar", skip="f")
    k.face([(5.5, 9.4, pz - 0.3), (-5.5, 9.4, pz - 0.3), (0, 11.4, pz - 0.3)], "ashlar", ao=0.9)
    for s in (-1, 1):
        q = [(s * 5.75, 9.42, pz - 0.6), (s * 5.75, 9.42, zf + 3.2), (0, 11.62, zf + 3.2), (0, 11.62, pz - 0.6)]
        slab(k, q if s < 0 else q[::-1], 0.22, "ROOF", edge="ashlar", edges=(0, 3) if s < 0 else (0, 3))
    with k.on_wall((5.3, pz - 0.25), (-5.3, pz - 0.25), 0.0) as L:
        sign_flat(k, L / 2, 8.75, 3.0, 36, 0.02, 0.6)
    # Clock tower.
    cz, w = (zf + z1) / 2, 2.35
    base = top - 1.6
    k.box(-w, w, base, 15.6, cz - w, cz + w, "WALL", skip="bt")
    if k.lod < 3:
        for y, g, h in ((13.2, 0.12, 0.2), (15.6, 0.42, 0.35)):
            k.box(-w - g, w + g, y, y + h, cz - w - g, cz + w + g, "ashlar")
    else:
        k.box(-w - 0.4, w + 0.4, 15.6, 15.95, cz - w - 0.4, cz + w + 0.4, "ashlar")
    for i in range(4):
        with k.at(0, 0, cz, i * np.pi / 2):
            with k.at(0, 0, w):
                clock_face(k, 0.95, 14.45)
    k.lathe([(1.55, 15.9), (1.55, 18.2)], 8, "TRIM", 0, cz, smooth=False)
    if k.lod < 2:
        for i in range(8):
            with k.at(0, 0, cz, (i + 0.5) / 8 * 2 * np.pi):
                k.rect(-0.4, 0.4, 16.3, 17.8, 1.55 * np.cos(np.pi / 8) + 0.01, "SOOT")
                if k.lod == 0:
                    for j in range(7):
                        k.box(-0.42, 0.42, 16.34 + j * 0.21, 16.46 + j * 0.21, 1.42, 1.49, "TRIM", skip="klr")
    k.lathe([(1.85, 18.15), (1.85, 18.35), (1.6, 18.9), (1.1, 19.5), (0.4, 19.95), (0.12, 20.2)], 10 if k.lod < 2 else 6, ["ashlar", "felt", "felt", "felt", "felt"], 0, cz, tint=(0.55, 0.85, 0.72))
    k.cyl(0, cz, 0.05, 20.1, 21.5, 5, "RUBBER")
    for x in (-8.0, 8.0):
        chimney(k, x, cz + 1.2, e + 1.0, top + 1.2, 1.4, 0.8, 4)


def school(k):
    x0, x1, z0, z1 = size("school")
    zf, e = z0 + 2.2, 4.7
    tall = dict(style="iron", depth=0.16, head="arch")
    F = [win(x, 1.1, 1.8, 2.7, **tall) for x in (-13.6, -11.0, -2.6, 0.2, 3.0, 13.6)] + [dor(-6.0, 1.7, 2.3, "glazed", fan=0.6, twin=True, depth=0.25)]
    B = rowwin(11, x0 + 0.5, x1 - 0.5, 1.1, 1.8, 2.7, **tall)
    S = [win(z, 1.1, 1.7, 2.7, **tall) for z in (-1.8, 2.4, 5.2)]
    top = shell(k, x0, x1, zf, z1, e, 4.4, F, B, S, S, hip=0.3, over=0.4, verge=0.25)
    # Three gabled classrooms toward the street.
    for c, w, dr in ((-6.0, 5.4, True), (9.0, 6.4, False), (-15.0 + 2.6, 5.2, False)):
        if c < -10:
            continue
        a, b = c - w / 2, c + w / 2
        items = [dor(c, 1.8, 2.35, "glazed", fan=0.65, twin=True, depth=0.3)] if dr else [dor(9.0, 1.7, 2.3, "glazed", fan=0.6, twin=True, depth=0.3)]
        shell(k, a, b, z0, zf + 0.3, e, w * 0.62, items, axis="z", over=0.35, verge=0.35, skip="B", pipes=())
        r = w * 0.62
        for s in (-1, 1):
            xe = c + s * (w / 2 + 0.35)
            ye, yr = e - 0.35 * (r / (w / 2)) + 0.04, e + r + 0.04
            q = [(xe, ye, zf + 0.3), (xe, ye, zf + 1.4), (c, yr, zf + 5.0), (c, yr, zf + 0.3)]
            slab(k, q if s < 0 else q[::-1], 0.1, "ROOF", edges=())
        with k.on_wall((b, z0), (a, z0), 0.0) as L:
            if k.lod < 2:
                with k.at(L / 2, 0, 0):
                    clock_face(k, 0.55, e + 1.05) if not dr else None
            sign_flat(k, L / 2, 3.65, 2.8, 37, 0.04)
            if k.lod < 2:
                k.box(0, L, e - 0.02, e + 0.14, 0, 0.05, "ashlar", skip="klr")
    # Bell cote on the ridge.
    zc = (zf + z1) / 2
    k.box(-0.75, 0.75, top - 0.6, top + 0.9, zc - 0.75, zc + 0.75, "TRIM", skip="b")
    if k.lod < 3:
        k.lathe([(1.25, top + 0.85), (0.0, top + 2.5)], 4, "ROOF", 0, zc, smooth=False, arc=(0.125, 1.125))
        if k.lod < 2:
            for i in range(4):
                with k.at(0, 0, zc, i * np.pi / 2):
                    k.rect(-0.5, 0.5, top - 0.1, top + 0.75, 0.757, "SOOT")
    for x in (x0 + 4, x1 - 7):
        chimney(k, x, zc + 0.8, top - 1.4, top + 0.9, 1.1, 0.75, 3)


def fire_station(k):
    x0, x1, z0, z1 = size("fire_station")
    e = 7.0
    F = [("door", x, 0.0, 3.5, 3.9, "garage", dict(depth=0.3, step=False, head="ashlar", code="paint_wood", tint=(0.42, 0.03, 0.025))) for x in (-5.9, -1.5)] + [dor(5.6 - 2.6, 1.0, 2.1, "glazed", fan=0.4, depth=0.2)] + rowwin(4, x0 + 0.3, 4.6, 4.75, 1.3, 1.4, "sash6")
    B = rowwin(5, x0, x1, 4.6, 1.2, 1.4, "sash6") + [dor(3, 1.0, 2.05, "plank"), win(-4.5, 1.2, 1.6, 1.4, "iron"), win(-0.5, 1.2, 1.6, 1.4, "iron")]
    S = rowwin(3, z0, z1, 4.6, 1.2, 1.4, "sash6")
    shell(k, x0, x1, z0, z1, e, 3.0, F, B, S, S, hip=1.0, over=0.4, plinth=0.5)
    # Hose tower at the right-hand corner.
    tx0, tx1, tz0, tz1 = 4.8, x1 + 0.02, z0 - 0.02, z0 + 3.8
    for w in "FBLR":
        items = [dor(5.6 + 0.9, 1.0, 2.1, "plank")] if w == "F" else []
        if w in "FLR":
            items.append(win((tx0 + tx1) / 2 if w == "F" else (tz0 + tz1) / 2, 8.6, 1.2, 1.3, "iron_small"))
        side(k, w, tx0, tx1, tz0, tz1, 10.6, items, "WALL", plinth=0.5)
    flat_roof(k, tx0, tx1, tz0, tz1, 10.4, 0.5)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L - 4.8, 4.35, 2.6, 38, 0.05)
        lantern(k, x1 + 3.7, 3.0, 0.0, 1.3)


def surgery(k):
    x0, x1, z0, z1 = size("surgery")
    F = [dor(1.0, 1.05, 2.1, "glazed", depth=0.15)] + [win(x, 0.9, 1.9, 1.3, "triple") for x in (-5.2, -2.2, 4.8)]
    B = rowwin(5, x0, x1, 1.0, 1.4, 1.2, "casement")
    S = [win(z, 1.0, 1.3, 1.2, "casement") for z in (-2.5, 1.5)]
    top = shell(k, x0, x1, z0, z1, 3.0, 2.95, F, B, S, S, hip=1.0, over=0.5)
    porch(k, 1.0, z0, 2.3, 2.2, 1.2, "gable")
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, x1 - 2.9, 1.75, 1.3, 39, 0.03)
        lantern(k, x1 - 1.0 - 0.9, 1.9, 0.0)
    chimney(k, x0 + 4.6, 0.8, 4.0, top + 0.7, 0.62, 0.95, 2)


def rail_halt(k):
    x0, x1, z0, z1 = size("rail_halt")
    e = 3.6
    F = [dor(0, 1.4, 2.2, "glazed", fan=0.45, twin=True, depth=0.15)] + [win(x, 0.95, 1.2, 1.7, "sash", head="arch") for x in (-4.8, -2.6, 2.6, 4.8)]
    top = shell(k, x0, x1, z0, z1, e, 2.6, F, F, [win(0.0, 1.0, 1.1, 1.6, "sash", head="arch")], [win(0.0, 1.0, 1.1, 1.6, "sash", head="arch")], over=0.35, verge=0.25)
    # Glazed canopy over the platform.
    y, out = 3.25, 2.7
    lean_to(k, x0 - 0.4, x1 + 0.4, z1, z1 + out, y + 0.15, y + 0.55, 0.0, 0.05, "corrugated", gut=False)
    if k.lod < 3:
        for i in range(5):
            x = x0 + 0.4 + (x1 - x0 - 0.8) * i / 4
            k.tube([(x, 0, z1 + out - 0.35), (x, y + 0.42, z1 + out - 0.35)], 0.07, 8 if k.lod == 0 else 4, "TRIM")
            if k.lod == 0:
                for s in (-1, 1):
                    k.tube([(x, 2.55, z1 + out - 0.35), (x + s * 0.35, 3.1, z1 + out - 0.35), (x + s * 0.62, y + 0.45, z1 + out - 0.35)], 0.03, 5, "TRIM")
        if k.lod < 2:
            # Fretted valance.
            n = int((x1 - x0 + 0.8) / 0.22) if k.lod == 0 else 1
            for i in range(n):
                a = x0 - 0.4 + (x1 - x0 + 0.8) * i / n
                b = x0 - 0.4 + (x1 - x0 + 0.8) * (i + 1) / n
                p = [(a, y + 0.22, z1 + out), (b, y + 0.22, z1 + out), (b, y + 0.55, z1 + out), (a, y + 0.55, z1 + out)]
                k.face(p, "TRIM")
                k.face(p[::-1], "TRIM")
                if k.lod == 0:
                    t = [(a, y + 0.22, z1 + out), ((a + b) / 2, y + 0.08, z1 + out), (b, y + 0.22, z1 + out)]
                    k.face(t, "TRIM")
                    k.face(t[::-1], "TRIM")
    with k.on_wall((x0, z1), (x1, z1), 0.0) as L:
        for x in (1.0, L - 1.0):
            sign_flat(k, x + 0.25, 2.95, 1.6, 40, 0.05)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        sign_flat(k, L / 2, 3.12, 2.4, 40, 0.05, 0.5)
        lantern(k, L / 2 - 1.1, 1.95, 0)
        lantern(k, L / 2 + 1.1, 1.95, 0)
    for x in (-4.6, 4.6):
        chimney(k, x, 0, top - 0.6, top + 0.9, 0.9, 0.6, 2)


def buttress(k, x, z, h, sx, sz, w=0.55, d=0.9, code="WALL"):
    """Stepped buttress leaning on a wall, pointing along (sx, sz)."""
    if k.lod >= 3:
        return
    a, b = ((x, z + w / 2 * (1 if sx < 0 else -1)), (x, z - w / 2 * (1 if sx < 0 else -1))) if sx else ((x + w / 2, z), (x - w / 2, z))
    yaw = {(1, 0): np.pi / 2, (-1, 0): -np.pi / 2, (0, 1): 0.0, (0, -1): np.pi}[(sx, sz)]
    with k.at(x, 0, z, yaw):
        steps = [(G0, h * 0.5, d), (h * 0.5, h * 0.9, d * 0.62)]
        for y0, y1, o in steps:
            k.box(-w / 2, w / 2, y0, y1, 0, o, code, skip="kbt")
            nx = d * 0.62 if o == d else 0.0
            rise = (o - nx) * 0.9
            k.face([(-w / 2, y1, o), (w / 2, y1, o), (w / 2, y1 + rise, nx), (-w / 2, y1 + rise, nx)], "ashlar")
            k.face([(-w / 2, y1, nx), (-w / 2, y1, o), (-w / 2, y1 + rise, nx)], code)
            k.face([(w / 2, y1, o), (w / 2, y1, nx), (w / 2, y1 + rise, nx)], code)


def lancets(k, a, b, y0, top, n, y, w, h, code="WALL", depth=0.35, mull=1, extra=(), pad=0.0):
    """Wall with a row of pointed windows and buttresses between them."""
    with k.on_wall(a, b, 0.0) as L:
        xs = [pad + (L - 2 * pad) * (i + 0.5) / n - w / 2 for i in range(n)]
        holes = [(x, x + w, y, y + h) for x in xs] + [e[0] for e in extra]
        panel(k, L, y0, top, holes, code)
        for x in xs:
            arched(k, x, y, w, h, depth, code, mullions=mull)
        for e in extra:
            e[1]()
        if k.lod < 2:
            k.box(0, L, G0, 0.55, 0, 0.12, "ashlar", skip="kblr")
            k.box(0, L, y - 0.32, y - 0.18, 0, 0.09, "ashlar", skip="klr")


def cross(k, x, y, z, s=0.9, code="ashlar"):
    k.box(x - 0.06, x + 0.06, y, y + s, z - 0.06, z + 0.06, code, skip="b")
    k.box(x - s * 0.33, x + s * 0.33, y + s * 0.55, y + s * 0.7, z - 0.055, z + 0.055, code)


def church(k):
    """Parish church: west tower with a broach spire, nave with aisles, chancel."""
    # Tower: x +-4.3, z -19 .. -10.2.
    tw, z0, z1 = 4.0, -18.7, -10.6
    zc = (z0 + z1) / 2
    hw = (z1 - z0) / 2
    H = 21.0
    for i, (a, b) in enumerate((((tw, z0), (-tw, z0)), ((-tw, z0), (-tw, z1)), ((-tw, z1), (tw, z1)), ((tw, z1), (tw, z0)))):
        with k.on_wall(a, b, 0.0) as L:
            holes = [(L / 2 - 1.0, L / 2 + 1.0, 15.6, 19.4)]
            if i == 0:
                holes += [(L / 2 - 1.15, L / 2 + 1.15, 0.0, 3.6), (L / 2 - 0.9, L / 2 + 0.9, 5.6, 10.4)]
            panel(k, L, G0, H, holes, "WALL", bands=(5.0, 14.6))
            # Belfry louvres.
            arched(k, L / 2 - 1.0, 15.6, 2.0, 3.8, 0.45, "WALL", fill="SOOT", mullions=1)
            if k.lod == 0:
                for j in range(9):
                    y = 15.7 + j * 0.33
                    k.box(L / 2 - 0.98, L / 2 + 0.98, y, y + 0.05, -0.42, -0.2, "slate", skip="lr")
            if i == 0:
                arched(k, L / 2 - 1.15, 0.0, 2.3, 3.6, 0.7, "WALL", fill="DOOR", mullions=0)
                arched(k, L / 2 - 0.9, 5.6, 1.8, 4.8, 0.4, "WALL", mullions=2)
                if k.lod < 2:
                    k.box(L / 2 - 2.0, L / 2 + 2.0, -0.5, 0.0, 0, 1.0, "ashlar", skip="kb")
                    k.box(L / 2 - 2.4, L / 2 + 2.4, -0.7, -0.16, 1.0, 1.5, "ashlar", skip="kb")
            with k.at(L / 2, 0, 0):
                if i in (0, 1, 3):
                    clock_face(k, 1.05, 13.0)
            if k.lod < 3:
                for y, g, h in ((0.0, 0.16, 0.9), (4.9, 0.14, 0.22), (11.2, 0.14, 0.2), (14.6, 0.14, 0.22), (20.6, 0.24, 0.4)):
                    if y == 0.0:
                        for p, q in ((-0.16, L / 2 - 1.3), (L / 2 + 1.3, L + 0.16)) if i == 0 else ((-0.16, L + 0.16),):
                            k.box(p, q, G0, h, 0, g, "ashlar", skip="kb")
                    else:
                        k.box(-g, L + g, y, y + h, 0, g, "ashlar", skip="k")
                # Battlements.
                n = 7
                k.box(0, L, H, H + 0.45, -0.35, 0.0, "WALL", skip="b")
                for j in range(n):
                    if j % 2 == 0:
                        c = L * (j + 0.5) / n
                        k.box(c - L / n / 2, c + L / n / 2, H + 0.45, H + 1.15, -0.35, 0.0, "WALL", skip="b")
                        if k.lod < 2:
                            k.box(c - L / n / 2 - 0.05, c + L / n / 2 + 0.05, H + 1.15, H + 1.25, -0.4, 0.05, "ashlar")
    k.face([(-tw, H, z1), (tw, H, z1), (tw, H, z0), (-tw, H, z0)], "felt")
    for sx in (-1, 1):
        for sz, z in ((-1, z0), (1, z1)):
            if sz < 0:
                buttress(k, sx * (tw - 0.45), z, 13.0, 0, sz, 0.8, 1.2)
            buttress(k, sx * tw, z - sz * 0.45, 13.0, sx, 0, 0.8, 1.2)
            if k.lod < 3:
                k.lathe([(0.42, H + 0.4), (0.42, H + 1.7), (0.0, H + 3.0)], 4, "ashlar", sx * (tw - 0.2), z - sz * 0.2, smooth=False, arc=(0.125, 1.125))
    # Spire.
    k.lathe([(3.5, H + 0.1), (0.12, 34.0)], 8, "slate", 0, zc, smooth=False, arc=(0.0625, 1.0625))
    k.cyl(0, zc, 0.05, 33.8, 35.4, 5, "RUBBER")
    if k.lod < 2:
        k.box(-0.45, 0.45, 34.7, 34.78, zc - 0.03, zc + 0.03, "RUBBER")
        for i in range(4):
            with k.at(0, 0, zc, i * np.pi / 2):
                k.face([(-0.55, 24.0, 2.82), (0.55, 24.0, 2.82), (0.0, 26.2, 2.65)], "SOOT")
                k.face([(-0.7, 23.9, 2.9), (0.0, 26.6, 2.75), (-0.1, 26.6, 1.6), (-0.9, 23.9, 2.3)], "slate")
                k.face([(0.7, 23.9, 2.9), (0.9, 23.9, 2.3), (0.1, 26.6, 1.6), (0.0, 26.6, 2.75)], "slate")
    # Nave with clerestory and aisles.
    nz0, nz1, nw, aw = z1, 11.4, 4.4, 7.9
    ne, nr, ae, at = 8.2, 4.7, 3.7, 6.0
    n = 6 if k.lod < 2 else 3
    for sx in (-1, 1):
        a, b = ((-nw, nz0), (-nw, nz1)) if sx < 0 else ((nw, nz1), (nw, nz0))
        with k.on_wall(a, b, 0.0) as L:
            xs = [L * (i + 0.5) / 6 - 0.5 for i in range(6)]
            panel(k, L, at - 0.3, ne, [(x, x + 1.0, 6.45, 7.85) for x in xs], "WALL")
            for x in xs:
                arched(k, x, 6.45, 1.0, 1.4, 0.25, "WALL", mullions=1)
        a, b = ((-aw, nz0 + 0.8), (-aw, nz1)) if sx < 0 else ((aw, nz1), (aw, nz0 + 0.8))
        extra = ()
        lancets(k, a, b, G0, ae, 6, 1.1, 1.35, 2.35, mull=2)
        for i in range(7):
            z = nz0 + 0.8 + (nz1 - nz0 - 0.8) * i / 6
            if not (sx > 0 and i == 1) or True:
                buttress(k, sx * aw, min(max(z, nz0 + 1.2), nz1 - 0.4), 3.6, sx, 0, 0.55, 0.8)
        for z, w in ((nz0 + 0.8, "F"), (nz1, "B")):
            p = ((aw, z), (nw, z)) if sx > 0 else ((-nw, z), (-aw, z))
            p = p if w == "F" else p[::-1]
            with k.on_wall(*p, 0.0) as L:
                hi = [(0, ae), (L, at)] if (sx > 0) == (w == "F") else [(0, at), (L, ae)]
                panel(k, L, G0, hi, [(L / 2 - 0.55, L / 2 + 0.55, 1.2, 3.2)], "WALL")
                arched(k, L / 2 - 0.55, 1.2, 1.1, 2.0, 0.3, "WALL")
        s = (at - ae) / (aw - nw)
        o = 0.35
        q = [(sx * (aw + o), ae - o * s, nz0 + 0.6), (sx * (aw + o), ae - o * s, nz1 + 0.2), (sx * nw, at, nz1 + 0.2), (sx * nw, at, nz0 + 0.6)]
        slab(k, q if sx < 0 else q[::-1], 0.12, "ROOF", edge="ashlar", edges=(0, 1, 3))
        gutter(k, q[0] if sx < 0 else q[1], q[1] if sx < 0 else q[0], 0.08, "RUBBER")
        # Main roof.
        s = nr / nw
        q = [(sx * (nw + o), ne - o * s, nz0 - 0.1), (sx * (nw + o), ne - o * s, nz1 + 0.35), (0, ne + nr, nz1 + 0.35), (0, ne + nr, nz0 - 0.1)]
        slab(k, q if sx < 0 else q[::-1], 0.14, "ROOF", edge="ashlar", edges=(0, 1, 3))
        gutter(k, q[0] if sx < 0 else q[1], q[1] if sx < 0 else q[0], 0.08, "RUBBER")
    ridge_tiles(k, (0, ne + nr, nz0), (0, ne + nr, nz1 + 0.35), r=0.14)
    with k.on_wall((-nw, nz1), (nw, nz1), 0.0) as L:
        panel(k, L, at - 0.3, [(0, ne), (L / 2, ne + nr), (L, ne)], [], "WALL")
    cross(k, 0, ne + nr + 0.05, nz1 + 0.25, 1.1)
    # Chancel with a big east window.
    cw, cz1, ce, cr = 3.5, 18.9, 6.2, 3.9
    lancets(k, (-cw, nz1), (-cw, cz1), G0, ce, 2, 1.9, 1.2, 3.2)
    lancets(k, (cw, cz1), (cw, nz1), G0, ce, 2, 1.9, 1.2, 3.2)
    with k.on_wall((-cw, cz1), (cw, cz1), 0.0) as L:
        panel(k, L, G0, [(0, ce), (L / 2, ce + cr), (L, ce)], [(L / 2 - 1.5, L / 2 + 1.5, 2.0, 7.0)], "WALL")
        arched(k, L / 2 - 1.5, 2.0, 3.0, 5.0, 0.4, "WALL", mullions=3)
    with k.at(0, 0, 0, np.pi / 2):
        # Ridge along z: local x = -z.
        gable_roof(k, -cz1, -nz1, -cw, cw, ce, cr, 0.3, 0.25, "ROOF", "ashlar", k.lod < 2, ())
    for sx in (-1, 1):
        buttress(k, sx * (cw - 0.3), cz1, 5.6, 0, 1, 0.6, 0.9)
        buttress(k, sx * cw, cz1 - 0.3, 5.6, sx, 0, 0.6, 0.9)
    cross(k, 0, ce + cr + 0.1, cz1 + 0.1, 1.0)
    # South porch at (8, -7).
    with k.at(aw, 0, -7.0, np.pi / 2):
        for a, b in (((-1.6, 0.0), (-1.6, 2.2)), ((1.6, 2.2), (1.6, 0.0))):
            with k.on_wall(a, b, 0.0) as L:
                panel(k, L, G0, 2.6, [], "WALL")
        with k.on_wall((-1.6, 2.2), (1.6, 2.2), 0.0) as L:
            panel(k, L, G0, [(0, 2.6), (L / 2, 4.6), (L, 2.6)], [(L / 2 - 0.85, L / 2 + 0.85, 0.0, 2.7)], "WALL")
            arched(k, L / 2 - 0.85, 0.0, 1.7, 2.7, 0.35, "WALL", fill="SOOT", mullions=0)
        for s in (-1, 1):
            q = [(s * 1.9, 2.25, 0.0), (s * 1.9, 2.25, 2.45), (0, 4.65, 2.45), (0, 4.65, 0.0)]
            slab(k, q if s < 0 else q[::-1], 0.1, "ROOF", edge="ashlar", edges=(0, 1))
        cross(k, 0, 4.7, 2.35, 0.7)


def chapel(k):
    x0, x1, z0, z1 = size("chapel")
    e, r = 4.4, 4.2
    lancets(k, (x0, z0), (x0, z1), G0, e, 4, 1.2, 0.95, 2.6)
    lancets(k, (x1, z1), (x1, z0), G0, e, 4, 1.2, 0.95, 2.6)
    with k.on_wall((x1, z0), (x0, z0), 0.0) as L:
        panel(k, L, G0, [(0, e), (L / 2, e + r), (L, e)], [(L / 2 - 0.85, L / 2 + 0.85, 0.0, 2.8), (L / 2 - 0.7, L / 2 + 0.7, 4.0, 6.4)], "WALL")
        arched(k, L / 2 - 0.85, 0.0, 1.7, 2.8, 0.45, "WALL", fill="DOOR", mullions=0)
        arched(k, L / 2 - 0.7, 4.0, 1.4, 2.4, 0.3, "WALL", mullions=1)
        if k.lod < 2:
            k.box(L / 2 - 1.3, L / 2 + 1.3, -0.5, 0.0, 0, 0.8, "ashlar", skip="kb")
    with k.on_wall((x0, z1), (x1, z1), 0.0) as L:
        panel(k, L, G0, [(0, e), (L / 2, e + r), (L, e)], [(L / 2 - 1.0, L / 2 + 1.0, 1.8, 5.4)], "WALL")
        arched(k, L / 2 - 1.0, 1.8, 2.0, 3.6, 0.35, "WALL", mullions=2)
    with k.at(0, 0, 0, np.pi / 2):
        top = gable_roof(k, z0, z1, x0, x1, e, r, 0.3, 0.12, "ROOF", "ashlar", k.lod < 2, ((1, -1), (-1, 1)))
    # Bellcote on the front gable.
    k.box(-0.75, 0.75, top - 0.7, top + 0.5, z0 - 0.1, z0 + 0.45, "WALL", skip="b")
    if k.lod < 3:
        for sx in (-1, 1):
            k.box(sx * 0.58 - 0.17, sx * 0.58 + 0.17, top + 0.5, top + 1.5, z0 - 0.1, z0 + 0.45, "WALL", skip="tb")
        for s in (-1, 1):
            q = [(s * 0.95, top + 1.35, z0 - 0.2), (s * 0.95, top + 1.35, z0 + 0.55), (0, top + 2.2, z0 + 0.55), (0, top + 2.2, z0 - 0.2)]
            slab(k, q if s < 0 else q[::-1], 0.12, "ashlar", under="ashlar", edge="ashlar")
        k.lathe([(0.27, top + 0.75), (0.2, top + 0.95), (0.12, top + 1.2), (0.0, top + 1.25)], 8, "rust", 0, z0 + 0.17)
        cross(k, 0, top + 2.15, z0 + 0.17, 0.6)
    for x, sx in ((x0, -1), (x1, 1)):
        for z in np.linspace(z0 + 0.4, z1 - 0.4, 5):
            buttress(k, x, z, 3.9, sx, 0, 0.5, 0.75)


def bandstand(k):
    n, r = 8, 3.1
    a = (np.arange(n) + 0.5) / n * 2 * np.pi
    k.lathe([(3.45, -0.5), (3.45, 0.75), (3.6, 0.75), (3.6, 0.88), (0.0, 0.88)], n, ["brick_red", "ashlar", "ashlar", "planks"], smooth=False, arc=(0.0, 1.0))
    if k.lod < 3:
        for q in a:
            x, z = 3.0 * np.sin(q), 3.0 * np.cos(q)
            k.tube([(x, 0.88, z), (x, 3.75, z)], 0.06, 7 if k.lod == 0 else 4, "TRIM")
        for i in range(n):
            if i == n // 2 - 1:
                continue
            p, q = a[i], a[(i + 1) % n]
            pa, pb = np.array([3.0 * np.sin(p), 0, 3.0 * np.cos(p)]), np.array([3.0 * np.sin(q), 0, 3.0 * np.cos(q)])
            k.beam(pa + UP * 1.75, pb + UP * 1.75, 0.05, 0.05, "TRIM", caps=False)
            if k.lod == 0:
                k.beam(pa + UP * 1.0, pb + UP * 1.0, 0.04, 0.04, "TRIM", caps=False)
                for j in range(1, 14):
                    m = pa + (pb - pa) * j / 14
                    k.beam(m + UP * 1.0, m + UP * 1.75, 0.018, 0.018, "TRIM", up=np.array([0, 0, 1.0]), caps=False)
                for s in (0, 1):
                    c = pa if s == 0 else pb
                    d = unit(pb - pa) * (1 if s == 0 else -1)
                    k.tube([c + UP * 3.1, c + d * 0.3 + UP * 3.4, c + d * 0.62 + UP * 3.72], 0.022, 5, "TRIM")
    k.lathe([(3.5, 3.7), (3.55, 3.85), (2.9, 4.35), (1.9, 4.85), (0.8, 5.15), (0.35, 5.2)], n, ["TRIM", "felt", "felt", "felt", "felt"], smooth=False, arc=(0.0, 1.0), tint=(0.62, 0.85, 0.76))
    k.lathe([(0.0, 3.95), (3.5, 3.7)], n, "planks", smooth=False) if k.lod < 2 else None
    k.lathe([(0.35, 5.2), (0.4, 5.45), (0.12, 5.75), (0.03, 6.3)], 8, "TRIM")
    if k.lod < 2:
        k.box(-0.8, 0.8, -0.5, 0.58, -3.95, -3.3, "ashlar", skip="b")
        k.box(-0.8, 0.8, -0.5, 0.29, -4.3, -3.95, "ashlar", skip="b")


def bus_shelter(k):
    """Timber and stone wayside shelter."""
    x0, x1, z0, z1 = size("bus_shelter")
    h = 2.12
    thick(k, (x0, 0.8), (x1, 0.8), -0.4, h, [], 0.12, "planks", "planks")
    for s in (-1, 1):
        a, b = ((x0, z0 + 0.25), (x0, 0.8)) if s < 0 else ((x1, 0.8), (x1, z0 + 0.25))
        thick(k, a, b, -0.4, h, [(0.35, 1.05, 1.0, 1.75)], 0.10, "planks", "planks", open_dark=False)
        k.box(min(s * 2.1, s * 2.0), max(s * 2.1, s * 2.0), -0.4, h, z0 + 0.2, z0 + 0.3, "timber", skip="b")
    if k.lod < 3:
        k.box(x0 + 0.12, x1 - 0.12, 0.42, 0.48, 0.28, 0.66, "timber")
        for x in (-1.7, 0, 1.7):
            k.box(x - 0.05, x + 0.05, -0.1, 0.42, 0.32, 0.6, "timber", skip="tb")
    k.face([(x0 - 0.15, -0.0, 0.7), (x1 + 0.15, 0.0, 0.7), (x1 + 0.15, 0.0, z0), (x0 - 0.15, 0.0, z0)], "slabs")
    gable_roof(k, x0, x1, z0 + 0.1, 0.8, h, 0.55, 0.22, 0.2, "ROOF", "TRIM", False, ())
    with k.on_wall((x1, z0 + 0.1), (x0, z0 + 0.1), 0.0) as L:
        sign_flat(k, L / 2, h - 0.08, 1.2, 47, 0.03)


ALL = dict(shop_a=shop_a, shop_b=shop_b, shop_c=shop_c, shop_d=shop_d, shop_e=shop_e, shop_f=shop_f, shop_g=shop_g, filling_station=filling_station, pub_a=pub_a, pub_b=pub_b, town_hall=town_hall, school=school,
           fire_station=fire_station, surgery=surgery, rail_halt=rail_halt, church=church, chapel=chapel, bandstand=bandstand, bus_shelter=bus_shelter)
OPTIONS = dict(church=dict(errors=(0.06, 0.18)), town_hall=dict(errors=(0.06, 0.18)))
