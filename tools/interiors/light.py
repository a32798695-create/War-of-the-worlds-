"""How much daylight and how much lamplight reaches every spot of a house, worked out once by casting rays.

Four numbers for each texel of the walls and each corner of the furniture: daylight (1 = under the open sky), the
main lamps of the room, its small lamps, and the main lamps of a room it is open to. The game multiplies them by
what the weather, the hour and the switches say."""
import numpy as np
from numba import njit, prange

import finishes
from kernel import _tree

SIZE = 512
RANGE = 2.0                 # what 255 stands for, stored as a fourth root: dark corners need fine steps
_grey = np.zeros(256)
for _n, _i in finishes.CODE.items():
    _grey[_i] = finishes.GREY[_n]


@njit(cache=True)
def shoot(tree, O, E, F, o, d, far):
    """Nearest hit along a ray: way, triangle and place on it."""
    box, node, order = tree
    i0 = 1.0 / (d[0] if abs(d[0]) > 1e-12 else 1e-12)
    i1 = 1.0 / (d[1] if abs(d[1]) > 1e-12 else 1e-12)
    i2 = 1.0 / (d[2] if abs(d[2]) > 1e-12 else 1e-12)
    stack = np.zeros(96, np.int64)
    top, best, bu, bv = 1, -1, 0.0, 0.0
    while top > 0:
        top -= 1
        me = stack[top]
        u, v = (box[me, 0] - o[0]) * i0, (box[me, 3] - o[0]) * i0
        t0, t1 = min(u, v), max(u, v)
        u, v = (box[me, 1] - o[1]) * i1, (box[me, 4] - o[1]) * i1
        t0, t1 = max(t0, min(u, v)), min(t1, max(u, v))
        u, v = (box[me, 2] - o[2]) * i2, (box[me, 5] - o[2]) * i2
        t0, t1 = max(t0, min(u, v)), min(t1, max(u, v))
        if t0 > t1 or t1 < 0.0 or t0 > far:
            continue
        if node[me, 1] == 0:
            stack[top], stack[top + 1] = node[me, 0], node[me, 0] + 1
            top += 2
            continue
        for k in range(node[me, 0], node[me, 0] + node[me, 1]):
            i = order[k]
            e0, e1, e2, f0, f1, f2 = E[i, 0], E[i, 1], E[i, 2], F[i, 0], F[i, 1], F[i, 2]
            p0, p1, p2 = d[1] * f2 - d[2] * f1, d[2] * f0 - d[0] * f2, d[0] * f1 - d[1] * f0
            det = e0 * p0 + e1 * p1 + e2 * p2
            if abs(det) < 1e-14:
                continue
            s0, s1, s2 = o[0] - O[i, 0], o[1] - O[i, 1], o[2] - O[i, 2]
            u = (s0 * p0 + s1 * p1 + s2 * p2) / det
            if u < 0.0 or u > 1.0:
                continue
            q0, q1, q2 = s1 * e2 - s2 * e1, s2 * e0 - s0 * e2, s0 * e1 - s1 * e0
            v = (d[0] * q0 + d[1] * q1 + d[2] * q2) / det
            if v < 0.0 or u + v > 1.0:
                continue
            t = (f0 * q0 + f1 * q1 + f2 * q2) / det
            if 1e-5 < t < far:
                far, best, bu, bv = t, i, u, v
    return far, best, bu, bv


@njit(cache=True)
def sky(y):
    return 0.20 if y < 0.0 else (0.50 if y < 0.22 else 1.0)


