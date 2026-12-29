#!/usr/bin/env bash
# Run the repo-supplied SETUP_COMMAND from factory.config.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ -z "${SETUP_COMMAND}" ]]; then
  echo "No SETUP_COMMAND configured."
  exit 0
fi

echo "Running SETUP_COMMAND."
bash -c "${SETUP_COMMAND}"
