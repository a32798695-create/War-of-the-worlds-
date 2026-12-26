"""Packs what build.py worked out into resources the game opens near a house: the pieces of furniture once for all,
one file for each layout, the shells with open doorways, the finishes in all styles."""
import glob
import io
import json
import os
import pickle
import subprocess
import sys

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE, os.path.join(HERE, "plans")]
import shapes
import finishes
import light
import settle
import common
import meshpack
from kernel import to_surface

FOLDER = "resources/interiors"
TOGETHER = 400000           # bytes of pieces that are squeezed as one: similar ones lie side by side
_written = []


def plain(v):
    """Numbers short enough for a header."""
    if isinstance(v, dict):
        return {k: plain(x) for k, x in v.items()}
    if isinstance(v, (list, tuple, np.ndarray)):
        return [plain(x) for x in v]
    if isinstance(v, (float, np.floating)):
        return round(float(v), 4)
    if isinstance(v, np.integer):
        return int(v)
    return bool(v) if isinstance(v, np.bool_) else v


def marks(*columns):
    return np.stack([np.clip(np.round(c), 0, 255).astype(np.uint8) for c in columns], 1)


def tables(name, arrays, meta):
    common.write_pack(common.cache_path("in_" + name + ".pack"), arrays, dict(meta, target="res://%s/%s.res" % (FOLDER, name)), level=19)
    _written.append(name)


def resources():
    """Hands everything written so far to the game's own format."""
    r = subprocess.run(["godot", "--headless", "--path", ROOT, "-s", "res://tools/interiors/pack.gd", "--", *_written], capture_output=True, text=True, timeout=900)
    total = 0.0
    for line in (r.stdout + r.stderr).splitlines():
        if line.startswith("PACK") and " OK " in line:
            total += float(line.split()[-2])
        elif "PACK" in line or "ERROR" in line or "rror:" in line:
            print(line)
    print("%d resources, %.2f MB" % (len(_written), total))
    _written.clear()


def steps(i):
    """Corners of triangles as steps from one to the next."""
    return np.diff(np.asarray(i, np.int64).ravel(), prepend=0).astype(np.int32)


def walls(d, s):
    """Walls, floors and ceilings of a storey: places, directions, metres along the wall, place on the light sheet."""
    P, N, U, V, M, I = [], [], [], [], [], []
    n = 0
    size = float(d["sheet"].shape[0])
    for c in d["house"].charts:
        if c["storey"] != s:
            continue
        for j, p in enumerate(c["polys"]):
            code = finishes.CODE[c["codes"][j if len(c["codes"]) > 1 else 0]]
            P.append(c["o"] + p[:, :1] * c["ds"] + p[:, 1:] * c["dv"])
            N.append(np.tile(c["n"], (len(p), 1)))
            flat = abs(c["n"][1]) > 0.3
            U.append(np.column_stack([p[:, 0], p[:, 1] if flat else -p[:, 1]]))
            V.append((np.column_stack([c["x"], c["y"]]) + 1.5 + (p - c["lo"]) * c["dens"]) / size)
            M.append(np.tile([code, c["room"], 0, 0], (len(p), 1)))
            tri = np.array([(0, k, k + 1) for k in range(1, len(p) - 1)])
            a = P[-1][tri]
            turn = np.einsum("ij,j->i", np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), c["n"]) > 0
            tri[turn] = tri[turn][:, ::-1]          # front faces are clockwise
            I.append(tri + n)
            n += len(p)
    return [np.concatenate(v) for v in (P, N, U, V, M, I)]