@njit(cache=True, parallel=True)
def direct(P, N, room, space, main, spill, inside, IO, IE, IF, outside, XO, XE, XF, WC, WU, WV, WN, WS, WT, LP, LR, LQ, LI, side_n, lamp_n):
    out = np.zeros((len(P), 4))
    for i in prange(len(P)):
        n = N[i]
        o = P[i] + n * 0.012
        r0, r1 = (np.sin(i * 12.9898) * 43758.5453) % 1.0, (np.sin(i * 78.233) * 12345.678) % 1.0
        for w in range(len(WC)):
            if WS[w] != space[room[i]]:
                continue
            area = 4.0 * np.sqrt((WU[w] ** 2).sum() * (WV[w] ** 2).sum())
            got = 0.0
            for a in range(side_n):
                for b in range(side_n):
                    s, t = ((a + (r0 + b * 0.37) % 1.0) / side_n) * 1.88 - 0.94, ((b + (r1 + a * 0.61) % 1.0) / side_n) * 1.88 - 0.94
                    q = WC[w] + WU[w] * s + WV[w] * t
                    d = q - o
                    rr = (d * d).sum()
                    r = np.sqrt(rr)
                    d = d / r
                    cp, cw = (n * d).sum(), -(WN[w] * d).sum()
                    if cp <= 0.0 or cw <= 0.0:
                        continue
                    if shoot(inside, IO, IE, IF, o, d, r - 0.03)[1] >= 0:
                        continue
                    glow = sky(d[1])
                    if shoot(outside, XO, XE, XF, q + d * 0.09, d, 9.0)[1] >= 0:
                        glow = 0.16
                    got += glow * cp * cw / (rr + 0.01)
            out[i, 0] += got * area / (side_n * side_n) / np.pi * WT[w]
        for l in range(len(LP)):
            k = 2 if LI[l, 0] == 2 else 1
            home = LI[l, 1]
            if k == 1:
                c = 1 if main[room[i]] == home else (3 if spill[room[i]] == home else 0)
            else:
                c = 2 if room[i] == home else 0
            if c == 0:
                continue
            got = 0.0
            for a in range(lamp_n):
                g = a * 2.399 + r0 * 6.283
                h = (a + 0.5) / lamp_n * 2 - 1
                e = np.sqrt(max(1 - h * h, 0.0))
                q = LP[l] + LQ[l, 0] * np.array([e * np.cos(g), h, e * np.sin(g)])
                d = q - o
                rr = (d * d).sum()
                r = np.sqrt(rr)
                d = d / r
                cp = (n * d).sum()
                if cp <= 0.0 or shoot(inside, IO, IE, IF, o, d, r - 0.02)[1] >= 0:
                    continue
                y = -d[1]                          # up as seen from the lamp
                f = LQ[l, 3] + ((LQ[l, 1] - LQ[l, 3]) * y * y if y > 0 else (LQ[l, 2] - LQ[l, 3]) * y * y)
                got += f * cp / (rr + 0.06)
            out[i, c] += got / lamp_n * LR[l]
    return out


