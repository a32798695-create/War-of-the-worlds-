#!/bin/bash
# Pictures of people, see tools/humans/look.gd. Same options as tools/common/shot.sh, plus --stage (test ground).
#   tools/humans/look.sh --stage --shots=/abs/shots.json --out=/abs/dir
source "$(dirname "$0")/../common/env.sh"
out="$(printf '%s\n' "$@" | sed -n 's/^--out=//p')"
mkdir -p "$out"
"$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-200}" "$GODOT" --path "$ROOT" \
  --rendering-method mobile --audio-driver Dummy --resolution "${RES:-960x540}" --fixed-fps 30 \
  res://tools/humans/look.tscn -- "$@" >"$out/look.log" 2>&1
grep -E '^(SHOT|look)' "$out/look.log"
summarize_errors "$out/look.log" 12
