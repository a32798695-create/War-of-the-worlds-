# Shared settings for the command-line tools. Source this file.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-godot}"
# Software Vulkan, so the real Forward+ renderer runs without a GPU.
if [ -f /usr/share/vulkan/icd.d/lvp_icd.json ]; then
  export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
fi
export LP_NUM_THREADS="${LP_NUM_THREADS:-4}"
# Print each distinct engine error once, with a count.
summarize_errors() {
  grep -E 'SCRIPT ERROR|SHADER ERROR|^ERROR|Parse Error|BROKEN|^FAIL|^        |^ +at: ' "$1" | sort | uniq -c | sort -rn | head -"${2:-40}"
}
