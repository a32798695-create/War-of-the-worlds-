"""Writes .import files so Godot uses the right importer and settings the first time.
Existing files are left alone unless --force is given."""
import os
import sys

from common import ROOT

ARRAY = '''[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://{path}"

[params]

compress/mode=2
compress/high_quality={hq}
compress/high_quality_mode={grid}
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal={h}
slices/vertical={v}
'''
IMAGE = '''[remap]

importer="image"
type="Image"

[deps]

source_file="res://{path}"

[params]

'''
TEXTURE = '''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{path}"

[params]

compress/mode=2
compress/high_quality={hq}
compress/high_quality_mode={grid}
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
mipmaps/preserve_alpha_test_coverage={cover}
mipmaps/alpha_test_threshold=0.5
roughness/mode=0
process/fix_alpha_border={border}
process/size_limit=0
detect_3d/compress_to=0
'''

# Relief pictures hold four things that have nothing to do with each other: two slopes, roughness, depth. Plain
# compression puts the sixteen texels of a block on one line through all four, which shows as squares wherever the light
# brushes a surface. The finer kind takes the same memory: BC7 on computers, ASTC on phones, there with the finest
# grid of 4x4, which the engine does not always take by itself.
FINE = dict(hq="true", grid=1)

FILES = {
    "resources/world/height.webp": IMAGE, "resources/world/water.webp": IMAGE, "resources/world/ground_ids.webp": IMAGE, "resources/world/aux_map.webp": IMAGE,
    "resources/world/far_height.webp": IMAGE, "resources/world/wet.webp": IMAGE,
    "resources/world/land.webp": IMAGE, "resources/world/biome.webp": IMAGE,
    "textures/world/ground_albedo.webp": (ARRAY, dict(h=4, v=4)), "textures/world/ground_normal.webp": (ARRAY, dict(h=4, v=4)),
    "textures/world/valley_far.webp": (ARRAY, dict(h=2, v=2)), "textures/world/valley_relief.webp": (TEXTURE, dict(border="false")), "textures/world/macro_noise.png": (TEXTURE, dict(border="false")), "textures/world/valley_map.webp": (TEXTURE, dict(border="false")),
    "textures/world/ripples.png": (TEXTURE, dict(normal=1)), "textures/world/structure_albedo.webp": (ARRAY, dict(h=4, v=8)), "textures/world/structure_normal.webp": (ARRAY, dict(h=4, v=8, **FINE)),
    "textures/world/signs.webp": (TEXTURE, dict()), "textures/world/foliage_albedo.webp": (TEXTURE, dict(cover="true")), "textures/world/foliage_normal.webp": (TEXTURE, FINE),
    "textures/world/bark_albedo.webp": (ARRAY, dict(h=1, v=4)), "textures/world/bark_normal.webp": (ARRAY, dict(h=1, v=4, **FINE)),
    "textures/world/tree_far_albedo.webp": (TEXTURE, dict(cover="true")), "textures/world/tree_far_normal.webp": (TEXTURE, FINE),
}


def write(path, spec, force=False, **extra):
    target = os.path.join(ROOT, path + ".import")
    if os.path.exists(target) and not force:
        return
    text, args = spec if isinstance(spec, tuple) else (spec, {})
    open(target, "w").write(text.format(**{"path": path, "hq": "false", "grid": 0, "border": "false", "normal": 0, "cover": "false", "h": 4, "v": 4, **args, **extra}))
    print("import settings:", path)


if __name__ == "__main__":
    for path, spec in FILES.items():
        write(path, spec, "--force" in sys.argv)
