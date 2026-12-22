#!/bin/bash
# Measure main-thread time along a road trip through the running game.
#   tools/common/perf.sh --chapter=invasion --seconds=30 --speed=20
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" timeout "${T:-240}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 res://tests/harness/perf.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^PERF' "$log" || tail -8 "$log"
summarize_errors "$log" 15
rm -f "$log"
exit $code
