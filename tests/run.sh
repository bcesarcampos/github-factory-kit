#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failed=0

for test_script in "${ROOT}/tests"/test-*.sh; do
  echo "== $(basename "${test_script}") =="
  if ! bash "${test_script}"; then
    failed=1
  fi
done

if [[ "${failed}" -ne 0 ]]; then
  echo "One or more tests failed." >&2
  exit 1
fi

echo "All kit tests passed."
