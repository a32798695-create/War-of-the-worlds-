"""Build models/tripod/harrow.glb and textures/tripod/harrow_bake.png.

  tools/common/heavy.sh /opt/art/bin/python tools/tripod/build_harrow.py [--fast] [--no-bake]

One leg is modelled and copied to three yaw angles by the skins. A source model
of about 350 k triangles exists only here: its bolts, seams, rungs and cables are
baked into the normal, occlusion and wear maps of the nearest shipped level.
Occlusion is taken with the whole machine standing at rest.
"""
import os
import sys
import time
import warnings

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
warnings.filterwarnings("ignore", category=RuntimeWarning)

import harrow_spec as H
from meshkit import Kit, finalize, Ry
from PIL import Image

import atlas
import glb
import harrow_body
import harrow_leg
import raycast

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "models", "tripod", "harrow.glb")
MAPS = os.path.join(ROOT, "textures", "tripod", "harrow_bake.png")
FAST = "--fast" in sys.argv
# Detail of the shipped levels: up to 70 m, 250 m, 700 m and beyond.
LEVELS = (2.0, 2.8, 3.55, 4.0)
YAW = H.LEG_YAW[0]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def turned(p, yaw):
    return p @ Ry(yaw)[:3, :3].T


def model(d):
    """(leg in leg space, body in rig space) at a level of detail."""
    leg, body = Kit(d, seed=5), Kit(d, seed=9)
    harrow_leg.build(leg)
    harrow_body.build(body)
    return finalize(leg), finalize(body)


def standing(leg, body):
    """Ray scene of the whole machine at rest."""
    tri = lambda m: m["pos"][m["idx"].astype(np.int64)]
    return raycast.Scene(np.concatenate([turned(tri(leg), y) for y in H.LEG_YAW] + [tri(body)]))


def occlude(m, scene, yaw, rays):
    m["ao"] = scene.occlusion(turned(m["pos"], yaw), turned(m["nrm"], yaw), rays, 5.0)


def density(p, ao, glows):
    """Texels where eyes can come close: people stand on the ground."""
    return max(abs(p[1] - 1.7), 3.5) ** -0.8 * np.clip(ao * 2.2, 0.35, 1.0)


def pack(m, names, baked):
    """Vertex colours and extra channels in the layout harrow_hull.gdshader reads."""
    lut = np.array([names.index(n) for n in m["bones"]])
    x, y, z = m["pos"].T
    r = np.hypot(x, z)
    soil = np.clip(m["soil"] + smooth(9.0, 0.3, y) ** 1.6 * (r > 9), 0, 1)
    # Soot gathers high up around the crown and in sheltered corners.
    soot = np.clip(m["soot"] + smooth(30, 44, y) * 0.3 * (r < 7) + (1 - m["ao"]) * 0.22, 0, 1)
    light = m["glow"] >= 0  # the glow group keeps its light gradient in both
    ao, wear = (np.ones(len(x)), np.where(light, m["wear"], 0.0)) if baked else (m["ao"], m["wear"])
    return dict(pos=m["pos"], nrm=m["nrm"], tan=m["tan"], uv=m["uv"], uv2=m.get("uv2", np.full((len(x), 2), atlas.NEUTRAL_UV)),
                color=np.stack([ao, wear, soot, soil], 1), extra=np.stack([m["mat"], m["glow"], x, y, z, m["seed"]], 1),
                ja=lut[m["ja"]], jb=lut[m["jb"]], wb=m["wb"], idx=m["idx"])


def main():
    rests = harrow_leg.bone_rests()
    leg_names, body_joints = list(harrow_leg.BONES), harrow_body.joints()
    body_names = [j[0] for j in body_joints]
    joints, skins, nodes, meshes = list(body_joints), {"Body": [(n, o) for n, o, _ in body_joints]}, [], {}
    for i, yaw in enumerate(H.LEG_YAW):
        joints += [(n + "_%d" % i, turned(np.asarray(rests[n], float)[None], yaw)[0], yaw) for n in leg_names]
        skins["Leg%d" % i] = [(n + "_%d" % i, rests[n]) for n in leg_names]
    for d, level in enumerate(LEVELS):
        t0 = time.time()
        leg, body = model(level)
        scene = standing(leg, body)
        occlude(leg, scene, YAW, 16 if FAST else 64)
        occlude(body, scene, 0.0, 16 if FAST else 64)
        if d == 0 and "--no-bake" not in sys.argv:
            source = model(0.0)
            whole = standing(*source)
            maps = []
            for m, src, yaw in ((leg, source[0], YAW), (body, source[1], 0.0)):
                m["uv2"], draw, _ = atlas.layout(m, density)
                maps.append(atlas.bake(m, m["uv2"], draw, src, whole, 8 if FAST else 40, lambda p, yaw=yaw: turned(p, yaw)))
            Image.fromarray(np.concatenate(maps), "RGBA").save(MAPS)
            print("source %d tris, maps %.1f MB, %.0f s" % (len(source[0]["idx"]) * 3 + len(source[1]["idx"]), os.path.getsize(MAPS) / 1e6, time.time() - t0), flush=True)
        meshes["leg_lod%d" % d] = pack(leg, leg_names, d == 0)
        meshes["body_lod%d" % d] = pack(body, body_names, d == 0)
        nodes += [("Leg%d_L%d" % (i, d), "leg_lod%d" % d, "Leg%d" % i) for i in range(3)] + [("Body_L%d" % d, "body_lod%d" % d, "Body")]
        n, nb = len(leg["idx"]), len(body["idx"])
        print("lod%d  leg %5d  body %5d  machine %5d tris  %5d vertices  %.1f s" % (d, n, nb, n * 3 + nb, len(leg["pos"]) + len(body["pos"]), time.time() - t0), flush=True)
    glb.write(OUT, joints, skins, meshes, nodes)
    print("%s  %.1f MB  %d bones" % (OUT, os.path.getsize(OUT) / 1e6, len(joints)))


if __name__ == "__main__":
    main()
