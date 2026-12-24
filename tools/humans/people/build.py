"""Builds heads and bodies one by one into tools/humans/_cache/models/."""
import os
import pickle
import time

import numpy as np

from . import atlas, cast, heads, model, sleeves, tailor, undershirt
from .bodies import LEGS, SHOES, TOP, UNDER, Wardrobe, cut, tucked
from .raster import linear_to_srgb

CACHE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "_cache", "models")
HEAD_SIZE, BODY_SIZE, HAIR_SIZE = 512, 1024, 512
HEADS_PER_LAYER = 4


def head(source, rig, number):
    spec = cast.HEADS[number]
    parts, hair, info = heads.build(source, rig, spec)
    if spec.get("hat"):
        parts += spec["hat"](source, rig, spec, info, hair)
    corner = number % HEADS_PER_LAYER
    layer = number // HEADS_PER_LAYER
    out = _finish(parts, HEAD_SIZE, layer, ((corner % 2) * 0.5, 0.5 - (corner // 2) * 0.5), 0.5)
    if hair is not None:
        out["hair"] = _hair(hair, spec, number)
    out["corner"] = corner
    return out


def body(source, rig, number):
    spec = cast.BODIES[number]
    wardrobe = Wardrobe(source, rig, spec["macro"])
    parts = spec["make"](wardrobe)
    shoes = [p for p in parts if p.zone == SHOES]
    if len(shoes) == 1:
        # Without boots over the trousers.
        for part in [p for p in parts if p.zone in (TOP, LEGS)]:
            if part.piece.verts[:, 1].min() < 0.3:
                tucked(shoes[0].piece, part.piece, rig)
    for part in [p for p in parts if p.zone == UNDER]:
        # A shirt has room under the jacket: it came through on the shoulders when an arm went up.
        for over in [p.piece for p in parts if p.zone == TOP]:
            part.piece = tailor.tucked_under(part.piece, over, 0.010, 2)
    shirt = undershirt.sew([p for p in parts if p.zone not in (LEGS, SHOES)], spec["sit"], spec.get("shirt", number))
    parts.append(shirt)
    for i, part in enumerate(parts):
        over = [p.piece for p in parts if p is not part and p is not shirt and not part.outermost and (p.zone < part.zone or p.outermost or part is shirt)]
        if over:
            # Vests have wide holes and move less than what is under them.
            away = model.hidden(part.piece, over, margin=0.03 if part.zone in (TOP, UNDER) and any(p.outermost for p in parts) else 0.045)
            if away.any():
                if part is shirt and (~away).sum() < 12:
                    parts.remove(shirt)
                    break
                part.piece = cut(part.piece, ~away)
                # The paint knows the triangles by their numbers before the cut.
                part.numbers = np.where(~away)[0]
    hands = wardrobe.hands(spec["skin"], spec.get("forearms", False))
    for part in [p for p in parts if p.zone in (TOP, UNDER)]:
        inside = sleeves.cuffs(part.piece, hands.piece, rig)
        if inside is not None:
            part.keep = np.zeros(len(part.piece.verts))
            part.keep[np.concatenate([k for _, k, _ in sleeves.ends(part.piece, rig)])] = 1.0
            parts.append(atlas.Part(inside, part.zone, rough=1.0, density=0.35, paint=sleeves.in_shadow, triangles=(40, 20)))
    for part in parts:
        part.straight = True
    parts.append(hands)
    out = _finish(parts, BODY_SIZE, number, (0.0, 0.0), 1.0)
    if out["spot"] is None:
        raise SystemExit("no room for a lining in the picture of " + spec["name"])
    out["meshes"] = [model.lined(m, out["spot"]) for m in out["meshes"]]
    return out


def _finish(parts, size, layer, origin, scale):
    density = atlas.pack(parts, size)
    fine = [model.split(model.shrink(p, 0)) for p in parts]
    coarse = [model.split(model.shrink(p, 1)) for p in parts]
    color, packed, spot = model.bake(parts, size, fine)
    return dict(meshes=[model.join(fine, layer, origin, scale), model.join(coarse, layer, origin, scale)], layer=layer, size=size, density=density, spot=spot,
                color=np.round(linear_to_srgb(color) * 255).astype(np.uint8), packed=np.round(packed * 255).astype(np.uint8),
                pieces=[(p.zone, p.zone2, p.piece, p.uv) for p in parts])


def _hair(hair, spec, number):
    piece = hair.piece
    part = atlas.Part(piece, heads.HAIR, heads.HAIR, 0.55, triangles=spec.get("hair_triangles", (720, 260)))
    part.uv = piece.uvs[piece.tri_uvs]
    meshes = [model.join([model.split(model.shrink(part, level))], number, (0.0, 0.0), 1.0) for level in (0, 1)]
    return dict(meshes=meshes, picture=_hair_picture(piece.picture), piece=piece)


def _hair_picture(picture):
    """Neutral strands (0.5 is the usual colour) with their opacity, HAIR_SIZE square."""
    from PIL import Image
    light = picture[..., :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    solid = picture[..., 3] > 0.5
    middle = np.median(light[solid]) if solid.any() else 0.2
    # Every style gets strands one can see: the smoothest had a third of the others' contrast and looked like felt.
    spread = np.log(np.maximum(light[solid], 1e-4) / max(middle, 1e-4)).clip(-2, 2).std() if solid.any() else 1.0
    tone = np.clip(0.5 * (light / max(middle, 1e-4)) ** np.clip(0.42 / max(spread, 1e-3), 0.8, 2.6), 0, 1)
    tone = np.where(picture[..., 3] > 0.05, tone, 0.42)
    pixels = np.stack([linear_to_srgb(tone)] * 3 + [picture[..., 3]], -1)
    image = Image.fromarray(np.round(pixels * 255).astype(np.uint8), "RGBA")
    # Shrink colour and opacity apart, or the clear parts would darken the edges.
    small = np.asarray(image.convert("RGB").resize((HAIR_SIZE, HAIR_SIZE), Image.LANCZOS))
    alpha = np.asarray(image.getchannel("A").resize((HAIR_SIZE, HAIR_SIZE), Image.LANCZOS))
    return np.dstack([small, alpha])


def light(built):
    """Without the source pictures: they are baked into `color` and `packed`, and are 50 MB each."""
    for _, _, piece, _ in built["pieces"]:
        piece.picture = piece.normal = None
    return built


def path(kind, name):
    return os.path.join(CACHE, "%s_%s.pickle" % (kind, name))


def run(jobs):
    """jobs: list of ("head" or "body", number)."""
    from .rig import Rig
    from .source import Source
    os.makedirs(CACHE, exist_ok=True)
    source = Source()
    rig = Rig(source)
    for kind, number in jobs:
        start = time.time()
        spec = (cast.HEADS if kind == "head" else cast.BODIES)[number]
        result = (head if kind == "head" else body)(source, rig, number)
        with open(path(kind, spec["name"]) + ".new", "wb") as handle:
            pickle.dump(light(result), handle, protocol=5)
        os.replace(path(kind, spec["name"]) + ".new", path(kind, spec["name"]))
        print("%s %-14s %s triangles, %.0f texels per metre, %.1f s" % (
            kind, spec["name"], " / ".join(str(len(m["tris"])) for m in result["meshes"]), result["density"], time.time() - start), flush=True)
