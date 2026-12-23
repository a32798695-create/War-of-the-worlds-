"""Hats, modelled on the head that wears them: woolly hat, flat cap, hard hat. The hair under a hat is cut away.
Short curls are made the same way: a soft shell instead of cards.

Every function: (source, rig, spec, info, hair) -> list of parts, and it shortens hair.piece where needed.
"""
import bpy  # noqa: F401  (makes mathutils importable)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from .atlas import Part
from .bodies import cut
from .source import BONE_INDEX as B
from .tailor import facing_out, grain, grid_piece

HAIR, HAT = 6, 7
COLUMNS = 28


class Skull:
    """Distance of the head's surface from a point inside it, seen from all sides."""

    def __init__(self, info, hair, puff=0.0):
        face = info["look"].face
        self.look = info["look"]
        self.middle = np.array([0.0, self.look.brow_y + 0.012, 0.5 * (face.verts[face.verts[:, 1] > self.look.brow_y][:, 2].min() + face.verts[face.verts[:, 1] > self.look.brow_y][:, 2].max())])
        self.tree = BVHTree.FromPolygons(face.verts.tolist(), face.tris.tolist())
        self.top = face.verts[:, 1].max()

    def reach(self, way):
        way = way / np.linalg.norm(way)
        hit = self.tree.ray_cast(Vector(self.middle + way * 0.3), Vector(-way), 0.3)
        return 0.3 - hit[3] if hit[0] is not None else 0.09

    def ring(self, tilt, columns=COLUMNS):
        """Reach for a ring of directions; tilt(azimuth) is the angle over the horizon in radians."""
        a = np.linspace(0, 2 * np.pi, columns, endpoint=False)
        ways = np.stack([np.sin(a) * np.cos(tilt(a)), np.sin(tilt(a)), np.cos(a) * np.cos(tilt(a))], 1)
        r = np.array([self.reach(w) for w in ways])
        for _ in range(3):
            r = 0.5 * r + 0.25 * (np.roll(r, 1) + np.roll(r, -1))
        return a, ways, r


def _piece(rows, name):
    places = np.stack(rows)
    w = np.zeros(places.shape[:2] + (len(B),))
    w[..., B["head"]] = 1.0
    piece = grid_piece(places, w, name, closed=True)
    return facing_out(piece, places.reshape(-1, 3).mean(0) - (0, 0.05, 0))


def _trim(hair, skull, rim, room):
    """Hair that would stand through the hat goes; what hangs below the rim stays."""
    if hair is None:
        return
    piece = hair.piece
    p = piece.verts[piece.tris].mean(1) - skull.middle
    a = np.arctan2(p[:, 0], p[:, 2])
    high = np.arctan2(p[:, 1], np.hypot(p[:, 0], p[:, 2]))
    hair.piece = cut(piece, high < rim(a) + room)


def woolly(ribs=0.011, pompom=False):
    def make(source, rig, spec, info, hair):
        skull = Skull(info, hair)
        # Over the brows in front, over the ears at the sides, low in the neck.
        rim = lambda a: np.radians(4.0 - 13.0 * (1 - np.cos(a)) * 0.5 - 7.0 * np.abs(np.sin(a)))
        rows, count = [], 11
        for k in range(count):
            t = k / (count - 1)
            tilt = lambda a, t=t: rim(a) * (1 - t) + np.radians(89.0) * t
            a, ways, r = skull.ring(tilt)
            cuff = 0.021 if t < 0.32 else 0.014
            slack = 0.012 * np.sin(np.pi * min(t * 1.1, 1.0)) + 0.016 * t ** 3
            rows.append(skull.middle + ways * (r + cuff + slack)[:, None])
        inner = skull.middle + skull.ring(rim)[1] * (skull.ring(rim)[2] + 0.004)[:, None]
        rows.insert(0, inner - (0, 0.004, 0))
        _trim(hair, skull, rim, -0.02)

        def paint(rgb, point, n, uv, t, b):
            p = point - skull.middle
            a = np.arctan2(p[:, 0], p[:, 2])
            tone = 0.5 * (0.78 + 0.30 * (0.5 + 0.5 * np.cos(a * 56)) + 0.05 * grain(point, 0.004))
            high = np.arctan2(p[:, 1], np.hypot(p[:, 0], p[:, 2]))
            edge = np.abs((high - rim(a)) / (np.radians(89) - rim(a)) - 0.32) < 0.018
            tone = np.where(edge, tone * 0.65, tone)
            return np.repeat(np.clip(tone, 0.05, 1)[:, None], 3, 1).astype(np.float32), np.zeros(len(t), np.float32)
        return [Part(_piece(rows, "woolly"), HAT, HAT, 0.97, 1.0, paint, (300, 110))]
    return make


