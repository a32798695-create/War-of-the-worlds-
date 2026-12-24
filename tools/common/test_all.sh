#!/bin/bash
# Every headless test, by area side by side: tools/common/test_all.sh [areas ...]
# Each run has its own user:// folder, so they do not write over each other's files.
source "$(dirname "$0")/env.sh"
areas=("$@")
[ ${#areas[@]} -eq 0 ] && mapfile -t areas < <(ls "$ROOT/tests/unit" | sed -nE 's/^test_([a-z]+)[_.].*gd$/\1/p' | sort -u)
work="$(mktemp -d)"
# The long ones first; as many at a time as JOBS says.
order=()
for a in atmosphere humans world machine; do [[ " ${areas[*]} " == *" $a "* ]] && order+=("$a"); done
for a in "${areas[@]}"; do [[ " ${order[*]} " == *" $a "* ]] || order+=("$a"); done
run() {
  mkdir -p "$work/$1.home"
  XDG_DATA_HOME="$work/$1.home" "$ROOT/tools/common/test.sh" "test_$1" >"$work/$1.txt" 2>&1
  echo $? >"$work/$1.code"
}
for a in "${order[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-3}" ]; do wait -n; done
  run "$a" &
done
wait
passed=0; failed=0; code=0
for a in "${order[@]}"; do
  line="$(grep '^TESTS' "$work/$a.txt" | tail -1)"
  echo "$a: ${line:-no result, exit $(cat "$work/$a.code")}"
  passed=$((passed + $(sed -nE 's/^TESTS ([0-9]+) passed.*/\1/p' <<<"$line" | grep . || echo 0)))
  failed=$((failed + $(sed -nE 's/.* ([0-9]+) failed.*/\1/p' <<<"$line" | grep . || echo 0)))
  [ "$(cat "$work/$a.code")" = 0 ] || { code=1; grep -vE '^(pass|TESTS)' "$work/$a.txt" | head -40; }
done
echo "ALL $passed passed, $failed failed"
rm -rf "$work"
exit $code
