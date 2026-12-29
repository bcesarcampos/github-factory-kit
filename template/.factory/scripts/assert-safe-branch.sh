#!/usr/bin/env bash
# Abort if the Factory is about to operate on a protected branch name.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

TARGET="${1:-}"
if [[ -z "${TARGET}" ]]; then
  echo "Usage: assert-safe-branch.sh <branch>" >&2
  exit 1
fi

NORMALIZED="${TARGET#refs/heads/}"
PREFIX_RE="${BRANCH_PREFIX//\//\\/}"

refuse() {
  echo "Refusing to operate on protected branch '$1'." >&2
  exit 1
}

case "${NORMALIZED}" in
  main|master|"${BASE_BRANCH}")
    refuse "${NORMALIZED}"
    ;;
esac

if [[ ! "${NORMALIZED}" =~ ^${PREFIX_RE}issue-[0-9]+-[0-9]+$ ]]; then
  echo "Factory branches must match ${BRANCH_PREFIX}issue-<number>-<run_id>." >&2
  echo "Got: ${TARGET}" >&2
  exit 1
fi

CURRENT="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
if [[ "${CURRENT}" == "main" || "${CURRENT}" == "master" || "${CURRENT}" == "${BASE_BRANCH}" ]]; then
  echo "Working tree is on '${CURRENT}'. Factory must not commit or push from this branch." >&2
  exit 1
fi

echo "Branch guard passed for ${NORMALIZED}."
