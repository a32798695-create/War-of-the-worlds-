#!/bin/bash
# Combine several images into one contact sheet for quick review.
#   tools/common/sheet.sh out.png img1.png img2.png ...   (COLS=2 W=800)
out="$1"; shift
montage "$@" -tile "${COLS:-2}x" -geometry "${W:-800}x+4+4" -background '#111' -fill white -pointsize 18 -label '%t' "$out" 2>/dev/null \
  || montage "$@" -tile "${COLS:-2}x" -geometry "${W:-800}x+4+4" -background '#111' "$out"
echo "$out"
