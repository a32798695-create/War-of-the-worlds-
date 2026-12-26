"""Where the doors of all buildings are, for the ones that stay shut: whoever tries a handle there gets an answer.

  /opt/art/bin/python tools/interiors/doorsteps.py        writes resources/interiors/doorsteps.res"""
import importlib
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "plans")]
import plan                             # sets the paths of the building kit
import pack
import parts
from kernel import Kit

MODULES = ("homes", "shops", "farm", "industry")
OUTER = 0.30                            # doors below this height can be reached from the ground


def doors_of(f, modules):
    """Foot in the middle, outward direction, width and height of every door of a model."""
    out = []
    def note(k, x, y, w, h, style, depth):
        M = k.M[-1]
        at = (M @ [x + w / 2, y, -depth, 1])[:3]
        if style != "garage" and at[1] < OUTER and w < 2.4:
            out.append([*at, M[0, 2], M[2, 2], w, h])
    def door(k, x, y, w, h, style="panel", depth=0.12, fan=0.0, *a, **kw):
        note(k, x, y, w, h, style, depth)
    def shopfront(k, a, b, H, door, door_w=1.0, recess=0.75, *r, **kw):
        note(k, door, 0.0, door_w, 2.1, "shop", recess)
    old = [(m, n, getattr(m, n)) for m in modules for n in ("door", "shopfront") if hasattr(m, n)]
    for m, n, _ in old:
        setattr(m, n, door if n == "door" else shopfront)
    try:
        f(Kit(0, 1))
    finally:
        for m, n, v in old:
            setattr(m, n, v)
    return out


def main():
    modules = [importlib.import_module(n) for n in MODULES]
    rows, first = [], {}
    for m in modules:
        for name, f in m.ALL.items():
            found = doors_of(f, [parts] + modules)
            if found:
                first[name] = [len(rows), len(found)]
                rows += found
    pack.tables("doorsteps", dict(doors=np.array(rows, np.float32)), dict(models=first))
    pack.resources()
    print("%d doors of %d models" % (len(rows), len(first)), first)


if __name__ == "__main__":
    main()