@njit(cache=True, parallel=True)
def bounce(P, N, room, main, spill, inside, IO, IE, IF, kind, ref, TX, TY, hue, home, tex, vert, rays, turn):
    out = np.zeros((len(P), 4))
    for i in prange(len(P)):
        n = N[i]
        up = np.array([0.0, 1.0, 0.0]) if abs(n[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        t = np.cross(n, up)
        t /= np.sqrt((t * t).sum())
        b = np.cross(n, t)
        o = P[i] + n * 0.012
        r0 = (np.sin(i * 12.9898 + turn) * 43758.5453) % 1.0
        mr, sr = main[room[i]], spill[room[i]]
        for j in range(rays):
            w = (j + 0.5) / rays
            g = 6.2831853 * ((j * 0.6180339887 + r0) % 1.0)
            r = np.sqrt(w)
            d = t * (r * np.cos(g)) + b * (r * np.sin(g)) + n * np.sqrt(1 - w)
            far, k, u, v = shoot(inside, IO, IE, IF, o, d, 30.0)
            if k < 0:
                continue
            h = home[k]
            a, c, e = 0.0, 0.0, 0.0
            if kind[k] == 0:
                x = int(TX[k, 0] * (1 - u - v) + TX[k, 1] * u + TX[k, 2] * v)
                y = int(TY[k, 0] * (1 - u - v) + TY[k, 1] * u + TY[k, 2] * v)
                L = tex[min(max(y, 0), tex.shape[0] - 1), min(max(x, 0), tex.shape[1] - 1)]
            elif kind[k] == 1:
                L = vert[ref[k, 0]] * (1 - u - v) + vert[ref[k, 1]] * u + vert[ref[k, 2]] * v
            else:
                continue
            q = hue[k] / rays
            out[i, 0] += L[0] * q
            if room[i] == h:
                out[i, 2] += L[2] * q
            if main[h] == mr:
                out[i, 1] += L[1] * q
            elif main[h] == sr:
                out[i, 3] += L[1] * q
            if spill[h] == mr:
                out[i, 1] += L[3] * q
            elif spill[h] == sr:
                out[i, 3] += L[3] * q
    return out


def pack_charts(charts, size=SIZE):
    """Places all charts on the sheet as finely as they fit; adds x, y, dens, s0, v0, w, h."""
    for c in charts:
        p = np.vstack(c["polys"])
        c["lo"], c["hi"] = p.min(0), p.max(0)
        c["len"] = np.linalg.norm(c["ds"]), np.linalg.norm(c["dv"])
    dens = 26.0
    while True:
        x, y, row = 0, 0, 0
        ok = True
        for c in sorted(charts, key=lambda c: -(c["hi"][1] - c["lo"][1])):
            w, h = (int(np.ceil((c["hi"][a] - c["lo"][a]) * dens)) + 3 for a in (0, 1))
            c["w"], c["h"] = w, h
            if x + w > size:
                x, y, row = 0, y + row, 0
            c["x"], c["y"] = x, y
            x += w
            row = max(row, h)
            ok &= w <= size
        if ok and y + row <= size:
            break
        dens *= 0.985
    for c in charts:
        c["dens"] = dens
    return dens


def texel_points(c):
    """Points on the wall for every texel of a chart; those off the wall move to its nearest edge."""
    s = c["lo"][0] + (np.arange(c["w"]) - 1.0) / c["dens"]
    v = c["lo"][1] + (np.arange(c["h"]) - 1.0) / c["dens"]
    S, V = np.meshgrid(s, v)
    q = np.column_stack([S.ravel(), V.ravel()])
    best, dist, number = q.copy(), np.full(len(q), 1e9), np.zeros(len(q), int)
    for j, p in enumerate(c["polys"]):
        area = np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1])
        p = p if area > 0 else p[::-1]
        d, at = np.full(len(q), 1e9), q.copy()
        inside = np.ones(len(q), bool)
        for a, b in zip(p, np.roll(p, -1, 0)):
            e = b - a
            l = np.linalg.norm(e)
            if l < 1e-6:
                continue
            e = e / l
            off = -(q[:, 0] - a[0]) * e[1] + (q[:, 1] - a[1]) * e[0]
            inside &= off >= 0
            t = np.clip((q - a) @ e, 0, l)
            near = a + t[:, None] * e
            r = np.linalg.norm(q - near, axis=1)
            sel = r < d
            d[sel], at[sel] = r[sel], near[sel] + np.array([-e[1], e[0]]) * 0.02
        d[inside], at[inside] = 0.0, q[inside]
        sel = d < dist
        dist[sel], best[sel], number[sel] = d[sel], at[sel], j
    ok = dist < 1.6 / c["dens"]
    P = c["o"] + best[:, :1] * c["ds"] + best[:, 1:] * c["dv"]
    return P, ok, number


def tri(charts):
    """Triangles of the structure with their places on the sheet."""
    O, X, Y, H, R = [], [], [], [], []
    for c in charts:
        for p, code in zip(c["polys"], c["codes"] * (len(c["polys"]) if len(c["codes"]) == 1 else 1)):
            P = c["o"] + p[:, :1] * c["ds"] + p[:, 1:] * c["dv"]
            x, y = c["x"] + 1.5 + (p[:, 0] - c["lo"][0]) * c["dens"], c["y"] + 1.5 + (p[:, 1] - c["lo"][1]) * c["dens"]
            for j in range(1, len(p) - 1):
                t = [0, j, j + 1]
                O.append(P[t]), X.append(x[t]), Y.append(y[t]), H.append(_grey[finishes.CODE[code]]), R.append(c["room"])
    return np.array(O), np.array(X), np.array(Y), np.array(H), np.array(R)


