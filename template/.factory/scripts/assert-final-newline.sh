#!/usr/bin/env bash
# Abort if an added or modified text file does not end with a newline.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BASE_REF="${1:-}"
HEAD_REF="${2:-HEAD}"

if [[ -z "${BASE_REF}" ]]; then
  echo "Usage: assert-final-newline.sh <base-ref> [head-ref]" >&2
  exit 1
fi

offenders=()
while IFS= read -r -d '' path; do
  [[ -z "${path}" ]] && continue
  offenders+=("${path}")
done < <(factory_newline_offenders "${BASE_REF}" "${HEAD_REF}")

if [[ "${#offenders[@]}" -gt 0 ]]; then
  echo "Text files must end with a newline:" >&2
  printf '%s\n' "${offenders[@]}" | LC_ALL=C sort | sed 's/^/  /' >&2
  exit 1
fi

echo "Final newline guard passed."
