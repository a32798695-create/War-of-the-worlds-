#!/bin/bash
# Make the app icon from the real machine model. Run again when its look changes.
#   tools/common/make_icon.sh
source "$(dirname "$0")/env.sh"
set -e
view="$(mktemp --suffix=.png)"
out="$ROOT/resources/icon"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout 120 "$GODOT" --path "$ROOT" \
  --rendering-method mobile --audio-driver Dummy --resolution 1024x1024 res://tools/common/icon/render.tscn -- "$view"
"${PYTHON:-/opt/art/bin/python}" "$ROOT/tools/common/icon/compose.py" "$view" "$out"
mv "$out/icon.png" "$ROOT/icon.png"
rm -f "$view"
ls -la "$ROOT/icon.png" "$out"
