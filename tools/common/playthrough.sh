#!/bin/bash
# Play the story from beginning to end with an automatic player.
#   tools/common/playthrough.sh [--chapter=prologue] [--speed=10] [--limit=40]
# --chapter=emergence --watch=60 --linger=60 lets the machine catch the player.
source "$(dirname "$0")/env.sh"
log="$(mktemp)"
heavy_blind timeout "${T:-600}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy --fixed-fps 60 res://tests/harness/playthrough.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^PLAY' "$log"
summarize_errors "$log" 20
[ "$code" = 124 ] && { echo "timed out"; tail -5 "$log"; }
rm -f "$log"
exit $code
