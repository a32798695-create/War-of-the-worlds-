"""Pieces of a crown as they look from some way off, modelled leaf by leaf: bunches of shoots
at the end of a branch, a fringe of single leaves, gaps that stay open. The leaves are drawn
about half as large again as they are, so that in the small mips every leaf is still a dot of
its own and a crown 50 m away reads as leaves, not as blots. clumps.py puts them into the
second half of the leaf atlas."""
import numpy as np
from scipy.ndimage import gaussian_filter

from leaves import PX, SS, Spray, at, box_down, dress, pal, path, shade, srgb

# Outline, size (share of the cell), distance on the twig, colours, their weights.
BROAD = {
    "oak": ("oak", (0.050, 0.076), 0.027, ["#8f5a26", "#a9702c", "#6f4a22", "#b98a3c", "#7a6a2c", "#5e6428"], [5, 5, 3, 3, 3, 2]),
    "beech": ("beech", (0.044, 0.064), 0.023, ["#b5652b", "#c98435", "#9a5023", "#d6a048", "#8c7a30"], [5, 5, 3, 3, 1.5]),
    "maple": ("maple", (0.056, 0.084), 0.030, ["#b23a1d", "#d0611f", "#dd902c", "#8d2a1a", "#e0b040"], [4, 5, 4, 2, 2]),
    "birch": ("birch", (0.034, 0.050), 0.019, ["#d9b23c", "#c99c2e", "#b8a838", "#8f9234", "#e2c65a"], [5, 4, 3, 2, 2]),
    "lime": ("heart", (0.046, 0.068), 0.026, ["#d2b23e", "#b9a33a", "#979638", "#74822f", "#c98f32"], [4, 4, 4, 3, 1.5]),
    "hawthorn": ("haw", (0.034, 0.050), 0.019, ["#6d7d38", "#85903f", "#58682f", "#a88c38", "#a85a2c"], [5, 5, 4, 2.5, 1.5]),
    "box": ("beech", (0.032, 0.048), 0.017, ["#4a662c", "#5c7a38", "#3d5528", "#6f8d42", "#85964a"], [4, 5, 3, 3, 1.2]),
}
# Shoots hang (1) or stand out (0).
HANG = {"birch": 0.55, "lime": 0.12, "oak": 0.05, "beech": 0.10, "maple": 0.12, "pine": -0.15}
KINDS = [*BROAD, "ash", "willow", "pine"]
ROOT = np.array([0.5, 0.86])


class Mass(Spray):
    """Nothing may reach over the edge of the cell, where it would be cut off in a straight line."""

    def inside(self, at, size):
        return (np.abs(np.asarray(at)[:, :2] - 0.5) < 0.488 - np.asarray(size)[:, None] * 0.55).all(1)

    def leaf(self, kind, at, z, phi, size, colors, **more):
        k = self.inside(at, size)
        super().leaf(kind, np.asarray(at)[k], np.asarray(z)[k], np.asarray(phi)[k], np.asarray(size)[k], colors[k], **more)

    def needles(self, at, z, phi, length, width, colors, **more):
        k = self.inside(at, np.asarray(length) * 1.6)
        super().needles(at[k], z[k], phi[k], length[k], width, colors[k], **more)


def bunches(s, count, color="#4b3a2b", shoots=(5, 8), fan=1.15, hang=0.0, wide=0.34):
    """The end of a branch: from its foot at the lower edge twigs lead to bunches of shoots with
    gaps between them, some in front and some behind. Returns the shoots, one list per bunch."""
    rng = s.rng
    spots = []
    while len(spots) < count:
        # The place that is farthest from those before, out of a few.
        q = [np.array([0.5, 0.49]) + r * wide * np.array([np.sin(a), np.cos(a)]) for r, a in zip(np.sqrt(rng.random(7)), rng.uniform(0, 6.283, 7))]
        spots.append(max(q, key=lambda c: min([np.hypot(*(c - o)) for o in spots] or [1.0])))
    out = []
    for k, c in enumerate(spots):
        z = 0.24 * ((k * 0.618) % 1.0)
        way = c - ROOT
        far, turn = np.hypot(*way), np.arctan2(way[0], -way[1])
        twig = path(ROOT + rng.normal(0, 0.015, 2), turn + rng.normal(0, 0.1), far, 0.0, rng, 14, z0=z - 0.03, wobble=0.06)
        s.stem(twig, 0.0050, 0.0022, srgb(color))
        size = rng.uniform(0.10, 0.155)
        n = int(rng.integers(*shoots))
        fine = []
        for j in range(n):
            q, d = at(twig, [1.0 - 0.30 * rng.random() * size / 0.13])
            a = turn + fan * (2 * (j + rng.uniform(0.2, 0.8)) / n - 1)
            a += hang * np.sin(np.pi - a) * 1.1
            b = path(q[0], a, size * rng.uniform(0.75, 1.30), rng.normal(0, 0.4), rng, 10, z0=q[0, 2] + rng.uniform(0, 0.06), wobble=0.09)
            s.stem(b, 0.0024, 0.0012, srgb(color))
            fine.append(b)
        out.append(fine)
    return out


