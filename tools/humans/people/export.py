"""Collects everything built so far into game files: pictures in textures/humans (with their import settings) and one
binary, tools/humans/_cache/people.bin, from which build_resources.gd makes meshes, clips and tables.

Godot people look along -Z, ours along +Z: everything is turned half round on the way out.
"""
import json
import os
import pickle

import numpy as np
from PIL import Image

from . import build as models
from . import cast, clips, model, template
from .mocap import matrix_to_quat
from .rig import Rig, pose_matrices
from .source import BONES, PARENTS, Source

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
TURN = np.array([-1.0, 1.0, -1.0])
FLIP = np.diag(TURN)
# Side of one layer in the game: outfits, heads (four to a layer), their detail pictures, hair. 576 texels for a
# whole outfit are about 280 per metre; a phone shows 170 per metre of somebody three metres away.
BODY_TILE, BODY_DETAIL, HEAD_TILE, HEAD_DETAIL, HAIR_TILE = 576, 288, 1024, 512, 320
IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://%s"

[params]

compress/mode=2
compress/high_quality=%s
compress/high_quality_mode=%d
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=%d
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=%d
slices/vertical=%d
"""


class Box:
    """Named arrays in one file: a line of JSON, then the raw numbers."""

    def __init__(self):
        self.head, self.blobs, self.at = {}, [], 0

    def put(self, name, array, kind=np.float32):
        data = np.ascontiguousarray(array, kind).tobytes()
        self.head[name] = [self.at, len(data)]
        self.blobs.append(data)
        self.at += len(data)

    def save(self, path, info):
        text = json.dumps({"arrays": self.head, "info": info}).encode()
        with open(path, "wb") as handle:
            handle.write(np.int64(len(text)).tobytes())
            handle.write(text)
            for blob in self.blobs:
                handle.write(blob)


def load_all():
    def get(kind, spec):
        with open(models.path(kind, spec["name"]), "rb") as handle:
            return models.light(pickle.load(handle))
    return [get("head", s) for s in cast.HEADS], [get("body", s) for s in cast.BODIES]


def put_mesh(box, name, mesh):
    order, weights = model.few_bones(mesh["weights"])
    box.put(name + "_pos", mesh["pos"] * TURN)
    box.put(name + "_nrm", mesh["nrm"] * TURN)
    box.put(name + "_tan", np.concatenate([mesh["tan"][:, :3] * TURN, mesh["tan"][:, 3:]], 1))
    box.put(name + "_uv", mesh["uv"])
    box.put(name + "_look", mesh["look"], np.uint8)
    box.put(name + "_move", mesh["move"], np.float16)
    box.put(name + "_bones", order, np.int32)
    box.put(name + "_weights", weights)
    # Godot's front faces turn clockwise.
    box.put(name + "_tris", mesh["tris"][:, [0, 2, 1]], np.int32)


def picture(path, tiles, size, quality):
    # No empty layers: they would take up memory like any other.
    columns = next(c for c in (4, 5, 6, 3, 7, len(tiles)) if len(tiles) % c == 0)
    rows = len(tiles) // columns
    depth = tiles[0].shape[2]
    sheet = np.zeros((rows * size, columns * size, depth), np.uint8)
    for i, tile in enumerate(tiles):
        y, x = i // columns * size, i % columns * size
        sheet[y:y + size, x:x + size] = tile
    full = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    image = Image.fromarray(sheet, "RGB" if depth == 3 else "RGBA")
    if quality:
        image.save(full, "WEBP", quality=quality, method=4)
    else:
        image.save(full, "WEBP", lossless=True, exact=True, method=3)
    with open(full + ".import", "w") as handle:
        # Pictures kept without loss hold four unrelated things in one texel. Plain compression would show there as
        # squares on the cloth, the finer kind takes the same memory. Mode 1 is the finest grid: left to itself, the
        # engine takes a coarse one for hair.
        fine = not quality
        handle.write(IMPORT % (path, "true" if fine else "false", int(fine), 0, columns, rows))
    print("%s %d layers of %d, %.1f MB" % (path, len(tiles), size, os.path.getsize(full) / 1e6))


def resized(image, side):
    """Smaller, channel by channel: the alpha here is no opacity but a map of its own."""
    if image.shape[0] == side:
        return image
    return np.dstack([np.asarray(Image.fromarray(image[..., c]).resize((side, side), Image.LANCZOS)) for c in range(image.shape[2])])


def head_layers(heads):
    """Colour and detail, four heads to a layer."""
    color, detail = [], []
    size, part = models.BODY_SIZE, models.HEAD_SIZE
    for start in range(0, len(heads), models.HEADS_PER_LAYER):
        c = np.full((size, size, 3), 128, np.uint8)
        d = np.tile(np.array([128, 128, 255, 0], np.uint8), (size, size, 1))
        for h in heads[start:start + models.HEADS_PER_LAYER]:
            y, x = h["corner"] // 2 * part, h["corner"] % 2 * part
            c[y:y + part, x:x + part], d[y:y + part, x:x + part] = h["color"], h["packed"]
        color.append(c)
        detail.append(d)
    return color, detail


def put_motion(box, rig, takes):
    """Clips as local turns for the skeleton and as finished matrices for the crowd."""
    rows, table = [], []
    for name, kind, turns, pelvis, seconds, way, hands in takes:
        out = FLIP @ turns @ FLIP
        local = out.copy()
        for i in range(1, len(BONES)):
            local[:, i] = np.swapaxes(out[:, PARENTS[i]], -1, -2) @ out[:, i]
        quat = matrix_to_quat(local)
        for t in range(1, len(quat)):
            quat[t] = np.where((quat[t] * quat[t - 1]).sum(-1, keepdims=True) < 0, -quat[t], quat[t])
        box.put("clip_" + name + "_quat", quat)
        box.put("clip_" + name + "_pelvis", pelvis * TURN)
        places = pose_matrices(rig, turns, pelvis)
        shift = (places - np.einsum("tbij,bj->tbi", turns, rig.heads)) * TURN
        first = sum(len(r) for r in rows)
        rows.append(np.concatenate([out, shift[..., None]], -1).reshape(len(turns), -1))
        table.append(dict(name=name, kind=kind, first=first, frames=len(turns), seconds=seconds, way=way, hands=hands))
    box.put("motion", np.concatenate(rows), np.float16)
    return table, sum(len(r) for r in rows)


def build():
    heads, bodies = load_all()
    rig = Rig(Source())
    box = Box()
    for kind, group in (("body", bodies), ("head", heads)):
        for i, m in enumerate(group):
            for level in (0, 1):
                put_mesh(box, "%s_%d_%d" % (kind, i, level), m["meshes"][level])
                if "hair" in m:
                    put_mesh(box, "hair_%d_%d" % (i, level), m["hair"]["meshes"][level])
    body_rows, body_tris, body_start = template.build(rig, bodies, True)
    head_rows, head_tris, head_start = template.build(rig, heads, False)
    points = body_rows.shape[1] + head_rows.shape[1]
    shapes = np.zeros((len(bodies) + len(heads), points * template.TEXELS, 4), np.float32)
    shapes[:len(bodies), :body_rows.shape[1] * template.TEXELS] = body_rows.reshape(len(bodies), -1, 4)
    shapes[len(bodies):, body_rows.shape[1] * template.TEXELS:] = head_rows.reshape(len(heads), -1, 4)
    for texel in (0, 1):
        shapes[:, texel::template.TEXELS, :3] *= TURN
    box.put("shapes", shapes, np.float16)
    levels = []
    for level in range(len(template.LEVELS)):
        body, head = body_tris[level], head_tris[level]
        n, m = body.max() + 1, head.max() + 1
        columns = np.concatenate([body_start[level] + np.arange(n), body_rows.shape[1] + head_start[level] + np.arange(m)])
        box.put("template_%d_points" % level, np.stack([columns, np.arange(n + m) >= n, np.zeros(n + m)], 1))
        box.put("template_%d_tris" % level, np.concatenate([body, head + n])[:, [0, 2, 1]], np.int32)
        levels.append([int(body_start[level]), int(n), int(head_start[level]), int(m), len(body), len(head)])
    for kind, rows, tris, start, group in (("body", body_rows, body_tris, body_start, bodies), ("head", head_rows, head_tris, head_start, heads)):
        for i in range(len(group)):
            p = rows[i, start[1]:start[1] + tris[1].max() + 1]
            bones, share = p[:, 0, 3].astype(int), p[:, 1, 3]
            # A little inside what is seen, or people would throw specks of shadow on themselves.
            box.put("shade_%s_%d_pos" % (kind, i), (p[:, 0, :3] - p[:, 1, :3] * (0.022 if kind == "body" else 0.014)) * TURN)
            box.put("shade_%s_%d_bones" % (kind, i), np.stack([bones % 32, bones // 32, bones * 0, bones * 0], 1), np.int32)
            box.put("shade_%s_%d_weights" % (kind, i), np.stack([1 - share, share, share * 0, share * 0], 1))
            box.put("shade_%s_%d_tris" % (kind, i), tris[1][:, [0, 2, 1]], np.int32)
    with open(clips.CACHE, "rb") as handle:
        table, frames = put_motion(box, rig, pickle.load(handle))
    box.put("offsets", rig.offsets * TURN)
    box.put("joints", rig.heads * TURN)
    info = dict(
        bones=[b[0] for b in BONES], parents=PARENTS.tolist(), clips=table, frames=frames, levels=levels, points=points, texels=template.TEXELS,
        bodies=[_public(s) for s in cast.BODIES], heads=[_public(s) for s in cast.HEADS], hair=[int("hair" in h) for h in heads],
        eye=(0.5 * (rig.extra["l-eye"] + rig.extra["r-eye"]) * TURN).tolist())
    box.save(os.path.join(os.path.dirname(clips.CACHE), "people.bin"), info)
    picture("textures/humans/outfits_albedo.webp", [resized(b["color"], BODY_TILE) for b in bodies], BODY_TILE, 92)
    picture("textures/humans/outfits_detail.webp", [resized(b["packed"], BODY_DETAIL) for b in bodies], BODY_DETAIL, 0)
    color, detail = head_layers(heads)
    picture("textures/humans/heads_albedo.webp", [resized(c, HEAD_TILE) for c in color], HEAD_TILE, 92)
    picture("textures/humans/heads_detail.webp", [resized(d, HEAD_DETAIL) for d in detail], HEAD_DETAIL, 0)
    blank = np.zeros((HAIR_TILE, HAIR_TILE, 4), np.uint8)
    picture("textures/humans/hair.webp", [resized(h["hair"]["picture"], HAIR_TILE) if "hair" in h else blank for h in heads], HAIR_TILE, 0)
    print("%d outfits, %d heads, %d clips with %d frames, %.1f MB" % (len(bodies), len(heads), len(table), frames, box.at / 1e6))


def build_moves():
    """The clips of moves.py: only for skeletons, the crowd never sees them."""
    from . import moves
    rig = Rig(Source())
    box = Box()
    with open(moves.CACHE, "rb") as handle:
        table, _ = put_motion(box, rig, pickle.load(handle))
    path = os.path.join(os.path.dirname(moves.CACHE), "moves.bin")
    box.save(path, dict(bones=[b[0] for b in BONES], clips=table))
    print("%d movements, %.1f MB" % (len(table), box.at / 1e6))


def _public(spec):
    """What the game needs to know about a head or an outfit."""
    macro = spec["macro"]
    race = macro["race"]
    return dict(name=spec["name"], sit=spec["sit"], man=macro["sex"] > 0.5, age=macro["age"], race=max(race, key=race.get) if len(race) == 1 else "mixed",
                colors=spec.get("colors", {}), work=spec.get("work", ""), share=spec.get("share", 1.0))
