"""Vehicles of our own design. Fronts face -Z, wheels stand on y = 0. `wheels` can be left
out so that the same bodies serve the drivable GLB files (see vehicle_glb.py)."""
import numpy as np

from parts import *


def skin(k, P, code_of, angle=42, mirror=True):
    """Shade a grid of points [station][section] as a smooth body; code_of(i, j) gives
    (material, options) or None. Mirrored across x = 0."""
    P = np.asarray(P, float)
    S, M = P.shape[:2]
    N = np.zeros((S - 1, M - 1, 3))
    for i in range(S - 1):
        for j in range(M - 1):
            a, b, c, d = P[i, j], P[i, j + 1], P[i + 1, j + 1], P[i + 1, j]
            n = np.cross(c - a, d - b)
            l = np.linalg.norm(n)
            N[i, j] = n / l if l > 1e-9 else 0
    lim = np.cos(np.radians(angle))

    def normal(i, j, vi, vj):
        out = np.zeros(3)
        for a in (vi - 1, vi):
            for b in (vj - 1, vj):
                if 0 <= a < S - 1 and 0 <= b < M - 1 and N[a, b] @ N[i, j] > lim:
                    out = out + N[a, b]
        if vj == M - 1 and mirror:
            out = out * [0, 1, 1]
        return unit(out) if np.linalg.norm(out) > 1e-6 else N[i, j]
    for i in range(S - 1):
        for j in range(M - 1):
            got = code_of(i, j)
            if got is None or not N[i, j].any():
                continue
            code, kw = got if isinstance(got, tuple) else (got, {})
            ids = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            p = [P[q] for q in ids]
            n = [normal(i, j, *q) for q in ids]
            keep = [q for q in range(4) if np.linalg.norm(p[q] - p[q - 1]) > 1e-6]
            if len(keep) < 3:
                continue
            p, n = [p[q] for q in keep], [n[q] for q in keep]
            uv = [(q[2], -q[1] - abs(q[0]) * 0.7) for q in p]
            k.face(p, code, uv=uv, nrm=n, **kw)
            if mirror:
                f = np.array([-1.0, 1, 1])
                k.face([q * f for q in p[::-1]], code, uv=uv[::-1], nrm=[q * f for q in n[::-1]], **kw)


def wheel(k, x, z, r=0.31, w=0.20, rim="CHROME", side=1, tyre=0.62, hub=True):
    """Wheel on an axle along x; side: +1 on the right, -1 on the left."""
    n = {0: 20, 1: 12}.get(k.lod, 7)
    with k.at(x, r, z, 0.0, 0.0, -np.pi / 2 * side):
        # Local y points outward.
        o = w / 2
        ri = r * tyre
        if k.lod >= 3:
            a = np.arange(6) / 6 * 2 * np.pi
            k.face([(r * np.sin(q), o * 0.9, r * np.cos(q)) for q in a], "RUBBER", nrm=[(0, 1, 0)] * 6)
            return
        if k.lod == 2:
            k.lathe([(r, -o), (r, o), (ri, o)], n, "RUBBER")
            k.lathe([(ri, o), (0.0, o * 0.7)], n, rim)
            return
        k.lathe([(ri, -o), (r * 0.94, -o), (r, -o * 0.6), (r, o * 0.6), (r * 0.94, o), (ri, o)], n, "RUBBER")
        if k.lod < 2:
            k.lathe([(ri, o), (ri * 0.93, o * 0.55), (ri * 0.55, o * 0.35), (ri * 0.42, o * 0.72), (0.0, o * 0.8)], n, rim)
            if k.lod == 0 and hub:
                for i in range(5):
                    a = i / 5 * 2 * np.pi
                    k.lathe([(0.020, o * 0.80), (0.0, o * 0.92)], 5, "RUBBER", ri * 0.3 * np.sin(a), ri * 0.3 * np.cos(a))
        else:
            k.lathe([(ri, o), (0.0, o * 0.6)], n, rim)


def liner(k, x, z, r, yc, depth=0.36):
    """Dark wheel well seen through the arch on the +x and -x sides."""
    n = 8 if k.lod == 0 else 4
    a = np.linspace(0, np.pi, n + 1)
    for s in (-1, 1):
        ring = [(z + r * np.cos(q), yc + r * np.sin(q)) for q in a]
        for (z0, y0), (z1, y1) in zip(ring[:-1], ring[1:]):
            q = [(s * x, y0, z0), (s * (x - depth), y0, z0), (s * (x - depth), y1, z1), (s * x, y1, z1)]
            k.face(q if s > 0 else q[::-1], "RUBBER", ao=0.4)
        pts = [(s * (x - depth), y, zz) for zz, y in ring] + [(s * (x - depth), 0.12, z - r), (s * (x - depth), 0.12, z + r)]
        k.face(pts[::-1] if s > 0 else pts, "RUBBER", ao=0.4)


def stations(k, keys, axles, R):
    """z values: the shape's own keys plus wheel arches."""
    z = set(keys)
    if k.lod < 2:
        for c in axles:
            for q in np.linspace(0, np.pi, 9 if k.lod == 0 else 5):
                z.add(round(c + R * np.cos(q), 4))
            for e in (c - R, c + R):
                z.add(round(e - 0.002 * np.sign(e - c) * -1, 4))
    z = sorted(z)
    if k.lod == 0:
        out = [z[0]]
        for a, b in zip(z[:-1], z[1:]):
            n = max(int(np.ceil((b - a) / 0.32)), 1)
            out += [a + (b - a) * i / n for i in range(1, n + 1)]
        z = out
    return np.array(z)


def interp(z, table):
    t = np.array(table, float)
    return np.interp(z, t[:, 0], t[:, 1])


def ribbon(k, path, normals, w, code, lift=0.004, **kw):
    """Flat strip along a path on the body: seams, seals, mouldings."""
    p = np.asarray(path, float)
    if len(p) < 2:
        return
    n = np.array(np.broadcast_to(np.asarray(normals, float), p.shape))
    t = np.gradient(p, axis=0)
    rows = []
    for q, m, d in zip(p, n, t):
        m = unit(m)
        side = unit(np.cross(d - m * (d @ m), m)) * w / 2
        rows.append((q + m * lift - side, q + m * lift + side, m))
    for a, b in zip(rows[:-1], rows[1:]):
        q, m = [a[0], a[1], b[1], b[0]], [a[2], a[2], b[2], b[2]]
        turned = np.cross(q[1] - q[0], q[2] - q[0]) @ (a[2] + b[2]) < 0
        k.face(q[::-1] if turned else q, code, nrm=m[::-1] if turned else m, **kw)


def both(k, path, normals, w, code, **kw):
    """The same strip on the right and on the left side."""
    p, n = np.asarray(path, float), np.asarray(normals, float)
    for s in (1, -1):
        f = np.array([s, 1.0, 1.0])
        ribbon(k, p * f, n * f, w, code, **kw)


