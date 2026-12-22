#!/bin/bash
# Draw calls and triangles by kind of scenery for a list of views (file format of shot.sh).
#   tools/world/budget.sh --views=/abs/views.json [--quality=1]
source "$(dirname "$0")/../common/env.sh"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-240}" \
  "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy \
  --resolution "${RES:-320x180}" --fixed-fps 30 res://tools/world/budget.tscn -- "$@" >"$log" 2>&1
code=$?
grep -A24 '^BUDGET' "$log" | grep -v '^--\|ERROR\|   at:'
summarize_errors "$log" 25
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
rm -f "$log"
exit $code
