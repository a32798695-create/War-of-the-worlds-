"""Trees. Broadleaves and pines grow by space colonisation inside a crown shape, spruce and
larch in whorls; branch thickness follows the number of twigs a branch carries."""
import numpy as np
from numba import njit

from mesh import BARK, CELLS, CLUMP, PLAIN, Plant, unit

# Size in metres on screen at which the coarser levels take over: about 26, 58 and 95 m at 1080p.
EDGES = (0.030, 0.068, 0.112)


@njit(cache=True)
def _colonise(pts, pos, par, n0, step, influence, kill, limit, lift, jitter, seed):
    np.random.seed(seed)
    P = pts.shape[0]
    near = np.full(P, -1)
    dist = np.full(P, 1e9)
    alive = np.ones(P, np.bool_)
    kids = np.zeros(pos.shape[0], np.int64)
    n = n0
    fresh = 0
    for _ in range(400):
        for p in range(P):
            if not alive[p]:
                continue
            for i in range(fresh, n):
                d = np.sqrt((pts[p, 0] - pos[i, 0]) ** 2 + (pts[p, 1] - pos[i, 1]) ** 2 + (pts[p, 2] - pos[i, 2]) ** 2)
                if d < dist[p]:
                    dist[p], near[p] = d, i
            if dist[p] < kill:
                alive[p] = False
        fresh = n
        acc = np.zeros((n, 3))
        cnt = np.zeros(n)
        for p in range(P):
            if alive[p] and dist[p] < influence:
                i = near[p]
                for k in range(3):
                    acc[i, k] += (pts[p, k] - pos[i, k]) / dist[p]
                cnt[i] += 1
        made = 0
        for i in range(fresh):
            if cnt[i] == 0 or kids[i] >= 3 or n >= limit:
                continue
            d = acc[i] / cnt[i]
            d = d / (np.sqrt((d * d).sum()) + 1e-9)
            if par[i] >= 0:
                q = pos[i] - pos[par[i]]
                d = d + 0.55 * q / (np.sqrt((q * q).sum()) + 1e-9)
            d[1] += lift
            for k in range(3):
                d[k] += np.random.normal(0, jitter)
            d = d / (np.sqrt((d * d).sum()) + 1e-9)
            new = pos[i] + d * step
            clash = False
            for j in range(max(0, n - 4000), n):
                if (pos[j, 0] - new[0]) ** 2 + (pos[j, 1] - new[1]) ** 2 + (pos[j, 2] - new[2]) ** 2 < (0.45 * step) ** 2:
                    clash = True
                    break
            if clash:
                continue
            pos[n] = new
            par[n] = i
            kids[i] += 1
            n += 1
            made += 1
        if made == 0:
            break
    return n


def crown_points(rng, count, shape, base, top, radius, lobes=0.28, hollow=0.45):
    """Random points in a crown. shape(t) gives the relative radius from base (0) to top (1)."""
    out = []
    k1, k2, k3 = rng.uniform(0, 6.28, 3)
    while len(out) < count:
        t, a = rng.random(), rng.uniform(0, 2 * np.pi)
        r = shape(t)
        if rng.random() > r * r + 0.05:
            continue
        r *= radius * (1 + lobes * (0.6 * np.sin(2 * a + k1 + t * 4) + 0.4 * np.sin(5 * a + k2 - t * 7) + 0.3 * np.sin(k3 + t * 11)))
        r *= rng.random() ** hollow
        out.append((np.cos(a) * r, base + (top - base) * t, np.sin(a) * r))
    return np.array(out)