def seams(k, spec, P, Z, wr):
    """What makes a shell of sheet metal a car: seals round the windows, gaps round doors, bonnet and
    boot, mouldings, a gutter along the roof, lips round the wheel arches, seats behind the glass."""
    at = lambda z: int(np.argmin(np.abs(Z - z)))
    bright = "RUBBER" if spec.get("plain") else "CHROME"
    R = wr + 0.065
    cross = lambda i, j=6: np.concatenate([P[i, j:], P[i, j:-1][::-1] * np.array([-1.0, 1, 1])])
    # Screens: a black seal, and a bright insert on the better cars.
    for a, b in (spec["front"], spec["rear"]):
        if b > Z[-1] + 0.01:
            continue
        i0, i1 = at(a), at(b)
        d = P[i1, 8] - P[i0, 8]
        n = unit(np.array([0.0, d[2], -d[1]]))
        n = n if n[1] > 0 else -n
        tilt = unit(n + np.array([0.25, 0, 0]))
        for w, code, lift in ((0.034, "RUBBER", 0.003),) + (() if bright == "RUBBER" else ((0.011, "CHROME", 0.006),)):
            for i in (i0, i1):
                ribbon(k, cross(i), n, w, code, lift)
            both(k, P[i0:i1 + 1, 6], tilt, w, code, lift=lift)
    # Side windows.
    for a, b in spec["glass"]:
        i0, i1 = at(a), at(b)
        q = P[i0:i1 + 1]
        n = np.cross(P[i1, 4] - P[i0, 4], P[(i0 + i1) // 2, 5] - P[(i0 + i1) // 2, 4])
        n = unit(n if n[0] > 0 else -n)
        for path in (q[:, 4] + [0, 0.012, 0], q[:, 5] - [0, 0.012, 0], np.array([P[i0, 4], P[i0, 5]]), np.array([P[i1, 4], P[i1, 5]])):
            both(k, path, n, 0.024, "RUBBER", lift=0.003)
            if bright != "RUBBER":
                both(k, path, n, 0.009, "CHROME", lift=0.006)
        # Seats: a back and a head rest, a little lighter than the dark behind the glass.
        z = b - 0.22
        yb, yt = float(interp(z, spec["belt"])) + 0.03, float(interp(z, spec["top"])) - 0.09
        if b - a > 0.45 and yt - yb > 0.25:
            xb, xt = float(interp(z, spec["width"])) * 0.95, float(interp(z, spec["roof"]))
            on = lambda zz, y: np.array([xb + (xt - xb) * (y - yb) / (yt + 0.035 - yb), y, zz]) + n * 0.0025
            for shape in ([(0.17, 0.0), (0.16, 0.62), (0.10, 0.72), (-0.02, 0.72), (-0.10, 0.62), (-0.16, 0.0)], [(0.11, 0.78), (0.10, 1.0), (0.0, 1.0), (-0.02, 0.78)]):
                q = [on(z + u, yb + v * (yt - yb)) for u, v in shape]
                turned = np.cross(q[1] - q[0], q[2] - q[0]) @ n < 0
                k.face(q[::-1] if turned else q, "DARKGLASS", tint=(1.7, 1.6, 1.5), nrm=[n] * len(q))
                q = [p * np.array([-1.0, 1, 1]) for p in q]
                k.face(q if turned else q[::-1], "DARKGLASS", tint=(1.7, 1.6, 1.5), nrm=[n * np.array([-1.0, 1, 1])] * len(q))
    # Doors: gaps from the window down, and one along the sill.
    out = np.array([1.0, 0.06, 0.0])
    doors = [spec["axles"][0] + R + 0.11] + list(spec.get("doors", ()))
    low = lambda z: max([0.0] + [wr + np.sqrt(max(R * R - (z - c) ** 2, 0.0)) + 0.03 for c in spec["axles"] if abs(z - c) < R])

    def flank(z, y):
        """Point on the side of the body at a height."""
        i = at(z)
        w, yb = float(interp(z, spec["width"])), float(interp(z, spec["belt"]))
        mid = P[i, 2, 1]
        return np.array([np.interp(y, [P[i, 0, 1], P[i, 1, 1], mid, yb - 0.05, yb], [w * 0.93, w * 0.985, w, w * 0.985, w * 0.95]), y, z])
    for z in doors:
        yb = float(interp(z, spec["belt"]))
        y0 = max(P[at(z), 0, 1] + 0.09, low(z))
        if y0 < yb - 0.2:
            both(k, [flank(z, y) for y in (y0, 0.5 * (y0 + yb), yb - 0.05, yb - 0.004)], out, 0.011, "RUBBER", lift=0.002)
    if len(doors) > 1:
        y = float(P[at(0.0), 0, 1]) + 0.09
        both(k, [flank(z, y) for z in np.linspace(doors[0], doors[-1], 4) if low(z) < y], [1.0, -0.1, 0], 0.011, "RUBBER", lift=0.002)
    # Moulding along the flank, broken at the wheels.
    run = []
    for i in list(range(len(Z))) + [None]:
        y = spec.get("moulding", 0.56)
        if i is not None and low(Z[i]) < y - 0.045 and Z[0] + 0.02 < Z[i] < Z[-1] - 0.02:
            run.append(flank(Z[i], y))
        else:
            if len(run) > 1:
                both(k, run, [1.0, 0.0, 0.0], 0.030 if spec.get("plain") else 0.018, bright, lift=0.007)
            run = []
    # Bonnet and boot lid.
    f, r = spec["front"][0], spec["rear"][1]
    up = np.array([0.12, 1.0, 0.0])
    if f - Z[0] > 0.4:
        i0, i1 = at(Z[0] + 0.09), at(f - 0.07)
        both(k, P[i0:i1 + 1, 5] * [0.97, 1, 1] + [0, 0.002, 0], up, 0.011, "RUBBER", lift=0.004)
        for i, w in ((i0, 0.011), (i1, 0.045)):
            ribbon(k, cross(i, 5) * [0.97, 1, 1] + [0, 0.002, 0], [0, 1.0, 0], w, "RUBBER", 0.004)
    if Z[-1] - r > 0.35:
        i0, i1 = at(r + 0.09), at(Z[-1] - 0.04)
        both(k, P[i0:i1 + 1, 5] * [0.97, 1, 1] + [0, 0.002, 0], up, 0.011, "RUBBER", lift=0.004)
        ribbon(k, cross(i0, 5) * [0.97, 1, 1] + [0, 0.002, 0], [0, 1.0, 0], 0.011, "RUBBER", 0.004)
    # Gutter where roof and side meet.
    i0, i1 = at(spec["front"][1]), at(min(spec["rear"][0], Z[-1]))
    both(k, P[i0:i1 + 1, 5] + [0.004, 0.006, 0], [0.75, 0.65, 0], 0.016, bright, lift=0.006)
    # Lips round the wheel arches.
    for c in spec["axles"]:
        a = np.linspace(-0.12, np.pi + 0.12, 9)
        w = float(interp(c, spec["width"]))
        x = w * 0.985 + 0.007
        ring = [(R - 0.003, w * 0.93 - 0.03), (R - 0.003, x), (R + 0.022, x), (R + 0.040, w * 0.945)]
        for s in (1, -1):
            for q0, q1 in zip(a[:-1], a[1:]):
                for (r0, x0), (r1, x1) in zip(ring[:-1], ring[1:]):
                    q = [np.array([s * x0, wr + r0 * np.sin(q0), c + r0 * np.cos(q0)]), np.array([s * x1, wr + r1 * np.sin(q0), c + r1 * np.cos(q0)]),
                         np.array([s * x1, wr + r1 * np.sin(q1), c + r1 * np.cos(q1)]), np.array([s * x0, wr + r0 * np.sin(q1), c + r0 * np.cos(q1)])]
                    k.face(q if s < 0 else q[::-1], "PAINT")


def body(k, L, W, spec, paint="PAINT", glass_="DARKGLASS", wheels=True, wr=0.31, trim="RUBBER", details=True):
    """Car-like body. spec keys: top, belt, width, roof (half width at the roof) as
    (z, value) tables; axles; sill; glass: list of (z0, z1) side windows; front, rear:
    (z0, z1) of the screens."""
    R = wr + 0.065
    keys = sorted({p[0] for t in ("top", "belt", "width", "roof") for p in spec[t]} | {q for g in spec["glass"] for q in g} | set(spec["front"]) | set(spec["rear"]))
    if k.lod >= 2:
        keys = sorted({p[0] for p in spec["top"]} | set(spec["front"]) | set(spec["rear"]))
    if k.lod >= 3:
        keys = sorted({spec["top"][0][0], spec["top"][-1][0]} | set(spec["front"]) | set(spec["rear"]))
    first, last = spec["top"][0][0], spec["top"][-1][0]
    Z = stations(k, [z for z in keys if first <= z <= last], spec["axles"], R)
    sill = spec.get("sill", 0.20)
    P = []
    for z in Z:
        w, yb, yt, wt = (float(interp(z, spec[t])) for t in ("width", "belt", "top", "roof"))
        # The ends rise from the ground, so that the car clears a kerb.
        end = min(z - Z[0], 9.0 if spec.get("bed") else Z[-1] - z)
        lo = sill + 0.075 * max(1.0 - end / 0.42, 0.0) ** 1.5 if k.lod < 2 else sill
        for c in spec["axles"]:
            if abs(z - c) < R - 1e-4 and k.lod < 2:
                lo = max(lo, wr + np.sqrt(R * R - (z - c) ** 2))
        cab = yt > yb + 0.12
        yb = min(yb, yt - 0.015)
        lo = min(lo, yb - 0.12)
        mid = min(max(lo + 0.05, 0.52), yb - 0.08)
        xt = wt if cab else w * 0.86
        P.append([(w * 0.93, lo, z), (w * 0.985, min(lo + 0.08, mid), z), (w, mid, z), (w * 0.985, yb - 0.05, z), (w * 0.95, yb, z), (xt, yt - (0.055 if cab else 0.012), z), (xt * 0.90, yt - 0.012, z), (xt * 0.5, yt + 0.006, z), (0.0, yt + 0.014, z)])
    P = np.array(P)
    zm = (Z[:-1] + Z[1:]) / 2
    inside = lambda z, spans: any(a < z < b for a, b in spans)
    # Coarse levels keep the lines that carry the shape.
    lines = np.arange(9) if k.lod < 2 else np.array([0, 2, 4, 5, 8])
    P = P[:, lines]

    def code_of(i, j):
        z = zm[i]
        j = lines[j + 1] - 1
        if j == 0:
            return (trim, dict(tint=(1.5, 1.5, 1.5)))
        if j == 4 and inside(z, spec["glass"]):
            return glass_
        if j >= 6 and (inside(z, [spec["front"]]) or inside(z, [spec["rear"]])):
            return glass_
        return paint
    skin(k, P, code_of)
    # Ends.
    for i, flip in ((0, False), (-1, True)):
        q = [tuple(p) for p in P[i]]
        ring = q + [(-x, y, z) for x, y, z in q[::-1][1:]]
        k.face(ring if flip else ring[::-1], paint)
    if k.lod < 2:
        for c in spec["axles"]:
            liner(k, float(interp(c, spec["width"])) * 0.95, c, R, wr)
    if wheels:
        for c in spec["axles"]:
            x = float(interp(c, spec["width"])) - 0.13
            for s in (-1, 1):
                wheel(k, s * x, c, wr, 0.19, side=s)
    if details and k.lod < 2:
        fittings(k, spec, P, Z, L, W, sill)
    if details and k.lod == 0:
        seams(k, spec, P, Z, wr)
    return P, Z


def fittings(k, spec, P, Z, L, W, sill):
    """Bumpers, lamps, grille, plates, mirrors, door gaps and handles."""
    f, r = Z[0], Z[-1]
    wf, wb = float(interp(f, spec["width"])), float(interp(r, spec["width"]))
    yf, yr = float(interp(f, spec["top"])), float(interp(r, spec["top"]))
    by = spec.get("bumper", 0.42)
    for z, w, s in ((f, wf, -1), (r, wb, 1)):
        a, b = (z - 0.09, z + 0.03) if s < 0 else (z - 0.03, z + 0.09)
        k.box(-w * 0.97, w * 0.97, by - 0.07, by + 0.07, a, b, "RUBBER" if spec.get("plain") else "CHROME")
        if k.lod == 0:
            for q in (-1, 1):
                za, zb = (z + 0.02, z + 0.36) if s < 0 else (z - 0.36, z - 0.02)
                k.box(min(q * w * 0.97, q * w * 0.99), max(q * w * 0.97, q * w * 1.015), by - 0.06, by + 0.06, za, zb, "RUBBER" if spec.get("plain") else "CHROME")
    # Front: grille and lamps.
    gy0, gy1 = by + 0.09, yf - 0.07
    k.box(-wf * 0.56, wf * 0.56, gy0, gy1, f - 0.012, f, "RUBBER", skip="f")
    if k.lod == 0:
        n = max(int((gy1 - gy0) / 0.042), 2)
        for i in range(n):
            y = gy0 + 0.012 + i * (gy1 - gy0 - 0.02) / n
            k.box(-wf * 0.55, wf * 0.55, y, y + 0.012, f - 0.026, f - 0.01, "CHROME", skip="flr")
    for s in (-1, 1):
        x = s * wf * 0.74
        rr = min((gy1 - gy0) * 0.62, 0.105)
        cy = (gy0 + gy1) / 2 + 0.01
        n = 14 if k.lod == 0 else 7
        with k.at(x, cy, f, 0, -np.pi / 2, 0):
            k.lathe([(rr * 1.18, 0.0), (rr * 1.18, 0.022), (rr, 0.03)], n, "CHROME")
            k.lathe([(rr, 0.018), (rr * 0.6, 0.034), (0.0, 0.04)], n, "GLASS", tint=(0.05, 0.05, 0.0), par=9)
        k.box(x - 0.07, x + 0.07, by + 0.085, by + 0.12, f - 0.02, f, "tiles", skip="f", tint=(1.6, 0.9, 0.35))
        # Rear lamps.
        xr = s * wb * 0.80
        k.box(xr - 0.09, xr + 0.09, yr - 0.24, yr - 0.09, r, r + 0.02, "paint_metal", skip="k", tint=(0.42, 0.02, 0.02))
        if k.lod == 0:
            k.box(xr - 0.09, xr + 0.09, yr - 0.29, yr - 0.245, r, r + 0.018, "paint_metal", skip="k", tint=(0.7, 0.7, 0.65))
    for z, s in ((f - 0.093, -1), (r + 0.093, 1)):
        w, h = 0.26, 0.065
        y = by
        q = [(w, y - h, z), (-w, y - h, z), (-w, y + h, z), (w, y + h, z)] if s < 0 else [(-w, y - h, z), (w, y - h, z), (w, y + h, z), (-w, y + h, z)]
        k.face(q, "PLATE", uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    # Mirrors, handles, gaps between doors.
    za = spec["front"][1]
    for s in (-1, 1):
        x = float(interp(za, spec["width"])) * 0.97
        yb = float(interp(za, spec["belt"]))
        if k.lod:
            k.box(min(s * x, s * (x + 0.17)), max(s * x, s * (x + 0.17)), yb + 0.02, yb + 0.14, za - 0.28, za - 0.20, "RUBBER")
        else:
            k.beam((s * (x - 0.03), yb + 0.05, za - 0.21), (s * (x + 0.06), yb + 0.07, za - 0.22), 0.05, 0.03, "RUBBER", caps=False)
            back = [(s * (x + a), yb + 0.08 + b, za - 0.185) for a, b in ((0.02, -0.055), (0.17, -0.055), (0.185, -0.03), (0.185, 0.035), (0.165, 0.06), (0.02, 0.06))]
            front = [(s * (x + 0.10) + (p[0] - s * (x + 0.10)) * 0.7, yb + 0.08 + (p[1] - yb - 0.08) * 0.7, za - 0.275) for p in back]
            for a in range(6):
                b = (a + 1) % 6
                q = [back[a], front[a], front[b], back[b]]
                k.face(q if s > 0 else q[::-1], "PAINT")
            k.face(front[::-1] if s > 0 else front, "PAINT")
            k.face(back if s > 0 else back[::-1], "RUBBER")
            glass = [(s * (x + 0.10) + (p[0] - s * (x + 0.10)) * 0.86, yb + 0.08 + (p[1] - yb - 0.08) * 0.86, za - 0.183) for p in back]
            k.face(glass if s > 0 else glass[::-1], "CHROME")
        if k.lod == 0:
            for zd in spec.get("doors", ()):
                ybb = float(interp(zd, spec["belt"]))
                hx = float(interp(zd - 0.16, spec["width"])) * 0.99
                k.box(min(s * hx, s * (hx + 0.028)), max(s * hx, s * (hx + 0.028)), ybb - 0.13, ybb - 0.10, zd - 0.20, zd - 0.06, "CHROME", skip="")
    if k.lod == 0:
        zc, yc = spec["front"][0], float(interp(spec["front"][0], spec["belt"]))
        for x in (-0.45, 0.12):
            k.beam((x, yc + 0.06, zc + 0.03), (x + 0.42, yc + 0.18, zc + 0.16), 0.014, 0.014, "RUBBER", caps=False)
        for s in (-0.45, 0.45):
            k.tube([(s, 0.24, r - 0.3), (s, 0.24, r + 0.05)], 0.022, 6, "rust") if s > 0 else None


def car_a(k, wheels=True, paint="PAINT", glass_="DARKGLASS", details=True):
    """Four-door saloon."""
    spec = dict(top=[(-2.16, 0.70), (-2.05, 0.77), (-1.15, 0.90), (-0.98, 0.92), (-0.32, 1.38), (0.10, 1.42), (0.72, 1.40), (1.32, 0.98), (1.45, 0.95), (2.06, 0.90), (2.16, 0.84)],
                belt=[(-2.16, 0.68), (-2.05, 0.75), (-0.98, 0.88), (1.40, 0.93), (2.06, 0.88), (2.16, 0.82)], width=[(-2.16, 0.68), (-2.08, 0.77), (-1.8, 0.83), (-0.8, 0.86), (1.0, 0.86), (1.9, 0.82), (2.10, 0.76), (2.16, 0.70)],
                roof=[(-0.98, 0.72), (-0.32, 0.60), (0.72, 0.60), (1.32, 0.68)], axles=(-1.36, 1.28), front=(-0.98, -0.32), rear=(0.72, 1.32), glass=[(-0.56, 0.12), (0.18, 0.80)], doors=(0.15, 0.98))
    body(k, 4.32, 1.72, spec, paint, glass_, wheels, details=details)


def car_b(k, wheels=True, details=True):
    """Small hatchback."""
    spec = dict(top=[(-1.85, 0.72), (-1.74, 0.80), (-1.06, 0.92), (-0.92, 0.94), (-0.30, 1.42), (0.15, 1.46), (1.25, 1.42), (1.70, 0.96), (1.80, 0.90), (1.85, 0.84)], belt=[(-1.85, 0.70), (-0.92, 0.90), (1.70, 0.94), (1.85, 0.82)],
                width=[(-1.85, 0.66), (-1.76, 0.75), (-1.45, 0.80), (-0.6, 0.83), (1.0, 0.83), (1.7, 0.78), (1.85, 0.70)], roof=[(-0.92, 0.70), (-0.30, 0.58), (1.25, 0.58), (1.70, 0.68)], axles=(-1.18, 1.14), front=(-0.92, -0.30),
                rear=(1.25, 1.70), glass=[(-0.52, 0.30), (0.38, 1.10)], doors=(0.34,), plain=True, bumper=0.44)
    body(k, 3.7, 1.66, spec, wheels=wheels, wr=0.29, details=details)


def car_c(k, wheels=True, details=True):
    """Estate car with a roof rack."""
    spec = dict(top=[(-2.24, 0.72), (-2.12, 0.79), (-1.18, 0.93), (-1.0, 0.95), (-0.36, 1.43), (0.10, 1.47), (1.80, 1.44), (2.10, 0.98), (2.20, 0.90), (2.24, 0.84)], belt=[(-2.24, 0.70), (-1.0, 0.91), (2.10, 0.95), (2.24, 0.82)],
                width=[(-2.24, 0.70), (-2.14, 0.79), (-1.8, 0.85), (-0.6, 0.875), (1.4, 0.875), (2.1, 0.82), (2.24, 0.74)], roof=[(-1.0, 0.74), (-0.36, 0.62), (1.80, 0.62), (2.10, 0.72)], axles=(-1.40, 1.36), front=(-1.0, -0.36), rear=(1.80, 2.10),
                glass=[(-0.60, 0.10), (0.16, 0.82), (0.90, 1.72)], doors=(0.13, 0.96))
    body(k, 4.48, 1.75, spec, wheels=wheels, wr=0.315, details=details)
    if k.lod < 2 and details:
        for s in (-1, 1):
            k.beam((s * 0.52, 1.54, -0.1), (s * 0.52, 1.54, 1.6), 0.03, 0.03, "CHROME")
            for z in (0.0, 0.75, 1.5):
                k.beam((s * 0.52, 1.44, z), (s * 0.52, 1.55, z), 0.025, 0.025, "CHROME", up=np.array([0, 0, 1.0]))
        for z in (0.15, 0.6, 1.05, 1.5):
            k.beam((-0.52, 1.555, z), (0.52, 1.555, z), 0.03, 0.02, "CHROME")


def pickup(k, wheels=True):
    spec = dict(top=[(-2.42, 0.86), (-2.30, 0.95), (-1.20, 1.08), (-1.04, 1.10), (-0.52, 1.66), (-0.20, 1.70), (0.30, 1.69), (0.42, 1.10), (0.45, 1.08)], belt=[(-2.42, 0.84), (-1.04, 1.05), (0.45, 1.07)],
                width=[(-2.42, 0.72), (-2.32, 0.82), (-2.0, 0.88), (-0.6, 0.91), (0.45, 0.91)], roof=[(-1.04, 0.80), (-0.52, 0.68), (0.30, 0.68), (0.42, 0.80)], axles=(-1.55,), front=(-1.04, -0.52), rear=(0.30, 0.42), glass=[(-0.72, 0.18)], sill=0.34, doors=(0.24,), bumper=0.55, moulding=0.74, bed=True)
    wr = 0.37
    P, Z = body(k, 4.9, 1.84, spec, wheels=False, wr=wr, details=False)
    # Load bed.
    x, z0, z1, y0, y1 = 0.91, 0.50, 2.42, 0.62, 1.06
    R, c = wr + 0.07, 1.42
    for s in (-1, 1):
        a, b = ((-x, z0), (-x, z1)) if s < 0 else ((x, z1), (x, z0))
        with k.on_wall(a, b, 0.0) as L:
            u = (c - z0) if s < 0 else (z1 - c)
            if k.lod < 2:
                q = np.linspace(np.pi, 0, 9 if k.lod == 0 else 5)
                arch = [(u + R * np.cos(t), max(wr + R * np.sin(t), 0.36)) for t in q]
                k.face([(0, 0.36, 0), arch[0] + (0,), (arch[0][0], y1, 0), (0, y1, 0)], "PAINT")
                k.face([arch[-1] + (0,), (L, 0.36, 0), (L, y1, 0), (arch[-1][0], y1, 0)], "PAINT")
                for m, n in zip(arch[:-1], arch[1:]):
                    k.face([(m[0], m[1], 0), (n[0], n[1], 0), (n[0], y1, 0), (m[0], y1, 0)], "PAINT")
            else:
                k.rect(0, L, 0.36, y1, 0, "PAINT")
            k.box(0, L, y1 - 0.02, y1 + 0.02, -0.09, 0.01, "PAINT", skip="b")
            k.face([(L, y0, -0.08), (0, y0, -0.08), (0, y1, -0.08), (L, y1, -0.08)], "PAINT", ao=0.7, tint=(0.8, 0.8, 0.8))
    k.face([(-x + 0.08, y0, z1), (x - 0.08, y0, z1), (x - 0.08, y0, z0), (-x + 0.08, y0, z0)], "RUBBER", ao=0.7, tint=(2, 2, 2))
    k.box(-x, x, 0.42, y1, z1 - 0.05, z1, "PAINT")
    k.face([(-x, 0.36, z0), (x, 0.36, z0), (x, y1, z0), (-x, y1, z0)], "PAINT", ao=0.7)
    if k.lod < 2:
        liner(k, 0.88, c, R, wr)
        full = dict(spec, width=spec["width"] + [(2.42, 0.91)], top=spec["top"] + [(2.42, 1.06)], belt=spec["belt"] + [(2.42, 1.06)])
        fittings(k, full, P, np.array([Z[0], z1]), 4.9, 1.84, 0.34)
    if k.lod == 0:
        seams(k, spec, P, Z, wr)
    if wheels:
        for zc in (-1.55, c):
            for s in (-1, 1):
                wheel(k, s * 0.76, zc, wr, 0.23, side=s, rim="galvanised")


def van(k, wheels=True):
    spec = dict(top=[(-2.42, 0.86), (-2.30, 0.98), (-1.86, 1.12), (-1.74, 1.16), (-1.02, 2.04), (-0.60, 2.14), (2.34, 2.12), (2.42, 2.02)], belt=[(-2.42, 0.84), (-1.74, 1.10), (2.42, 1.14)],
                width=[(-2.42, 0.76), (-2.32, 0.87), (-2.0, 0.93), (-1.0, 0.95), (2.3, 0.95), (2.42, 0.90)], roof=[(-1.74, 0.86), (-1.02, 0.80), (2.42, 0.82)], axles=(-1.60, 1.42), front=(-1.74, -1.02), rear=(9.0, 9.1), glass=[(-1.32, -0.48)], sill=0.28,
                doors=(-0.42, 1.0), plain=True, bumper=0.48)
    P, Z = body(k, 4.84, 1.9, spec, wheels=wheels, wr=0.34)
    if k.lod < 2:
        for s in (-1, 1):
            q = [(s * 0.42 - 0.30, 1.28, 2.43), (s * 0.42 + 0.30, 1.28, 2.43), (s * 0.42 + 0.27, 1.82, 2.43), (s * 0.42 - 0.27, 1.82, 2.43)]
            k.face(q, "DARKGLASS")
        k.box(-0.006, 0.006, 0.5, 2.05, 2.41, 2.432, "RUBBER", skip="k")


def box_wheels(k, axles, x, r, w=0.26, twin=(), rim="galvanised"):
    for z in axles:
        for s in (-1, 1):
            wheel(k, s * x, z, r, w, rim, s, 0.60)
            if z in twin and k.lod < 2:
                wheel(k, s * (x - w - 0.04), z, r, w, rim, s, 0.60, False)


def truck(k, wheels=True):
    """Flat-bed lorry with stake sides."""
    spec = dict(top=[(-3.62, 1.12), (-3.52, 1.24), (-2.86, 1.42), (-2.74, 1.46), (-2.28, 2.22), (-2.0, 2.28), (-1.42, 2.26), (-1.34, 1.52), (-1.30, 1.50)], belt=[(-3.62, 1.10), (-2.74, 1.40), (-1.30, 1.48)],
                width=[(-3.62, 0.82), (-3.50, 0.95), (-3.0, 1.03), (-1.30, 1.05)], roof=[(-2.74, 0.94), (-2.28, 0.82), (-1.42, 0.82), (-1.34, 0.94)], axles=(-2.62,), front=(-2.74, -2.28), rear=(-1.42, -1.34), glass=[(-2.46, -1.52)], sill=0.46, doors=(-1.46,), bumper=0.62)
    P, Z = body(k, 7.4, 2.3, spec, wheels=False, wr=0.45, details=False)
    if k.lod < 2:
        full = dict(spec, width=spec["width"] + [(3.7, 1.1)], top=spec["top"] + [(3.7, 1.0)], belt=spec["belt"] + [(3.7, 1.0)])
        fittings(k, full, P, np.array([Z[0], 3.72]), 7.4, 2.3, 0.46)
    for x in (-0.42, 0.42):
        k.box(x - 0.05, x + 0.05, 0.62, 0.86, -3.2, 3.6, "RUBBER", tint=(2, 2, 2))
    k.box(-1.15, 1.15, 0.98, 1.12, -1.15, 3.72, "planks")
    if k.lod < 3:
        for z in (-0.6, 0.8, 2.2, 3.4):
            k.box(-1.0, 1.0, 0.86, 0.98, z - 0.05, z + 0.05, "RUBBER", tint=(2, 2, 2))
        k.box(-1.15, 1.15, 1.12, 2.05, -1.15, -1.08, "planks")
        for s in (-1, 1):
            for z in np.linspace(-0.95, 3.6, 5):
                k.box(min(s * 1.10, s * 1.15), max(s * 1.10, s * 1.15), 1.12, 1.85, z - 0.04, z + 0.04, "timber", skip="b")
            for y in (1.20, 1.45, 1.70) if k.lod < 2 else (1.45,):
                h = 0.17 if k.lod < 2 else 0.6
                k.box(min(s * 1.07, s * 1.10), max(s * 1.07, s * 1.10), y - (0 if k.lod < 2 else 0.25), y + h - (0 if k.lod < 2 else 0.0), -1.08, 3.7, "planks")
        for y in (1.20, 1.45, 1.70) if k.lod < 2 else (1.45,):
            k.box(-1.08, 1.08, y - (0 if k.lod < 2 else 0.25), y + 0.17, 3.67, 3.70, "planks")
        k.box(-1.02, -0.60, 0.5, 0.86, -0.7, 0.5, "PAINT")
    if k.lod < 2:
        liner(k, 1.0, -2.62, 0.515, 0.45)
    if wheels:
        box_wheels(k, (-2.62, 2.0), 0.90, 0.45, 0.24, (2.0,))


def bus(k, wheels=True):
    """Country bus, rounded and high-windowed."""
    w, H, L0, L1 = 1.2, 2.92, -4.7, 4.7
    y0, yb, yw = 0.36, 1.42, 2.34
    n = {0: 7, 1: 4}.get(k.lod, 2)
    zs = [L0, L0 + 0.10, L0 + 0.42] + ([] if k.lod >= 2 else [-3.4 + R * 1.0 for R in ()]) + [L1 - 0.42, L1 - 0.10, L1]
    axles, R = (-3.0, 2.7), 0.56
    Z = stations(k, zs + [-3.95, -2.9, -1.85, -0.8, 0.25, 1.3, 2.35, 3.4, 4.2], axles, R)
    P = []
    for z in Z:
        e = min(z - L0, L1 - z)
        f = np.clip(e / 0.42, 0, 1)
        b = np.sqrt(1 - (1 - f) ** 2) if f < 1 else 1.0
        ww, hh = w * (0.80 + 0.20 * b), y0 + (H - y0) * (0.90 + 0.10 * b)
        lo = y0
        for c in axles:
            if abs(z - c) < R - 1e-4 and k.lod < 2:
                lo = max(lo, 0.48 + np.sqrt(R * R - (z - c) ** 2))
        P.append([(ww * 0.97, lo, z), (ww, max(lo + 0.06, 0.9), z), (ww, yb - 0.10, z), (ww, yb, z), (ww * 0.965, yw, z), (ww * 0.93, hh - 0.30, z), (ww * 0.78, hh - 0.10, z), (ww * 0.4, hh - 0.01, z), (0, hh, z)])
    P = np.array(P)
    zm = (Z[:-1] + Z[1:]) / 2
    bay_ = lambda z: -3.95 < z < 4.2

    def code_of(i, j):
        if j == 3 and bay_(zm[i]):
            return "DARKGLASS"
        if j == 2 or j == 0:
            return ("PAINT", dict(tint=(0.6, 0.6, 0.6)))
        if j >= 4:
            return ("paint_metal", dict(tint=(0.72, 0.68, 0.56)))
        return "PAINT"
    skin(k, P, code_of)
    for i, flip in ((0, False), (-1, True)):
        q = [tuple(p) for p in P[i]]
        ring = q + [(-x, y, z) for x, y, z in q[::-1][1:]]
        k.face(ring if flip else ring[::-1], "PAINT")
    if k.lod < 2:
        for z in (-3.95, -2.9, -1.85, -0.8, 0.25, 1.3, 2.35, 3.4, 4.2):
            for s in (-1, 1):
                k.beam((s * 1.203, yb, z), (s * 1.162, yw, z), 0.09, 0.012, "PAINT", up=np.array([1.0, 0, 0]), caps=False)
        zf = L0 - 0.012
        for s in (-1, 1):
            k.box(min(s * 0.05, s * 0.88), max(s * 0.05, s * 0.88), 1.35, 2.2, zf, L0, "DARKGLASS", skip="f")
            for c, z in ((-1, L0), (1, L1)):
                q = 0.09 if c < 0 else 0.07
                with k.at(s * 0.72, 0.82, z, 0, -np.pi / 2 if c < 0 else np.pi / 2, 0):
                    k.lathe([(q * 1.2, 0.0), (q * 1.2, 0.02), (q, 0.03), (0.0, 0.04)], 12 if k.lod == 0 else 6, ["CHROME", "CHROME", "GLASS" if c < 0 else "paint_metal"], tint=(0.05, 0.05, 0.0) if c < 0 else (0.4, 0.02, 0.02), par=9)
        k.box(-0.72, 0.72, 1.35, 2.15, L1, L1 + 0.012, "DARKGLASS", skip="k")
        k.box(-0.6, 0.6, 2.32, 2.60, L0 - 0.02, L0 + 0.02, "RUBBER", skip="f")
        k.face([(0.52, 2.33, L0 - 0.025), (-0.52, 2.33, L0 - 0.025), (-0.52, 2.59, L0 - 0.025), (0.52, 2.59, L0 - 0.025)], "SIGN", uv=[(0, 1), (1, 1), (1, 0), (0, 0)], par=48)
        for z in (L0 - 0.06, L1 + 0.02):
            k.box(-0.95, 0.95, 0.40, 0.58, z, z + 0.05, "CHROME")
        k.box(-1.215, -1.2, 0.55, 2.3, -4.05, -3.55 + 0.0, "DARKGLASS", skip="r") if False else None
        k.box(1.2, 1.212, 0.5, 2.3, -4.2 + 0.05, -3.62 + 0.05 - 0.02, "RUBBER", skip="l") if k.lod == 0 else None
        for c in axles:
            liner(k, 1.14, c, R, 0.48)
    if wheels:
        box_wheels(k, axles, 1.02, 0.48, 0.26, (2.7,))


def tractor(k, wheels=True):
    """Old farm tractor."""
    p = dict(code="PAINT")
    k.box(-0.24, 0.24, 0.70, 1.02, -1.35, 0.1, "RUBBER", tint=(2, 2, 2))
    n = 10 if k.lod == 0 else 5
    a = np.linspace(0, np.pi / 2, n // 2 + 1)
    prof = [(0.28, 0.95), (0.29, 1.20)] + [(0.27 * np.cos(q) + 0.02, 1.20 + 0.16 * np.sin(q)) for q in a[1:-1]] + [(0.0, 1.37)]
    skin(k, [[(x, y, z) for x, y in prof] for z in (-1.42, -1.3, -0.6, 0.1)], lambda i, j: "PAINT")
    k.box(-0.27, 0.27, 0.80, 1.32, -1.44, -1.40, "RUBBER")
    k.box(-0.30, 0.30, 0.95, 1.34, 0.08, 0.16, "PAINT")
    k.box(-0.34, 0.34, 0.45, 0.95, 0.1, 1.05, "RUBBER", tint=(2, 2, 2))
    if k.lod < 3:
        # Mudguards.
        for s in (-1, 1):
            q = np.linspace(0.05 * np.pi, 0.85 * np.pi, 7 if k.lod == 0 else 4)
            ring = [(0.62 + 0.82 * np.cos(t), 0.72 + 0.82 * np.sin(t)) for t in q]
            for (z0, y0), (z1, y1) in zip(ring[:-1], ring[1:]):
                x0, x1 = s * 0.42, s * 0.86
                f = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z1), (x0, y1, z1)]
                k.face(f if s < 0 else f[::-1], "PAINT")
                k.face([(u, v - 0.012, w) for u, v, w in (f if s > 0 else f[::-1])], "PAINT", ao=0.5)
        k.box(-0.24, 0.24, 1.02, 1.08, 0.55, 0.95, "RUBBER")
        k.box(-0.24, 0.24, 1.08, 1.38, 0.90, 0.96, "RUBBER")
        k.beam((0, 1.05, 0.12), (0, 1.42, 0.36), 0.03, 0.03, "RUBBER")
        t = np.linspace(0, 2 * np.pi, 13 if k.lod == 0 else 7)
        c, u, v = np.array([0, 1.43, 0.37]), np.array([1.0, 0, 0]), unit(np.array([0, 0.55, 0.83]) * [1, 1, 1])
        w = np.array([0, 0.83, -0.55]) * -1
        k.tube([c + u * 0.19 * np.cos(q) + np.array([0, 0.55, 0.83]) * 0.19 * np.sin(q) for q in t], 0.014, 5, "RUBBER")
        k.tube([(0.16, 1.3, -0.85), (0.16, 2.05, -0.85)], 0.032, 7, "rust")
        k.beam((-0.55, 0.62, -1.05), (0.55, 0.62, -1.05), 0.08, 0.10, "RUBBER", tint=(2, 2, 2))
        for s in (-1, 1):
            with k.at(s * 0.40, 1.12, -1.28, 0, -np.pi / 2, 0):
                k.lathe([(0.02, -0.08), (0.085, 0.0), (0.085, 0.02), (0.0, 0.03)], 10 if k.lod == 0 else 6, ["PAINT", "CHROME", "GLASS"], tint=(0.05, 0.05, 0.0), par=9)
            k.box(min(s * 0.3, s * 0.62), max(s * 0.3, s * 0.62), 0.55, 0.59, -0.1, 0.35, "RUBBER", tint=(2, 2, 2))
    if wheels:
        for s in (-1, 1):
            wheel(k, s * 0.64, 0.62, 0.72, 0.36, "paint_metal", s, 0.58)
            wheel(k, s * 0.62, -1.05, 0.38, 0.18, "paint_metal", s, 0.60)
            if k.lod == 0:
                for i in range(18):
                    q = i / 18 * 2 * np.pi
                    d = np.array([0, np.cos(q), np.sin(q)])
                    e = np.array([0, -np.sin(q), np.cos(q)])
                    c = np.array([s * 0.64, 0.72, 0.62]) + d * 0.735
                    k.beam(c + [-0.16, 0, 0] - e * 0.05, c + [0.0, 0, 0] + e * 0.05, 0.035, 0.05, "RUBBER", up=d)
                    k.beam(c + [0.16, 0, 0] - e * 0.05, c + [0.0, 0, 0] + e * 0.05, 0.035, 0.05, "RUBBER", up=d)


def trailer(k, wheels=True):
    """Farm trailer with drop sides and a drawbar."""
    k.box(-1.0, 1.0, 0.82, 0.92, -1.8, 1.9, "planks")
    for x in (-0.5, 0.5):
        k.box(x - 0.05, x + 0.05, 0.62, 0.82, -1.8, 1.9, "rust")
    for a, b, c, d in ((-1.0, -0.95, -1.8, 1.9), (0.95, 1.0, -1.8, 1.9)):
        k.box(a, b, 0.92, 1.38, c, d, "PAINT" if k.lod else "planks")
    k.box(-0.95, 0.95, 0.92, 1.38, -1.8, -1.75, "planks")
    k.box(-0.95, 0.95, 0.92, 1.38, 1.85, 1.9, "planks")
    if k.lod < 2:
        for z in (-1.75, -0.55, 0.65, 1.85):
            for s in (-1, 1):
                k.box(min(s * 1.0, s * 1.05), max(s * 1.0, s * 1.05), 0.8, 1.4, z - 0.04, z + 0.04, "rust")
    for s in (-1, 1):
        k.beam((s * 0.5, 0.7, -1.8), (0, 0.55, -3.1), 0.08, 0.1, "rust")
    k.tube([(0, 0.55, -3.05), (0, 0.55, -3.3)], 0.05, 6, "rust")
    k.beam((0.12, 0.0, -2.9), (0.12, 0.7, -2.9), 0.05, 0.05, "rust", up=np.array([0, 0, 1.0]))
    if wheels:
        for s in (-1, 1):
            wheel(k, s * 0.86, 0.3, 0.38, 0.22, "rust", s, 0.6)


def car_wreck(k):
    """Burnt-out saloon on its rims."""
    with k.at(0, -0.10, 0, 0, 0.02, 0.03):
        car_a(k, wheels=False, paint="rust", glass_="SOOT", details=False)
    for z in (-1.36, 1.28):
        for s in (-1, 1):
            with k.at(s * 0.73, 0.18, z, 0, 0, -np.pi / 2 * s):
                k.lathe([(0.19, -0.08), (0.2, 0.0), (0.19, 0.08), (0.12, 0.05), (0.0, 0.05)], 12 if k.lod == 0 else 7, "rust")
    if k.lod < 2:
        k.box(-0.55, 0.55, 0.45, 0.8, -0.3, 0.2, "rust")


def bogie(k, z, r=0.42):
    for s in (-1, 1):
        k.box(s * 0.80 - 0.05, s * 0.80 + 0.05, 0.38, 0.72, z - 1.0, z + 1.0, "RUBBER", tint=(1.6, 1.5, 1.4))
        for dz in (-0.62, 0.62):
            with k.at(s * 0.72, r + 0.16, z + dz, 0, 0, -np.pi / 2 * s):
                k.lathe([(r, -0.05), (r, 0.03), (r * 0.8, 0.05), (r * 0.3, 0.02), (0.0, 0.08)], 14 if k.lod == 0 else 7, "rust")


def underframe(k, L):
    k.box(-1.15, 1.15, 0.92, 1.10, -L / 2, L / 2, "RUBBER", tint=(1.8, 1.7, 1.6))
    if k.lod < 3:
        for z in (-L / 2 + 1.6, L / 2 - 1.6):
            bogie(k, z)
        for s in (-1, 1):
            for x in (-0.86, 0.86):
                with k.at(x, 1.0, s * L / 2, 0 if s > 0 else np.pi, np.pi / 2, 0):
                    k.lathe([(0.07, 0.0), (0.07, 0.4), (0.2, 0.4), (0.2, 0.44), (0.0, 0.46)], 10 if k.lod == 0 else 6, "rust")
            k.box(-0.08, 0.08, 0.95, 1.1, s * L / 2 - 0.02 if s > 0 else s * L / 2 - 0.35, s * L / 2 + 0.35 if s > 0 else s * L / 2 + 0.02, "rust")


def wagon_flat(k):
    underframe(k, 9.0)
    k.box(-1.3, 1.3, 1.10, 1.18, -4.5, 4.5, "planks")
    for i, z in enumerate((-2.6, 0.2, 2.4)):
        for j in range(3):
            k.lathe([(0.0, 0.0)], 3, "rust") if False else None
        with k.at(0, 1.18, z):
            n = 12 if k.lod == 0 else 7
            for x in (-0.62, 0.62):
                with k.at(x, 0.42, -0.95, 0, np.pi / 2, 0):
                    k.lathe([(0.24, 0.0), (0.42, 0.0), (0.42, 1.9), (0.24, 1.9), (0.24, 0.0)], n, "rust")


def wagon_open(k):
    underframe(k, 9.0)
    x, y0, y1 = 1.35, 1.10, 2.45
    for a, b in (((x, -4.5), (-x, -4.5)), ((-x, -4.5), (-x, 4.5)), ((-x, 4.5), (x, 4.5)), ((x, 4.5), (x, -4.5))):
        with k.on_wall(a, b, 0.0) as L:
            k.rect(0, L, y0, y1, 0, "PAINT" if False else "rust", tint=(0.9, 0.85, 0.8))
            k.face([(L, y0, -0.06), (0, y0, -0.06), (0, y1, -0.06), (L, y1, -0.06)], "rust", ao=0.6)
            k.box(-0.03, L + 0.03, y1, y1 + 0.1, -0.09, 0.05, "rust")
            if k.lod < 2:
                n = max(int(L / 1.12), 2)
                for i in range(n + 1):
                    c = min(max(L * i / n, 0.05), L - 0.05)
                    k.box(c - 0.05, c + 0.05, y0, y1, 0, 0.09, "rust", skip="kb")
    # Coal inside.
    rng = np.random.default_rng(8)
    m = 9 if k.lod == 0 else 4
    X, Z = np.linspace(-x + 0.06, x - 0.06, 4), np.linspace(-4.44, 4.44, m + 1)
    Y = 2.0 + 0.36 * np.array([[np.sin(np.pi * i / 3) * (0.7 + 0.3 * np.cos(j * 1.7)) for j in range(m + 1)] for i in range(4)])
    for i in range(3):
        for j in range(m):
            k.face([(X[i], Y[i, j + 1], Z[j + 1]), (X[i + 1], Y[i + 1, j + 1], Z[j + 1]), (X[i + 1], Y[i + 1, j], Z[j]), (X[i], Y[i, j], Z[j])], "coal")


def wagon_tank(k):
    underframe(k, 9.0)
    n = {0: 24, 1: 14}.get(k.lod, 8)
    with k.at(0, 2.28, 0, 0, np.pi / 2, 0):
        k.lathe([(0.0, -4.3), (0.7, -4.2), (1.08, -3.95), (1.18, -3.7), (1.18, 3.7), (1.08, 3.95), (0.7, 4.2), (0.0, 4.3)], n, "PAINT")
        if k.lod < 2:
            for y in (-3.5, -1.2, 1.2, 3.5):
                k.lathe([(1.18, y - 0.04), (1.205, y), (1.18, y + 0.04)], n, "PAINT", tint=(0.8, 0.8, 0.8))
    k.lathe([(0.42, 3.3), (0.42, 3.72), (0.48, 3.72), (0.48, 3.8), (0.0, 3.85)], 12 if k.lod == 0 else 7, "PAINT")
    if k.lod < 2:
        for s in (-1, 1):
            for z in (-3.0, 3.0):
                k.beam((s * 0.9, 1.1, z), (s * 0.8, 1.6, z), 0.3, 0.3, "RUBBER", up=np.array([0, 0, 1.0]), tint=(1.8, 1.7, 1.6))
        k.box(-0.8, 0.8, 3.46, 3.5, -1.2, 1.2, "galvanised")
        for x in (1.24,):
            for g in (-0.2, 0.2):
                k.beam((x, 1.1, g), (x * 0.72, 3.46, g), 0.04, 0.04, "rust", up=np.array([1.0, 0, 0]))
            for i in range(7):
                f = (i + 0.5) / 7
                k.beam((x * (1 - 0.28 * f), 1.1 + 2.36 * f, -0.2), (x * (1 - 0.28 * f), 1.1 + 2.36 * f, 0.2), 0.03, 0.03, "rust")


ALL = dict(car_a=car_a, car_b=car_b, car_c=car_c, pickup=pickup, van=van, truck=truck, bus=bus, tractor=tractor, trailer=trailer, car_wreck=car_wreck, wagon_flat=wagon_flat, wagon_open=wagon_open, wagon_tank=wagon_tank)
OPTIONS = {}
