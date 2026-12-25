"""The body of a car as two smooth sheets: a band that runs from the front bumper over bonnet, screen,
roof and boot to the rear bumper, and the flank below it. A form is given by its outline from the
side, its width from above and how the windows lean in; what makes a car of it is cut out of the
sheets (sheets.py). Fronts face -Z, wheels stand on y = 0."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial import Delaunay

from sheets import N, P, Q, T, WIDTH, Sheet, join, smooth

# How far apart points lie along the outline, over the flank, and how round the edges are, by level.
STEP = (0.17, 0.34, 0.9, 3.0)
FLANK = ((0.20, 0.13), (0.42, 0.24), (1.1, 0.5), (9.0, 9.0))
FILLET = (3, 2, 0, 0)
EDGE = (np.array([0.0, 0.13, 0.40, 0.68, 1.0]), np.array([0.0, 0.5, 1.0]), np.array([0.0, 1.0]), np.array([0.0]))
ACROSS = (np.array([0.86, 0.60, 0.30, 0.0]), np.array([0.62, 0.0]), np.array([0.0]), np.array([0.0]))


class Shape:
    """path: outline seen from the side, from the front bumper's lower edge over the roof to the rear:
    (z, y, fillet, edge, crown[, bulge]): how round the corner is, the radius of the edge towards the
    flank, how far the middle of the car lies outside of the outline, how far the next stretch arches.
    width, belt: (z, value) half width of the body and height of the window line."""

    def __init__(self, path, width, belt, sill=0.20, waist=0.62, tuck=0.055, shoulder=0.028, ledge=0.014, lean=0.27, bend=0.24, lod=0):
        self.lod, self.sill, self.waist, self.tuck, self.shoulder, self.ledge, self.lean, self.bend = lod, sill, waist, tuck, shoulder, ledge, lean, bend
        self.width_at = PchipInterpolator(*np.array(width, float).T)
        self.belt_at = PchipInterpolator(*np.array(belt, float).T)
        self._trace([tuple(p) + (0.0,) * (6 - len(p)) for p in path])
        self._edge()

    # --- The outline ---------------------------------------------------------------------------------

    def _trace(self, path):
        c = np.array([p[:2] for p in path], float)
        soft = np.array([p[2:5] for p in path], float)
        bulge = [p[5] for p in path]
        n, out = len(c), []
        turn = FILLET[self.lod]
        ends = []
        for i in range(n):
            if i in (0, n - 1) or turn == 0 or soft[i, 0] < 1e-4:
                ends.append((c[i], c[i], [c[i]]))
                continue
            u, v = c[i - 1] - c[i], c[i + 1] - c[i]
            f = min(soft[i, 0], np.linalg.norm(u) * 0.48, np.linalg.norm(v) * 0.48)
            a, b = c[i] + u / np.linalg.norm(u) * f, c[i] + v / np.linalg.norm(v) * f
            ends.append((a, b, [a * (1 - t) ** 2 + 2 * c[i] * t * (1 - t) + b * t * t for t in np.linspace(0, 1, turn + 1)]))
        for i in range(n):
            for q in ends[i][2]:
                out.append((*q, soft[i, 1], soft[i, 2]))
            if i == n - 1:
                break
            a, b = ends[i][1], ends[i + 1][0]
            l = np.linalg.norm(b - a)
            m = max(int(round(l / STEP[self.lod])), 1)
            if bulge[i] and self.lod < 3:
                m = max(m, 2)
            side = np.array([-(b - a)[1], (b - a)[0]]) / max(l, 1e-9)
            for t in np.arange(1, m) / m:
                q = a + (b - a) * t + side * bulge[i] * 4 * t * (1 - t)
                # The edge changes along the straight, evenly from one corner to the next.
                e = t * t * (3 - 2 * t)
                out.append((*q, *(soft[i, 1:3] * (1 - e) + soft[i + 1, 1:3] * e)))
        out = np.array(out)
        keep = np.concatenate([[True], np.linalg.norm(np.diff(out[:, :2], axis=0), axis=1) > 1e-5])
        self.line = out = out[keep]
        way = np.diff(out[:, :2], axis=0)
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        way = np.vstack([way[:1], way[:-1] + way[1:], way[-1:]])
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        # Away from the car.
        self.out = np.column_stack([-way[:, 1], way[:, 0]])
        self.s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(out[:, :2], axis=0), axis=1))])

    def _edge(self):
        """Where flank and band meet."""
        if self.lod == 3:
            self.line[:, 2] = 0.0
        r = self.line[:, 2:3]
        self.rim = self.line[:, :2] - self.out * r
        self.rim_x = self.flank(self.rim[:, 0], self.rim[:, 1])
        e = 0.004
        ahead = self.rim + self.out * e
        self.slope = (self.flank(ahead[:, 0], ahead[:, 1]) - self.rim_x) / e
        r = r[:, 0]
        self.top_x = self.rim_x + np.minimum(self.slope, 0.0) * r - r * 1.15

    def flank(self, z, y):
        """Half width of the body at a point of its side."""
        z, y = np.asarray(z, float), np.asarray(y, float)
        z = np.clip(z, self.width_at.x[0], self.width_at.x[-1])
        w, belt = self.width_at(z), self.belt_at(z)
        below = np.clip((self.waist - y) / max(self.waist - self.sill, 1e-3), 0, 1.3)
        above = np.clip((y - self.waist) / np.maximum(belt - self.waist, 1e-3), 0, 1)
        over = np.maximum(y - belt, 0.0)
        t = np.clip(over / 0.02, 0, 1)
        return w * (1 - self.tuck * below ** 2) - self.shoulder * above ** 2 - self.ledge * t * t * (3 - 2 * t) - self.lean * over - self.bend * over ** 2

    # --- Places on the outline -------------------------------------------------------------------------

    def _where(self, column, value, first, last):
        """Length along the outline at which z or y takes a value, between two shares of the way."""
        n = len(self.s)
        a, b = int(first * (n - 1)), int(np.ceil(last * (n - 1)))
        v = self.line[a:b + 1, column]
        for i in range(len(v) - 1):
            if (v[i] - value) * (v[i + 1] - value) <= 0 and v[i] != v[i + 1]:
                return float(self.s[a + i] + (self.s[a + i + 1] - self.s[a + i]) * (value - v[i]) / (v[i + 1] - v[i]))
        return float(self.s[a] if abs(v[0] - value) < abs(v[-1] - value) else self.s[b])

    def nose(self, y):
        """Length at which the front is this high."""
        top = int(np.argmax(self.line[:, 1])) / (len(self.s) - 1)
        return self._where(1, y, 0.0, top)

    def tail(self, y):
        top = int(np.argmax(self.line[:, 1]))
        n = len(self.s)
        v = self.line[:, 1]
        for i in range(n - 2, top, -1):
            if (v[i] - y) * (v[i + 1] - y) <= 0 and v[i] != v[i + 1]:
                return float(self.s[i] + (self.s[i + 1] - self.s[i]) * (y - v[i]) / (v[i + 1] - v[i]))
        return float(self.s[-1])

    def over(self, z):
        """Length at which the upper side of the car passes z."""
        a = int(np.argmin(self.line[:, 0]))
        b = int(np.argmax(self.line[:, 0]))
        n = len(self.s) - 1
        return self._where(0, z, a / n, b / n)

    def edge_x(self, s):
        """Half width of the band's flat part there."""
        return np.interp(s, self.s, self.top_x)

    def at(self, s, x=0.0, up=0.0):
        """A point on the band: length along the outline, sideways, height above the paint."""
        z, y = np.interp(s, self.s, self.line[:, 0]), np.interp(s, self.s, self.line[:, 1])
        m = np.array([np.interp(s, self.s, self.out[:, 0]), np.interp(s, self.s, self.out[:, 1])])
        m /= np.linalg.norm(m)
        c = np.interp(s, self.s, self.line[:, 3]) * max(1 - (x / self.edge_x(s)) ** 2, 0) + up
        return np.array([x, y + m[1] * c, z + m[0] * c])

    def top(self, z):
        """Height at which the flank ends below the roof."""
        a, b = int(np.argmin(self.rim[:, 0])), int(np.argmax(self.rim[:, 0]))
        r = self.rim[min(a, b):max(a, b) + 1]
        order = np.argsort(r[:, 0], kind="stable")
        return np.interp(z, r[order, 0], r[order, 1])

    # --- The two sheets, right half ----------------------------------------------------------------------

    def band(self):
        lam, across = EDGE[self.lod], ACROSS[self.lod]
        rows, uv = [], []
        for i in range(len(self.s)):
            z, y, r, c = self.line[i]
            m = np.array([0.0, self.out[i, 1], self.out[i, 0]])
            foot = np.array([0.0, self.rim[i, 1], self.rim[i, 0]])
            xa, xb, g = self.rim_x[i], self.top_x[i], self.slope[i]
            k = 2 * c / max(xb, 0.05)
            h = np.clip((r - k * (xa - xb)) / max(1 + k * g, 0.2), 0.0, r * 1.5)
            row, own = [], []
            for l in lam:
                x = xa * (1 - l) ** 2 + 2 * (xa + g * h) * l * (1 - l) + xb * l * l
                up = 2 * h * l * (1 - l) + r * l * l
                row.append(foot + m * up + np.array([x, 0, 0]))
                own.append((x + (1 - l) * r * 0.4, self.s[i]))
            for a in across:
                x = xb * a
                row.append(foot + m * (r + c * (1 - a * a)) + np.array([x, 0, 0]))
                own.append((x, self.s[i]))
            rows.append(row)
            uv.append(own)
        g, uv = np.array(rows), np.array(uv)
        return _sheet(g, uv)

    def side(self):
        """The flank: points on a loose grid, with those of the rim and of the lower edge."""
        dz, dy = FLANK[self.lod]
        rim = self.rim
        ends = rim[-1], rim[0]
        n = max(int(np.ceil(abs(ends[0][0] - ends[1][0]) / dz)), 1)
        low = np.column_stack([np.linspace(ends[0][0], ends[1][0], n + 1)[1:-1], np.linspace(ends[0][1], ends[1][1], n + 1)[1:-1]])
        outline = np.vstack([rim, low])
        pts = [outline]
        z0, z1 = rim[:, 0].min(), rim[:, 0].max()
        if self.lod < 3:
            zz = np.linspace(z0, z1, max(int((z1 - z0) / dz), 1) + 1)
            top = float(rim[:, 1].max())
            for j, y in enumerate(np.arange(self.sill + dy * 0.7, top, dy)):
                pts.append(np.column_stack([zz + (j % 2 - 0.5) * dz * 0.5, np.full(len(zz), y)]))
            # Along the window line the body has a step.
            for up in (-0.012, 0.022) if self.lod < 2 else (0.0,):
                fine = np.linspace(z0, z1, max(int((z1 - z0) / dz * 1.3), 1) + 1)
                line = np.column_stack([fine, self.belt_at(np.clip(fine, self.belt_at.x[0], self.belt_at.x[-1])) + up])
                near = np.concatenate(pts[1:]) if len(pts) > 1 else np.zeros((0, 2))
                if len(near):
                    far = np.abs(near[:, 1] - self.belt_at(np.clip(near[:, 0], self.belt_at.x[0], self.belt_at.x[-1]))) > dy * 0.45
                    pts = [outline, near[far]]
                self._lines = getattr(self, "_lines", []) + [line]
            pts += self._lines
        inner = np.concatenate(pts[1:]) if len(pts) > 1 else np.zeros((0, 2))
        if len(inner):
            seg = np.linalg.norm(np.roll(outline, -1, 0) - outline, axis=1)
            gap = np.min(np.linalg.norm(inner[:, None] - outline[None], axis=2), axis=1)
            inner = inner[inside(inner, outline) & (gap > min(dy * 0.45, float(np.median(seg)) * 0.7)) & (_reach(inner, outline) > dy * 0.22)]
        q = np.vstack([outline, inner])
        tri = Delaunay(q).simplices
        tri = tri[inside(q[tri].mean(1), outline)]
        a, b, c = q[tri[:, 0]], q[tri[:, 1]], q[tri[:, 2]]
        area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
        tri = tri[np.abs(area) > 1e-7]
        area = area[np.abs(area) > 1e-7]
        # Seen from the right, front to the right: clockwise in (z, y).
        tri = np.where((area > 0)[:, None], tri[:, ::-1], tri)
        x = self.flank(q[:, 0], q[:, 1])
        x[:len(rim)] = self.rim_x
        v = np.zeros((len(tri), 3, WIDTH))
        v[:, :, 0], v[:, :, 1], v[:, :, 2] = x[tri], q[tri][:, :, 1], q[tri][:, :, 0]
        v[:, :, 6], v[:, :, 7] = v[:, :, 2], -v[:, :, 1]
        return Sheet(v, "PAINT")

    def sheets(self, thick=None):
        """Flank and band with one skin of light over both. thick(points) -> how far below the paint
        the inside of the body lies."""
        side, band = self.side(), self.band()
        whole = join(side, band)
        whole.metal[:] = True
        smooth(whole, 180.0)
        n = whole.v[:, :, N].copy()
        # The sheet ends in the middle of the car, where its other half begins.
        mid = np.abs(whole.v[:, :, 0]) < 1e-6
        n[mid, 0] = 0.0
        t = np.full(whole.v.shape[:2], 0.045) if thick is None else thick(whole.v[:, :, P])
        whole.v[:, :, Q] = whole.v[:, :, P] - n * t[:, :, None]
        smooth(whole, 38.0 if self.lod < 2 else 50.0)
        whole.v[mid, 3] = 0.0
        whole.v[:, :, N] /= np.maximum(np.linalg.norm(whole.v[:, :, N], axis=2, keepdims=True), 1e-9)
        a = len(side)
        return whole.pick(slice(0, a)), whole.pick(slice(a, None))


