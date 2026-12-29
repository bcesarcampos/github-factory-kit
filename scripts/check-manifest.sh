#!/usr/bin/env bash
# Fail if template/.factory/MANIFEST is stale.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp)"
cleanup() {
  rm -f "${TMP}"
}
trap cleanup EXIT

cp "${ROOT}/template/.factory/MANIFEST" "${TMP}"
bash "${ROOT}/scripts/make-manifest.sh" >/dev/null
if ! cmp -s "${TMP}" "${ROOT}/template/.factory/MANIFEST"; then
  echo "template/.factory/MANIFEST is out of date. Run scripts/make-manifest.sh." >&2
  diff -u "${TMP}" "${ROOT}/template/.factory/MANIFEST" || true
  # Restore the committed manifest after the comparison rewrite.
  cp "${TMP}" "${ROOT}/template/.factory/MANIFEST"
  exit 1
fi

echo "MANIFEST is up to date."
