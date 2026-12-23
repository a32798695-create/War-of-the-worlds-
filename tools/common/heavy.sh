#!/bin/bash
# Run a CPU- or RAM-heavy command (Blender, Godot rendering, imports, erosion)
# in one of a few machine-wide slots, so parallel work does not overload the box.
#   tools/common/heavy.sh <command> [args...]
# First come, first served. Imports have a lane of their own: HEAVY_DIR, HEAVY_SLOTS.
#
# Only this wrapper holds the lock. The command runs without the lock's file
# descriptor, so a process it leaves behind can never keep a slot busy.
slots="${HEAVY_SLOTS:-2}"
dir="${HEAVY_DIR:-/tmp/hollow_ground_locks}"
mkdir -p "$dir/queue"
ticket="$dir/queue/$(date +%s%N).$$"
: > "$ticket"
trap 'rm -f "$ticket"' EXIT

# True for the oldest ticket. Those of processes that are gone are cleared away.
my_turn() {
  local t pid
  for t in "$dir"/queue/*; do
    pid="${t##*.}"
    if ! grep -qs heavy.sh "/proc/$pid/cmdline"; then
      rm -f "$t"
      continue
    fi
    [[ "$t" == "$ticket" ]]
    return
  done
  return 0
}

# Megabytes that are still free here. A container can have less than the machine shows:
# write its limit into /tmp/hollow_ground_locks/limit_mb.
free_mb() {
  local total available limit
  total=$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
  available=$(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo)
  limit="$(cat /tmp/hollow_ground_locks/limit_mb 2>/dev/null)"
  [ -n "$limit" ] && [ "$limit" -lt "$total" ] && available=$((available - total + limit))
  echo "$available"
}

# Two pictures at once can need 4 GB each. With little memory left, the next waits
# for one that is running; if none is, waiting would not help.
enough_memory() {
  local i
  [ "$(free_mb)" -gt "${HEAVY_FREE_MB:-5000}" ] && return 0
  for i in $(seq 1 "$slots"); do
    flock -n "$dir/slot.$i" true || return 1
  done
}

while :; do
  if my_turn && enough_memory; then
    for i in $(seq 1 "$slots"); do
      exec {fd}>"$dir/slot.$i"
      if flock -n "$fd"; then
        rm -f "$ticket"
        # In the background so that a signal reaches the traps at once. <&0 keeps
        # stdin, which bash would otherwise replace with /dev/null.
        "$@" <&0 {fd}>&- &
        child=$!
        trap 'kill -TERM "$child" 2>/dev/null' TERM INT HUP
        wait "$child"
        code=$?
        # A trapped signal ends wait early; stay until the command is really gone.
        while kill -0 "$child" 2>/dev/null; do
          wait "$child"
          code=$?
        done
        exit "$code"
      fi
      exec {fd}>&-
    done
  fi
  sleep 0.5
done
