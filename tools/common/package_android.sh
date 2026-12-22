#!/bin/bash
# Build an Android package that can be installed on a phone.
#   tools/common/package_android.sh [out.apk]        what is committed, release build
#   DEBUG=1 tools/common/package_android.sh          with the debug engine
#
# The project is copied to build/android first, because phones need their textures
# in other formats (ETC2/ASTC) than computers. The copy keeps its import cache, so
# only the first build is slow.
#
# Needs Godot's export templates, a JDK, and adb, apksigner and zipalign (from the
# Android SDK, or on Ubuntu: apt install adb apksigner zipalign).
# Signing: set GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and _PASSWORD to use your
# own key, as a store asks for. Otherwise a test key is made in build/android; a
# phone only accepts updates signed with the same key as the first install.
source "$(dirname "$0")/env.sh"
set -e
work="$ROOT/build/android"
src="$work/src"
out="${1:-$work/HollowGround.apk}"
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
mkdir -p "$work/config/godot" "$(dirname "$out")"
touch "$ROOT/build/.gdignore"

echo "== copying the committed project"
[ -d "$src/.git" ] || git clone -q --shared --no-checkout "$ROOT" "$src"
# Checking out touches only what changed, so the rest keeps its finished import.
git -C "$src" checkout -q -f --detach "$(git -C "$ROOT" rev-parse HEAD)"
sed -i 's#^textures/vram_compression/import_s3tc_bptc=true#textures/vram_compression/import_s3tc_bptc=false\ntextures/vram_compression/import_etc2_astc=true#' "$src/project.godot"
grep -q '^textures/vram_compression/import_etc2_astc=true' "$src/project.godot"

echo "== tools and key"
java_home="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
if [ -z "$ANDROID_HOME" ]; then
  ANDROID_HOME="$work/sdk"
  # Only adb and apksigner are used. The exporter also looks for the other two
  # folders, which hold what custom Java builds need, so they stay empty here.
  mkdir -p "$ANDROID_HOME"/{platform-tools,build-tools/36.1.0,platforms/android-36,cmdline-tools/latest}
  ln -sf "$(command -v adb)" "$ANDROID_HOME/platform-tools/adb"
  ln -sf "$(command -v apksigner)" "$ANDROID_HOME/build-tools/36.1.0/apksigner"
fi
key="$work/test.keystore"
[ -f "$key" ] || keytool -genkeypair -keystore "$key" -storepass android -keypass android -alias androiddebugkey \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Hollow Ground test build" 2>/dev/null
cat > "$work/config/godot/editor_settings-4.8.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$java_home"
export/android/debug_keystore = "$key"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
SETTINGS
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$key}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"

echo "== storing textures for phones"
log="$work/import.log"
"$ROOT/tools/common/heavy.sh" "$GODOT" --headless --path "$src" --import >"$log" 2>&1 || { tail -20 "$log"; exit 1; }
echo "== packing"
log="$work/export.log"
rm -f "$out"
# With a screen and the phone renderer, not --headless: only then can the exporter
# compile the shaders. A phone would need a long first start to do that itself.
XDG_CONFIG_HOME="$work/config" "$ROOT/tools/common/heavy.sh" "$ROOT/tools/common/on_display.sh" timeout "${T:-1500}" \
  "$GODOT" --path "$src" --rendering-method mobile --audio-driver Dummy \
  "--export-$([ -n "$DEBUG" ] && echo debug || echo release)" Android "$out" >"$log" 2>&1 || true
[ -f "$out" ] || { echo "no package was made:"; grep -vE '^$' "$log" | tail -25; exit 1; }
"$ROOT/tools/common/inspect_android.sh" "$out"
