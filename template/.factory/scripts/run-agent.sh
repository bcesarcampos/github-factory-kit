#!/usr/bin/env bash
# Dispatch one Factory agent round to the selected provider adapter.
# GitHub tokens and unused provider credentials are stripped before launch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

MODE="${1:-implement}"
PROMPT_FILE="${2:-}"
OUTPUT_FILE="${3:-}"
WORKSPACE="${4:-${GITHUB_WORKSPACE:-$(pwd)}}"

if [[ -z "${PROMPT_FILE}" || -z "${OUTPUT_FILE}" ]]; then
  echo "Usage: run-agent.sh <implement|retry|dry-run> <prompt-file> <json-output> [workspace-dir]" >&2
  exit 1
fi

PROVIDER="${FACTORY_AGENT_PROVIDER:-}"
if [[ -z "${PROVIDER}" ]]; then
  PROVIDER="$(factory_resolve_provider)"
fi
if ! factory_is_known_provider "${PROVIDER}"; then
  echo "Unknown agent provider '${PROVIDER}'. Use cursor, claude, codex, or gemini." >&2
  exit 1
fi

ADAPTER="${SCRIPT_DIR}/agents/${PROVIDER}.sh"
if [[ ! -f "${ADAPTER}" ]]; then
  echo "Agent adapter not found: ${ADAPTER}" >&2
  exit 1
fi

bash "${ADAPTER}" "${MODE}" "${PROMPT_FILE}" "${WORKSPACE}" "${OUTPUT_FILE}"
