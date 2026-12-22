"""Build models/tripod/harrow.glb: four levels of detail on one flat skeleton.

  tools/common/heavy.sh /opt/art/bin/python tools/tripod/build_harrow.py [--fast] [--only=leg]

One leg is modelled and copied to three yaw angles; occlusion is baked against
the whole machine standing at rest.
"""
import os
import sys
import time
import warnings

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
warnings.filterwarnings("ignore", category=RuntimeWarning)

import glb
import harrow_leg
import harrow_spec as H
from meshkit import Kit, finalize, Ry
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "models", "tripod", "harrow.glb")
FAST = "--fast" in sys.argv
ONLY_LEG = "--only=leg" in sys.argv


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def turned(p, yaw):
    return p @ Ry(yaw)[:3, :3].T


def raw(kits):
    """Triangle soup (v, t) of [(kit, yaw)] for the occlusion tree."""
    vs, ts, off = [], [], 0
    for k, yaw in kits:
        for c in k.chunks:
            vs.append(turned(c["v"], yaw))
            ts.append(c["t"] + off)
            off += len(c["v"])
    return np.concatenate(vs), np.concatenate(ts)


def level(d):
    """One level of detail: (leg arrays in leg space, body arrays or None)."""
    leg = Kit(d, seed=5)
    harrow_leg.build(leg)
    body = None
    if not ONLY_LEG:
        import harrow_body
        body = Kit(d, seed=9)
        harrow_body.build(body)
    rays = (12 if FAST else 56) if d == 0 else (10 if FAST else 32)
    v, t = raw([(leg, y) for y in H.LEG_YAW] + ([(body, 0.0)] if body else []))
    tree = BVHTree.FromPolygons(v.tolist(), t.tolist(), all_triangles=True)
    # Bake with the leg standing in its real place, then return to leg space.
    yaw = H.LEG_YAW[0]
    leg.chunks = [dict(c, v=turned(c["v"], yaw)) for c in leg.chunks]
    m = finalize(leg, rays, 5.0, tree)
    m["pos"], m["nrm"] = turned(m["pos"], -yaw), turned(m["nrm"], -yaw)
    return m, finalize(body, rays, 5.0, tree) if body else None


def pack(m, names):
    """Vertex colours and extra channels in the layout harrow_hull.gdshader reads."""
    lut = np.array([names.index(n) for n in m["bones"]])
    x, y, z = m["pos"].T
    r = np.hypot(x, z)
    soil = np.clip(m["soil"] + smooth(9.0, 0.3, y) ** 1.6 * (r > 9), 0, 1)
    # Soot gathers high up around the crown and in sheltered corners.
    soot = np.clip(m["soot"] + smooth(30, 44, y) * 0.3 * (r < 7) + (1 - m["ao"]) * 0.22, 0, 1)
    return dict(pos=m["pos"], nrm=m["nrm"], uv=m["uv"], color=np.stack([m["ao"], m["wear"], soot, soil], 1),
                extra=np.stack([m["mat"], m["glow"], x, y, z, m["seed"]], 1),
                ja=lut[m["ja"]], jb=lut[m["jb"]], wb=m["wb"], idx=m["idx"])


def main():
    rests = harrow_leg.bone_rests()
    leg_names = list(harrow_leg.BONES)
    joints, skins, nodes, meshes = [], {}, [], {}
    if not ONLY_LEG:
        import harrow_body
        joints += harrow_body.joints()
        skins["Body"] = [(n, o) for n, o, _ in joints]
        body_names = [j[0] for j in joints]
    for i, yaw in enumerate(H.LEG_YAW):
        joints += [(n + "_%d" % i, turned(np.asarray(rests[n], float)[None], yaw)[0], yaw) for n in leg_names]
        skins["Leg%d" % i] = [(n + "_%d" % i, rests[n]) for n in leg_names]
    for d in range(4):
        t0 = time.time()
        leg, body = level(d)
        meshes["leg_lod%d" % d] = pack(leg, leg_names)
        nodes += [("Leg%d_L%d" % (i, d), "leg_lod%d" % d, "Leg%d" % i) for i in range(3)]
        if body:
            meshes["body_lod%d" % d] = pack(body, body_names)
            nodes.append(("Body_L%d" % d, "body_lod%d" % d, "Body"))
        n, nb = len(leg["idx"]), len(body["idx"]) if body else 0
        print("lod%d  leg %6d  body %6d  machine %6d tris  %.1fs" % (d, n, nb, n * 3 + nb, time.time() - t0), flush=True)
    glb.write(OUT, joints, skins, meshes, nodes)
    print("%s  %.1f MB  %d bones" % (OUT, os.path.getsize(OUT) / 1e6, len(joints)))


if __name__ == "__main__":
    main()
