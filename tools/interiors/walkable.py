"""Can somebody with shoulders walk from the front door into every room and to every door? Draws the floor plan."""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

STEP = 0.03
BODY = 0.325                # the capsule of the player has 0.32
CLIMB = 0.40


def field(h, s):
    """Free floor of a storey: where the middle of a body can be."""
    zs = [z for z in h.zones if z.storey == s]
    p = np.vstack([z.poly for z in zs])
    lo, hi = p.min(0) - 0.6, p.max(0) + 0.6
    nx, nz = (np.ceil((hi - lo) / STEP)).astype(int)
    X, Z = np.meshgrid(lo[0] + (np.arange(nx) + 0.5) * STEP, lo[1] + (np.arange(nz) + 0.5) * STEP, indexing="xy")
    y0 = h.levels[s][0]
    solid = np.zeros(X.shape, bool)
    for x, y, z, hx, hy, hz, yaw, big in h.solids:
        if y + hy < y0 + CLIMB or y - hy > y0 + 1.75:
            continue
        c, n = np.cos(yaw), np.sin(yaw)
        dx, dz = X - x, Z - z
        u, v = dx * c - dz * n, dx * n + dz * c
        solid |= (np.abs(u) < hx) & (np.abs(v) < hz)
    low, floor = np.ones(X.shape, bool), np.zeros(X.shape, bool)
    for z in zs:
        inside = np.ones(X.shape, bool)
        for i in range(len(z.poly)):
            a, b = z.edge(i)
            d = (b - a) / np.linalg.norm(b - a)
            inside &= -(Z - a[1]) * d[0] + (X - a[0]) * d[1] < 0.01
        low &= ~(inside & (z.top(X, Z) - y0 > 1.80))
        floor |= inside
    for f in h.flights:
        q = np.stack([X, np.full(X.shape, y0), Z, np.ones(X.shape)], -1) @ f["M"].T
        on = (q[..., 0] > 0) & (q[..., 0] < f["width"]) & (q[..., 2] < -f["going"] * 1.5) & (q[..., 2] > -f["going"] * (f["n"] - 1) - 0.02)
        solid |= on if s == 0 else False
        if s > 0:
            solid |= on & ~floor & (q[..., 2] > -f["going"] * (f["n"] - 1.5))
    doors = np.zeros(X.shape, bool)
    for d in h.doors:
        if d["storey"] == s:
            n, m = d["normal"], d["middle"]
            along = np.abs((X - m[0]) * n[2] - (Z - m[2]) * n[0])
            across = np.abs((X - m[0]) * n[0] + (Z - m[2]) * n[2])
            doors |= (along < d["width"] / 2 - 0.02) & (across < 0.45)
    for m, n, w, _, _ in h.passages:
        if abs(m[1] - 1.0 - y0) < 0.1:
            along = np.abs((X - m[0]) * n[2] - (Z - m[2]) * n[0])
            across = np.abs((X - m[0]) * n[0] + (Z - m[2]) * n[2])
            doors |= (along < w / 2 - 0.02) & (across < 0.45)
    wall = (solid | low) & ~(doors & low & ~solid)
    r = int(np.ceil(BODY / STEP))
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1]
    free = ~ndimage.binary_dilation(wall, (xx ** 2 + yy ** 2) * STEP ** 2 < BODY ** 2)
    return X, Z, wall, free, solid


def check(h, picture=None):
    """Prints what cannot be reached. Returns the number of faults."""
    faults, ims = [], []
    for s in range(len(h.levels)):
        X, Z, wall, free, solid = field(h, s)
        parts, n = ndimage.label(free)
        spot = lambda x, z: parts[np.clip(int((z - Z[0, 0]) / STEP + 0.5), 0, parts.shape[0] - 1), np.clip(int((x - X[0, 0]) / STEP + 0.5), 0, parts.shape[1] - 1)]
        def near(x, z, reach=0.30):
            here = (np.hypot(X - x, Z - z) < reach) & free
            v = parts[here]
            return np.bincount(v).argmax() if len(v) else 0
        starts = []
        for d in h.doors:
            if d["storey"] != s:
                continue
            for side in (-1, 1):
                p = d["middle"] + d["normal"] * side * 0.62
                if d["b"] < 0 and not any(z.contains(p[0], p[2]) for z in h.zones if z.storey == s):
                    continue
                starts.append((d["name"], h.rooms[d["a"]].name, near(p[0], p[2])))
        if s > 0:
            for f in h.flights:
                M = np.linalg.inv(f["M"])
                p = M @ [f["width"] / 2, 0, -f["going"] * f["n"] - 0.2, 1]
                starts.append(("stairs", "head", near(p[0], p[2])))
        else:
            for f in h.flights:
                p = np.linalg.inv(f["M"]) @ [f["width"] / 2, 0, 0.45, 1]
                starts.append(("stairs", "foot", near(p[0], p[2])))
        main = {k for q, _, k in starts if q in ("front", "stairs") and k}      # two homes under one roof: two ways in
        if len(main) > sum(d["name"] == "front" for d in h.doors):
            main = {next(k for q, _, k in starts if q in ("front", "stairs") and k)}
        for name, room, k in starts:
            if k not in main:
                faults.append("storey %d: no way to the %s of %s" % (s, name, room))
        for r in h.rooms:
            zs = [z for z in r.zones if z.storey == s]
            if zs:
                inside = np.zeros(X.shape, bool)
                for z in zs:
                    q = np.ones(X.shape, bool)
                    for i in range(len(z.poly)):
                        a, b = z.edge(i)
                        d = (b - a) / np.linalg.norm(b - a)
                        q &= -(Z - a[1]) * d[0] + (X - a[0]) * d[1] < 0
                    inside |= q
                share = (np.isin(parts, list(main)) & inside).sum() * STEP ** 2
                if share < (0.12 if r.kind in ("bathroom", "store") else 0.25) and r.kind != "stairs":
                    faults.append("storey %d: %s has only %.2f m2 to walk on" % (s, r.name, share))
        im = np.full((*X.shape, 3), 245, np.uint8)
        im[wall] = (150, 150, 150)
        im[solid] = (90, 80, 70)
        im[free] = (190, 200, 235)
        im[np.isin(parts, list(main)) & free] = (150, 215, 150)
        I = Image.fromarray(im).resize((im.shape[1] * 3, im.shape[0] * 3), Image.NEAREST)
        D = ImageDraw.Draw(I)
        at = lambda x, z: ((x - X[0, 0]) / STEP * 3, (z - Z[0, 0]) / STEP * 3)
        for r in h.rooms:
            zs = [z for z in r.zones if z.storey == s]
            if zs:
                D.text(at(*zs[0].poly.mean(0)), r.name, fill=(200, 0, 0))
        for p in h.placed:
            if p["storey"] == s:
                D.text(at(p["M"][0, 3], p["M"][2, 3]), h.names[p["item"]][:9], fill=(0, 0, 160))
        for d in h.doors:
            if d["storey"] == s:
                D.line([at(d["pivot"][0], d["pivot"][2]), at(2 * d["middle"][0] - d["pivot"][0], 2 * d["middle"][2] - d["pivot"][2])], fill=(255, 120, 0), width=3)
        ims.append(I)
    if picture:
        W, H = sum(i.width for i in ims) + 10, max(i.height for i in ims)
        out = Image.new("RGB", (W, H), (0, 0, 0))
        x = 0
        for i in ims:
            out.paste(i, (x, 0))
            x += i.width + 10
        out.save(picture)
    for f in faults:
        print("  !", f)
    return len(faults)
