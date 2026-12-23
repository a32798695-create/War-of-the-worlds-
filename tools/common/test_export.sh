#!/bin/bash
# Export the game for this computer and play it for a moment. Catches what only
# fails outside the editor: files that were not packed, code that needs the editor.
#   tools/common/test_export.sh [menu|died|leave|<chapter> ...]     default: menu died leave prologue invasion
# "died" kills a running game and starts it again: its report has to come up first.
# "leave" closes the game while a chapter is still loading.
# Leaves the last picture of every run in build/linux.
source "$(dirname "$0")/env.sh"
out="$ROOT/build/linux"
game="$out/HollowGround.x86_64"
mkdir -p "$out"
touch "$ROOT/build/.gdignore"
rm -f "$game" "$out/HollowGround.pck"
log="$out/export.log"
"$ROOT/tools/common/heavy.sh" "$GODOT" --headless --path "$ROOT" --export-release Linux "$game" >"$log" 2>&1
[ -x "$game" ] || { echo "EXPORT FAIL: nothing was made"; tail -20 "$log"; exit 1; }
echo "EXPORT made $(( $(stat -c %s "$out/HollowGround.pck") / 1048576 )) MB of game data"
[ $# = 0 ] && set -- menu died leave prologue invasion

try() {
  part="$1"
  log="$out/$part.log"
  rm -f "$out/$part.png"
  # The game leaves by itself a few seconds after the chapter stands.
  chapter="--chapter=$part --stay=6"
  frames=100000
  [ "$part" = menu ] && chapter= && frames=25
  [ "$part" = leave ] && chapter=--chapter=prologue && frames=60
  # A data folder of its own: a test must not leave a saved game or settings behind.
  export XDG_DATA_HOME="$out/home/$part"
  rm -rf "$XDG_DATA_HOME"
  if [ "$part" = died ]; then
    chapter= frames=15
    SCREEN=800x360 "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout -s KILL 12 "$game" \
      --rendering-method mobile --audio-driver Dummy --resolution 800x360 -- --quality=0 >"$log" 2>&1
  fi
  SCREEN=800x360 SNAPSHOT="$out/$part.png" "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" \
    timeout "${T:-300}" "$game" --rendering-method mobile --audio-driver Dummy --resolution 800x360 --position 0,0 \
    --fixed-fps 10 --quit-after "$frames" -- --touch --quality=0 $chapter >"$log" 2>&1
  code=$?
  keep_crash "$log" "$code"
  # Stopping in the middle of a game leaves things in use; that is no fault.
  sed -i '/resources still in use at exit/d' "$log"
  errors="$(grep -cE 'SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error' "$log")"
  echo "EXPORT $part: exit $code, $errors errors, last picture $out/$part.png"
  if [ "$errors" -gt 0 ]; then
    summarize_errors "$log" 12
    # The released engine names no script; the editor's engine does.
    echo "  where it comes from:"
    (cd "$out" && timeout 200 "$GODOT" --headless --main-pack "$out/HollowGround.pck" --audio-driver Dummy \
      --fixed-fps 10 --quit-after "$frames" -- $chapter 2>&1 | grep -E 'SCRIPT ERROR|^ERROR|^ +at: ' | sort | uniq -c | sort -rn | head -12)
  fi
  [ "$code" = 0 ] && [ -f "$out/$part.png" ] && [ "$errors" = 0 ]
}

runs=()
for name in "$@"; do
  try "$name" &
  runs+=($!)
done
failed=0
for run in "${runs[@]}"; do
  wait "$run" || failed=1
done
exit $failed
