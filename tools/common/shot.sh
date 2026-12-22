#!/bin/bash
# Render stills with the real Forward+ renderer.
#   tools/common/shot.sh --scene=res://x.tscn --cam=0,20,60 --look=0,5,0 --out=/abs/dir
#   tools/common/shot.sh --shots=/abs/shots.json --out=/abs/dir --chapter=storm
# RES=1280x720 sets the size, T=200 the time limit, FPS=30 the simulated rate.
source "$(dirname "$0")/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
[ -n "$out" ] && mkdir -p "$out"
log="$(mktemp)"
run() {
  local display=$((200 + ($$ % 20000)))
  Xvfb ":$display" -screen 0 1920x1080x24 -nolisten tcp >/dev/null 2>&1 &
  local server=$!
  sleep 0.7
  DISPLAY=":$display" timeout "${T:-200}" "$GODOT" --path "$ROOT" --rendering-method forward_plus --audio-driver Dummy \
    --resolution "${RES:-1280x720}" --fixed-fps "${FPS:-30}" res://tests/harness/shot.tscn -- "$@" >"$log" 2>&1
  local code=$?
  kill "$server" 2>/dev/null
  wait "$server" 2>/dev/null
  return $code
}
export -f run
export ROOT GODOT log
"$ROOT/tools/common/heavy.sh" bash -c 'run "$@"' _ "$@"
code=$?
grep '^SHOT' "$log"
summarize_errors "$log" 25
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
cp "$log" "${out:-/tmp}/shot.log" 2>/dev/null
rm -f "$log"
exit $code
