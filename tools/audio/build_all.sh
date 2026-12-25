#!/bin/bash
# Rebuild every sound of the atmosphere team, then the banks. About five minutes.
# SFX_CC0 must point at the "sounds" folder of the CC0 kit named in
# docs/credits/atmosphere.md; only make_foley.py and make_places.py read it.
cd "$(dirname "$0")" || exit 1
python="${PYTHON:-/opt/art/bin/python}"
for part in weather nature crowd foley places organ breakage score menu houses cars signals; do
  "$python" "make_$part.py" || exit 1
done
"$python" make_banks.py
