#!/bin/bash
# Render stills with the phone renderer and compare their cost with the budget.
#   tools/common/shot.sh --scene=res://x.tscn --cam=0,20,60 --look=0,5,0 --out=/abs/dir
#   tools/common/shot.sh --shots=/abs/shots.json --out=/abs/dir --chapter=storm
# PHONE=1 uses a phone's screen shape (1600x720) with touch controls. RES=1280x720
# sets the size, T=200 the time limit, FPS=30 the simulated rate. RENDERER is the
# phone renderer (mobile) unless you set another one.
# In a shot list, {"name":"rise","stand":90,"at":"event","aim":14,"advance":60,"hud":true} is what
# the player sees 90 m away on open ground ("at":"machine" for the nearest machine).
source "$(dirname "$0")/env.sh"
if [ -n "$PHONE" ]; then
  RES="${RES:-1600x720}"
  set -- "$@" --touch
fi
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
[ -n "$out" ] && mkdir -p "$out"
log="$(mktemp)"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-200}" \
  "$GODOT" --path "$ROOT" --rendering-method "${RENDERER:-mobile}" --audio-driver Dummy \
  --resolution "${RES:-1280x720}" --fixed-fps "${FPS:-30}" res://tests/harness/shot.tscn -- "$@" >"$log" 2>&1
code=$?
keep_crash "$log" "$code"
grep '^SHOT' "$log"
summarize_errors "$log" 25
[ "$code" = 124 ] && { echo "timed out; last lines:"; tail -5 "$log"; }
cp "$log" "${out:-/tmp}/shot.log" 2>/dev/null
rm -f "$log"
exit $code