def smooth(sheet, charts, size=7, spread=9.0, step=0.15):
    """Takes the grain out of the light of walls and floors, but leaves the shadows of the furniture."""
    v = np.clip(sheet.astype(np.float32), 0, None) ** 0.25
    for c in charts:
        x, y, w, h = (int(c[k]) for k in ("x", "y", "w", "h"))
        w, h = w + 3, h + 3
        q = v[y:y + h, x:x + w]
        for _ in range(3):
            p = np.pad(q, ((size // 2,) * 2, (size // 2,) * 2, (0, 0)), mode="edge")
            total, weight = np.zeros_like(q), np.zeros_like(q)
            for j in range(size):
                for i in range(size):
                    r = p[j:j + q.shape[0], i:i + q.shape[1]]
                    k = np.exp(-((i - size // 2) ** 2 + (j - size // 2) ** 2) / spread - ((r - q) / step) ** 2)
                    total += r * k
                    weight += k
            q = total / weight
        v[y:y + h, x:x + w] = q
    return np.clip(np.round(v / light.RANGE ** 0.25 * 255.0), 0, 255).astype(np.uint8)


def calm(corner, verts):
    """Averages the light of corners that lie close together and face the same way: less grain, smaller files."""
    P, N, room = np.asarray(verts["P"], float), np.asarray(verts["N"], float), np.asarray(verts["room"], float)
    v = (np.clip(np.asarray(corner, float), 0, light.RANGE) / light.RANGE) ** 0.25 * 255
    pairs = cKDTree(np.column_stack([P / 0.08, N * 1.4, room * 5.0])).query_pairs(1.0, output_type="ndarray")
    n = np.arange(len(P))
    a, b = np.r_[pairs[:, 0], pairs[:, 1], n], np.r_[pairs[:, 1], pairs[:, 0], n]
    m = coo_matrix((np.ones(len(a)), (a, b))).tocsr()
    v = (m @ v) / np.asarray(m.sum(1))
    return (np.round(v / 4.0) * 4).clip(0, 252).astype(np.uint8)


def side_by_side(sheet):
    """The four kinds of light as one grey picture: keeps every edge and is a quarter as large."""
    h, w = sheet.shape[:2]
    g = np.zeros((h * 2, w * 2), np.uint8)
    for c in range(4):
        y, x = c // 2 * h, c % 2 * w
        g[y:y + h, x:x + w] = sheet[..., c]
    out = io.BytesIO()
    Image.fromarray(g, "L").convert("RGB").save(out, "WEBP", quality=97, method=5)
    return np.frombuffer(out.getvalue(), np.uint8)


def rounded(v, steps):
    """Numbers that take less room in the file."""
    return (np.round(np.asarray(v) * steps) / steps).astype(np.float32)


def layout(d, item_of):
    h = d["house"]
    arrays, storeys = {}, []
    at = 0
    corner = calm(d["corner"], d["verts"])
    for s, b in enumerate(d["blocks"]):
        P, N, UV, code, par, shade, part, I = b["fit"]
        end = b["end"]
        arrays["fit%d_pos" % s], arrays["fit%d_nrm" % s], arrays["fit%d_uv" % s] = rounded(P, 1024), rounded(N, 32), rounded(UV, 512)
        arrays["fit%d_mark" % s] = marks(code, shade * 255 if shade.max() <= 1.01 else shade, part, par)
        arrays["fit%d_idx" % s] = steps(I[:, ::-1])
        baked = corner[at:end].copy()
        room = d["verts"]["room"][at:end]
        baked[:, 3] = np.minimum(np.round(baked[:, 3] / 17.0), 15) * 16 + room
        # Furniture comes room by room: the game draws only rooms that can be seen.
        spans, o = [], len(P)
        for p in b["placed"]:
            spans.append((p["room"], o, o + len(h.pieces[p["item"]].P), p))
            o = spans[-1][2]
        spans.sort(key=lambda q: q[0])
        arrays["light%d" % s] = np.concatenate([baked[:len(P)]] + [baked[q[1]:q[2]] for q in spans])
        groups, o = [], len(P)
        for q in spans:
            if not groups or groups[-1]["room"] != q[0]:
                groups.append(dict(room=q[0], start=o, placed=[]))
            groups[-1]["placed"].append([item_of[(h.name, q[3]["item"])], q[3]["first"], *q[3]["M"][:3].ravel()])
            o += q[2] - q[1]
        w = walls(d, s)
        for k, v, t in zip(("pos", "nrm", "uv", "uv2", "mark", "idx"), w, (np.float32, np.float32, np.float32, np.float32, np.uint8, np.int32)):
            arrays["wall%d_%s" % (s, k)] = steps(v) if k == "idx" else v.astype(t)
        storeys.append(dict(groups=groups))
        at = end
    arrays["sheet"] = side_by_side(smooth(d["sheet"], h.charts))
    for s, g in enumerate(h.probes):
        arrays["air%d" % s] = light.store(g["light"]).reshape(-1, 4)
    arrays["solids"] = np.array(h.solids, np.float32)
    arrays["prisms"] = np.concatenate([np.array(p[0]) for p in h.prisms]).astype(np.float32)
    arrays["prism_size"] = np.array([[len(p[0]), p[1]] for p in h.prisms], np.int32)
    zones = [dict(poly=z.poly, y0=z.y0, planes=z.planes, room=z.room.index, storey=z.storey, floor=z.has_floor) for z in h.zones]
    rooms = [dict(name=r.name, kind=r.kind, space=r.space, main=int(h.main[r.index]), spill=int(h.spill[r.index]), floor=r.floor, box=r.box(), level=r.level()) for r in h.rooms]
    doors = [dict({k: v for k, v in q.items() if k != "outer"}, outer=-1 if q["outer"] is None else q["outer"], **w) for q, w in zip(h.doors, settle.swings(h))]
    movers = [{k: v for k, v in m.items() if k in ("kind", "pivot", "turn", "room", "storey")} for m in h.movers]
    curtains = [dict(frame=c["frame"][:3].ravel(), a=c["a"], b=c["b"], room=c["room"], storey=c["storey"], number=c["number"]) for c in h.curtains]
    panes = [dict(kind=p["kind"], pts=p["pts"], room=p["room"], storey=p["storey"], mover=p.get("mover", -1)) for p in h.panes]
    outer = [dict(id=o["id"], frame=o["M"][:3].ravel(), x=o["x"], y=o["y"], w=o["w"], h=o["h"], depth=o["depth"]) for o in h.open if o["kind"] == "door" and o["room"] is not None]
    air = [{k: g[k] for k in ("x0", "z0", "nx", "nz", "step")} for g in h.probes]
    ways = [[a, b] for _, _, _, a, b in h.passages]
    spots, moved, lost = settle.spots(h)
    print("%s: %d places for people, %d moved to where there is room, %d dropped" % (h.name, len(spots), moved, lost))
    meta = plain(dict(name=h.name, air=air, ways=ways, model=h.model, levels=h.levels, storeys=storeys, zones=zones, rooms=rooms, doors=doors, movers=movers, uses=h.uses, lamps=h.lamps, spots=spots, curtains=curtains, panes=panes, outer=outer,
                      flights=[dict(f, M=f["M"][:3].ravel()) for f in h.flights]))
    tables(h.name, arrays, meta)


def library(all_):
    """Each different piece once, similar ones together."""
    found, item_of, pieces, names = {}, {}, [], []
    for d in all_:
        h = d["house"]
        for i, q in enumerate(h.pieces):
            key = (q.P.shape, q.P.tobytes(), q.code.tobytes(), q.UV.tobytes())
            if key not in found:
                found[key] = len(pieces)
                pieces.append(q)
                names.append(h.names[i])
            item_of[(h.name, i)] = found[key]
    order = sorted(range(len(pieces)), key=lambda i: (names[i], len(pieces[i].P)))
    number = {i: n for n, i in enumerate(order)}
    item_of = {k: number[v] for k, v in item_of.items()}
    groups, size = [[]], 0
    for i in order:
        n = len(pieces[i].P) * 36 + pieces[i].I.size * 4
        if groups[-1] and size + n > TOGETHER:
            groups.append([])
            size = 0
        groups[-1].append(i)
        size += n
    arrays, meta, first = {}, [], 0
    for g, group in enumerate(groups):
        ps = [pieces[i] for i in group]
        parts = [rounded(q.P, 2048) for q in ps] + [rounded(q.N, 32) for q in ps] + [rounded(q.UV, 512) for q in ps] \
            + [marks(q.code, q.shade * 255 if q.shade.max() <= 1.01 else q.shade, q.part, q.par) for q in ps] + [steps(q.I[:, ::-1]) for q in ps]
        arrays["group%d" % g] = np.frombuffer(b"".join(np.ascontiguousarray(v).tobytes() for v in parts), np.uint8)
        meta.append(dict(first=first, corners=[len(q.P) for q in ps], indices=[int(q.I.size) for q in ps], moving=[int(q.part.max() > 0) for q in ps]))
        first += len(ps)
    tables("pieces", arrays, dict(groups=meta))
    print("library: %d pieces in %d groups, %d corners, %d triangles" % (len(pieces), len(groups), sum(len(q.P) for q in pieces), sum(len(q.I) for q in pieces)))
    return item_of


def finish_tables():
    def row(f):
        return [*f["a"], f["layer"], *f["b"], f["relief"], *f["c"], f["rough"], f["scale"], f["rscale"], f["bump"], f["metal"] + 2 * f["glow"]]
    fixed = np.zeros((128, 16), np.float32)
    for n, i in finishes.CODE.items():
        if n in finishes.FIXED:
            fixed[i] = row(finishes.FIXED[n])
    arrays, meta = dict(fixed=fixed), dict(slots=[finishes.CODE[s] for s in finishes.SLOTS], names=list(finishes.SLOTS), styles={})
    for s, st in finishes.STYLES.items():
        rows, index = [], []
        for slot in finishes.SLOTS:
            index.append([len(rows), len(st[slot])])
            rows += [row(f) for f in st[slot]]
        arrays["style_" + s] = np.array(rows, np.float32)
        meta["styles"][s] = index
    tables("finishes", arrays, meta)


def main():
    os.makedirs(os.path.join(ROOT, FOLDER), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "models/interiors"), exist_ok=True)
    all_ = [pickle.load(open(f, "rb")) for f in sorted(glob.glob(os.path.join(HERE, "_cache", "*.pkl")))]
    if not all_:
        return
    item_of = library(all_)
    finish_tables()
    shells, seen = {}, set()
    for d in all_:
        layout(d, item_of)
        h = d["house"]
        if h.model in seen:
            continue
        seen.add(h.model)
        def surface(V, F):
            m = dict(P=V[:, :3], N=V[:, 3:6], UV=V[:, 6:8], U2=V[:, 8:10], C=V[:, 10:], lists=[F.ravel().astype(np.int32)], errors=[])
            m["N"] = m["N"] / np.maximum(np.linalg.norm(m["N"], axis=1, keepdims=True), 1e-9)
            return to_surface(m)
        shells[h.model] = [surface(*h.shell)]
        for key, (V, F) in h.leaves.items():
            if len(F):
                shells["%s_leaf_%d" % (h.model, key)] = [surface(V, F)]
    resources()
    meshpack.write("in_shells", shells, "res://models/interiors/shells.res")


if __name__ == "__main__":
    main()
