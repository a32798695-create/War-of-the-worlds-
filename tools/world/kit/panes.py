"""Window panes: where they sit in a wall, and the number that each of them carries in the alpha
of its colour (tints() in kernel.py). The upper four bits say which room lies behind it, and by
that whether a light is on there (at_home() in world_common.gdshaderinc); the lower four how it
is furnished. So a pane shows one room over all its width, and at every level of detail the same
one. The walls of the distant town (s12_far.py) draw their windows as a pattern and take the room
from column and row."""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

GLASS, CHOICE = 40, 64
UP = np.array([0.0, 1.0, 0.0])
# All shop windows of a house belong to one room.
SHOP = 15
# How many of the rooms behind panes of a kind are lit at night: homes, shops, works, churches,
# greenhouses; 9 is the lamp of a car.
LIT = np.array([0.52, 0.75, 0.60, 0.52, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])


def room_of(col, row):
    """The same in horizon.gdshader."""
    return (col * 4 + row * 7) % 15


def pieces(T, n):
    """Label of the connected piece of each triangle."""
    e = np.vstack([T[:, [0, 1]], T[:, [1, 2]]])
    _, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), directed=False)
    return lab[T[:, 0]]


def clusters(x, tol):
    x = np.sort(x)
    cut = np.nonzero(np.diff(x) > tol)[0] + 1
    return np.array([g.mean() for g in np.split(x, cut)])


def level(m, i):
    """Triangles of level i and their material codes."""
    T = np.asarray(m["lists"][i]).reshape(-1, 3)
    return T, np.round(m["U2"][T[:, 0], 0]).astype(int) % CHOICE


def windows(m, i=2):
    """Centre, normal, width, height, kind and corners of every upright pane of a level, the second
    coarsest if nothing else is said."""
    T, code = level(m, i)
    T = T[code == GLASS]
    out = []
    if len(T):
        lab = pieces(T, len(m["P"]))
        for l in np.unique(lab):
            v = np.unique(T[lab == l])
            p, n = m["P"][v], m["N"][v[0]]
            if abs(n[1]) > 0.3:
                continue
            u = np.cross(UP, n)
            out.append((p.mean(0), n, np.ptp(p @ u), np.ptp(p[:, 1]), int(round(m["U2"][v[0], 1])), v))
    return out


def grid(p, n, wins):
    """The windows in a wall with the corners p and the normal n: which, and where their columns and
    rows are; None for a wall without any."""
    u = np.cross(UP, n)
    pu, pv = p @ u, p[:, 1]
    hit = [i for i, (q, k, *_) in enumerate(wins) if k @ n > 0.95 and abs((q - p[0]) @ n) < 0.35 and pu.min() - 0.1 < q @ u < pu.max() + 0.1 and pv.min() - 0.1 < q[1] < pv.max() + 0.1]
    if not hit:
        return None
    q = np.array([wins[i][0] for i in hit])
    return hit, clusters(q @ u, 0.6), clusters(q[:, 1], 0.7)


def numbers(m):
    """The number of every vertex that belongs to a pane, 0 for the others."""
    out = np.zeros(len(m["P"]), int)
    wins = windows(m) if len(m["lists"]) > 2 else []
    room = [None] * len(wins)
    if wins:
        T, code = level(m, 3 if len(m["lists"]) > 3 else 2)
        lab = pieces(T, len(m["P"]))
        for l in np.unique(lab):
            t = T[lab == l]
            p, n = m["P"][np.unique(t)], m["N"][t[0, 0]]
            if code[lab == l][0] == GLASS or abs(n[1]) > 0.3 or np.abs(m["N"][np.unique(t)] - n).max() > 0.05:
                continue
            found = grid(p, n, wins)
            if found:
                u = np.cross(UP, n)
                for i in found[0]:
                    if room[i] is None:
                        room[i] = room_of(int(np.abs(found[1] - wins[i][0] @ u).argmin()), int(np.abs(found[2] - wins[i][0][1]).argmin()))
    for i in range(len(m["lists"])):
        T, code = level(m, i)
        T = T[code == GLASS]
        if not len(T):
            continue
        lab = pieces(T, len(m["P"]))
        for l in np.unique(lab):
            v = np.unique(T[lab == l])
            c, n = m["P"][v].mean(0), m["N"][v[0]]
            same = [j for j, (q, k, *_) in enumerate(wins) if k @ n > 0.95 and np.linalg.norm(q - c) < 0.35]
            if same:
                look, r = same[0], room[same[0]]
            else:
                # By its place, which is the same at every level.
                look, r = int(np.round(c * 4).astype(int) @ (3, 5, 7)), None
            if r is None:
                r = room_of(int(np.floor((c[0] + c[2]) / 3.6)), int(np.floor(c[1] / 2.7)))
            if int(round(m["U2"][v[0], 1])) == 1:
                r = SHOP
            out[v] = r * 16 + look * 7 % 16
    return out