def flat_cap(source, rig, spec, info, hair):
    skull = Skull(info, hair)
    rim = lambda a: np.radians(15.0 - 12.0 * (1 - np.cos(a)) * 0.5)
    a, ways, r = skull.ring(rim)
    band = skull.middle + ways * (r + 0.007)[:, None]
    ahead = 0.5 + 0.5 * np.cos(a)
    rows = [band - (0, 0.006, 0) - ways * 0.003, band]
    # The crown bulges over the band, is higher behind and falls to the peak in front.
    wide = band.copy()
    wide += ways * (1, 0, 1) * (0.010 + 0.014 * ahead)[:, None]
    wide[:, 1] = skull.top - 0.028 - 0.030 * ahead
    rows.append(0.45 * band + 0.55 * wide + ways * (1, 0, 1) * 0.006)
    rows.append(wide)
    centre = np.array([0.0, skull.top + 0.013, skull.middle[2] - 0.004])
    for t in (0.35, 0.65, 0.88, 0.99):
        lift = np.sqrt(1 - (1 - t) ** 2)
        row = wide * (1 - t) + centre * t
        row[:, 1] = wide[:, 1] + (centre[1] - wide[:, 1]) * lift
        rows.append(row)
    _trim(hair, skull, rim, 0.0)
    crown = _piece(rows, "cap")
    # The peak: a stiff crescent in front.
    s = np.radians(np.linspace(-62, 62, 13))
    inner = skull.middle + np.stack([np.sin(s) * np.cos(rim(s)), np.sin(rim(s)), np.cos(s) * np.cos(rim(s))], 1) * np.interp(s % (2 * np.pi), a, r + 0.007, period=2 * np.pi)[:, None]
    out = 0.052 * np.cos(s * np.pi / 2 / np.radians(66)) ** 0.7
    way = np.stack([np.sin(s) * 0.55, np.full(13, -0.30), np.cos(s)], 1)
    outer = inner + way / np.linalg.norm(way, axis=1, keepdims=True) * out[:, None]
    lift = np.array([0, 0.005, 0])
    places = np.stack([inner + lift, 0.5 * (inner + outer) + lift * 1.3, outer + lift * 0.4, outer - lift * 0.4, 0.5 * (inner + outer) - lift * 0.2, inner - lift])
    w = np.zeros((6, 13, len(B)))
    w[..., B["head"]] = 1.0
    peak = facing_out(grid_piece(places, w, "peak"), places.reshape(-1, 3).mean(0))

    def paint(rgb, point, n, uv, t, b):
        u, v = point[:, 0] + point[:, 2] * 0.3, point[:, 2] - point[:, 1]
        zig = np.abs(((v + np.abs(((u / 0.02) % 1.0) - 0.5) * 0.016) / 0.009) % 1.0 - 0.5)
        tone = 0.5 * (0.84 + 0.36 * zig + 0.12 * grain(point, 0.0035))
        return np.repeat(np.clip(tone, 0.05, 1)[:, None], 3, 1).astype(np.float32), np.zeros(len(t), np.float32)
    return [Part(crown, HAT, HAT, 0.92, 1.0, paint, (230, 90)), Part(peak, HAT, HAT, 0.9, 1.0, paint, (70, 26))]


