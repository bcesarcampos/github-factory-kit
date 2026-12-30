#!/usr/bin/env bash
# Write an edit-only Factory prompt for one agent round.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

PROVIDER="${FACTORY_AGENT_PROVIDER:-}"
if [[ -z "${PROVIDER}" ]]; then
  PROVIDER="$(factory_resolve_provider)"
fi

ISSUE_NUMBER="${1:-}"
ROUND="${2:-}"
ISSUE_FILE="${3:-}"
OUTPUT_FILE="${4:-}"
FAILURE_LOG="${5:-}"

if [[ -z "${ISSUE_NUMBER}" || -z "${ROUND}" || -z "${ISSUE_FILE}" || -z "${OUTPUT_FILE}" ]]; then
  echo "Usage: write-prompt.sh <issue-number> <round> <issue-file> <output-file> [failure-log]" >&2
  exit 1
fi

{
  echo "You are the Factory implementation agent for issue #${ISSUE_NUMBER}."
  echo "Round: ${ROUND} of ${MAX_AGENT_ROUNDS}."
  echo
  echo "Hard constraints:"
  echo "- Edit files only. Do not commit, push, create branches, or open pull requests."
  echo "- Do not run git, gh, sudo, curl, wget, or ssh."
  if [[ "${PROVIDER}" == "gemini" ]]; then
    echo "- The only shell command allowed is \`bash ${VERIFY_SCRIPT}\`. Use the built-in file tools to list, search, read and edit files."
  fi
  echo "- Do not modify paths matching: ${PROTECTED_PATH_REGEX}"
  if [[ -n "${ALLOWED_PATH_REGEX}" ]]; then
    echo "- Only modify paths matching: ${ALLOWED_PATH_REGEX}"
  fi
  echo "- Do not read or write secrets, .env files, or API keys."
  echo "- Files must end with a newline."
  echo "- Keep the change limited to the issue scope."
  echo
  echo "Issue:"
  cat "${ISSUE_FILE}"
  if [[ -n "${FAILURE_LOG}" && -f "${FAILURE_LOG}" ]]; then
    echo
    echo "The previous round failed local verification. Fix the failures below."
    echo
    factory_write_retry_log "${FAILURE_LOG}"
  fi
} > "${OUTPUT_FILE}"
