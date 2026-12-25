"""Quick pictures of furniture without the game, with its finishes and a soft light from above left.

  look.py out.jpg [--style cottage] [--pick 0] name[:key=value,...] ...     all pieces when none is named"""
import os
import sys

import numpy as np
from numba import njit
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import shapes
import finishes
import paint

SS = 2
TILE = 420


def linear(t):
    return np.where(t <= 0.04045, t / 12.92, ((t + 0.055) / 1.055) ** 2.4)


def table(style, pick):
    """Colours and layers of all finishes in one style."""
    out = []
    for n in finishes.CODE:
        if n in finishes.SLOTS:
            o = finishes.STYLES[style][n]
            out.append(o[pick % len(o)])
        else:
            out.append(finishes.FIXED[n])
    return out


_layers = None


def layers():
    global _layers
    if _layers is None:
        _layers = np.stack([linear(np.asarray(Image.open(os.path.join(paint.OUT, n + "_a.png")).convert("RGB").resize((256, 256), Image.BOX), np.float32) / 255) for n, _ in paint.ALBEDO])
    return _layers


@njit(cache=True)
def fill(X, Y, W, N, UV, code, T, img, nrm, zb):
    """Perspective fill: writes finish number and picture place, direction and depth."""
    h, w = zb.shape
    for t in range(len(T)):
        a, b, c = T[t]
        area = (X[b] - X[a]) * (Y[c] - Y[a]) - (X[c] - X[a]) * (Y[b] - Y[a])
        if area >= -1e-9:
            continue
        x0, x1 = max(int(min(X[a], X[b], X[c])), 0), min(int(max(X[a], X[b], X[c])) + 1, w - 1)
        y0, y1 = max(int(min(Y[a], Y[b], Y[c])), 0), min(int(max(Y[a], Y[b], Y[c])) + 1, h - 1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                u = ((X[b] - x) * (Y[c] - y) - (X[c] - x) * (Y[b] - y)) / area
                v = ((X[c] - x) * (Y[a] - y) - (X[a] - x) * (Y[c] - y)) / area
                s = 1 - u - v
                if u < 0 or v < 0 or s < 0:
                    continue
                q = u * W[a] + v * W[b] + s * W[c]
                if q <= zb[y, x]:
                    continue
                zb[y, x] = q
                for k in range(2):
                    img[y, x, k] = (u * W[a] * UV[a, k] + v * W[b] * UV[b, k] + s * W[c] * UV[c, k]) / q
                img[y, x, 2] = code[a]
                for k in range(3):
                    nrm[y, x, k] = (u * W[a] * N[a, k] + v * W[b] * N[b, k] + s * W[c] * N[c, k]) / q


def render(P, N, UV, code, T, fins, eye, at, size=TILE, fov=32.0, extra=None):
    S = size * SS
    f = np.asarray(at, float) - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    d = P - eye
    z = np.maximum(d @ f, 1e-3)
    k = S / 2 / np.tan(np.radians(fov / 2))
    X, Y = S / 2 + d @ r * k / z, S / 2 - d @ u * k / z
    near = (z[T] > 0.05).all(1)
    img, nrm, zb = np.zeros((S, S, 3)), np.zeros((S, S, 3)), np.zeros((S, S))
    fill(X, Y, 1 / z, N, UV, code.astype(float), T[near], img, nrm, zb)
    A, B, C = (np.array([f_[k] for f_ in fins]) for k in "abc")
    lay, sc = np.array([f_["layer"] for f_ in fins]), np.array([f_["scale"] for f_ in fins])
    c = np.clip(img[..., 2], 0, len(fins) - 1).astype(int)
    px = layers()
    q = (img[..., :2] * sc[c][..., None] % 1.0 * px.shape[1]).astype(int) % px.shape[1]
    t = px[lay[c], q[..., 1], q[..., 0]]
    col = t[..., :1] * A[c] + t[..., 1:2] * B[c] + t[..., 2:] * C[c]
    n = nrm / np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)
    sun = np.array([-0.45, 0.70, 0.55])
    lit = 0.42 + 0.26 * n[..., 1] + 0.62 * np.clip(n @ sun, 0, 1)
    col = np.where(zb[..., None] > 0, col * lit[..., None], 0.32)
    col = np.clip(col, 0, 1).reshape(size, SS, size, SS, 3).mean((1, 3))
    return Image.fromarray((np.where(col <= 0.0031308, col * 12.92, 1.055 * col ** (1 / 2.4) - 0.055) * 255).astype(np.uint8))


def solid_of(k):
    """Everything of a piece, moving parts shut, as arrays."""
    P, N, UV, U2, C, I = k.arrays()
    out = [(P, N, UV, U2[:, 0], I)]
    for p in k.parts:
        a = p["maker"].arrays()
        f = p["frame"]
        out.append((a[0] @ f[:3, :3].T + f[:3, 3], a[1] @ f[:3, :3].T, a[2], a[3][:, 0], a[5]))
    base, res = 0, [[], [], [], [], []]
    for o in out:
        for i in range(4):
            res[i].append(o[i])
        res[4].append(o[4] + base)
        base += len(o[0])
    return [np.concatenate(r) for r in res]


def shot(name, args, fins, turn=0.55, size=TILE):
    import furniture
    for m in ("furniture_kitchen", "furniture_small"):
        try:
            __import__(m)
        except ImportError:
            pass
    k = furniture.build(name, **args)
    P, N, UV, code, T = solid_of(k)
    lo, hi = P.min(0), P.max(0)
    mid, r = (lo + hi) / 2, np.linalg.norm(hi - lo) / 2
    eye = mid + np.array([np.sin(turn), 0.42, np.cos(turn)]) / np.linalg.norm([1, 0.42]) * r / np.tan(np.radians(16)) * 1.0
    im = render(P, N, UV, code, T, fins, eye, mid, size)
    ImageDraw.Draw(im).text((6, 4), "%s %d tris %.2f x %.2f x %.2f" % (name, len(T), *(hi - lo)), fill=(255, 255, 255))
    return im


def main():
    args = sys.argv[1:]
    out = args.pop(0)
    style, pick, turn = "cottage", 0, 0.55
    while args and args[0].startswith("--"):
        key, value = args.pop(0), args.pop(0)
        if key == "--style":
            style = value
        elif key == "--pick":
            pick = int(value)
        elif key == "--turn":
            turn = float(value)
    import furniture
    for m in ("furniture_kitchen", "furniture_small"):
        try:
            __import__(m)
        except ImportError:
            pass
    names = args or list(furniture.PIECES)
    fins = table(style, pick)
    ims = []
    for a in names:
        n, _, kv = a.partition(":")
        kw = {}
        for item in filter(None, kv.split(",")):
            key, _, v = item.partition("=")
            kw[key] = eval(v, {}, {}) if v[:1] in "0123456789-TFN(['\"" else v
        ims.append(shot(n, kw, fins, turn))
    cols = min(5, max(int(np.ceil(np.sqrt(len(ims)))), 1))
    rows = (len(ims) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * TILE, rows * TILE))
    for i, im in enumerate(ims):
        sheet.paste(im, (i % cols * TILE, i // cols * TILE))
    sheet.save(out, quality=88)


if __name__ == "__main__":
    main()
