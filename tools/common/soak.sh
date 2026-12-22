#!/bin/bash
# Play the whole game headless at high speed and report problems.
#   tools/common/soak.sh --chapter=storm --minutes=12 --speed=20
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" timeout "${T:-900}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 res://tests/harness/soak.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^SOAK' "$log"
summarize_errors "$log" 25
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
rm -f "$log"
exit $code