def solve(house, verts, occluders, quick=False, draft=False):
    """verts: dict(P, N, room, code) of everything lit by corner; occluders: (triangles into verts). Returns the
    sheet (size, size, 4) and the light of the corners."""
    import time
    t0 = time.time()
    charts = house.charts
    SIZE = 192 if draft else 512
    dens = pack_charts(charts, SIZE)
    So, Sx, Sy, Sh, Sr = tri(charts)
    P, N, room, T = verts["P"], verts["N"], verts["room"], occluders
    vt = P[T]
    A = np.concatenate([So, vt])
    kind = np.concatenate([np.zeros(len(So), int), np.ones(len(vt), int)])
    ref = np.concatenate([np.zeros((len(So), 3), int), T])
    TX, TY = np.concatenate([Sx, np.zeros((len(vt), 3))]), np.concatenate([Sy, np.zeros((len(vt), 3))])
    hue = np.concatenate([Sh, _grey[np.clip(verts["code"][T[:, 0]], 0, 255)]])
    home = np.concatenate([Sr, room[T[:, 0]]])
    inside = _tree(A.min(1), A.max(1), A.mean(1))
    IO, IE, IF = A[:, 0].copy(), A[:, 1] - A[:, 0], A[:, 2] - A[:, 0]
    V, F = house.shell
    X = V[F][:, :, :3]
    outside = _tree(X.min(1), X.max(1), X.mean(1))
    XO, XE, XF = X[:, 0].copy(), X[:, 1] - X[:, 0], X[:, 2] - X[:, 0]
    # Which lamps a room hears of.
    names = sorted({r.space for r in house.rooms})
    space = np.array([names.index(r.space) for r in house.rooms])
    lit = {l["room"] for l in house.lamps if l["group"] == 1}
    main, spill = np.full(len(house.rooms), -1), np.full(len(house.rooms), -2)
    for r in house.rooms:
        others = [q.index for q in house.rooms if q.space == r.space and q.index != r.index and q.index in lit]
        main[r.index] = r.index if r.index in lit else (others.pop(0) if others else -1)
        if others:
            spill[r.index] = others[0]
    house.main, house.spill = main, spill
    # Panes let the day in.
    W = [p for p in house.panes if p["kind"] == "pane"]
    q = np.array([p["pts"] for p in W])
    WC, WU, WV = q.mean(1), (q[:, 1] - q[:, 0]) / 2, (q[:, 3] - q[:, 0]) / 2
    WN = np.array([p["n"] for p in W])
    WS = np.array([space[p["room"]] for p in W])
    WT = np.full(len(W), 0.80)
    L = house.lamps
    LP = np.array([l["at"] for l in L]).reshape(-1, 3)
    LR = np.array([l["power"] for l in L], float)
    LQ = np.array([(l["radius"], l["up"], l["down"], l["side"]) for l in L], float).reshape(-1, 4)
    LI = np.array([(l["group"], l["room"]) for l in L]).reshape(-1, 2)
    # Receivers: texels first, corners after them.
    tp, tn, tr, where = [], [], [], []
    for c in charts:
        p, ok, number = texel_points(c)
        yy, xx = np.meshgrid(np.arange(c["h"]) + c["y"], np.arange(c["w"]) + c["x"], indexing="ij")
        tp.append(p[ok]), tn.append(np.tile(c["n"], (ok.sum(), 1))), tr.append(np.full(ok.sum(), c["room"])), where.append(np.column_stack([yy.ravel()[ok], xx.ravel()[ok]]))
    tp, tn, tr, where = np.concatenate(tp), np.concatenate(tn), np.concatenate(tr), np.concatenate(where)
    # The air people stand in: six ways at each point of a coarse grid.
    probes, qp, qr = probe_grid(house)
    six = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float)
    P, N, room = np.concatenate([P, np.repeat(qp, 6, 0)]), np.concatenate([N, np.tile(six, (len(qp), 1))]), np.concatenate([room, np.repeat(qr, 6)])
    allP, allN, allR = np.concatenate([tp, P]), np.concatenate([tn, N]), np.concatenate([tr, room])
    nt = len(tp)
    k = (1, 1) if draft else ((3, 2) if quick else (4, 6))
    base = direct(allP, allN, allR, space, main, spill, inside, IO, IE, IF, outside, XO, XE, XF, WC, WU, WV, WN, WS, WT, LP, LR, LQ, LI, *k)
    total = base.copy()
    sheet = np.zeros((SIZE, SIZE, 4))
    mask = np.zeros((SIZE, SIZE), bool)
    mask[where[:, 0], where[:, 1]] = True
    for step, rays in enumerate((10,) if draft else ((24, 16) if quick else (96, 64, 32))):
        sheet[where[:, 0], where[:, 1]] = total[:nt]
        more = bounce(allP, allN, allR, main, spill, inside, IO, IE, IF, kind, ref, TX, TY, hue, home, sheet, total[nt:], rays, float(step))
        soft = np.zeros_like(sheet)
        soft[where[:, 0], where[:, 1]] = more[:nt]
        for c in charts:                        # quiet the noise inside every chart
            y, x, h, w = c["y"], c["x"], c["h"], c["w"]
            soft[y:y + h, x:x + w] = smooth(soft[y:y + h, x:x + w], mask[y:y + h, x:x + w])
        total[:nt] = base[:nt] + soft[where[:, 0], where[:, 1]]
        total[nt:] = base[nt:] + more[nt:]
    sheet[where[:, 0], where[:, 1]] = total[:nt]
    for c in charts:
        y, x, h, w = c["y"], c["x"], c["h"], c["w"]
        sheet[y:y + h, x:x + w] = spread(sheet[y:y + h, x:x + w], mask[y:y + h, x:x + w])
    air = total[nt + len(verts["P"]):].reshape(-1, 6, 4).mean(1)
    for g in probes:
        g["light"] = np.zeros((g["count"], 4))
        g["light"][g["inside"]] = air[g["first"]:g["first"] + len(g["inside"])]
        g["light"] = g["light"].reshape(g["nz"], g["nx"], 4)
        ok = np.zeros(g["count"], bool)
        ok[g["inside"]] = True
        g["light"] = spread(g["light"], ok.reshape(g["nz"], g["nx"]))
    house.probes = probes
    print("light: %.1f texels/m, %d texels, %d corners, %d lamps, %d panes, %.1f s" % (dens, nt, len(verts["P"]), len(L), len(W), time.time() - t0), flush=True)
    return sheet, total[nt:nt + len(verts["P"])]


