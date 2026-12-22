#!/bin/bash
# Load every script, shader, scene and resource; list anything broken.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
timeout "${T:-240}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy res://tests/harness/check_project.tscn >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
summarize_errors "$log" 60
grep '^CHECK' "$log" || { echo "check did not finish (exit $code)"; tail -20 "$log"; }
rm -f "$log"
exit $code
