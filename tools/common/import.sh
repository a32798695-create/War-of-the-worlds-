#!/bin/bash
# Import new or changed assets and register script classes.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
# Mostly a few seconds: no need to wait for somebody's long render.
export HEAVY_DIR="${HEAVY_DIR:-/tmp/hollow_ground_locks/import}" HEAVY_SLOTS=1
"$ROOT/tools/common/heavy.sh" timeout "${T:-600}" "$GODOT" --headless --path "$ROOT" --import >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
summarize_errors "$log" 40
echo "import exit $code"
rm -f "$log"
exit $code