def probe_grid(house, step=0.5, height=1.15):
    """Points at breast height on a grid over each storey, where there is a room."""
    grids, P, R = [], [], []
    for s, (y, _) in enumerate(house.levels):
        zones = [z for z in house.zones if z.storey == s]
        q = np.vstack([z.poly for z in zones])
        x0, z0 = q.min(0)
        nx, nz = (np.ceil((q.max(0) - (x0, z0)) / step).astype(int)).tolist()
        inside = []
        for j in range(nz):
            for i in range(nx):
                x, z = x0 + (i + 0.5) * step, z0 + (j + 0.5) * step
                for w in zones:
                    if w.contains(x, z, -0.08) and float(w.top(x, z)) > y + height + 0.1:
                        inside.append(j * nx + i)
                        P.append((x, y + height, z)), R.append(w.room.index)
                        break
        grids.append(dict(x0=float(x0), z0=float(z0), nx=nx, nz=nz, step=step, count=nx * nz, inside=np.array(inside, int), first=len(P) - len(inside)))
    return grids, np.array(P, float).reshape(-1, 3), np.array(R, int)


def smooth(a, m, times=2):
    for _ in range(times):
        s, n = a * m[..., None], m.astype(float)
        for ax in (0, 1):
            pad = [(1, 1) if i == ax else (0, 0) for i in range(2)]
            sp, np_ = np.pad(s, pad + [(0, 0)]), np.pad(n, pad)
            cutter = lambda q, d: q[tuple(slice(d, q.shape[i] - 2 + d) if i == ax else slice(None) for i in range(2))]
            s, n = cutter(sp, 0) + 2 * cutter(sp, 1) + cutter(sp, 2), cutter(np_, 0) + 2 * cutter(np_, 1) + cutter(np_, 2)
        a = np.where(m[..., None], s / np.maximum(n, 1e-9)[..., None], a)
    return a


def spread(a, m):
    """Fills what lies off the wall from beside it."""
    a, m = a.copy(), m.copy()
    for _ in range(max(a.shape)):
        if m.all() or not m.any():
            break
        s, n = np.zeros_like(a), np.zeros(m.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            r, q = np.roll(a * m[..., None], (dy, dx), (0, 1)), np.roll(m, (dy, dx), (0, 1)).astype(float)
            if dy:
                e = 0 if dy > 0 else -1
                r[e], q[e] = 0, 0
            else:
                e = 0 if dx > 0 else -1
                r[:, e], q[:, e] = 0, 0
            s, n = s + r, n + q
        new = ~m & (n > 0)
        a[new] = s[new] / n[new][:, None]
        m |= new
    return a


def store(a):
    return np.round(np.clip(np.asarray(a, np.float32) / RANGE, 0, 1) ** 0.25 * 255).astype(np.uint8)
