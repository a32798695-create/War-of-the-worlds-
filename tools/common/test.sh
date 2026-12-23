#!/bin/bash
# Run headless tests: tools/common/test.sh [filter]
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
timeout "${T:-1500}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 res://tests/harness/run_tests.tscn -- "--filter=$1" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep -E '^(pass|FAIL|TESTS|        )' "$log" || tail -20 "$log"
errors="$(grep -cE 'SCRIPT ERROR|SHADER ERROR' "$log")"
[ "$errors" -gt 0 ] && { echo "--- $errors script/shader errors:"; summarize_errors "$log" 20; }
[ "$code" = 124 ] && echo "timed out"
rm -f "$log"
exit $code