def broad(s, name):
    outline, size, gap, colours, weights = BROAD[name]
    all_ = []
    for b in bunches(s, 10 if name in ("hawthorn", "box", "birch") else 9, hang=HANG.get(name, 0.0)):
        # The first shoot of dress() keeps its foot bare.
        dress(s, b, gap, outline, size, colours, weights, whorl=2, tilt=0.55, stalk=0.25, count=24, skip=0.14, first=0.05)
        all_ += b
    if name == "hawthorn":
        n, rng = 40, s.rng
        c = np.array([at(all_[i], [rng.uniform(0.3, 1)])[0][0] for i in rng.integers(0, len(all_), n)])
        s.leaf("berry", c[:, :2], c[:, 2] + 0.05, np.zeros(n), np.full(n, 0.016), pal(rng, n, ["#9c1f16", "#b52a1a", "#7a1712"]), tilt=0.1, curl=-1.2, rough=0.3, count=12, mark=3)


def ash(s):
    """Feathered leaves in loose bunches at the ends of the twigs."""
    rng = s.rng
    for b in bunches(s, 10, "#55503f", shoots=(2, 4), fan=0.8):
        for a in b:
            for j in range(4):
                q, d = at(a, [1.0 - 0.16 * j])
                turn = d[0] + np.pi / 2 + (j - 1.5) * 0.75 + rng.normal(0, 0.15)
                r = path(q[0], turn, rng.uniform(0.11, 0.16), rng.normal(0, 0.35), rng, 8, z0=q[0, 2] + rng.uniform(0, 0.05))
                s.stem(r, 0.0016, 0.0010, srgb("#7d7a3c"))
                t = np.repeat(np.linspace(0.25, 0.90, 3), 2)
                p, dd = at(r, t)
                phi = np.concatenate([dd + np.tile([1.0, -1.0], 3) * 1.0, [dd[-1]]])
                c = np.concatenate([p, r[-1:]])
                size = rng.uniform(0.046, 0.064, 7)
                pos = c[:, :2] + np.stack([np.cos(phi), np.sin(phi)], 1) * (size * 0.54)[:, None]
                tone = pal(rng, 1, ["#a9a638", "#8c9634", "#c6b548", "#75862f"], [4, 4, 3, 2], 0.22)
                s.leaf("leaflet", pos, c[:, 2] + 0.004 + rng.uniform(0, 0.02, 7), phi, size, tone * (1 + rng.normal(0, 0.12, (7, 1))), tilt=0.45, count=16)


def willow(s):
    """Switches that hang from the upper edge."""
    rng = s.rng
    for k in range(34):
        x = 0.5 + rng.uniform(-0.40, 0.40)
        top = rng.uniform(0.03, 0.30)
        a = path((x, top), np.pi + (0.5 - x) * 0.25, rng.uniform(0.38, 0.66) * (1.15 - abs(x - 0.5)), rng.normal(0, 0.12), rng, 20, z0=rng.uniform(0, 0.20), wobble=0.03)
        s.stem(a, 0.0026, 0.0014, srgb("#7c7434"))
        tone = ["#9fa055", "#b8ab50", "#808b4a", "#c9b85c", "#6f7d45"]
        dress(s, [a], 0.022, "narrow", (0.070, 0.105), [tone[k % 5], tone[(k * 2 + 1) % 5]], angle=0.50, tilt=0.4, stalk=0.0, count=12, skip=0.12)


def pine(s):
    """Bottle brushes at the ends of bare twigs."""
    rng = s.rng
    for b in bunches(s, 11, "#6b5138", shoots=(4, 6), fan=1.0, hang=HANG["pine"]):
        for a in b:
            n = 120
            t = rng.uniform(0.25, 1.0, n)
            q, d = at(a, t)
            turn = d + rng.choice([-1, 1], n) * rng.uniform(0.15, 1.05, n) * (1.2 - 0.6 * t)
            s.needles(q[:, :2], q[:, 2] + rng.uniform(-0.01, 0.05, n), turn, rng.uniform(0.055, 0.085, n), 0.0050, pal(rng, n, ["#46603f", "#567049", "#35492f", "#6a7f4e"], [4, 4, 3, 2], 0.25))


def paint(name, seed):
    """One cell. Returns colour (linear), normal xy, light let through and roughness, cover."""
    s = Mass(seed)
    if name in BROAD:
        broad(s, name)
    else:
        globals()[name](s)
    # Every leaf has a tone of its own, as if some were lit and some were not.
    s.colors = [c * np.clip(s.rng.normal(1.0, 0.24, (len(c), 1)), 0.45, 1.6).astype(np.float32) if len(c) > 1 else c for c in s.colors]
    hit, col, n, through, rough = shade(s)
    # What lies deep in the crown is in the shade of the twigs in front.
    high = np.clip(s.gb.z / 0.28, 0, 1)
    front = gaussian_filter((s.gb.z > 0.15).astype(np.float32), 0.012 * PX * SS)
    col = col * ((0.62 + 0.46 * high) * (1 - 0.35 * np.roll(front, (int(0.02 * PX * SS), 0), (0, 1)) * (high < 0.5)))[..., None]
    a = box_down(hit, SS)
    pre = lambda x: box_down(x * hit.reshape(hit.shape + (1,) * (x.ndim - 2)), SS)
    return pre(col), np.stack([pre(n[..., 0]), pre(-n[..., 1])], -1) * 0.85, np.stack([pre(through), pre(rough)], -1), a
