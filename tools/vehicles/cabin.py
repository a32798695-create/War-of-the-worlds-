"""The inside of the cars: seats, dashboard, steering wheel, pedals, doors, floor. Everything is made
for a place to sit: the point between the hips of the driver, with the measures of DriverSeat.

Finishes (FINISH) are drawn by shaders/vehicles/car_cabin.gdshader, not by the one for houses."""
import numpy as np

from carbody import _sheet
from sheets import N, P, T, Sheet, along, box as frame, edges, join, rounded, smooth, split, wall
from cars import DOOR_LEFT

FINISH = {n: i for i, n in enumerate(("plastic", "soft", "cloth", "plain", "carpet", "lining", "paint", "rubber", "controls", "chrome", "mirror", "needle"))}
# Parts that move, after those of the body (cars.py). Same numbers in car_state.gdshaderinc.
RIM, SPEED, REVS, PEDAL_GAS, PEDAL_BRAKE, LEVER = 12, 13, 14, 15, 16, 17
# Pieces of cabin_controls.png: x, y, width, height of 1024 x 512.
CONTROLS = {"cars": (0, 0, 640, 256), "works": (0, 256, 640, 256), "stack": (640, 0, 256, 384), "side_vent": (896, 0, 128, 128), "speaker": (896, 128, 128, 128), "switches": (896, 256, 128, 64), "gears": (896, 320, 64, 64)}
# Middles and size of the dials in there, in shares of the piece: x, y, radius (of its width).
DIALS = {"cars": ((196 / 640, 134 / 256, 104 / 640), (432 / 640, 134 / 256, 104 / 640)), "works": ((320 / 640, 134 / 256, 108 / 640), None)}
WHEEL, RIM_RADIUS, LEAN = np.array([0.0, 0.36, -0.42]), 0.185, np.radians(24.0)
HEELS, EYES = np.array([0.0, -0.24, -0.80]), np.array([0.0, 0.66, 0.06])


def grid(g, finish, tint=(1, 1, 1), uv=None, way=None, angle=40.0, part=0):
    """A sheet over a grid of points; uv in metres along rows and columns unless given. It is seen from
    outside of the hollow it makes, or from where `way` points."""
    g = np.asarray(g, float)
    if uv is None:
        a = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g, axis=0), axis=2).mean(1))])
        b = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g, axis=1), axis=2).mean(0))])
        uv = np.stack(np.meshgrid(a, b, indexing="ij"), 2)
    s = _sheet(g, np.asarray(uv, float))
    s.metal[:] = False
    s.paint(FINISH[finish], tint)
    s.part[:] = part
    return smooth(facing(s, way), angle)


def facing(s, way=None):
    """Turned round if it shows its back."""
    p = s.v[:, :, P]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    if way is None:
        seen = (n * (p.mean(1) - p.mean((0, 1)))).sum()
    else:
        seen = (n @ np.asarray(way, float)).sum()
    if seen < 0:
        s.v = s.v[:, ::-1].copy()
        s.v[:, :, N] *= -1
    return s


def poly(pts, finish, tint=(1, 1, 1), uv=None, part=0, way=None):
    """A flat piece, counter-clockwise from the front, or seen from where `way` points."""
    p = np.asarray(pts, float)
    if way is not None and np.cross(p[1] - p[0], p[2] - p[0]) @ np.asarray(way, float) < 0:
        p, uv = p[::-1], None if uv is None else np.asarray(uv)[::-1]
    n = np.cross(p[1] - p[0], p[2] - p[0])
    n /= max(np.linalg.norm(n), 1e-12)
    if uv is None:
        u = np.cross([0, 1.0, 0], n) if abs(n[1]) < 0.95 else np.array([1.0, 0, 0])
        u /= np.linalg.norm(u)
        uv = np.column_stack([p @ u, -(p @ np.cross(n, u))])
    v = np.zeros((len(p) - 2, 3, 11))
    for i in range(1, len(p) - 1):
        for j, q in enumerate((0, i, i + 1)):
            v[i - 1, j, P], v[i - 1, j, N], v[i - 1, j, T] = p[q], n, uv[q]
    return Sheet(v, FINISH[finish], tint, 0.0, part)


