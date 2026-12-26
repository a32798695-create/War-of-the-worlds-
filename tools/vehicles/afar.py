"""Other people's cars, for whoever sees them from more than a dozen metres.

`middle`: the car one drives with a tenth of its corners: the body as parked cars have it from there, a
front door that opens, wheels that turn, and the inside drawn together to its large shapes.
`still`: the same body in one piece with dark windows, as a parked car, and `speck` for far away."""
import zlib

import numpy as np

import cars
from cabin import LEVER, PEDAL_BRAKE, PEDAL_GAS, REVS, RIM, SPEED, rod
from cars import DOOR_LEFT
from kernel import CODE, Kit
from sheets import N, P, T, inward, join, outline, smooth, split, wall
from thinning import thin


def coarse(sheet, size):
    """Draws the corners of each finish together that lie in one small cube of the room."""
    look = np.column_stack([sheet.code, np.round(sheet.tint * 200), np.round(sheet.par * 8), sheet.part]).astype(np.int64)
    _, region = np.unique(look, axis=0, return_inverse=True)
    p, uv = sheet.v[:, :, P].reshape(-1, 3), sheet.v[:, :, T].reshape(-1, 2)
    key = np.column_stack([np.repeat(region.reshape(-1), 3), np.floor(p / size).astype(np.int64)])
    _, own = np.unique(key, axis=0, return_inverse=True)
    own = own.reshape(-1)
    n = own.max() + 1
    count = np.bincount(own, minlength=n)
    mean = lambda a: np.column_stack([np.bincount(own, a[:, i], n) / count for i in range(a.shape[1])])
    at, place = mean(p), mean(uv)
    tri = own.reshape(-1, 3)
    ok = np.nonzero((tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2]))[0]
    # The same three corners in the same order are one triangle.
    low = tri[ok].argmin(1)
    turned = np.column_stack([tri[ok, (low + i) % 3] for i in range(3)])
    _, first = np.unique(turned, axis=0, return_index=True)
    ok = ok[np.sort(first)]
    out = sheet.pick(ok)
    out.v[:, :, P], out.v[:, :, T] = at[tri[ok]], place[tri[ok]]
    return smooth(out.pick(out.area() > 1e-6), 50.0)


def inside(m):
    """Seats, dashboard, doors and roof in large shapes, and a thin steering wheel."""
    c = m.cabin
    small = np.isin(c.part, [RIM, SPEED, REVS, PEDAL_GAS, PEDAL_BRAKE, LEVER])
    rough = coarse(c.pick(~small), 0.125)
    ring = c.pick(c.part == RIM).v[:, :, P].reshape(-1, 3) - m.rim
    r = float(np.linalg.norm(ring, axis=1).max()) - 0.012
    axis = np.asarray(m.axis, float) / np.linalg.norm(m.axis)
    right = np.array([1.0, 0, 0])
    up = np.cross(axis, right)
    a = np.linspace(0, 2 * np.pi, 13)[:-1]
    at = lambda q, t: np.asarray(m.rim) + (right * np.cos(t) + up * np.sin(t)) * q
    dark = (0.17, 0.17, 0.175)
    wheel = [rod([at(r, t) for t in a], 0.017, 3, "soft", dark, RIM, True)]
    wheel += [rod([at(0.02, t), at(r, t)], 0.022, 3, "soft", dark, RIM) for t in (0.0, np.pi, 1.5 * np.pi)]
    return join(rough, *wheel)


def middle(m, from_kit, halves, off_middle, turned):
    """Sheets of the car one drives, seen from some way off: outside, inside, glass."""
    s = cars.finish_spec(cars.SPECS[m.name](), 1)
    k = Kit(1, zlib.crc32(m.name.encode()))
    k.drive = True
    k.thick = m.thick
    cars.car(k, s)
    loose, _ = from_kit(k)
    skin = k.skin
    door, rest = split(skin, m.k.door, (2, 1), lambda t: t.lane < 0)
    door.part[:] = DOOR_LEFT
    see = lambda q: (q.code == CODE["DARKGLASS"]) & np.isin(q.part, (0, DOOR_LEFT))
    loop = off_middle(outline(door))
    edge, frame = wall(loop, inward(None), "PAINT"), wall(turned(loop), inward(None), "PAINT")
    edge.part[:] = DOOR_LEFT
    skin = thin(join(rest, door), 0.005, 16.0, 0.006)
    shell = join(skin.pick(~see(skin)), edge, frame)
    return join(halves(shell), loose), inside(m), halves(skin.pick(see(skin)))


def still(name, lod, from_kit):
    """A parked car as one piece."""
    k = Kit(lod, zlib.crc32(name.encode()))
    cars.car(k, cars.finish_spec(cars.SPECS[name](), lod))
    return from_kit(k)[0]
