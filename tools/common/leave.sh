#!/bin/bash
# Leaves the game at many different moments, without a picture. A node that belongs to nobody at that
# moment is never cleaned up, and outside the editor the engine crashes over what it still draws.
#   tools/common/leave.sh [--chapter=<chapter>] [--mode=tripod] [--at="60 200 ..."]     default: the main menu
source "$(dirname "$0")/env.sh"
moments="20 60 100 140 180 220 260 300 340 380 420 460 520 600 700 800 1000 1300"
game=()
for word in "$@"; do
  case "$word" in
    --at=*) moments="${word#--at=}" ;;
    *) game+=("$word") ;;
  esac
done
logs="$(mktemp -d)"
export XDG_DATA_HOME="$logs/home"
one() {
  timeout 300 "$GODOT" --headless --path "$ROOT" --verbose --audio-driver Dummy --fixed-fps 10 --quit-after "$1" \
    -- --touch --quality=0 "${game[@]}" >"$logs/$1.log" 2>&1
  code=$?
  left="$(grep 'Leaked instance: .* - Node path' "$logs/$1.log" | sed 's/Leaked instance: //; s/:[0-9]*.*//' | sort | uniq -c | sort -rn | head -4 | tr -s ' \n' ' ')"
  [ "$code" = 0 ] && [ -z "$left" ] || echo "LEAVE after $1 pictures: exit $code, left behind:$left"
}
running=0
for moment in $moments; do
  one "$moment" >"$logs/$moment.txt" &
  running=$((running + 1))
  [ "$running" -ge "${JOBS:-3}" ] && wait -n && running=$((running - 1))
done
wait
found="$(cat "$logs"/*.txt)"
[ -n "$found" ] && echo "$found"
echo "LEAVE ${game[*]:-menu}: $(wc -w <<<"$moments") moments, $(grep -c . <<<"$found") with something left behind (logs in $logs)"
[ -z "$found" ]
