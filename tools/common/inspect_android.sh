#!/bin/bash
# Check a finished Android package: signature, contents, texture formats, size.
#   tools/common/inspect_android.sh game.apk
apk="$1"
list="$(mktemp)"
unzip -lv "$apk" | awk 'NR>3 {print $1, $3, $8}' >"$list"
failed=0
say() { echo "PACKAGE $*"; }
bad() { echo "PACKAGE FAIL $*"; failed=1; }
say "$(basename "$apk") $(( $(stat -c %s "$apk") / 1048576 )) MB"
apksigner verify --min-sdk-version 24 "$apk" >/dev/null 2>&1 && say "signature is valid" || bad "signature"
zipalign -c 4 "$apk" >/dev/null 2>&1 && say "aligned" || bad "not aligned"
aapt dump badging "$apk" 2>/dev/null | grep -E "^(package|sdkVersion|targetSdkVersion|application-label:|native-code|uses-permission|uses-feature)" | sed 's/^/PACKAGE   /'
[ "$(awk '{print $3}' "$list" | grep -c '\.s3tc\.ctex\|\.bptc\.ctex')" = 0 ] || bad "holds textures that phones cannot read"
for word in /tests/ /tools/ /docs/ /uploads/; do
  n="$(awk '{print $3}' "$list" | grep -c "assets$word" || true)"
  [ "$n" = 0 ] || bad "$n files from $word"
done
say "by kind (MB inside the package):"
awk '{n=$3; k="other"; if (n ~ /^lib\//) k="engine"; else if (n ~ /ctex|ctexarray|ctex3d|\.exr|\.image/) k="textures"; else if (n ~ /\.(oggvorbisstr|sample|mp3str)/) k="sound"; else if (n ~ /\.(scn|res|mesh)$/) k="scenes, models, data"; else if (n ~ /\.gdc?$/) k="scripts"; s[k]+=$2} END {for (k in s) printf "PACKAGE   %7.1f  %s\n", s[k]/1048576, k}' "$list" | sort -k2 -rn
say "largest files:"
sort -k2 -rn "$list" | head -12 | awk '{printf "PACKAGE   %7.1f  %s\n", $2/1048576, $3}'
rm -f "$list"
exit $failed
