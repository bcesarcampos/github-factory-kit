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

# Parse git --numstat -z records, including rename triples.
# Format: added TAB deleted TAB path NUL
# Rename: added TAB deleted TAB NUL old NUL new NUL
parse_numstat_z() {
  local record added deleted path rest
  while IFS= read -r -d '' record; do
    added="${record%%$'\t'*}"
    rest="${record#*$'\t'}"
    deleted="${rest%%$'\t'*}"
    path="${rest#*$'\t'}"
    if [[ -z "${path}" ]]; then
      IFS= read -r -d '' _old || true
      IFS= read -r -d '' path || true
    fi
    printf '%s\t%s\t%s\n' "${added}" "${deleted}" "${path}"
  done
}

collect_numstat() {
  git diff --numstat -z --diff-filter=d "${BASE_REF}...${HEAD_REF}" | parse_numstat_z
  git diff --numstat -z --diff-filter=d "${BASE_REF}" | parse_numstat_z
  git diff --cached --numstat -z --diff-filter=d "${BASE_REF}" | parse_numstat_z

  local path status
  while IFS= read -r -d '' path; do
    [[ -z "${path}" ]] && continue
    set +e
    git diff --no-index --numstat -z -- /dev/null "${path}" | parse_numstat_z
    status=$?
    set -e
    # --no-index exits 1 when the files differ, which is expected for a new file.
    if [[ "${status}" -gt 1 ]]; then
      echo "Could not inspect untracked file: ${path}" >&2
      return 1
    fi
  done < <(git ls-files --others --exclude-standard -z)
}

path_in_list() {
  local needle="$1"
  local item
  shift
  for item in "$@"; do
    if [[ "${item}" == "${needle}" ]]; then
      return 0
    fi
  done
  return 1
}

binary_paths=()
candidate_paths=()

while IFS=$'\t' read -r added deleted path; do
  [[ -z "${path}" ]] && continue
  if ! path_in_list "${path}" "${candidate_paths[@]+"${candidate_paths[@]}"}"; then
    candidate_paths+=("${path}")
  fi
  if [[ "${added}" == "-" && "${deleted}" == "-" ]]; then
    if ! path_in_list "${path}" "${binary_paths[@]+"${binary_paths[@]}"}"; then
      binary_paths+=("${path}")
    fi
  fi
done < <(collect_numstat)

file_ends_with_newline() {
  local file="$1"
  local last
  last="$(tail -c 1 -- "${file}" | od -An -tu1 | tr -d '[:space:]')"
  [[ "${last}" == "10" ]]
}

offenders=()
for path in "${candidate_paths[@]+"${candidate_paths[@]}"}"; do
  if path_in_list "${path}" "${binary_paths[@]+"${binary_paths[@]}"}"; then
    continue
  fi
  if [[ ! -f "${path}" || -L "${path}" ]]; then
    continue
  fi
  if [[ ! -s "${path}" ]]; then
    continue
  fi
  if ! file_ends_with_newline "${path}"; then
    offenders+=("${path}")
  fi
done

if [[ "${#offenders[@]}" -gt 0 ]]; then
  echo "Text files must end with a newline:" >&2
  printf '%s\n' "${offenders[@]}" | LC_ALL=C sort | sed 's/^/  /' >&2
  exit 1
fi

echo "Final newline guard passed."
