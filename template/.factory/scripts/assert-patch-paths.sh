#!/usr/bin/env bash
# Abort if a unified diff touches protected paths or leaves the allow-list.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

PATCH_FILE="${1:-}"
if [[ -z "${PATCH_FILE}" || ! -f "${PATCH_FILE}" ]]; then
  echo "Usage: assert-patch-paths.sh <patch-file>" >&2
  exit 1
fi

extract_paths() {
  awk '
    /^diff --git / {
      for (i = 3; i <= 4; i++) {
        p = $i
        sub(/^a\//, "", p)
        sub(/^b\//, "", p)
        print p
      }
    }
    /^(\+\+\+|---) / {
      p = $2
      sub(/^a\//, "", p)
      sub(/^b\//, "", p)
      print p
    }
  ' "${PATCH_FILE}" | sed '/^$/d' | sort -u
}

paths=()
while IFS= read -r path; do
  [[ -z "${path}" || "${path}" == "/dev/null" ]] && continue
  path="${path#a/}"
  path="${path#b/}"
  paths+=("${path}")
done < <(extract_paths)

if [[ "${#paths[@]}" -eq 0 ]]; then
  echo "Patch contains no file paths." >&2
  exit 1
fi

if ! printf '%s\n' "${paths[@]}" | factory_assert_paths; then
  exit 1
fi

echo "Patch path guard passed."
