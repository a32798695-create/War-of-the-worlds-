"""Helpers for plans: roofs, bays, plans that also exist the other way round."""
import numpy as np


def slopes(z0, z1, eaves, rise, thick, flat, ridge=None, sides=(True, True)):
    """Planes of a ceiling under a roof with its ridge along x; ridge: its z if not in the middle."""
    m = (z0 + z1) / 2 if ridge is None else ridge
    out = []
    if sides[0]:
        s = rise / (m - z0)
        out.append((0.0, s, eaves - s * z0 - thick * np.sqrt(1 + s * s)))
    if sides[1]:
        s = rise / (z1 - m)
        out.append((0.0, -s, eaves + s * z1 - thick * np.sqrt(1 + s * s)))
    return out + [(0.0, 0.0, flat)]


def gable(x0, x1, eaves, rise, thick, flat):
    """The same with the ridge along z."""
    return [(b, a, c) for a, b, c in slopes(x0, x1, eaves, rise, thick, flat)]


def bay(cx, wall, w, out, inner, thick=0.10, facing=-1):
    """Outline of the floor in a canted bay of the kit, from the inner face of the wall outwards."""
    c = out * 0.85 * 0.7
    l = np.hypot(c, out)
    n = np.array([out, c]) / l                              # of the slanting side, inwards
    x0 = w / 2 - thick / n[0]                               # where its inner face meets the wall
    zf = out - thick
    x1 = x0 - zf * c / out
    f = facing
    p = [(-x0, inner), (-x0, wall), (-x1, wall + f * zf), (x1, wall + f * zf), (x0, wall), (x0, inner)]
    return [(cx + a, b) for a, b in p]


class Turned:
    """A plan written for one side of the street, and mirrored for the other."""
    def __init__(self, h, m=1):
        self.h, self.m = h, m

    def box(self, x0, x1, z0, z1):
        return (min(self.m * x0, self.m * x1), max(self.m * x0, self.m * x1), z0, z1)

    def zone(self, room, x0, x1, z0, z1, **kw):
        return room.zone(self.box(x0, x1, z0, z1), **kw)

    def door(self, a, b, x, z, along, hinge=1, **kw):
        """hinge: 1 on the side of larger x or z."""
        self.h.door(a, b, self.m * x, z, along, hinge=self._hinge(a, b, self.m * x, z, along, hinge), **kw)

    def _hinge(self, a, b, x, z, along, hinge):
        # In the frame of the wall of room a, s grows along t = (n.z, -n.x).
        n = np.array([0.0, 1.0]) if along == "x" else np.array([1.0, 0.0])
        face = n if self.h._side(a, x, z, n) else -n
        t = np.array([face[1], -face[0]])
        want = np.array([self.m * hinge, 0.0]) if along == "x" else np.array([0.0, hinge])
        return 1 if t @ want > 0 else -1

    def passage(self, a, b, x, z, along, **kw):
        self.h.passage(a, b, self.m * x, z, along, **kw)

    def spot(self, x, z, yaw, *more):
        return (self.m * x, z, self.m * yaw, *more)

    def stairs(self, room, x0, x1, z, going, rise, n, wall=-1, storey=0, back=True, **kw):
        """Between x0 and x1 with the first riser at z, climbing to the back (or the front); wall: -1 or 1, the
        side with the wall, 0: both, 2: none."""
        a, b, _, _ = self.box(x0, x1, 0, 0)
        wall = wall * self.m if wall in (-1, 1) else wall
        side = {-1: ("open", "wall"), 1: ("wall", "open"), 0: ("wall", "wall"), 2: ("open", "open")}[wall]
        if back:
            self.h.stairs(room, b, z, np.pi, b - a, going, rise, n, storey, left=side[0], right=side[1], **kw)
        else:
            self.h.stairs(room, a, z, 0.0, b - a, going, rise, n, storey, left=side[1], right=side[0], **kw)

    def rail(self, x0, z0, x1, z1, storey=1, **kw):
        a, b = (self.m * x0, z0), (self.m * x1, z1)
        self.h.rail(*((a, b) if self.m > 0 or z0 != z1 else (b, a)), storey, **kw)
