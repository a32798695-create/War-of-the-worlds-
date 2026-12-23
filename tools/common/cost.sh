#!/bin/bash
# What each part of the picture costs, as a share of the whole.
#   tools/common/cost.sh --chapter=emergence --stand=95 --advance=60 --out=/abs/dir
# RES=800x360 sets the size, T=900 the time limit. See tests/harness/cost.gd.
source "$(dirname "$0")/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
[ -n "$out" ] && mkdir -p "$out"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-900}" \
  "$GODOT" --path "$ROOT" --rendering-method mobile --audio-driver Dummy --resolution "${RES:-800x360}" --fixed-fps 30 \
  res://tests/harness/cost.tscn -- --touch "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^COST' "$log"
summarize_errors "$log" 12
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
rm -f "$log"
exit $code
