#!/bin/bash
# Run a CPU- or RAM-heavy command (Blender, Godot rendering, imports, erosion)
# in one of a few machine-wide slots, so parallel work does not overload the box.
#   tools/common/heavy.sh <command> [args...]
slots="${HEAVY_SLOTS:-2}"
dir="${HEAVY_DIR:-/tmp/hollow_ground_locks}"
mkdir -p "$dir"
while :; do
  for i in $(seq 1 "$slots"); do
    exec {fd}>"$dir/slot.$i"
    if flock -n "$fd"; then
      "$@"
      exit $?
    fi
    exec {fd}>&-
  done
  sleep 0.7
done
