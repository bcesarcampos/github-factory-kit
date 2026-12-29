#!/usr/bin/env bash
# Abort if a commit range touches protected paths or leaves the allow-list.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BASE_REF="${1:-}"
HEAD_REF="${2:-HEAD}"

if [[ -z "${BASE_REF}" ]]; then
  echo "Usage: assert-commit-paths.sh <base-ref> [head-ref]" >&2
  exit 1
fi

if ! git diff --name-only "${BASE_REF}...${HEAD_REF}" | factory_assert_paths; then
  exit 1
fi

echo "Commit path guard passed."
