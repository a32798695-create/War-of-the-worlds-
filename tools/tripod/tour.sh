#!/bin/bash
# Play the machine with an automatic hand and look whether everything works.
#   tools/tripod/tour.sh [--chapter=quiet|march|rising] [--acts=walk,weapon] [--quality=1]
#   tools/tripod/tour.sh --pictures=/abs/folder ...   the same with the phone renderer and pictures
# RES=1280x576 sets the size of the pictures, T=900 the time limit, SCENE another tour.
source "$(dirname "$0")/../common/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--pictures=//p')"
scene="${SCENE:-res://tests/harness/tour_machine.tscn}"
log="$(mktemp)"
if [ -n "$out" ]; then
  mkdir -p "$out"
  "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-900}" \
    "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-1280x576}" --fixed-fps 60 \
    "$scene" -- "$@" >"$log" 2>&1
else
  heavy_blind timeout "${T:-900}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 "$scene" -- "$@" >"$log" 2>&1
fi
code=$?
keep_crash "$log" "$code"
grep '^TOUR' "$log"
summarize_errors "$log" 20
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
[ -n "$out" ] && cp "$log" "$out/tour.log"
rm -f "$log"
exit $code
