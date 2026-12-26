"""Builds the layouts of houses into tools/interiors/_cache/<name>.pkl, looks at them, packs them for the game.

  build.py cottage_a [--quick|--draft|--keep] [--look out.jpg]      one model, all its layouts
  build.py cottage_a --plan                          only the floor plans (_cache/<name>.png) and what is blocked
  build.py --pack                                    everything built so far into resources/interiors"""
import importlib
import os
import pickle
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "plans")]
import shapes
import finishes
import light
import plan
import walkable

CACHE = os.path.join(HERE, "_cache")


def rooms_of(h, P, N, fallback):
    """Room in front of every corner."""
    q = P + N * 0.06
    out = np.full(len(P), -1)
    for z in h.zones:
        ok = (out < 0) & (q[:, 1] > z.y0 - 0.30) & (q[:, 1] < z.top(q[:, 0], q[:, 2]) + 0.40)
        for i in range(len(z.poly)):
            a, b = z.edge(i)
            d = (b - a) / np.linalg.norm(b - a)
            ok &= -(q[:, 2] - a[1]) * d[0] + (q[:, 0] - a[0]) * d[1] < 0.055
        out[ok] = z.room.index
    return np.where(out < 0, fallback, out)


def gather(h):
    """Everything lit by corner, storey by storey in the order the game puts it together: joinery, doors,
    curtains, then the furniture."""
    blocks = []
    for s in range(len(h.levels)):
        parts = [(h.fit[s], np.eye(4), 0)]
        for i, m in enumerate(h.movers):
            if "maker" in m and m["storey"] == s:
                parts.append((m["maker"], m["frame"], i + 1))
        for c in h.curtains:
            if c["storey"] == s:
                parts.append((c["maker"], c["frame"], 64 + c["number"]))
        P, N, UV, code, par, shade, part, I = [], [], [], [], [], [], [], []
        n = 0
        for k, M, mover in parts:
            a = k.arrays()
            if not len(a[0]):
                continue
            w = plan.weld(a[0] @ M[:3, :3].T + M[:3, 3], a[1] @ M[:3, :3].T, a[2], a[3][:, 0], a[3][:, 1], a[4][:, 3], np.full(len(a[0]), mover), a[5], 0.7 if mover == 0 else 1.2)
            for l, v in zip((P, N, UV, code, par, shade, part), w[:7]):
                l.append(v)
            I.append(w[7] + n)
            n += len(w[0])
        fit = [np.concatenate(v) for v in (P, N, UV, code, par, shade, part, I)]
        blocks.append(dict(fit=fit, placed=[p for p in h.placed if p["storey"] == s]))
    return blocks


def finish(h, quick=False, draft=False):
    blocks = gather(h)
    P, N, room, code, T, spans = [], [], [], [], [], []
    n = 0
    for b in blocks:
        f = b["fit"]
        r = rooms_of(h, f[0], f[1], 0)
        # Curtains throw no shade, and inner doors stand ajar in a house where people live.
        ajar = [i + 1 for i, m in enumerate(h.movers) if m["kind"] == "door" and h.doors[m["door"]]["outer"] is None]
        still = (f[6] < 64) & ~np.isin(f[6], ajar)
        still = still[f[7][:, 0]]
        P.append(f[0]), N.append(f[1]), room.append(r), code.append(f[3]), T.append(f[7][still] + n)
        spans.append((n, n + len(f[0])))
        n += len(f[0])
        for p in b["placed"]:
            q = h.pieces[p["item"]]
            M = p["M"]
            P.append(q.P @ M[:3, :3].T + M[:3, 3]), N.append(q.N @ M[:3, :3].T), room.append(np.full(len(q.P), p["room"])), code.append(q.code)
            fixed = (q.part[q.I[:, 0]] == 0)
            if not q.lamps:
                T.append(q.I[fixed] + n)
            n += len(q.P)
        b["end"] = n
    v = dict(P=np.concatenate(P), N=np.concatenate(N), room=np.concatenate(room), code=np.concatenate(code))
    sheet, corner = light.solve(h, v, np.concatenate(T), quick, draft)
    return dict(house=h, blocks=blocks, verts=v, sheet=sheet.astype(np.float16), corner=corner.astype(np.float16), spans=spans)


def main():
    args = sys.argv[1:]
    quick, draft = "--quick" in args, "--draft" in args
    look = args[args.index("--look") + 1] if "--look" in args else None
    names = [a for a in args if not a.startswith("--") and a != look]
    os.makedirs(CACHE, exist_ok=True)
    for name in names:
        module = importlib.import_module(name)
        for i, f in enumerate(module.ALL):
            t = time.time()
            h = f()
            h.name = "%s_%d" % (name, i)
            faults = walkable.check(h, os.path.join(CACHE, h.name + ".png"))
            if faults:
                print("%s: %d ways are blocked" % (h.name, faults))
            shut = [o["id"] for o in h.open if o["room"] is None and o["style"] != "garage" and o["at"][1] < h.levels[-1][0] + 2.0]
            if shut:
                print("%s: no room behind the openings %s" % (h.name, shut))
            if len(h.rooms) > 16 or len(h.movers) > 63 or len(h.curtains) > 24:
                raise SystemExit("%s: %d rooms, %d moving parts, %d curtains: more than the shaders know" % (h.name, len(h.rooms), len(h.movers), len(h.curtains)))
            if "--plan" in args:
                continue
            kept = os.path.join(CACHE, h.name + ".pkl")
            if "--keep" in args and os.path.exists(kept):
                # Only solid parts, doors or uses have changed: the light stays.
                d, blocks = pickle.load(open(kept, "rb")), gather(h)
                n = sum(len(b["fit"][0]) + sum(len(h.pieces[p["item"]].P) for p in b["placed"]) for b in blocks)
                if n != len(d["corner"]):
                    raise SystemExit("%s: %d corners now, %d with light: bake it again" % (h.name, n, len(d["corner"])))
                h.main, h.spill, h.probes = d["house"].main, d["house"].spill, d["house"].probes
                for old, new in zip(d["house"].charts, h.charts):
                    new.update({k: old[k] for k in ("x", "y", "w", "h", "dens", "lo", "hi", "len")})
                d["house"] = h
            else:
                d = finish(h, quick, draft)
            with open(os.path.join(CACHE, h.name + ".tmp"), "wb") as out:
                pickle.dump(d, out)
            os.replace(os.path.join(CACHE, h.name + ".tmp"), os.path.join(CACHE, h.name + ".pkl"))
            tris = sum(len(b["fit"][7]) for b in d["blocks"]) + sum(len(h.pieces[p["item"]].I) for p in h.placed)
            print("%s: %d triangles of things, %d of walls, %.1f s" % (h.name, tris, sum(len(p) - 2 for c in h.charts for p in c["polys"]), time.time() - t), flush=True)
            if look:
                import view
                view.sheet(d, look)
    if "--pack" in args:
        import pack
        pack.main()


if __name__ == "__main__":
    main()
