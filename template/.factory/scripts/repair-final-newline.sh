#!/usr/bin/env bash
# Append one newline to changed or new non-empty text files that lack it.
# Binary files, symlinks, deleted files, empty files, unchanged files, and
# paths the agent may not change are left untouched. The final-newline guard
# still fails on anything this repair leaves behind.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BASE_REF="${1:-}"
HEAD_REF="${2:-HEAD}"

if [[ -z "${BASE_REF}" ]]; then
  echo "Usage: repair-final-newline.sh <base-ref> [head-ref]" >&2
  exit 1
fi

repaired=0
while IFS= read -r -d '' path; do
  [[ -z "${path}" ]] && continue
  if factory_path_is_protected "${path}"; then
    continue
  fi
  if ! factory_path_is_allowed "${path}"; then
    continue
  fi
  if [[ ! -f "${path}" || -L "${path}" || ! -s "${path}" || ! -w "${path}" ]]; then
    continue
  fi
  printf '\n' >> "${path}"
  echo "Appended a missing final newline: ${path}"
  repaired=$((repaired + 1))
done < <(factory_newline_offenders "${BASE_REF}" "${HEAD_REF}")

if [[ "${repaired}" -eq 0 ]]; then
  echo "No missing final newlines to repair."
fi
