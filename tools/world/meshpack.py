"""Mesh hand-over to Godot: many meshes in one pack, turned into a WorldMeshLibrary
resource by pack.gd. A mesh has one or more surfaces; a surface may carry its own
coarser index lists, which Godot switches between by size on screen."""
import os
import subprocess

import numpy as np

from common import ROOT, cache_path, log, write_pack


def surface(pos, idx, nrm=None, uv=None, uv2=None, col=None, lods=(), material=0):
    n = len(pos)
    return dict(pos=np.asarray(pos, np.float32), idx=np.asarray(idx, np.int32).ravel(), nrm=None if nrm is None else np.asarray(nrm, np.float32), uv=None if uv is None else np.asarray(uv, np.float32),
                uv2=None if uv2 is None else np.asarray(uv2, np.float32), col=None if col is None else np.asarray(col, np.uint8).reshape(n, 4), lods=[(float(e), np.asarray(i, np.int32).ravel()) for e, i in lods], material=int(material))


def write(name, meshes, target, compress=True, store=False):
    """meshes: {key: [surface, ...]}. target: res:// path of the library to create. store: one
    surface each, kept packed until needed (WorldMeshStore)."""
    arrays, index = {}, []
    cols = {k: [] for k in ("pos", "nrm", "uv", "uv2", "col", "idx")}
    at = dict.fromkeys(cols, 0)
    for key, surfaces in meshes.items():
        entry = []
        for s in surfaces:
            rec = {"m": s["material"]}
            for k in ("pos", "nrm", "uv", "uv2", "col", "idx"):
                a = s[k]
                if a is None:
                    continue
                rec[k] = [at[k], a.size]
                at[k] += a.size
                cols[k].append(a.ravel())
            rec["lods"] = []
            for e, i in s["lods"]:
                rec["lods"].append([e, at["idx"], i.size])
                at["idx"] += i.size
                cols["idx"].append(i)
            entry.append(rec)
        index.append([key if isinstance(key, int) else str(key), entry])
    for k, v in cols.items():
        if v:
            arrays[k] = np.concatenate(v)
    write_pack(cache_path(name + ".pack"), arrays, dict(meshes=index, target=target, compress=compress, store=store), level=3)
    run_pack("meshes", name)


def run_pack(*args):
    """Run pack.gd headless."""
    env = dict(os.environ)
    r = subprocess.run(["godot", "--headless", "--path", ROOT, "-s", "res://tools/world/pack.gd", "--", *args], capture_output=True, text=True, timeout=600, env=env)
    for line in (r.stdout + r.stderr).splitlines():
        if "PACK" in line or "ERROR" in line or "rror:" in line:
            print(line)
    return r.returncode
