#!/bin/bash
# Play the story with the automatic player and keep a picture of what the player sees now and then.
#   tools/common/storyboard.sh /abs/folder [--every=20] [--chapter=prologue] [--speed=6]
# RES=1600x720 sets the size (default 1066x480), T=1800 the time limit.
source "$(dirname "$0")/env.sh"
out="${1:?folder for the pictures}"; shift
mkdir -p "$out"
log="$out/play.log"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-1800}" \
  "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-1066x480}" --fixed-fps 60 \
  res://tests/harness/playthrough.tscn -- --touch --speed=6 "$@" --pictures="$out" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^PLAY' "$log"
summarize_errors "$log" 20
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
exit $code
