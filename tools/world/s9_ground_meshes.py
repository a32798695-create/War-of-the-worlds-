"""Stage 9: packs roads, pavements, kerbs, paved plots and water into mesh libraries."""
import pickle

import numpy as np

import meshpack
from common import *

CURB = 0.12
WALK, KERB, PATCH0 = 16, 17, 20


def paving(entry):
    """One surface per chunk. UV: metres across / along, UV2: kind, half width or edge
    distance, colour: r marking fade, g random."""
    P, N_, U, U2, C, I = [], [], [], [], [], []
    base = 0

    def push(p, n, u, u2, c, i):
        nonlocal base
        P.append(p), N_.append(n), U.append(u), U2.append(u2), C.append(c)
        I.append(np.asarray(i, np.int64) + base)
        base += len(p)
    up = lambda n: np.tile([0.0, 1.0, 0.0], (n, 1))
    if "road" in entry:
        v, i = entry["road"]
        n = len(v)
        push(np.column_stack([v[:, 0], np.zeros(n), v[:, 1]]), up(n), v[:, 2:4], np.column_stack([v[:, 4], v[:, 5]]), np.column_stack([v[:, 6] * 255, np.zeros(n), np.zeros(n), np.full(n, 255)]), i)
    if "walk" in entry:
        v, i = entry["walk"]
        n = len(v)
        push(np.column_stack([v[:, 0], np.full(n, CURB), v[:, 1]]), up(n), v[:, 2:4], np.column_stack([np.full(n, WALK), v[:, 4]]), np.column_stack([np.full(n, 255), v[:, 5] * 255, np.zeros(n), np.full(n, 255)]), i)
    for k, lo in (("kerb", -0.06), ("edge", -0.25)):
        s = entry.get(k)
        if s is None or not len(s):
            continue
        a, b = s[:, 0:2], s[:, 2:4]
        d = b - a
        l = np.maximum(np.linalg.norm(d, axis=1), 1e-6)
        n3 = np.column_stack([d[:, 1] / l, np.zeros(len(s)), -d[:, 0] / l])
        # Pavement lies on the other side of an outer edge.
        flip = False
        m = len(s)
        q = np.empty((m, 4, 3))
        q[:, 0] = np.column_stack([a[:, 0], np.full(m, lo), a[:, 1]])
        q[:, 1] = np.column_stack([b[:, 0], np.full(m, lo), b[:, 1]])
        q[:, 2] = np.column_stack([b[:, 0], np.full(m, CURB), b[:, 1]])
        q[:, 3] = np.column_stack([a[:, 0], np.full(m, CURB), a[:, 1]])
        along = (a[:, 0] + a[:, 1])[:, None] + np.column_stack([np.zeros(m), l, l, np.zeros(m)])
        height = np.tile([lo, lo, CURB, CURB], (m, 1))
        if k == "edge":
            n3 = -n3
        tri = np.array([0, 1, 2, 0, 2, 3]) if k == "kerb" else np.array([0, 2, 1, 0, 3, 2])
        idx = (np.arange(m)[:, None] * 4 + tri).ravel()
        push(q.reshape(-1, 3), np.repeat(n3, 4, 0), np.column_stack([along.ravel(), height.ravel()]), np.tile([KERB, 0.0 if k == "kerb" else 1.0], (m * 4, 1)), np.tile([255, 0, 0, 255], (m * 4, 1)), idx)
    if "patch" in entry:
        v, i = entry["patch"]
        n = len(v)
        push(np.column_stack([v[:, 0], np.full(n, 0.0), v[:, 1]]), up(n), v[:, 2:4], np.column_stack([PATCH0 + v[:, 4], v[:, 5]]), np.column_stack([np.full(n, 255), v[:, 6] * 255, np.zeros(n), np.full(n, 255)]), i)
    return meshpack.surface(np.vstack(P), np.concatenate(I), np.vstack(N_), np.vstack(U), np.vstack(U2), np.clip(np.vstack(C), 0, 255).astype(np.uint8))


def main():
    chunks = pickle.load(open(cache_path("s7_meshes.pkl"), "rb"))
    meshpack.write("roads", {int(k): [paving(e)] for k, e in chunks.items()}, "res://models/world/ground/roads.res")
    water = pickle.load(open(cache_path("s7_water.pkl"), "rb"))
    out = {}
    for k, (v, i) in water.items():
        n = len(v)
        out[int(k)] = [meshpack.surface(v[:, :3], i, np.tile([0.0, 1.0, 0.0], (n, 1)), v[:, 3:5], None, np.column_stack([v[:, 5] * 255, np.zeros((n, 2)), np.full(n, 255)]).astype(np.uint8))]
    meshpack.write("water", out, "res://models/world/ground/water.res")
    print(meshpack.run_pack("tables", "tables"))


if __name__ == "__main__":
    main()
