#!/bin/bash
# Run a command as if the computer had an ordinary phone's graphics chip (phone_chip.cpp says
# what that means). Compare its pictures with those of the same command without it.
#   tools/phone_chip/run.sh tools/common/shot.sh --shots=/abs/shots.json --out=/abs/dir
# PHONE_CHIP=half,limits,tiles leaves parts out. PHONE_CHIP_NAME="Mali-G57 MC2" names the
# chip. CHECK=1 puts Vulkan's own checker in front, which then measures the game against
# the phone's limits; SYNC=1 lets it look for missing waits as well.
# Needs: apt-get install g++ libvulkan-dev spirv-tools vulkan-validationlayers
source "$(dirname "$0")/../common/env.sh"
here="$ROOT/tools/phone_chip"
place="$ROOT/build/phone_chip"
lib="$place/libphone_chip.so"
mkdir -p "$place"
exec {lock}>"$place/lock"
flock "$lock"
if [ "$here/phone_chip.cpp" -nt "$lib" ]; then
  g++ -std=c++17 -O2 -fPIC -shared -fvisibility=hidden -o "$lib.new" "$here/phone_chip.cpp" -lSPIRV-Tools && mv "$lib.new" "$lib" || exit 1
fi
exec {lock}>&-
cat > "$place/phone_chip.json" <<JSON
{"file_format_version":"1.2.0","layer":{"name":"VK_LAYER_LOCAL_phone_chip","type":"GLOBAL","library_path":"$lib",
"api_version":"1.3.0","implementation_version":"1","description":"behaves like a phone's graphics chip"}}
JSON
export VK_LAYER_PATH="$place:/usr/share/vulkan/explicit_layer.d"
export VK_INSTANCE_LAYERS="VK_LAYER_LOCAL_phone_chip"
[ -n "$CHECK$SYNC" ] && export VK_INSTANCE_LAYERS="VK_LAYER_KHRONOS_validation:VK_LAYER_LOCAL_phone_chip"
[ -n "$SYNC" ] && export VK_LAYER_ENABLES="VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT"
exec "$@"
