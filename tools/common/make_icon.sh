#!/bin/bash
# Make the app icon from the game itself. Run again when the look of the machine changes.
#   tools/common/make_icon.sh
source "$(dirname "$0")/env.sh"
set -e
python="${PYTHON:-/opt/art/bin/python}"
work="$(mktemp -d)"
out="$ROOT/resources/icon"
# The machine as an emblem over the green (the first three pictures of portrait.json) ...
"$python" -c 'import json, sys; json.dump(json.load(open(sys.argv[1]))[:3], open(sys.argv[2], "w"))' \
  "$ROOT/tools/tripod/portrait.json" "$work/icon.json"
T="${T:-900}" RES=1024x1024 "$ROOT/tools/tripod/pose_shot.sh" --chapter=free_roam --shots="$work/icon.json" --out="$work"
# ... and alone without background, for the icon in one colour.
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout 120 "$GODOT" --path "$ROOT" \
  --rendering-method mobile --audio-driver Dummy --resolution 1024x1024 res://tools/common/icon/render.tscn -- "$work/alone.png"
"$python" "$ROOT/tools/common/icon/compose.py" "$work/icon.png" "$work/alone.png" "$out"
mv "$out/icon.png" "$ROOT/icon.png"
rm -rf "$work"
ls -la "$ROOT/icon.png" "$out"
