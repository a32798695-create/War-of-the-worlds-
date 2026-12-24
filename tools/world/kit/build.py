"""Builds the model libraries.

  python tools/world/kit/build.py homes [name ...]     one library, or a few models of it
  python tools/world/kit/build.py homes --pack         only writes the models of the last run again
Groups: homes shops farm industry ruins vehicles props country runs bridges"""
import importlib
import os
import pickle
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]

import meshpack
from common import cache_path
from kernel import bake, to_surface

# Error in metres at which each coarser level is accepted; bigger things hold detail longer.
ERRORS = {"homes": (0.045, 0.13), "shops": (0.045, 0.13), "farm": (0.05, 0.15), "industry": (0.08, 0.24), "ruins": (0.05, 0.16), "props": (0.018, 0.06), "vehicles": (0.018, 0.075), "country": (0.05, 0.16), "bridges": (0.08, 0.25)}


def main():
    group = sys.argv[1]
    module = importlib.import_module(group)
    store = cache_path(f"kit_{group}.pkl")
    done = pickle.load(open(store, "rb")) if os.path.exists(store) else {}
    names = [n for n in sys.argv[2:] if n != "--pack"] or (list(module.ALL) if len(sys.argv) < 3 else [])
    for name in names:
        t = time.time()
        opt = getattr(module, "OPTIONS", {}).get(name, {})
        m = bake(module.ALL[name], name, opt.get("errors", ERRORS.get(group, (0.045, 0.14))), lods=4, reach=opt.get("reach", 5.0), floor=opt.get("floor", True), ao=opt.get("ao", True))
        done[name] = m
        lo, hi = m["P"].min(0), m["P"].max(0)
        print(f"{name:18s} tris {m['count']}  size {hi[0] - lo[0]:.1f} x {hi[1]:.1f} x {hi[2] - lo[2]:.1f}  {time.time() - t:.1f} s", flush=True)
    done = {k: v for k, v in done.items() if k in module.ALL}
    pickle.dump(done, open(store, "wb"))
    meshes = {k: [to_surface(v)] for k, v in done.items()}
    # Without their finest level, for the lowest preset (WorldKit.light).
    meshes.update({k + "_light": [to_surface(done[k], first=1)] for k in getattr(module, "LIGHT", ()) if k in done})
    meshpack.write("kit_" + group, meshes, f"res://models/world/kit/{group}.res")


if __name__ == "__main__":
    main()
