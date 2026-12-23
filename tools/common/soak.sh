#!/bin/bash
# Play the whole game headless at high speed and report problems.
#   tools/common/soak.sh --chapter=storm --minutes=12 --speed=20
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
heavy_blind timeout "${T:-900}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 res://tests/harness/soak.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^SOAK' "$log"
summarize_errors "$log" 25
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
# A run full of errors is no good run, whatever it says itself. What the engine reports while it
# closes and the hints of the navigation do not count.
bad=$(grep -E '^(SCRIPT ERROR|SHADER ERROR|ERROR|USER ERROR)' "$log" | grep -c -v -E 'still in use at exit|edge error|leaked')
if [ "$bad" -gt 0 ]; then
  echo "SOAK FAIL: $bad errors in the log"
  mkdir -p "$ROOT/build/crashes" && cp "$log" "$ROOT/build/crashes/soak-$(date +%Y%m%d-%H%M%S).log"
  [ "$code" = 0 ] && code=1
fi
rm -f "$log"
exit $code
