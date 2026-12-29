#!/usr/bin/env bash
# Abort if protected paths or paths outside the optional allow-list changed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BASE_REF="${1:-HEAD}"

if ! factory_collect_changed_paths "${BASE_REF}" | factory_assert_paths; then
  exit 1
fi

echo "Protected path guard passed."
