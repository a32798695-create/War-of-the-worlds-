#!/bin/bash
# Record a moment of the game and print how loud every second of it is, on headphones and on a
# phone's own speaker.
#   tools/common/listen.sh --chapter=storm --phase=3 --at=0.2 --stand=150 --seconds=30 --out=/abs/file.wav
# See tests/harness/listen.gd for the options.
source "$(dirname "$0")/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
[ -n "$out" ] || { echo "say where to with --out=/abs/file.wav"; exit 2; }
log="$(mktemp)"
heavy_blind timeout "${T:-600}" "$GODOT" --headless --path "$ROOT" --audio-driver Dummy res://tests/harness/listen.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^LISTEN' "$log" >"${out%.wav}.txt"
summarize_errors "$log" 12
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
[ -f "$out" ] && "${PYTHON:-/opt/art/bin/python}" "$ROOT/tools/audio/heard.py" "$out"
rm -f "$log"
exit $code