def block(x0, x1, y0, y1, z0, z1, finish, tint=(1, 1, 1), skip="", part=0):
    a = dict(l=[(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)], r=[(x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1)], b=[(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
             t=[(x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0)], k=[(x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)], f=[(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)])
    return join(*[poly(q, finish, tint, part=part) for k, q in a.items() if k not in skip])


def pillow(c, half, finish, tint=(1, 1, 1), n=(8, 5), power=3.4, turn=0.0, part=0):
    """A soft block: a ball blown up towards its corners. turn: leaning back, radians."""
    a, b = np.linspace(-np.pi, np.pi, n[0] * 2 + 1), np.linspace(-np.pi / 2, np.pi / 2, n[1] + 1)
    e = lambda t: np.sign(t) * np.abs(t) ** (2 / power)
    rows = []
    for v in b:
        ring = np.stack([e(np.cos(v)) * e(np.sin(a)), np.full(len(a), e(np.sin(v))), e(np.cos(v)) * e(np.cos(a))], 1) * half
        rows.append(ring)
    g = np.array(rows)
    cy, sy = np.cos(turn), np.sin(turn)
    g = g @ np.array([[1, 0, 0], [0, cy, sy], [0, -sy, cy]]) + np.asarray(c)
    return grid(g, finish, tint, angle=60.0, part=part)


def rod(path, r, sides, finish, tint=(1, 1, 1), part=0, close=False):
    """Round bar along points."""
    p = np.asarray(path, float)
    t = np.gradient(p, axis=0) if not close else np.roll(p, -1, 0) - np.roll(p, 1, 0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    ref = np.array([0, 1.0, 0]) if abs(t[0][1]) < 0.9 else np.array([1.0, 0, 0])
    x = np.cross(ref, t[0])
    a = np.linspace(0, 2 * np.pi, sides + 1)
    rows = []
    for i in range(len(p)):
        x = x - t[i] * (x @ t[i])
        x /= np.linalg.norm(x)
        y = np.cross(t[i], x)
        rows.append(p[i] + (np.outer(np.cos(a), x) + np.outer(np.sin(a), y)) * (r if np.ndim(r) == 0 else r[i]))
    if close:
        rows.append(rows[0])
    return grid(np.array(rows), finish, tint, angle=70.0, part=part)


def control(name, middle, across, up, part=0):
    """A piece of the sheet of controls on a flat quad: half vectors to the right and up."""
    x, y, w, h = CONTROLS[name]
    e = 0.75
    u0, u1, v0, v1 = (x + e) / 1024, (x + w - e) / 1024, (y + e) / 512, (y + h - e) / 512
    m, a, b = np.asarray(middle, float), np.asarray(across, float), np.asarray(up, float)
    return poly([m - a - b, m + a - b, m + a + b, m - a + b], "controls", uv=np.array([(u0, v1), (u1, v1), (u1, v0), (u0, v0)]), part=part)


# --- Seats -----------------------------------------------------------------------------------------------

def _outline(points, n):
    """Points along a rounded line, evenly."""
    p = np.asarray(points, float)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[:, :2], axis=0), axis=1))])
    from scipy.interpolate import PchipInterpolator
    f = PchipInterpolator(s, p)
    return f(np.linspace(0, s[-1], n))


