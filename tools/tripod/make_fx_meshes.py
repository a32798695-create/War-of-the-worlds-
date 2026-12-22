"""Small meshes for the effects: a broken stone and the cone of a searchlight.
    python tools/tripod/make_fx_meshes.py
"""
import os
import numpy as np

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "models", "tripod")


def write(name, points, faces, note):
    """Flat shaded OBJ: every face owns its normal."""
    with open(os.path.join(OUT, name), "w") as f:
        f.write("# %s Made by tools/tripod/make_fx_meshes.py\n" % note)
        for p in points:
            f.write("v %.4f %.4f %.4f\n" % tuple(p))
        for a in faces:
            n = np.cross(points[a[1]] - points[a[0]], points[a[2]] - points[a[0]])
            f.write("vn %.4f %.4f %.4f\n" % tuple(n / max(np.linalg.norm(n), 1e-9)))
        for i, a in enumerate(faces):
            f.write("f " + " ".join("%d//%d" % (v + 1, i + 1) for v in a) + "\n")


def stone():
    """A lump cut by a few planes, one unit across."""
    rng = np.random.default_rng(5)
    t = (1 + 5 ** 0.5) / 2
    p = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)], float)
    p /= np.linalg.norm(p[0])
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(5):
        n = rng.normal(size=3)
        n /= np.linalg.norm(n)
        over = np.maximum(p @ n - 0.62, 0)
        p -= over[:, None] * n
    p *= rng.uniform(0.86, 1.1, (12, 1)) * np.array([1.0, 0.8, 0.9])
    write("stone.obj", p * 0.55, f, "Clod or stone.")


def cone(n=20, neck=0.055):
    """Open cone along -Z with radius 1 at the far end."""
    a = np.arange(n) * 2 * np.pi / n
    ring = np.stack([np.cos(a), np.sin(a), 0 * a], 1)
    p = np.concatenate([ring * neck, ring + (0, 0, -1)])
    f = []
    for i in range(n):
        j = (i + 1) % n
        f += [(i, n + i, n + j), (i, n + j, j)]
    write("beam_cone.obj", p, f, "Searchlight beam.")


stone()
cone()
