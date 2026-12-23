#!/bin/bash
# What fills the graphics memory, biggest first.
#   tools/common/memory.sh --quality=0 --chapter=invasion --advance=20
# RES=800x360 sets the size, T=900 the time limit. See tests/harness/memory.gd.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-900}" \
  "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-1600x720}" --fixed-fps 30 \
  res://tests/harness/memory.tscn -- --touch "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^MEMORY' "$log"
summarize_errors "$log" 12
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
rm -f "$log"
exit $code
