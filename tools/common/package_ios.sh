#!/bin/bash
# Make an Xcode project for iPhone and iPad.
#   TEAM_ID=ABCDE12345 tools/common/package_ios.sh
#
# Apple allows an app onto an iPhone only through Xcode on a Mac, signed with the
# owner's Apple developer account. This makes everything up to that point: open
# build/ios/HollowGround.xcodeproj on the Mac, choose your team, press Run.
# TEAM_ID is the ten-character team number of that account.
source "$(dirname "$0")/env.sh"
set -e
source "$(dirname "$0")/phone_copy.sh"
sed -i "s#^application/app_store_team_id=.*#application/app_store_team_id=\"${TEAM_ID:-XXXXXXXXXX}\"#" "$src/export_presets.cfg"
out="$ROOT/build/ios"
mkdir -p "$out"
echo "== making the Xcode project"
log="$work/export_ios.log"
"$ROOT/tools/common/heavy.sh" timeout "${T:-1500}" "$GODOT" --headless --path "$src" --export-release iOS "$out/HollowGround.ipa" >"$log" 2>&1 || true
project="$out/HollowGround.xcodeproj/project.pbxproj"
[ -f "$project" ] && [ -f "$out/HollowGround.pck" ] || { echo "no project was made:"; grep -vE '^$' "$log" | tail -25; exit 1; }
echo "XCODE project $out/HollowGround.xcodeproj, $(( $(stat -c %s "$out/HollowGround.pck") / 1048576 )) MB of game data"
[ -n "$TEAM_ID" ] || echo "XCODE no TEAM_ID given: choose your team in Xcode under Signing & Capabilities"
