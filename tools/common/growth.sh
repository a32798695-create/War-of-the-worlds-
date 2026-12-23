#!/bin/bash
# Play with the picture on and note the memory over time. It has to level off.
#   tools/common/growth.sh --chapter=prologue --seconds=300
# RES=320x144 sets the size (small: the picture itself does not matter), T=1500 the time limit.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
SCREEN=640x360 "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-1500}" \
  "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-320x144}" --fixed-fps 15 \
  res://tests/harness/growth.tscn -- --touch "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^GROWTH' "$log"
summarize_errors "$log" 12
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
rm -f "$log"
exit $code
