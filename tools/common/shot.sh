#!/bin/bash
# Render stills with the phone renderer and compare their cost with the budget.
#   tools/common/shot.sh --scene=res://x.tscn --cam=0,20,60 --look=0,5,0 --out=/abs/dir
#   tools/common/shot.sh --shots=/abs/shots.json --out=/abs/dir --chapter=storm
# PHONE=1 uses a phone's screen shape (1600x720) with touch controls. RES=1280x720
# sets the size, T=200 the time limit, FPS=30 the simulated rate. RENDERER is the
# phone renderer (mobile) unless you set another one.
source "$(dirname "$0")/env.sh"
if [ -n "$PHONE" ]; then
  RES="${RES:-1600x720}"
  set -- "$@" --touch
fi
export RES
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
[ -n "$out" ] && mkdir -p "$out"
log="$(mktemp)"
run() {
  # Not local: the exit trap runs after this function has returned.
  display=$((200 + ($$ % 20000)))
  server= game=
  trap 'kill $game $server 2>/dev/null' EXIT
  trap 'exit 143' TERM INT HUP
  # -terminate: the server also quits by itself once its last client is gone, so
  # nothing stays behind even if this shell is killed outright.
  Xvfb ":$display" -screen 0 1920x1080x24 -nolisten tcp -terminate >/dev/null 2>&1 &
  server=$!
  for _ in $(seq 80); do
    [ -S "/tmp/.X11-unix/X$display" ] && break
    sleep 0.1
  done
  DISPLAY=":$display" timeout "${T:-200}" "$GODOT" --path "$ROOT" --rendering-method "${RENDERER:-mobile}" --audio-driver Dummy \
    --resolution "${RES:-1280x720}" --fixed-fps "${FPS:-30}" res://tests/harness/shot.tscn -- "$@" >"$log" 2>&1 &
  game=$!
  wait "$game"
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