def upholstery(x, y, z, front, half, tone, n=(15, 8), bolster=0.032, thick=0.075, ribs=0):
    """One upholstered piece along an outline: rows from the front edge over the seat, seen from the side.
    front: (z, y, share of the width)."""
    line = _outline(front, n[0])
    way = np.gradient(line[:, :2], axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    # To the side where one sits: left of the way from front to back.
    out = np.column_stack([-way[:, 1], way[:, 0]])
    prof = [(-1.0, -thick), (-1.0, -0.012), (-0.965, 0.016), (-0.84, bolster), (-0.66, 0.006)] + [(q, 0.0) for q in np.linspace(-0.62, 0.62, 3 + ribs * 2)] + [(0.66, 0.006), (0.84, bolster), (0.965, 0.016), (1.0, -0.012), (1.0, -thick)]
    if ribs:
        for i in range(5, 8 + ribs * 2):
            prof[i] = (prof[i][0], 0.010 if i % 2 else 0.0)
    prof = np.array(prof)
    g = np.array([[(x + p * half * w, y + b + o[1] * h, z + a + o[0] * h) for p, h in prof] for (a, b, w), o in zip(line, out)])
    s = grid(g, "plain", tone, angle=50.0)
    lane = np.tile(np.arange(len(prof) - 1), (len(g) - 1) * 2)[:len(s)] if len(s) == (len(prof) - 1) * (len(g) - 1) * 2 else None
    m = (s.middle()[:, 0] - x) / half
    mid = np.abs(m) < 0.66
    s.code[mid] = FINISH["cloth"]
    s.tint[mid] = np.array(tone) * 1.0
    return s


def front_seat(p, tone, frame_tone, head=0.62, half=0.250):
    """Cushion, back and head rest around a place to sit."""
    x, y, z = p
    out = [upholstery(x, y, z, [(-0.415, -0.215, 0.96), (-0.445, -0.135, 1.0), (-0.375, -0.088, 1.0), (-0.20, -0.085, 1.0), (0.0, -0.098, 1.0), (0.135, -0.105, 0.96)], half, tone, n=(9, 8), thick=0.12),
           upholstery(x, y, z, [(0.105, -0.130, 0.94), (0.132, 0.02, 0.96), (0.150, 0.17, 0.99), (0.190, 0.34, 0.95), (0.232, 0.48, 0.80), (0.268, 0.545, 0.72), (0.318, 0.540, 0.72), (0.345, 0.46, 0.80), (0.335, 0.25, 0.94), (0.300, 0.0, 0.96), (0.275, -0.18, 0.95)], half, tone, n=(17, 8), thick=0.03, bolster=0.036)]
    out.append(pillow((x, y + head + 0.075, z + 0.292), (0.125, 0.085, 0.045), "plain", tone, (7, 6), 3.0, 0.22))
    for s in (-0.055, 0.055):
        out.append(rod([(x + s, y + 0.52, z + 0.280), (x + s, y + head + 0.02, z + 0.293)], 0.006, 5, "chrome"))
    # Frame and rails under it.
    out.append(block(x - half * 0.86, x + half * 0.86, y - 0.225, y - 0.115, z - 0.36, z + 0.24, "plastic", frame_tone, skip="bt"))
    return join(*out)


def bench(p, half, tone, head=True, back=0.52, x=0.0):
    """Seat for two or three."""
    _, y, z = p
    out = [upholstery(x, y, z, [(-0.44, -0.20, 1.0), (-0.455, -0.13, 1.0), (-0.38, -0.085, 1.0), (-0.18, -0.09, 1.0), (0.12, -0.115, 1.0)], half, tone, n=(8, 8), thick=0.03, bolster=0.012, ribs=1),
           upholstery(x, y, z, [(0.08, -0.13, 1.0), (0.12, 0.05, 1.0), (0.17, 0.25, 1.0), (0.225, back - 0.05, 1.0), (0.26, back, 0.98), (0.32, back + 0.005, 0.97), (0.34, back - 0.05, 0.98)], half, tone, n=(10, 8), thick=0.03, bolster=0.012, ribs=1)]
    if head:
        for s in (-0.55, 0.55):
            out.append(pillow((x + s * half, y + back + 0.085, z + 0.30), (0.115, 0.060, 0.040), "plain", tone, (6, 5), 3.0, 0.2))
    return join(*out)


# --- Dashboard ----------------------------------------------------------------------------------------------

def dashboard(c, half, tone, low_tone):
    """c: description of the cabin; half(y, z): half width of the inside there."""
    x, y, z = c["seat"]
    face, top, rear = z - 0.585, c["dash_top"], c["fire"]
    lip = top + 0.012
    line = np.array([(rear, top - 0.012), (face - 0.30, top + 0.004), (face - 0.11, lip), (face - 0.035, lip - 0.006), (face - 0.004, lip - 0.032), (face, lip - 0.075), (face - 0.012, lip - 0.19), (face - 0.028, lip - 0.265), (face - 0.075, lip - 0.330), (face - 0.20, lip - 0.360), (rear + 0.02, lip - 0.365)])
    xs = np.array([-1.0, -0.80, -0.55, -0.30, -0.12, 0.12, 0.30, 0.55, 0.80, 1.0])
    g = np.array([[(q * half(b, a), b - 0.016 * q * q, a - 0.045 * q * q) for q in xs] for a, b in line])
    s = grid(g, "plastic", tone, angle=48.0)
    s.tint[s.middle()[:, 1] < lip - 0.20] = low_tone
    out = [s]
    # The lid of the glove box: a dark line round it.
    gx = 0.46 * (1 if x < 0 else -1)
    lid = rounded(frame(gx - 0.21, gx + 0.21, lip - 0.235, lip - 0.095), 0.02, 2)
    from cars import gap
    from thinning import thin
    front = lambda t: (t.normal()[:, 2] > 0.5)
    a, inner = gap(s, lid, (0, 1), front, wide=0.006)
    a.code[a.code == 45] = FINISH["rubber"]
    out[0] = thin(join(a, inner), 0.0008, 8.0)
    out.append(block(gx - 0.05, gx + 0.05, lip - 0.118, lip - 0.106, face - 0.02, face + 0.010, "plastic", low_tone, skip="k"))
    # Middle: vents, radio, heater on one plate that turns a little towards the driver.
    w, h = 0.125, 0.1875
    m = np.array([0.0, lip - 0.040 - h, face + 0.020])
    lean = 0.13
    up = np.array([0, np.cos(lean), -np.sin(lean)])
    n = np.array([0, np.sin(lean), np.cos(lean)])
    out.append(control("stack", m, (w, 0, 0), up * h))
    ring = [m + np.array([sx * (w + 0.012), 0, 0]) + up * sy * (h + 0.010) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    inner_ring = [m + np.array([sx * w, 0, 0]) + up * sy * h for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for i in range(4):
        j = (i + 1) % 4
        out.append(poly([ring[i], ring[j], inner_ring[j], inner_ring[i]], "plastic", tone))
        out.append(poly([ring[j], ring[i], ring[i] - n * 0.10, ring[j] - n * 0.10], "plastic", tone))
    # Vents at the ends.
    for sx in (-1, 1):
        xv = sx * (half(lip - 0.08, face) - 0.115)
        out.append(control("side_vent", (xv, lip - 0.105, face + 0.0045 - 0.045 * (xv / half(lip, face)) ** 2 + 0.012), (0.052, 0, -0.010 * sx), (0, 0.052, 0)))
        out.append(block(xv - 0.058, xv + 0.058, lip - 0.163, lip - 0.047, face - 0.07, face - 0.045 * (xv / half(lip, face)) ** 2 + 0.013, "plastic", tone, skip="kf"))
    return join(*out)


def instruments(c, tone):
    """Hood and dials before the driver. Returns the sheet, the pivots of the two needles and the way
    they face."""
    x, y, z = c["seat"]
    face, lip = z - 0.585, c["dash_top"] + 0.012
    kind = c.get("dials", "cars")
    lean = 0.30
    up, n = np.array([0, np.cos(lean), -np.sin(lean)]), np.array([0, np.sin(lean), np.cos(lean)])
    w = 0.165
    h = w * 256 / 640
    m = np.array([x, lip - 0.012, face - 0.055])
    out = [control(kind, m, (w, 0, 0), up * h)]
    # The hood: an arch from the dash over the dials.
    a = np.linspace(0, np.pi, 11)
    arch = lambda rx, ry, dz, dy=0.0: np.array([m + np.array([rx * np.sign(np.cos(t)) * abs(np.cos(t)) ** 0.55, 0, 0]) + up * (ry * np.sin(t) ** 0.62 - 0.052 + dy) + n * dz for t in a])
    rows = [arch(w * 1.00, 0.126, 0.001), arch(w * 1.03, 0.130, 0.060), arch(w * 1.07, 0.139, 0.066), arch(w * 1.10, 0.143, 0.052), arch(w * 1.12, 0.143, -0.04), arch(w * 1.13, 0.132, -0.16)]
    out.append(grid(np.array(rows), "plastic", tone, angle=45.0, way=(0, 0.3, 1)))
    low = m - up * (h + 0.002)
    out.append(poly([low + [-w * 1.04, 0, 0], low + [w * 1.04, 0, 0], low + np.array([w * 1.04, 0, 0]) + n * 0.055, low + np.array([-w * 1.04, 0, 0]) + n * 0.055], "plastic", tone, way=up))
    pivots = []
    for i, d in enumerate(DIALS[kind]):
        if d is None:
            pivots.append(None)
            continue
        q = m + np.array([(d[0] * 2 - 1) * w, 0, 0]) - up * (d[1] * 2 - 1) * h + n * 0.004
        l = d[2] * 2 * w
        part = (SPEED, REVS)[i]
        out.append(poly([q + np.array([-0.0022, 0, 0]) - up * l * 0.14, q + np.array([0.0022, 0, 0]) - up * l * 0.14, q + np.array([0.0009, 0, 0]) + up * l * 0.86, q + np.array([-0.0009, 0, 0]) + up * l * 0.86], "needle", part=part))
        ring = [q + np.array([np.cos(t) * 0.0085, 0, 0]) + up * np.sin(t) * 0.0085 + n * 0.002 for t in np.linspace(0, 2 * np.pi, 9)[:-1]]
        out.append(poly(ring, "rubber"))
        pivots.append(q)
    return join(*out), pivots, n


def steering(c, tone):
    """Steering wheel, its column and the two stalks. The wheel is a part that turns."""
    m = np.array(c["seat"]) + WHEEL
    # The wheel's plane: its axis points to the driver's chest.
    axis = np.array([0, np.sin(LEAN), np.cos(LEAN)])
    up = np.array([0, np.cos(LEAN), -np.sin(LEAN)])
    right = np.array([1.0, 0, 0])
    a = np.linspace(0, 2 * np.pi, 27)[:-1]
    at = lambda r, t, d=0.0: m + right * r * np.cos(t) + up * r * np.sin(t) + axis * d
    out = [rod([at(RIM_RADIUS, t) for t in a], 0.0145, 7, "soft", (0.17, 0.17, 0.175), RIM, True)]
    spokes = c.get("spokes", (np.radians(172), np.radians(8), np.radians(270)))
    for t in spokes:
        d = right * np.cos(t) + up * np.sin(t)
        e = np.cross(axis, d)
        g = []
        for r, w, k, th in ((0.040, 0.044, -0.010, 0.012), (0.085, 0.030, -0.012, 0.010), (0.140, 0.020, -0.006, 0.008), (RIM_RADIUS - 0.004, 0.018, 0.0, 0.007)):
            o = m + d * r + axis * k
            g.append([o - e * w - axis * th, o - e * w * 0.9 + axis * th * 0.6, o + axis * th, o + e * w * 0.9 + axis * th * 0.6, o + e * w - axis * th])
        out.append(grid(np.array(g), "soft", (0.16, 0.16, 0.165), way=axis, angle=50.0, part=RIM))
    # The pad in the middle.
    b = np.linspace(0, 2 * np.pi, 17)
    sq = lambda r, d, p=0.62: [m + right * r * np.sign(np.cos(t)) * abs(np.cos(t)) ** p + up * r * 0.82 * np.sign(np.sin(t)) * abs(np.sin(t)) ** p + axis * d for t in b]
    out.append(grid(np.array([sq(0.070, -0.03), sq(0.074, 0.004), sq(0.066, 0.017), sq(0.040, 0.022), sq(0.001, 0.023)]), "soft", (0.15, 0.15, 0.155), angle=50.0, part=RIM))
    out.append(grid(np.array([sq(0.014, 0.0232, 1.0), sq(0.001, 0.0255, 1.0)]), "chrome", (0.8, 0.8, 0.8), part=RIM))
    # The column behind it.
    back = lambda r, d: [m + right * r * np.sign(np.cos(t)) * abs(np.cos(t)) ** 0.7 + up * r * 0.9 * np.sign(np.sin(t)) * abs(np.sin(t)) ** 0.7 - axis * d - up * 0.012 for t in b]
    out.append(grid(np.array([back(0.050, 0.26), back(0.054, 0.10), back(0.050, 0.036), back(0.001, 0.034)]), "plastic", tone, angle=50.0))
    for s, l in ((-1, 0.135), (1, 0.12)):
        p = m - axis * 0.055 + right * s * 0.045
        out.append(rod([p, p + right * s * l * 0.6 + up * 0.012, p + right * s * l + up * 0.022], [0.0062, 0.0055, 0.0085], 6, "plastic", (0.14, 0.14, 0.145)))
    return join(*out), m, axis


def pedals(c):
    """Clutch, brake and accelerator; the last two move."""
    x, y, z = c["seat"]
    f = c["floor"]
    out = []
    zp = z + HEELS[2] - 0.095
    pivot = np.array([0, f + 0.36, zp + 0.05])
    for dx, w, part, l in ((-0.115, 0.034, 0, 0.17), (-0.01, 0.034, PEDAL_BRAKE, 0.17), (0.105, 0.024, PEDAL_GAS, 0.13)):
        p = np.array([x + dx, f + l, zp + 0.004])
        out.append(block(p[0] - w, p[0] + w, p[1] - 0.030, p[1] + 0.030, p[2] - 0.010, p[2] + 0.010, "rubber", (1.6, 1.6, 1.6), part=part))
        out.append(rod([p + [0, 0.02, -0.008], [x + dx, f + 0.36, zp - 0.03]], 0.008, 5, "plastic", (0.4, 0.4, 0.4), part))
    return join(*out), pivot


def tunnel(c, half, tone, carpet_tone):
    """Floor, tunnel, gear lever and handbrake."""
    x, y, z = c["seat"]
    f, fire, back = c["floor"], c["fire"], c["floor_end"]
    out = []
    w, h = c.get("tunnel", (0.115, 0.10))
    zs = np.linspace(fire + 0.02, back, 6)
    # Floor on both sides, the slope before the pedals.
    toe = z + HEELS[2] - 0.02
    line = [(fire + 0.005, f + 0.36), (fire + 0.05, f + 0.24), (toe, f + 0.02), (toe + 0.09, f)] + [(q, f) for q in np.linspace(toe + 0.25, back, 4)]
    for s in (-1, 1):
        g = np.array([[(s * w, b, a), (s * (w + (half(f + 0.1, a) - w) * 0.5), b, a), (s * half(f + 0.1, a), b, a)] for a, b in line])
        out.append(grid(g, "carpet", carpet_tone, way=(0, 1, 0.3), angle=60.0))
        # A rubber mat.
        xm = s * abs(x)
        g = np.array([[(xm - 0.20, b + 0.006, a), (xm + 0.20, b + 0.006, a)] for a, b in line[2:6]])
        out.append(grid(g, "rubber", (1.5, 1.5, 1.5), way=(0, 1, 0.3), angle=60.0))
    prof = [(-w, 0.0), (-w * 0.92, h * 0.8), (-w * 0.6, h), (w * 0.6, h), (w * 0.92, h * 0.8), (w, 0.0)]
    g = np.array([[(p, f + q * (1.6 if a < z - 0.35 else 1.0), a) for p, q in prof] for a in (fire + 0.02, z - 0.62, z - 0.40, z - 0.20, back)])
    out.append(grid(g, "carpet", carpet_tone, way=(0, 1, 0), angle=35.0))
    if c.get("console", True):
        cy = f + h
        g = np.array([[(p * 0.80, cy - 0.01 + (0.045 if abs(q) > 0.05 else 0.0) * k, a) for p, q in prof] for a, k in ((z - 0.52, 1.0), (z - 0.30, 1.0), (z + 0.02, 1.0), (z + 0.30, 0.9))])
        out.append(grid(g, "plastic", tone, way=(0, 1, 0), angle=30.0))
        out.append(poly([(-w * 0.74, cy - 0.01, z + 0.30), (w * 0.74, cy - 0.01, z + 0.30), (w * 0.48, cy + 0.03, z + 0.30), (-w * 0.48, cy + 0.03, z + 0.30)], "plastic", tone, way=(0, 0, 1)))
    # Gear lever with its boot.
    p = np.array([0.0, f + h + 0.034, z - 0.29])
    b = np.linspace(0, 2 * np.pi, 9)
    ring = lambda r, d, dz: [p + np.array([r * np.cos(t), d, -r * np.sin(t) + dz]) for t in b]
    out.append(grid(np.array([ring(0.050, 0.0, 0), ring(0.040, 0.022, 0.002), ring(0.042, 0.030, 0.004), ring(0.026, 0.052, 0.006), ring(0.012, 0.075, 0.010)]), "soft", (0.35, 0.35, 0.35), angle=40.0, part=LEVER))
    out.append(rod([p + [0, 0.07, 0.010], p + [0, 0.155, 0.022]], 0.006, 6, "chrome", (0.7, 0.7, 0.7), LEVER))
    out.append(pillow(p + [0, 0.172, 0.024], (0.021, 0.026, 0.021), "soft", (0.4, 0.4, 0.4), (5, 5), 2.3, part=LEVER))
    q = p + np.array([0, 0.1985, 0.024])
    out.append(control("gears", q + [0, 0.0006, 0], (0.012, 0, 0), (0, 0, -0.012), LEVER))
    # Handbrake.
    e = np.array([0.0, f + h + 0.045, z + 0.18])
    out.append(rod([e, e + [0, 0.016, -0.16]], [0.011, 0.010], 6, "plastic", (0.4, 0.4, 0.4)))
    out.append(rod([e + [0, 0.013, -0.13], e + [0, 0.026, -0.245]], [0.0155, 0.0145], 7, "soft", (0.38, 0.38, 0.38)))
    return join(*out), p


def door_things(c, inner_x, tone, part, side, window):
    """What is on the inside of a front door: arm rest, handles, loudspeaker. inner_x(y, z) -> half
    width of the inside there."""
    x, y, z = c["seat"]
    out = []
    at = lambda yy, zz, d=0.0: np.array([side * (inner_x(yy, zz) - d), yy, zz])
    belt = c["belt_in"]
    # Arm rest with the handle one pulls the door shut with.
    ya, z0, z1 = belt - 0.235, z - 0.46, z + 0.03
    rows = []
    for q, d, dy in ((0.0, 0.0, -0.035), (0.0, 0.055, -0.030), (0.0, 0.066, 0.0), (0.0, 0.056, 0.022), (0.0, 0.0, 0.026)):
        rows.append([at(ya, a, 0.0) + np.array([-side * d * k, dy, 0]) for a, k in ((z0, 0.2), (z0 + 0.05, 0.85), (z0 + 0.2, 1.0), (z1 - 0.1, 1.0), (z1, 0.4))])
    out.append(grid(np.array(rows), "soft", tone, way=(-side, 0.4, 0), angle=50.0, part=part))
    # Handle that opens it.
    p = at(belt - 0.085, z - 0.36, 0.004)
    out.append(block(*sorted((p[0], p[0] - side * 0.016)), p[1] - 0.012, p[1] + 0.012, p[2] - 0.045, p[2] + 0.045, "chrome", (0.85, 0.85, 0.85), part=part))
    # Window winder or switches.
    if c.get("winder", True):
        p = at(belt - 0.34, z - 0.30, 0.002)
        out.append(rod([p, p + np.array([-side * 0.030, 0, 0])], 0.017, 8, "plastic", (0.35, 0.35, 0.35), part))
        q = p + np.array([-side * 0.030, 0, 0])
        out.append(rod([q, q + np.array([-side * 0.004, 0.035, 0.075])], 0.0075, 5, "chrome", (0.75, 0.75, 0.75), part))
        out.append(rod([q + np.array([-side * 0.004, 0.035, 0.075]), q + np.array([-side * 0.034, 0.035, 0.075])], 0.0095, 7, "plastic", (0.4, 0.4, 0.4), part))
    else:
        p = at(ya, z0 + 0.13, 0.03) + np.array([0, 0.0235, 0])
        out.append(control("switches", p, (0, 0, 0.055 * side), (side * 0.026, 0, 0), part))
    # Loudspeaker low at the front, and a pocket along the bottom.
    ys, zs = c["floor"] + 0.155, z - 0.52
    p = at(ys, zs, 0.010)
    out.append(control("speaker", p, (0, 0, 0.072 * side), (0, 0.072, 0), part))
    yp = c["floor"] + 0.10
    rows = [[at(yp - 0.045, a, d) + np.array([0, dy, 0]) for a in np.linspace(z - 0.40, z + 0.02, 4)] for d, dy in ((0.0, -0.01), (0.050, 0.0), (0.056, 0.085), (0.046, 0.085), (0.042, 0.02))]
    out.append(grid(np.array(rows), "plastic", tone, way=(-side, 0, 0), angle=40.0, part=part))
    return join(*out)


def overhead(c, roof_y, tone):
    """Sun visors, mirror and lamp."""
    x, y, z = c["seat"]
    zs = c["screen_top"]
    out = []
    for s in (-1, 1):
        xc = s * abs(x)
        a, b = np.array([xc, roof_y(xc, zs + 0.06) - 0.020, zs + 0.035]), np.array([xc, roof_y(xc, zs + 0.20) - 0.016, zs + 0.185])
        g = [[(xc + q, r[1] - e, r[2]) for q in (-0.19, 0.19)] for r, e in ((b, 0.016), (b, 0.0), ((a + b) / 2, 0.0), (a, 0.0), (a, 0.018), ((a + b) / 2, 0.020), (b, 0.016))]
        out.append(grid(np.array(g), "lining", np.array(tone) * 0.92, angle=40.0))
    m = np.array([0.0, roof_y(0.0, zs + 0.02) - 0.085, zs + 0.075])
    out.append(rod([m + [0, 0.075, -0.045], m + [0, 0.0, -0.010]], 0.007, 5, "plastic", (0.4, 0.4, 0.4)))
    # Turned to the driver.
    e = np.array(c["seat"]) + EYES - m
    d = e / np.linalg.norm(e) + np.array([0, 0, 1.0])
    d /= np.linalg.norm(d)
    r = np.cross([0, 1.0, 0], d)
    r /= np.linalg.norm(r)
    u = np.cross(d, r)
    t = np.linspace(0, 2 * np.pi, 21)
    ring = lambda k, h: [m + r * 0.112 * k * np.sign(np.cos(q)) * abs(np.cos(q)) ** 0.5 + u * 0.033 * k * np.sign(np.sin(q)) * abs(np.sin(q)) ** 0.7 + d * h for q in t]
    out.append(grid(np.array([ring(0.55, -0.030), ring(0.95, -0.018), ring(1.02, 0.004), ring(0.95, 0.008)]), "plastic", (0.35, 0.35, 0.36), angle=45.0))
    out.append(poly(ring(0.95, 0.0075)[:-1], "mirror"))
    out.append(block(-0.045, 0.045, roof_y(0, z - 0.05) - 0.018, roof_y(0, z - 0.05), z - 0.09, z - 0.02, "soft", (2.2, 2.2, 2.1), skip="t"))
    return join(*out)
