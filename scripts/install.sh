#!/usr/bin/env bash
# Copy the vendored Factory template into a target repository checkout.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="${ROOT}/template"
TARGET="${1:-}"

if [[ -z "${TARGET}" ]]; then
  echo "Usage: install.sh <target-repo-path>" >&2
  exit 1
fi

if [[ ! -d "${TARGET}" ]]; then
  echo "Target path does not exist: ${TARGET}" >&2
  exit 1
fi

TARGET="$(cd "${TARGET}" && pwd)"

is_repo_owned() {
  local rel="$1"
  case "${rel}" in
    .factory/factory.config|.factory/verify.sh|.factory/holdout|.factory/holdout/*)
      return 0
      ;;
  esac
  return 1
}

if [[ -f "${TARGET}/.factory/MANIFEST" ]]; then
  echo "This checkout already has .factory/MANIFEST. Use upgrade.sh instead." >&2
  exit 1
fi

copied=0
skipped=0

while IFS= read -r file; do
  rel="${file#"${TEMPLATE}/"}"
  dest="${TARGET}/${rel}"
  mkdir -p "$(dirname "${dest}")"
  if is_repo_owned "${rel}" && [[ -e "${dest}" ]]; then
    echo "Keeping existing repo-owned file: ${rel}"
    skipped=$((skipped + 1))
    continue
  fi
  if [[ -e "${dest}" ]] && ! is_repo_owned "${rel}"; then
    echo "Refusing to overwrite existing kit path: ${rel}" >&2
    echo "Move or remove it, or run upgrade.sh if the kit is already installed." >&2
    exit 1
  fi
  cp "${file}" "${dest}"
  if [[ "${rel}" == *.sh ]]; then
    chmod +x "${dest}"
  fi
  copied=$((copied + 1))
done < <(find "${TEMPLATE}" -type f | sort)

echo "Installed github-factory-kit into ${TARGET} (${copied} copied, ${skipped} repo-owned kept)."
echo "Next: edit .factory/factory.config and .factory/verify.sh, then open an install pull request."
