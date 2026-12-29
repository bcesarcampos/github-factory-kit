#!/usr/bin/env bash
# Write template/.factory/MANIFEST with a SHA-256 for each kit-owned file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="${ROOT}/template"
MANIFEST="${TEMPLATE}/.factory/MANIFEST"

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
    .factory/factory.config|.factory/verify.sh|.factory/MANIFEST|.factory/holdout|.factory/holdout/*)
      return 0
      ;;
  esac
  return 1
}

{
  echo "# github-factory-kit manifest. sha256  path"
  echo "# Kit-owned files only. Repo-owned files are omitted."
  while IFS= read -r file; do
    rel="${file#"${TEMPLATE}/"}"
    if is_repo_owned "${rel}"; then
      continue
    fi
    printf '%s  %s\n' "$(sha256_file "${file}")" "${rel}"
  done < <(find "${TEMPLATE}" -type f | LC_ALL=C sort)
} > "${MANIFEST}"

echo "Wrote ${MANIFEST}"
