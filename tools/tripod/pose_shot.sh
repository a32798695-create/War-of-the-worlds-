#!/bin/bash
# Staged pictures of the machine: tools/common/shot.sh with the helpers of pose_shot.gd.
#   T=900 RES=1024x1024 tools/tripod/pose_shot.sh --chapter=free_roam \
#     --shots="$PWD/tools/tripod/portrait.json" --out=/abs/dir
# portrait.json holds the angle for the app icon (the machine as an emblem) and the
# start picture (the viewer under fire), both at dusk under the storm.
root="$(cd "$(dirname "$0")/../.." && pwd)"
source <(sed -e "s#\$(dirname \"\$0\")#$root/tools/common#" -e 's#res://tests/harness/shot.tscn#res://tools/tripod/pose_shot.tscn#' "$root/tools/common/shot.sh")