class Skeleton:
    """Branch graph with radii, swing and phase per node, cut into chains."""

    def __init__(self, rng, trunk, points, step, influence, kill, trunk_r, tip_r, power, lift=0.05, jitter=0.10, limit=6000, seed=1, smooth=2):
        n0 = len(trunk)
        pos = np.zeros((limit, 3))
        par = np.full(limit, -1)
        pos[:n0] = trunk
        par[1:n0] = np.arange(n0 - 1)
        n = _colonise(points, pos, par, n0, step, influence, kill, limit, lift, jitter, seed)
        self.pos, self.par = pos[:n].copy(), par[:n].copy()
        self._weigh(trunk_r, tip_r, power)
        for _ in range(smooth):
            q = self.pos.copy()
            for c in self.chains:
                if len(c) > 2:
                    q[c[1:-1]] = self.pos[c[1:-1]] * 0.5 + (self.pos[c[:-2]] + self.pos[c[2:]]) * 0.25
            q[0] = self.pos[0]
            self.pos = q

    def _weigh(self, trunk_r, tip_r, power):
        n = len(self.par)
        load = np.zeros(n)
        kids = np.bincount(self.par[self.par >= 0], minlength=n)
        load[kids == 0] = 1.0
        best, most = np.full(n, -1), np.zeros(n)
        for i in range(n - 1, 0, -1):
            p = self.par[i]
            load[p] += load[i]
            if load[i] >= most[p]:
                most[p], best[p] = load[i], i
        self.load, self.rad = load, tip_r + (trunk_r - tip_r) * (load / load[0]) ** (1 / power)
        self.tips = kids == 0
        self.chains = []
        start = [0]
        for i in range(1, n):
            if best[self.par[i]] != i:
                start.append(i)
        for s in start:
            c = [s] if s == 0 else [self.par[s], s]
            while best[c[-1]] >= 0:
                c.append(best[c[-1]])
            self.chains.append(np.array(c))
        reach = np.abs(self.pos[:, [0, 2]] - self.pos[0, [0, 2]]).max() + 0.5
        self.sway, self.phase = np.zeros(n), np.zeros(n)
        limb = np.zeros(n, int)
        for i in range(1, n):
            p = self.par[i]
            l = np.linalg.norm(self.pos[i] - self.pos[p])
            self.sway[i] = self.sway[p] + l / reach * (1 - (self.rad[i] / trunk_r) ** 0.6)
            limb[i] = i if (self.rad[p] > trunk_r * 0.5 and best[p] != i) else limb[p]
        self.phase = (limb * 0.6180339) % 1.0
        self.sway = np.clip(self.sway * 0.8, 0, 0.9)

    def heading(self):
        d = np.zeros_like(self.pos)
        d[1:] = self.pos[1:] - self.pos[self.par[1:]]
        d[0] = (0, 1, 0)
        return unit(d)


