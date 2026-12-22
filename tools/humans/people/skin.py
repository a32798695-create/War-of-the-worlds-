"""The only place that reads a skin picture. It keeps the face, ears, neck and hands
(by the UV region of the faces `Source` shows) and paints everything else one flat
colour before anybody else can see, save or look at it."""
import numpy as np
from PIL import Image

from .raster import dilate, srgb_to_linear, uv_raster
from .source import quads_to_tris

_REFUSED = ("bare", "genital", "crotch", "aureol")


def load_skin(source, name, size=2048):
    """Linear HxWx3 picture of a skin with only face, ears, neck and hands on it."""
    if any(word in name for word in _REFUSED):
        raise PermissionError("%s is not used here" % name)
    tri_uvs, _ = quads_to_tris(source.skin_face_uvs)
    ids, _ = uv_raster(source.uvs, tri_uvs, size)
    kept = ids >= 0
    raw = Image.open("%s/characters_cc0/textures/skin_%s.jpg" % (source.root, name)).convert("RGB")
    if raw.size != (size, size):
        raw = raw.resize((size, size), Image.LANCZOS)
    picture = np.asarray(raw, np.float32) / 255.0
    flat = np.median(picture[kept], axis=0)
    picture = np.where(kept[..., None], picture, flat)
    del raw
    # The rim grows out of what was kept, never out of the picture.
    picture = dilate(picture.astype(np.float32), kept, 10)
    return srgb_to_linear(picture).astype(np.float32)
