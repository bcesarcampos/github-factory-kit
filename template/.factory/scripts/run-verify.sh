#!/usr/bin/env bash
# Run the repo-supplied verification script without Factory secrets.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config
factory_unset_secrets

if [[ ! -f "${VERIFY_SCRIPT}" ]]; then
  echo "Verification script not found: ${VERIFY_SCRIPT}" >&2
  exit 1
fi

echo "Running ${VERIFY_SCRIPT}."
bash "${VERIFY_SCRIPT}"
echo "Verification passed."
