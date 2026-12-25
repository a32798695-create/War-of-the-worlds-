# Shared settings for the command-line tools. Source this file.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-godot}"
# Software Vulkan, so the real renderer runs without a GPU.
if [ -f /usr/share/vulkan/icd.d/lvp_icd.json ]; then
  export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
fi
export LP_NUM_THREADS="${LP_NUM_THREADS:-4}"
# It keeps finished programs on disk, made for the processor it runs on. After a pause this
# computer may be another one, and those programs end the engine with signal 4.
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-$HOME/.cache/hollow_ground/$(grep -m1 '^flags' /proc/cpuinfo | md5sum | cut -c1-8)}"
# The software driver builds programs on many threads; with a heap for each of them it keeps
# gigabytes it no longer needs.
export MALLOC_ARENA_MAX="${MALLOC_ARENA_MAX:-2}" MALLOC_TRIM_THRESHOLD_="${MALLOC_TRIM_THRESHOLD_:-1048576}"
# Heavy jobs queue in heavy.sh. Imports, and runs without a picture, have a lane of
# their own each: they need not wait for somebody's long render.
heavy_import() { HEAVY_DIR="${HEAVY_DIR:-/tmp/hollow_ground_locks/import}" HEAVY_SLOTS=1 "$ROOT/tools/common/heavy.sh" "$@"; }
heavy_blind() { HEAVY_DIR="${HEAVY_DIR:-/tmp/hollow_ground_locks/blind}" HEAVY_SLOTS=1 "$ROOT/tools/common/heavy.sh" "$@"; }
# Print each distinct engine error once, with a count.
summarize_errors() {
  grep -E 'SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error|BROKEN|^FAIL|^        |^ +at: ' "$1" | sort | uniq -c | sort -rn | head -"${2:-40}"
}
# Keep the whole log of a run that crashed: keep_crash <log> <exit code>. A crash
# that comes once in fifty starts cannot be found from its last eight lines.
keep_crash() {
  case "$2" in 132|133|134|135|136|138|139) ;; *) return 0 ;; esac
  mkdir -p "$ROOT/build/crashes"
  local kept="$ROOT/build/crashes/$(date +%Y%m%d-%H%M%S)-$$.log"
  cp "$1" "$kept" && echo "CRASH: the engine died (exit $2). Whole log: $kept"
}