def wood(plant, sk, bark, thresholds=(0.014, 0.034, 0.068, 0.12), keep=(3, 5, 8, 12), light=None, roots=0.55, wrap=None):
    """Tubes for all chains thicker than the threshold of each level."""
    trunk_r = sk.rad[0]
    lob = np.random.default_rng(len(sk.pos)).uniform(0, 6.28, 3)

    def flare(pts, a):
        y = np.maximum(pts[:, 1:2] - pts[0, 1], 0)
        f = np.exp(-y / (trunk_r * 1.3))
        return 1 + roots * f * (0.75 + 0.45 * np.cos(3 * a[None] + lob[0]) + 0.30 * np.cos(5 * a[None] + lob[1]))
    for lod in range(len(plant.parts)):
        for k, c in enumerate(sk.chains):
            r = sk.rad[c]
            if k and r[1 if len(r) > 1 else 0] < thresholds[lod]:
                continue
            m = len(c)
            if k:
                r = r.copy()
                r[0] = min(r[0], r[1] * 1.25)
            use = np.unique(np.concatenate([np.arange(0, m, keep[lod]), [m - 1]])) if k else np.unique(np.concatenate([[0], [1] if lod < 2 else [], np.arange(2 if lod == 0 else keep[lod] // 2, m, 2 if lod == 0 else keep[lod]), [m - 1]]).astype(int))
            if lod:
                thin = use[r[use] > thresholds[lod] * 0.35]
                use = thin if len(thin) > 1 else use[:2]
            if len(use) < 2:
                continue
            big = r.max()
            sides = ((10, 6, 4, 3), (7, 5, 3, 3), (5, 3, 3, 3), (3, 3, 3, 3))[0 if big > 0.14 else 1 if big > 0.06 else 2 if big > 0.025 else 3][lod]
            p = sk.pos[c[use]]
            ao = np.ones(len(use)) if light is None else light(p)
            plant.tube(lod, p, r[use], sides, BARK[bark], sk.phase[c[-1]], ao, sk.sway[c[use]], flare=flare if k == 0 and lod < 3 else None, wrap=wrap)


def crown_light(center, radii, low=0.38):
    """Less light deep in the crown and under it."""
    def f(p):
        q = (p - center) / radii
        d = np.linalg.norm(q, axis=-1)
        return np.clip(low + (1 - low) * np.clip((d - 0.30) / 0.62, 0, 1) ** 1.2 * (0.80 + 0.20 * np.clip(q[..., 1], -1, 1)), low, 1.0)
    return f


def spread_out(points, count):
    """Order of points in which every next one is as far as possible from those before it."""
    count = min(count, len(points))
    pick = [int(np.argmax(points[:, 1]))]
    d = np.linalg.norm(points - points[pick[0]], axis=1)
    for _ in range(count - 1):
        pick.append(int(np.argmax(d)))
        d = np.minimum(d, np.linalg.norm(points - points[pick[-1]], axis=1))
    return np.array(pick)


class Lobes:
    """A crown is a heap of leafy masses, one on every limb. Each has a light and a dark side of
    its own, and shade gathers where two of them meet."""

    def __init__(self, tips, center, light, size=3.4):
        count = int(np.clip(np.prod(np.ptp(tips, axis=0)) / size ** 3 * 0.75, 5, 18))
        seeds = tips[spread_out(tips, count)]
        for _ in range(3):
            near = np.linalg.norm(tips[:, None] - seeds[None], axis=2).argmin(1)
            seeds = np.array([tips[near == k].mean(0) if (near == k).any() else seeds[k] for k in range(count)])
        self.seeds, self.radius = seeds, max(np.linalg.norm(tips - seeds[near], axis=1).mean() * 1.5, 0.3)
        self.center, self._light = center, light

    def _near(self, p):
        return np.sort(np.linalg.norm(p[:, None] - self.seeds[None], axis=2), axis=1)[:, :2], np.linalg.norm(p[:, None] - self.seeds[None], axis=2).argmin(1)

    def middle(self, p):
        """The point from which the leaves at p seem to bulge."""
        return self.seeds[self._near(p)[1]] * 0.55 + self.center * 0.45

    def light(self, p):
        d, _ = self._near(p)
        # 0 where two lobes touch, 1 well inside one of them.
        own = np.clip((d[:, 1] - d[:, 0]) / self.radius, 0, 1)
        return self._light(p) * (0.66 + 0.34 * own ** 0.7)


def rooted(sk, nodes, reach):
    """For every node the place on its own branch that lies `reach` further in."""
    out = np.empty((len(nodes), 3))
    for k, (n, r) in enumerate(zip(nodes, np.broadcast_to(reach, (len(nodes),)))):
        i = n
        while sk.par[i] >= 0 and np.linalg.norm(sk.pos[i] - sk.pos[n]) < r:
            i = sk.par[i]
        out[k] = sk.pos[i]
    return out


def leafage(plant, sk, rng, cell, counts, size, light, max_load=3, droop=0.15, spread=0.6, aspect=1.0, crown=0.62, growth=(1.0, 1.42, 2.0, 2.7), extra=None, fold=0.35, outward=0.25, clump=(2.0, 1.0)):
    """Cards on the thin ends of the branches, for each level fewer and larger ones."""
    heads = sk.heading()
    rng_c = np.random.default_rng(len(sk.pos))
    ends = np.nonzero(sk.load <= max_load)[0]
    ends = ends[sk.pos[ends, 1] > 0.5]
    weight = np.where(sk.tips[ends], 2.0, 1.0)
    order = ends[rng.choice(len(ends), max(counts), replace=max(counts) > len(ends), p=weight / weight.sum())]
    n = len(order)
    lobes = Lobes(sk.pos[ends], plant.center, light)
    light = lobes.light
    out = unit(sk.pos[order] - plant.center)
    axis = unit(heads[order] * 0.9 + rng.normal(0, spread, (n, 3)) + out * outward + np.array([0, -droop, 0]))
    ref = unit(np.array([0, 1.0, 0]) * 0.9 + out * 0.5 + rng.normal(0, 0.45, (n, 3)))
    base = sk.pos[order] - axis * size * 0.10
    jitter = rng.uniform(0.75, 1.25, n)
    cells = np.full(n, CELLS.index(cell))
    if extra is not None:
        cells[rng.random(n) < extra[1]] = CELLS.index(extra[0])
    if clump is not None:
        even = ends[spread_out(sk.pos[ends], max(int(counts[0] * 0.40 * clump[1]), 5))]
        out_c = unit(sk.pos[even] - plant.center)
        cells = np.resize(cells, max(len(cells), len(even)))
    for lod, count in enumerate(counts):
        k = slice(0, count)
        s = size * growth[lod] * jitter[k]
        if lod == 0 or clump is None:
            plant.cards(lod, base[k], axis[k], ref[k], s, s * aspect, cells[:count], light(base[k] + axis[k] * s[:, None] * 0.6), sk.sway[order[k]], sk.phase[order[k]], np.random.default_rng(7), fold=fold, crown=crown, folded=lod < 1, center=lobes.middle(base[k]))
        elif lod < 3:
            # What sticks out of the crown all around makes the outline leafy: single twigs up
            # close, clumps where a twig would look like one giant leaf.
            reach = np.abs(sk.pos[ends] - plant.center).max(0)
            rim = np.argsort(-np.linalg.norm((sk.pos[order] - plant.center) / reach, axis=1), kind="stable")
            rim = rim[:max(int(count * (1.0, 0.8)[lod - 1]), 6)]
            s = size * (0.95, 0.80 * (clump or (2.0,))[0])[lod - 1] * jitter[rim]
            at = sk.pos[order[rim]]
            up = unit(axis[rim] * 0.6 + out[rim] * 0.9 + np.array([0, 0.25, 0]))
            foot, lit = at - up * s[:, None] * 0.15, np.clip(light(at) * 1.08, 0, 1)
            if lod == 2:
                # A clump is the end of a branch: its foot lies further in on the same branch, so
                # that nothing hangs in the air.
                foot = rooted(sk, order[rim], s * 0.60)
                up = unit(at + out[rim] * 0.30 * s[:, None] - foot + rng_c.normal(0, 0.12, (len(rim), 3)) * s[:, None])
                lit = np.stack([light(foot), np.clip(light(at) * 1.10, 0, 1)], 1)
            plant.cards(lod, foot, up, rng_c.normal(0, 1, (len(rim), 3)), s, s * (aspect if lod == 1 else 1.0), cells[rim] + (0 if lod == 1 else CLUMP), lit, sk.sway[order[rim]], sk.phase[order[rim]], np.random.default_rng(7), fold=fold, crown=crown if lod == 1 else max(crown, 0.88), folded=False, center=lobes.middle(at))
        if clump is None:
            continue
        # Clumps: a few fill the crown up close, further away they are all of it.
        share, grow = ((0.17, 0.92), (0.36, 0.92), (0.20, 1.22), (0.115, 1.62))[lod]
        m = min(max(int(counts[0] * share * clump[1]), 5), len(even))
        q = slice(0, m)
        s = size * clump[0] * grow * jitter[q]
        # Some face outward, the others stand on edge so that the outline is leafy as well.
        flat = (np.arange(m) % 5 < 2)[:, None]
        loose = rng_c.normal(0, 1, (m, 3))
        at = sk.pos[even[q]]
        across = unit(np.where(flat, loose * 0.8 + np.array([0, 0.5, 0]) + out_c[q] * 0.2, out_c[q] + loose * 0.30))
        face = unit(np.where(flat, out_c[q] * 0.9 + np.array([0, 0.35, 0]) + rng_c.normal(0, 0.42, (m, 3)), rng_c.normal(0, 1, (m, 3)) * np.array([1.0, 0.65, 1.0])))
        across = unit(across - face * (across * face).sum(1, keepdims=True))
        at = at - (out_c[q] * s[:, None] * 0.10 if lod else out_c[q] * 0.35)
        foot = at - across * s[:, None] * 0.5
        # Deep in the crown there is less light than at its rim.
        lit = np.stack([light(foot), light(foot + across * s[:, None])], 1) if lod else light(at) * 0.80
        plant.cards(lod, foot, across, face, s, s, cells[q] + CLUMP, lit, sk.sway[even[q]], sk.phase[even[q]], np.random.default_rng(8), fold=0.45, crown=max(crown, 0.88) if lod else crown, folded=lod < 1, under=0.0 if lod == 0 else 0.20, center=lobes.middle(at))


def broadleaf(seed, height, base, radius, shape, trunk_r, cell, bark, counts, size, points=950, step=0.36, influence=3.2, kill=0.75, leader=0.45, power=1.75, tip=0.007, wobble=0.10, lift=0.03, jitter=0.12, lobes=0.28, droop=0.15, spread=0.6, low=0.38, lean=0.03, extra=None, max_load=3, aspect=1.0, fold=0.35, thresholds=None, stems=1, hollow=0.45, clump=(2.0, 1.0)):
    rng = np.random.default_rng(seed)
    plant = Plant()
    top = height
    pts = crown_points(rng, points, shape, base, top, radius, lobes, hollow)
    n = max(int((base + (top - base) * leader) / step), 2)
    t = np.linspace(0, 1, n)[:, None]
    w = np.cumsum(rng.normal(0, wobble, (n, 2)), 0) * step * 0.5
    trunk = np.column_stack([w[:, 0] + rng.normal(0, lean) * t[:, 0] * height, t[:, 0] * n * step, w[:, 1] + rng.normal(0, lean) * t[:, 0] * height])
    trunk -= trunk[0]
    trunk[0, 1] = -0.25
    pts[:, [0, 2]] += trunk[-1, [0, 2]] * 0.7
    sk = Skeleton(rng, trunk, pts, step, influence, kill, trunk_r, tip, power, lift, jitter, seed=seed)
    middle = base + (top - base) * 0.46
    plant.center = np.array([trunk[-1, 0] * 0.7, middle, trunk[-1, 2] * 0.7])
    light = crown_light(plant.center, np.array([radius, (top - base) * 0.55, radius]), low)
    wood(plant, sk, bark, light=lambda p: np.maximum(light(p), 0.55), thresholds=thresholds or (0.014, 0.034, 0.068, 0.12))
    if counts:
        leafage(plant, sk, rng, cell, counts, size, light, droop=droop, spread=spread, extra=extra, max_load=max_load, aspect=aspect, fold=fold, clump=clump)
    return plant, sk


def whorled(seed, height, radius, trunk_r, cell, size, bark, first=1.0, gap=0.44, per=6, droop=0.30, tip_up=0.25, power=0.85, sparse=0.0, low=0.36, density=1.0):
    """Spruce, larch: a straight trunk with rings of branches that carry flat sprays."""
    rng = np.random.default_rng(seed)
    plant = Plant()
    ys = [-0.25]
    while ys[-1] < height:
        ys.append(ys[-1] + 0.6)
    ys[-1] = height
    ys = np.array(ys)
    bend = np.cumsum(rng.normal(0, 0.012, (len(ys), 2)), 0)
    trunk = np.column_stack([bend[:, 0], ys, bend[:, 1]])
    trunk[:, [0, 2]] -= trunk[0, [0, 2]]
    rad = trunk_r * (1 - np.clip(ys / height, 0, 1)) ** 0.9 + 0.012
    f = lambda y: np.stack([np.interp(y, ys, trunk[:, 0]), y, np.interp(y, ys, trunk[:, 2])], -1)
    plant.center = np.array([0, height * 0.42, 0])
    flare = lambda pts, a: 1 + 0.5 * np.exp(-np.maximum(pts[:, 1:2], 0) / 0.35) * (0.8 + 0.4 * np.cos(4 * a[None]))
    dim = np.interp(ys, [0, first, first + 1.5, height], [0.75, 0.7, 0.45, 0.8])
    for lod, (every, sides) in enumerate(((2, 8), (4, 5), (8, 3), (30, 3))):
        k = np.unique(np.concatenate([np.arange(0, len(ys), every), [len(ys) - 1]]))
        plant.tube(lod, trunk[k], rad[k], sides, BARK[bark], 0, dim[k], (ys[k] / height) ** 2 * 0.1, flare=flare if lod < 2 else None)
    y = first
    rows = []
    turn = 0.0
    while y < height - 0.25:
        t = (y - first) / (height - first)
        reach = radius * (1 - t) ** power * (0.82 + 0.18 * min((t + 0.03) / 0.12, 1.0))
        n = max(int(round(per * (0.65 + 0.5 * (1 - t)))), 3)
        turn += 2.4
        for k in range(n):
            if rng.random() < sparse:
                continue
            rows.append((y + rng.uniform(-0.45, 0.45) * gap, turn + 2 * np.pi * (k + rng.uniform(-0.30, 0.30)) / n, reach * rng.uniform(0.66, 1.14), t, rng.normal(0, 0.10)))
        y += gap * (1 - 0.45 * t) * rng.uniform(0.85, 1.15)
    rows = np.array(rows)
    m = len(rows)
    order = rng.permutation(m)
    for lod, share in enumerate((1.0, 0.70, 0.42, 0.24)):
        use = rows[order[:int(m * share)]]
        grow = (1.0, 1.25, 1.60, 2.0)[lod]
        base, axis, ref, ln, wd, ao, sway, ph = [], [], [], [], [], [], [], []
        for i, (yy, a, reach, t, off_) in enumerate(use):
            d = np.array([np.cos(a), 0, np.sin(a)])
            side = np.array([-d[2], 0, d[0]])
            s = np.linspace(0, 1, 7)
            fall = droop * (1 - 0.95 * t) - 0.35 * t + off_
            line = f(yy) + d * (s * reach)[:, None] + np.array([0, 1.0, 0]) * (reach * (-fall * s + tip_up * s ** 2.4 * (1 - t * 0.5)))[:, None]
            w = np.clip(s * reach / radius, 0, 1) * 0.55
            phase = (a * 0.159 + yy * 0.37) % 1
            if lod < 2 and reach > 0.7:
                q = np.array([0, 3, 5]) if lod == 0 else np.array([0, 4])
                plant.tube(lod, line[q], np.interp(s[q], [0, 1], [0.010 + 0.011 * reach, 0.004]), 3, BARK[bark], phase, 0.6, w[q])
            sz = size * (0.62 + 0.48 * reach / radius) * grow
            if lod >= 2:
                spots = [max(1 - 0.92 * sz / max(reach, 0.1), 0.0)]
            else:
                count = max(int(np.ceil(reach / (size * 0.62) * density / (1.35 if lod else 1.0))), 1)
                spots = np.linspace(max(1 - 0.80 * sz / max(reach, 0.1), 0.0), 0.10, count) if count > 1 else [max(1 - 0.85 * sz / max(reach, 0.1), 0.0)]
            for j, u in enumerate(spots):
                p = np.array([np.interp(u, s, line[:, c]) for c in range(3)])
                q = np.array([np.interp(min(u + 0.25, 1), s, line[:, c]) for c in range(3)])
                g = unit(q - p + 1e-6 * d) if u < 0.97 else unit(line[-1] - line[-2])
                if lod == 0:
                    tilts = ((-0.62, 0.42), (0.62, -0.42)) if u < 0.75 else ((rng.uniform(-0.7, 0.7), 0.0),)
                else:  # Fewer cards, so they stand steeper to be seen from the side.
                    tilts = ((1.5 if (i + j) % 2 else -1.5, 0.0),)
                for roll, off in tilts:
                    base.append(p - g * sz * 0.04)
                    axis.append(g + side * (off + rng.uniform(-0.12, 0.12)))
                    ref.append(np.array([0, 1.0, 0]) + side * roll)
                    ln.append(sz * rng.uniform(0.9, 1.1)); wd.append(ln[-1] * 0.92)
                    ao.append(low + (1 - low) * np.clip((u * reach + 0.5 * sz) / max(radius * (1 - t) ** power, 0.4), 0, 1) ** 1.5 * (0.72 + 0.28 * t))
                    sway.append(0.12 + 0.5 * np.interp(u, s, w)); ph.append(phase)
        plant.cards(lod, np.array(base), np.array(axis), np.array(ref), np.array(ln), np.array(wd), CELLS.index(cell), np.array(ao), np.array(sway), np.array(ph), np.random.default_rng(3), fold=0.30, crown=0.50, bend=0.12, folded=lod < 1, upright=True)
    # The leading shoot.
    for lod in range(4):
        k = 3 if lod < 2 else 2
        a = np.arange(k) * np.pi / k
        z = np.zeros(k)
        s = size * (0.75, 0.9, 1.3, 1.8)[lod]
        plant.cards(lod, np.tile(f(height - s * 0.62), (k, 1)), np.tile([0, 1.0, 0], (k, 1)), np.stack([np.cos(a), z, np.sin(a)], 1), s, s * 0.8, CELLS.index(cell), 1.0, 0.2, 0.3, np.random.default_rng(4), folded=False, upright=True)
    return plant


dome = lambda t: np.sqrt(np.clip(1 - (2 * np.clip(t, 0, 1) ** 0.85 - 0.86) ** 2, 0, 1))
egg = lambda t: np.clip(np.sin(np.pi * np.clip(t, 0, 1) ** 0.72), 0, 1) ** 0.7
tall = lambda t: np.clip(np.sin(np.pi * np.clip(t * 0.93 + 0.07, 0, 1) ** 0.60), 0, 1) ** 0.75
column = lambda t: np.clip(np.sin(np.pi * np.clip(t * 0.90 + 0.10, 0, 1) ** 0.75), 0, 1) ** 0.5
flat = lambda t: np.sqrt(np.clip(1 - (1.7 * t - 0.75) ** 2, 0, 1))


def oak(v=0):
    p, _ = broadleaf(11 + v * 3, 14.5 + v, 2.9, 6.1 - 0.5 * v, dome, 0.44, "oak", "furrowed", (560, 260, 124, 60), 1.12, points=1100, leader=0.30, wobble=0.22, jitter=0.17, influence=3.4)
    return p


def oak_wood(v=0):
    """Grown among others: a long trunk and a narrow, high crown."""
    p, _ = broadleaf(211 + v * 3, 17.5 + v, 7.0 + v, 3.9, dome, 0.31, "oak", "furrowed", (430, 200, 96, 46), 1.12, points=720, leader=0.45, wobble=0.13, jitter=0.16, influence=3.2, lift=0.10)
    return p


def beech_wood(v=0):
    p, _ = broadleaf(221 + v * 3, 20.0 + v, 9.0 - v, 3.8, egg, 0.27, "beech", "smooth", (430, 200, 96, 46), 1.12, points=760, leader=0.60, wobble=0.06, lift=0.16, droop=0.05)
    return p


def beech(v=0):
    p, _ = broadleaf(21 + v * 5, 18.0 + v, 4.2, 5.2, egg, 0.37, "beech", "smooth", (560, 260, 124, 60), 1.10, points=1150, leader=0.55, wobble=0.07, lift=0.10, droop=0.05)
    return p


def maple(v=0):
    p, _ = broadleaf(31 + v * 7, 12.5 + v, 2.6, 4.6, egg, 0.28, "maple", "smooth", (480, 230, 110, 52), 1.02, points=900, leader=0.45, lift=0.08)
    return p


def birch(v=0):
    p, _ = broadleaf(41 + v * 9, 14.5 + v * 1.5, 3.4, 3.0, tall, 0.145, "birch", "birch", (400, 200, 96, 46), 0.98, points=760, leader=0.85, wobble=0.09, lift=0.10, droop=0.55, spread=0.45, step=0.34, kill=0.62, tip=0.005, low=0.5)
    return p


def ash():
    p, _ = broadleaf(51, 17.5, 5.0, 4.7, egg, 0.31, "ash", "furrowed", (460, 220, 106, 50), 1.15, points=720, leader=0.62, wobble=0.07, lift=0.16, step=0.42, kill=0.95, influence=3.8, low=0.5)
    return p


def lime():
    p, _ = broadleaf(61, 16.0, 2.4, 4.5, tall, 0.36, "lime", "furrowed", (580, 270, 126, 62), 1.10, points=1150, leader=0.65, wobble=0.06, lift=0.06)
    return p


def poplar():
    p, _ = broadleaf(71, 21.0, 1.4, 1.75, column, 0.34, "lime", "furrowed", (560, 260, 126, 62), 0.92, points=1250, leader=0.90, wobble=0.04, lift=0.55, droop=-0.65, spread=0.35, kill=0.55, influence=2.0, lobes=0.12)
    return p


def willow():
    rng = np.random.default_rng(5)
    p, sk = broadleaf(81, 11.0, 2.6, 5.2, dome, 0.46, "willow", "furrowed", None, 1.0, points=850, leader=0.22, wobble=0.20, jitter=0.15)
    light = crown_light(p.center, np.array([5.4, 5.2, 5.4]), 0.45)
    ends = np.nonzero((sk.load <= 3) & (sk.pos[:, 1] > 3.6))[0]
    order = ends[rng.permutation(len(ends))]
    out = unit((sk.pos[order] - p.center) * np.array([1, 0, 1]))
    for lod, (count, grow) in enumerate(((420, 1.0), (200, 1.35), (120, 2.2), (48, 2.9))):
        k = order[:count]
        n = len(k)
        r = np.random.default_rng(9)
        # Curtains: two cards hang below each twig, one under the other.
        top = sk.pos[k]
        l = np.minimum(r.uniform(1.3, 2.1, n), np.maximum(top[:, 1] - 1.0, 0.5))
        ax = unit(out[:n] * 0.28 + np.array([0, -1.0, 0]) + r.normal(0, 0.12, (n, 3)))
        ref = unit(out[:n] + r.normal(0, 0.5, (n, 3)))
        sway, phase = np.clip(sk.sway[k] + 0.15, 0, 1), sk.phase[k]
        if lod > 1:
            # Whole bunches, drawn out: a single twig of this size looks like one leaf a metre long.
            l = np.minimum(l * 1.9, np.maximum(top[:, 1] - 0.6, 0.8))
            p.cards(lod, top + ax * l[:, None] * 0.88, -ax, ref, l, 0.72 * grow, CELLS.index("willow") + CLUMP, light(top), sway, phase, np.random.default_rng(1), folded=False, crown=0.7)
            continue
        p.cards(lod, top, ax, ref, l, 0.72 * grow, CELLS.index("willow"), light(top), sway, phase, np.random.default_rng(1), folded=lod < 1, crown=0.7)
        low_ = top + ax * l[:, None] * 0.86
        m = low_[:, 1] > 1.9
        l2 = np.minimum(l * 0.9, np.maximum(low_[:, 1] - 0.7, 0.3))
        p.cards(lod, low_[m], unit(ax[m] * 0.6 + np.array([0, -1.0, 0])), ref[m], l2[m], 0.66 * grow, CELLS.index("willow"), light(low_[m]) * 0.95, 0.85, phase[m], np.random.default_rng(2), folded=False, crown=0.7)
    return p


def pine(v=0):
    p, _ = broadleaf(91 + v * 4, 18.5 + v, 8.8 + v, 3.6, flat, 0.27, "pine", "plated", (540, 260, 120, 58), 1.35, points=560, leader=0.60, wobble=0.10, step=0.42, kill=1.0, influence=3.6, droop=-0.35, spread=0.5, low=0.42, jitter=0.16)
    return p


def spruce(v=0):
    return whorled(101 + v, 19.5 + 2 * v, 3.1 + 0.3 * v, 0.24, "spruce", 1.45, "plated", first=1.1 + 1.6 * v, droop=0.42, tip_up=0.30)


def spruce_wood(v=0):
    """Plantation spruce: bare below, the live crown starts high."""
    return whorled(201 + v, 21.0 + 1.5 * v, 2.6, 0.21, "spruce", 1.45, "plated", first=7.5 - 1.8 * v, droop=0.45, tip_up=0.28, gap=0.46, per=6)


def larch():
    return whorled(111, 18.0, 3.1, 0.23, "larch", 1.35, "plated", first=4.6, gap=0.52, per=6, droop=0.12, tip_up=0.32, low=0.6, density=1.1)


def conifer_small():
    return whorled(121, 5.2, 1.35, 0.075, "spruce", 0.80, "plated", first=0.25, gap=0.26, per=7, droop=0.15, power=0.9)


def hawthorn():
    p, _ = broadleaf(131, 5.6, 1.0, 2.7, dome, 0.15, "hawthorn", "furrowed", (330, 150, 60, 26), 0.78, points=560, step=0.24, influence=1.9, kill=0.46, leader=0.25, wobble=0.25, jitter=0.20, tip=0.006)
    return p


def apple():
    p, _ = broadleaf(141, 4.6, 1.3, 2.3, dome, 0.12, "lime", "smooth", (250, 120, 50, 22), 0.68, points=420, step=0.22, influence=1.7, kill=0.44, leader=0.2, wobble=0.22, jitter=0.18, tip=0.006, low=0.45)
    rng = np.random.default_rng(3)
    n = 26
    a = rng.uniform(0, 6.28, n)
    r = 2.1 * np.sqrt(rng.uniform(0.4, 1.0, n))
    at = np.stack([np.cos(a) * r, 1.7 + 1.5 * rng.random(n), np.sin(a) * r], 1)
    for q in at:
        o = np.array([[0, 1, 0], [1, 0, 0], [0, 0, 1], [-1, 0, 0], [0, 0, -1], [0, -1, 0]], float)
        t = np.array([[0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4], [5, 1, 2], [5, 2, 3], [5, 3, 4], [5, 4, 1]])
        p.add(0, q + o * 0.045, o, np.zeros((6, 2)), PLAIN["apple"], 0.3, 0.9, 0.5, 0.5, 0, t)
    return p


def ornamental():
    p, _ = broadleaf(151, 6.4, 2.0, 1.95, egg, 0.10, "maple", "smooth", (260, 120, 50, 22), 0.72, points=460, step=0.24, influence=1.7, kill=0.45, leader=0.55, lift=0.12, tip=0.005)
    return p


def sapling():
    p, _ = broadleaf(161, 4.4, 0.9, 1.05, tall, 0.035, "birch", "smooth", (90, 44, 20, 10), 0.62, points=170, step=0.24, influence=1.4, kill=0.40, leader=0.85, lift=0.12, tip=0.004, thresholds=(0.005, 0.014, 0.03, 0.05), low=0.6)
    return p


def yew():
    p, _ = broadleaf(171, 8.0, 0.7, 3.2, dome, 0.34, "box", "plated", (460, 200, 80, 34), 1.02, points=800, step=0.30, influence=2.3, kill=0.60, leader=0.35, low=0.28)
    return p


def dead():
    p, sk = broadleaf(181, 12.0, 3.2, 4.2, dome, 0.34, "bare", "smooth", (70, 34, 14, 7), 1.2, points=230, step=0.45, influence=4.5, kill=1.5, leader=0.42, wobble=0.24, jitter=0.24, power=1.5, tip=0.018, low=0.8, clump=None)
    return p


def dead_fallen():
    """A trunk lying on its side with the stumps of its limbs."""
    p, _ = broadleaf(191, 10.5, 3.6, 2.6, dome, 0.30, "bare", "furrowed", (18, 10, 5, 3), 1.0, points=90, step=0.5, influence=4.5, kill=1.9, leader=0.75, wobble=0.12, power=1.35, tip=0.03, low=0.9, clump=None)
    turn = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1]], np.float32)
    for lod in p.parts:
        for i, q in enumerate(lod):
            P, N = q[0] @ turn.T, q[1] @ turn.T
            P = P + np.array([-5.0, 0.24, 0], np.float32)
            P[:, 1] = np.where(P[:, 1] < -0.12, -0.12 + (P[:, 1] + 0.12) * 0.15, P[:, 1])
            lod[i] = (P, N, *q[2:7], q[7] * 0, *q[8:])
    return p


TREES = {"oak": lambda: [oak(), oak(1)], "beech": lambda: [beech(), beech(1)], "maple": lambda: [maple()], "birch": lambda: [birch(), birch(1)], "ash": lambda: [ash()], "lime": lambda: [lime()], "poplar": lambda: [poplar()], "willow": lambda: [willow()],
         "pine": lambda: [pine(), pine(1)], "spruce": lambda: [spruce(), spruce(1)], "larch": lambda: [larch()], "oak_wood": lambda: [oak_wood(), oak_wood(1)], "beech_wood": lambda: [beech_wood(), beech_wood(1)], "spruce_wood": lambda: [spruce_wood(), spruce_wood(1)], "hawthorn": lambda: [hawthorn()], "apple": lambda: [apple()], "ornamental": lambda: [ornamental()], "sapling": lambda: [sapling()],
         "conifer_small": lambda: [conifer_small()], "yew": lambda: [yew()], "dead": lambda: [dead()], "dead_fallen": lambda: [dead_fallen()]}
