#!/bin/bash
# Make the data of the valley again, from the stage where a change begins up to the import.
#   tools/world/rebuild.sh roads     design_roads.py, s3, s4 or anything later was changed (6 min)
#   tools/world/rebuild.sh places    design_places.py, s5 or anything later (5 min)
#   tools/world/rebuild.sh maps      s6 or anything later: covers of the ground, tables, trees (4 min)
#   tools/world/rebuild.sh paving    only the look of carriageways and pavements (1 min)
#   tools/world/rebuild.sh models    kit/build.py made some models again: ruins, levels (2 min)
# One stage after the other; JOBS=4 runs those that do not need each other side by side.
# FONTS names a folder with the fonts of docs/credits/world.md; without it the map in the
# player's hand stays as it is. Needs the scratch files of an earlier run in tools/world/_cache.
source "$(dirname "$0")/../common/env.sh"
cd "$ROOT" || exit 1
PYTHON="nice ${PYTHON:-/opt/art/bin/python}"
LOGS="tools/world/_cache/logs"
mkdir -p "$LOGS"
rm -f "$LOGS/failed"

run() {
  local name="$1"; shift
  if "$@" >"$LOGS/$name.log" 2>&1; then echo "done $name $(date -u +%T)"; else echo "FAILED $name, see $LOGS/$name.log"; touch "$LOGS/failed"; fi
}
meet() { wait; if [ -e "$LOGS/failed" ]; then exit 1; fi; }
beside() { if [ "${JOBS:-1}" -gt 1 ]; then "$@" & else "$@"; fi; }
stage() { run "$1" $PYTHON "tools/world/$1.py" "${@:2}"; }
pack() { run "pack_$1" nice "$GODOT" --headless --path . -s res://tools/world/pack.gd -- tables "$1"; meet; }

case "$1" in roads | places | maps | paving | models) ;; *) sed -n '2,11p' "$0"; exit 2 ;; esac
if [ "$1" = roads ]; then
  # Two runs each: the first lays the roads as planned and places everything along them, the
  # second leads them round cliffs and lakes. So a new bend does not reshuffle the whole valley.
  for step in s3_roads s4_land; do stage "$step" plan; meet; stage "$step"; meet; done
fi
if [ "$1" = roads ] || [ "$1" = places ]; then stage s5_places; meet; fi
if [ "$1" = roads ] || [ "$1" = places ] || [ "$1" = maps ]; then
  stage s6_maps; meet
  for step in s7_meshes s7_water s8_tables; do beside stage "$step"; done; meet
  for step in s9_ground_meshes s10_trees; do beside stage "$step"; done
  beside run bridges $PYTHON tools/world/kit/build.py bridges
  beside run decks $PYTHON tools/world/kit/bridges.py; meet
  pack tables
  pack trees_table
fi
if [ "$1" = paving ]; then stage s7_meshes; meet; stage s9_ground_meshes; meet; fi
if [ "$1" = models ]; then run fallen $PYTHON tools/world/kit/fallen.py; meet; fi
if [ "$1" != paving ]; then
  run levels $PYTHON tools/world/kit/levels.py; meet
  stage s12_far; meet
  if [ -n "$FONTS" ]; then stage s11_map "$FONTS"; meet; fi
fi
run import tools/common/import.sh; meet
echo "All stages done $(date -u +%T)"
