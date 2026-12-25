#!/bin/bash
# Play both sides of the game with fingers only, from the main menu on, and look whether everything works.
#   tools/common/both_sides.sh [--acts=people,house,car,machine,again]
#   tools/common/both_sides.sh --pictures=/abs/folder ...   the same with the phone renderer and pictures
# RES=2340x1080 sets the size of the picture, T=1500 the time limit in seconds. Interrupted days are kept
# in a folder of its own.
source "$(dirname "$0")/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--pictures=//p')"
log="$(mktemp)"
home="$(mktemp -d)"
scene=res://tests/harness/both_sides.tscn
if [ -n "$out" ]; then
  mkdir -p "$out"
  XDG_DATA_HOME="$home" "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-1500}" \
    "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-1280x576}" --fixed-fps 60 \
    "$scene" -- --touch "$@" >"$log" 2>&1
else
  XDG_DATA_HOME="$home" heavy_blind timeout "${T:-1500}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --resolution "${RES:-2340x1080}" --fixed-fps 60 "$scene" -- --touch "$@" >"$log" 2>&1
fi
code=$?
keep_crash "$log" "$code"
grep '^SIDES' "$log"
summarize_errors "$log" 20
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
[ -n "$out" ] && cp "$log" "$out/sides.log"
rm -rf "$log" "$home"
exit $code