def hard_hat(source, rig, spec, info, hair):
    skull = Skull(info, hair)
    rim = lambda a: np.radians(13.0 - 7.0 * (1 - np.cos(a)) * 0.5)
    a, ways, r = skull.ring(rim)
    r = np.maximum(r, r.mean() * 0.96)
    ahead = np.clip(np.cos(a), 0, 1)
    base = skull.middle + ways * (r + 0.020)[:, None]
    brim = base + ways * (1, 0, 1) * (0.010 + 0.034 * ahead ** 2)[:, None] - np.array([0, 1.0, 0]) * (0.004 + 0.010 * ahead ** 2)[:, None]
    rows = [base - (0, 0.010, 0) - ways * 0.008, brim - (0, 0.003, 0), brim, base + (0, 0.006, 0)]
    centre = np.array([0.0, skull.top + 0.040, skull.middle[2]])
    for t in (0.18, 0.4, 0.62, 0.82, 0.98):
        lift = np.sqrt(1 - (1 - t) ** 2.4)
        row = base * (1 - t) + centre * t
        row[:, 1] = base[:, 1] + (centre[1] - base[:, 1]) * lift
        # The ridge over the top.
        row[:, 1] += 0.006 * np.exp(-(row[:, 0] / 0.016) ** 2) * min(1.0, 2.5 * t)
        rows.append(row)
    _trim(hair, skull, rim, 0.02)

    def paint(rgb, point, n, uv, t, b):
        tone = np.where(np.abs(np.abs(point[:, 0]) - 0.022) < 0.0025, 0.42, 0.5)
        return np.repeat(tone[:, None], 3, 1).astype(np.float32), np.zeros(len(t), np.float32)
    return [Part(_piece(rows, "hard_hat"), HAT, HAT, 0.32, 0.9, paint, (300, 110))]


def curls(thick=0.024):
    """Short curly hair as a shell that follows the head."""
    def make(source, rig, spec, info, hair):
        skull = Skull(info, hair)
        turn, high = (0, 35, 60, 80, 100, 125, 150, 180), (34, 31, 9, -9, -15, -27, -34, -37)
        rim = lambda a: np.radians(np.interp(np.degrees(np.abs((a + np.pi) % (2 * np.pi) - np.pi)), turn, high))
        rows, count = [], 12
        for k in range(count):
            t = k / (count - 1)
            tilt = lambda a, t=t: rim(a) * (1 - t) + np.radians(89.0) * t
            a, ways, r = skull.ring(tilt)
            s = min(t / 0.5, 1.0)
            full = thick * (0.16 + 0.84 * s * s * (3 - 2 * s)) * (1.0 + 0.10 * np.sin(5 * a + 7 * t) * np.sin(9 * t + 3 * a))
            rows.append(skull.middle + ways * (r + full)[:, None])
        rows.insert(0, skull.middle + skull.ring(rim)[1] * (skull.ring(rim)[2] - 0.004)[:, None])

        def paint(rgb, point, n, uv, t, b):
            x, y, z = (point * 1.0).T
            bend = np.sin(x * 390 + 2.2 * np.sin(y * 270)) * np.sin(y * 430 + 2.2 * np.sin(z * 290)) * np.sin(z * 410 + 2.2 * np.sin(x * 250))
            tone = 0.5 * (0.70 + 0.75 * np.clip(bend, -0.6, 1.0) + 0.16 * grain(point, 0.0025))
            return np.repeat(np.clip(tone, 0.05, 1)[:, None], 3, 1).astype(np.float32), np.zeros(len(t), np.float32)
        return [Part(_piece(rows, "curls"), HAIR, HAIR, 0.95, 1.2, paint, (420, 150))]
    return make
