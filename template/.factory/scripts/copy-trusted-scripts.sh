#!/usr/bin/env bash
# Copy Factory guard scripts and config from a trusted git ref.
set -euo pipefail

DEST="${1:-}"
REF="${2:-HEAD}"

if [[ -z "${DEST}" ]]; then
  echo "Usage: copy-trusted-scripts.sh <dest-dir> [git-ref]" >&2
  exit 1
fi

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

git archive "${REF}" .factory/scripts .factory/factory.config | tar -x -C "${WORKDIR}"
mkdir -p "${DEST}"
cp -a "${WORKDIR}/.factory/scripts/." "${DEST}/"
cp "${WORKDIR}/.factory/factory.config" "${DEST}/factory.config"
find "${DEST}" -type f -name '*.sh' -exec chmod +x {} +

echo "Copied trusted Factory scripts from ${REF} to ${DEST}."