def _sheet(g, uv):
    """A grid of points [row][column] as triangles."""
    n, m = g.shape[:2]
    v = np.zeros((n, m, WIDTH))
    v[:, :, P], v[:, :, T] = g, uv
    a, b, c, d = v[:-1, :-1], v[:-1, 1:], v[1:, 1:], v[1:, :-1]
    # The shorter diagonal bends less.
    cut = np.linalg.norm(a[:, :, P] - c[:, :, P], axis=2) <= np.linalg.norm(b[:, :, P] - d[:, :, P], axis=2)
    one = np.where(cut[:, :, None, None], np.stack([a, b, c], 2), np.stack([a, b, d], 2))
    two = np.where(cut[:, :, None, None], np.stack([a, c, d], 2), np.stack([b, c, d], 2))
    s = Sheet(np.concatenate([one.reshape(-1, 3, WIDTH), two.reshape(-1, 3, WIDTH)]), "PAINT")
    s.lane = np.tile(np.arange(m - 1), (n - 1) * 2)
    return s.pick(s.area() > 1e-8)


def inside(pts, poly):
    """Which points lie inside a closed line."""
    x, y = pts[:, 0:1], pts[:, 1:2]
    a, b = poly, np.roll(poly, -1, 0)
    cross = (a[None, :, 1] > y) != (b[None, :, 1] > y)
    with np.errstate(divide="ignore", invalid="ignore"):
        at = (b[None, :, 0] - a[None, :, 0]) * (y - a[None, :, 1]) / (b[None, :, 1] - a[None, :, 1]) + a[None, :, 0]
    return ((cross & (x < at)).sum(1) % 2) == 1


def _reach(pts, poly):
    """Distance of points from a closed line."""
    a, b = poly, np.roll(poly, -1, 0)
    e = b - a
    t = np.clip(((pts[:, None] - a[None]) * e[None]).sum(2) / np.maximum((e * e).sum(1), 1e-12)[None], 0, 1)
    return np.linalg.norm(pts[:, None] - (a[None] + e[None] * t[:, :, None]), axis=2).min(1)
