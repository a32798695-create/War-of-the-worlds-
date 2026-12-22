#!/bin/bash
# Import new or changed assets and register script classes.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" timeout "${T:-600}" "$GODOT" --headless --path "$ROOT" --import >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
summarize_errors "$log" 40
echo "import exit $code"
rm -f "$log"
exit $code
