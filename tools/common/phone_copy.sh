# Make a copy of the committed project with its textures stored for phones.
# Source this file after env.sh; it sets $work (scratch folder) and $src (the copy).
#
# Phones need their textures in other formats (ETC2/ASTC) than computers. The copy
# keeps its import cache, so only the first build is slow.
work="$ROOT/build/phone"
src="$work/src"
mkdir -p "$work"
touch "$ROOT/build/.gdignore"

echo "== copying the committed project"
[ -d "$src/.git" ] || git clone -q --shared --no-checkout "$ROOT" "$src"
# Checking out touches only what changed, so the rest keeps its finished import.
git -C "$src" checkout -q -f --detach "$(git -C "$ROOT" rev-parse HEAD)"
sed -i 's#^textures/vram_compression/import_s3tc_bptc=true#textures/vram_compression/import_s3tc_bptc=false\ntextures/vram_compression/import_etc2_astc=true#' "$src/project.godot"
grep -q '^textures/vram_compression/import_etc2_astc=true' "$src/project.godot"
# The test report of the game names the exact version it comes from.
sed -i "s#^\(config/version=\"[^\"]*\)\"#\1-$(git -C "$src" rev-parse --short HEAD)\"#" "$src/project.godot"
# A phone takes a package as an update only when its number is not lower than before.
build="$(git -C "$src" rev-list --count HEAD)"
sed -i "s#^version/code=.*#version/code=$build#; s#^application/version=.*#application/version=\"$build\"#" "$src/export_presets.cfg"

echo "== storing textures for phones"
log="$work/import.log"
"$ROOT/tools/common/heavy.sh" "$GODOT" --headless --path "$src" --import >"$log" 2>&1 || { tail -20 "$log"; exit 1; }
