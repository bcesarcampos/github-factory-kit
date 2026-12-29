#!/usr/bin/env bash
# Upgrade kit-owned files in a target checkout. Never overwrite repo-owned files.
# Locally modified kit files are left in place for manual resolution.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="${ROOT}/template"
TARGET="${1:-}"

if [[ -z "${TARGET}" ]]; then
  echo "Usage: upgrade.sh <target-repo-path>" >&2
  exit 1
fi

if [[ ! -d "${TARGET}" ]]; then
  echo "Target path does not exist: ${TARGET}" >&2
  exit 1
fi

TARGET="$(cd "${TARGET}" && pwd)"
OLD_MANIFEST="${TARGET}/.factory/MANIFEST"
NEW_MANIFEST="${TEMPLATE}/.factory/MANIFEST"

if [[ ! -f "${OLD_MANIFEST}" ]]; then
  echo "No .factory/MANIFEST found. Run install.sh first." >&2
  exit 1
fi

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print tolower($1)}'
  else
    shasum -a 256 "$1" | awk '{print tolower($1)}'
  fi
}

is_repo_owned() {
  local rel="$1"
  case "${rel}" in
    .factory/factory.config|.factory/verify.sh|.factory/holdout|.factory/holdout/*)
      return 0
      ;;
  esac
  return 1
}

manifest_hash() {
  local manifest="$1"
  local want="$2"
  local hash path
  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    hash="${line%% *}"
    path="${line#*  }"
    if [[ "${path}" == "${want}" ]]; then
      printf '%s' "${hash}"
      return 0
    fi
  done < "${manifest}"
  return 1
}

modified=()
updated=0

while IFS= read -r line || [[ -n "${line}" ]]; do
  [[ -z "${line}" || "${line}" == \#* ]] && continue
  new_hash="${line%% *}"
  rel="${line#*  }"
  if is_repo_owned "${rel}"; then
    continue
  fi
  src="${TEMPLATE}/${rel}"
  dest="${TARGET}/${rel}"
  if [[ ! -f "${src}" ]]; then
    echo "New manifest lists missing template file: ${rel}" >&2
    exit 1
  fi

  if [[ -f "${dest}" ]]; then
    current="$(sha256_file "${dest}")"
    old_hash=""
    if old_hash="$(manifest_hash "${OLD_MANIFEST}" "${rel}")"; then
      if [[ "${current}" != "${old_hash}" ]]; then
        echo "Locally modified kit file left for manual resolution: ${rel}"
        modified+=("${rel}")
        continue
      fi
    elif [[ "${current}" != "${new_hash}" ]]; then
      echo "Existing file is not in the installed manifest and differs from the kit: ${rel}"
      modified+=("${rel}")
      continue
    fi
  fi

  mkdir -p "$(dirname "${dest}")"
  cp "${src}" "${dest}"
  if [[ "${rel}" == *.sh ]]; then
    chmod +x "${dest}"
  fi
  updated=$((updated + 1))
done < "${NEW_MANIFEST}"

# Remove kit files that disappeared from the new manifest, unless locally modified.
while IFS= read -r line || [[ -n "${line}" ]]; do
  [[ -z "${line}" || "${line}" == \#* ]] && continue
  old_hash="${line%% *}"
  rel="${line#*  }"
  if is_repo_owned "${rel}"; then
    continue
  fi
  if manifest_hash "${NEW_MANIFEST}" "${rel}" >/dev/null; then
    continue
  fi
  dest="${TARGET}/${rel}"
  if [[ ! -f "${dest}" ]]; then
    continue
  fi
  current="$(sha256_file "${dest}")"
  if [[ "${current}" != "${old_hash}" ]]; then
    echo "Locally modified obsolete kit file left for manual resolution: ${rel}"
    modified+=("${rel}")
    continue
  fi
  rm -f "${dest}"
  echo "Removed obsolete kit file: ${rel}"
done < "${OLD_MANIFEST}"

if [[ "${#modified[@]}" -gt 0 ]]; then
  echo "Upgrade stopped before rewriting MANIFEST because kit files were modified locally:" >&2
  printf '  %s\n' "${modified[@]}" >&2
  echo "Resolve those files, then rerun upgrade.sh." >&2
  exit 1
fi

cp "${NEW_MANIFEST}" "${TARGET}/.factory/MANIFEST"
cp "${TEMPLATE}/.factory/VERSION" "${TARGET}/.factory/VERSION"
echo "Upgraded kit-owned files in ${TARGET} (${updated} written)."
echo "Repo-owned files were left unchanged: factory.config, verify.sh, holdout/."
