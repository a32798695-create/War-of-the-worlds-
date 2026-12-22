#!/bin/bash
# Pictures from a game that stays open between jobs.
#   studio.sh start <folder>                 start it (jobs and log go to the folder)
#   studio.sh shoot <folder> <shots> <out>   take the shots of a JSON list; waits for them
#   studio.sh stop <folder>
source "$(dirname "$0")/../../common/env.sh"
jobs="$2"
case "$1" in
start)
  mkdir -p "$jobs"; rm -f "$jobs"/job.json "$jobs"/done
  display=$((300 + ($$ % 20000)))
  (
    Xvfb ":$display" -screen 0 1920x1080x24 -nolisten tcp -terminate >/dev/null 2>&1 &
    for _ in $(seq 80); do [ -S "/tmp/.X11-unix/X$display" ] && break; sleep 0.1; done
    DISPLAY=":$display" "$GODOT" --path "$ROOT" --rendering-method forward_plus --audio-driver Dummy --resolution "${RES:-960x540}" \
      --fixed-fps 30 res://tools/world/kit/studio.tscn -- --jobs="$jobs" "${@:3}" >"$jobs/log" 2>&1 &
    echo $! >"$jobs/pid"
    wait
  ) >/dev/null 2>&1 &
  ;;
shoot)
  rm -f "$jobs/done"; mkdir -p "$4"
  lines=$(wc -l <"$jobs/log")
  python3 -c 'import json,sys; json.dump({"out": sys.argv[2], "shots": json.load(open(sys.argv[1]))}, open(sys.argv[3], "w"))' "$3" "$4" "$jobs/job.tmp"
  mv "$jobs/job.tmp" "$jobs/job.json"
  "$ROOT/tools/common/heavy.sh" bash -c 'until [ -e "$1/done" ] || ! kill -0 "$(cat "$1/pid")" 2>/dev/null; do sleep 0.3; done' _ "$jobs"
  tail -n +"$((lines + 1))" "$jobs/log" | grep -v '^$' | tail -40
  ;;
stop)
  kill "$(cat "$jobs/pid")"
  ;;
esac
