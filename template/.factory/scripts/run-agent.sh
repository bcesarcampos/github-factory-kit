#!/usr/bin/env bash
# Run the Cursor CLI with only CURSOR_API_KEY in the environment.
# GitHub tokens and production credentials are stripped before launch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

MODE="${1:-implement}"
PROMPT_FILE="${2:-}"
OUTPUT_FILE="${3:-}"

if [[ -z "${PROMPT_FILE}" || -z "${OUTPUT_FILE}" ]]; then
  echo "Usage: run-agent.sh <implement|retry|dry-run> <prompt-file> <json-output>" >&2
  exit 1
fi

if [[ -z "${CURSOR_API_KEY:-}" ]]; then
  echo "CURSOR_API_KEY is not set." >&2
  exit 1
fi

CONFIG_DIR="${CURSOR_CONFIG_DIR:?CURSOR_CONFIG_DIR is required}"

SAFE_PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"
SAFE_HOME="${HOME}"
SAFE_KEY="${CURSOR_API_KEY}"

run_agent() {
  env -i \
    HOME="${SAFE_HOME}" \
    USER="${USER:-runner}" \
    PATH="${SAFE_PATH}" \
    LANG="${LANG:-C.UTF-8}" \
    TMPDIR="${TMPDIR:-/tmp}" \
    CURSOR_API_KEY="${SAFE_KEY}" \
    CURSOR_CONFIG_DIR="${CONFIG_DIR}" \
    "$@"
}

PROMPT="$(cat "${PROMPT_FILE}")"

COMMON_ARGS=(
  -p
  --trust
  # Hosted Linux runners block the CLI sandbox, and macOS sandbox support is untested.
  # Isolation relies on the ephemeral runner VM, env -i secret stripping,
  # user-level deny rules, trusted-script guards, and separate verify/publish jobs.
  --sandbox disabled
  --output-format json
  --model "${FACTORY_MODEL}"
  --disable-project-configs
)

case "${MODE}" in
  dry-run)
    run_agent agent "${COMMON_ARGS[@]}" --mode ask "${PROMPT}" > "${OUTPUT_FILE}"
    ;;
  implement|retry)
    run_agent agent "${COMMON_ARGS[@]}" --force "${PROMPT}" > "${OUTPUT_FILE}"
    ;;
  *)
    echo "Unknown agent mode: ${MODE}" >&2
    exit 1
    ;;
esac

if ! jq -e . "${OUTPUT_FILE}" >/dev/null; then
  echo "Cursor CLI did not return JSON." >&2
  exit 1
fi

if jq -e '.is_error == true' "${OUTPUT_FILE}" >/dev/null; then
  echo "Cursor CLI reported an error result." >&2
  jq '{type, subtype, is_error, result}' "${OUTPUT_FILE}" >&2
  exit 1
fi

echo "Agent round '${MODE}' finished."
jq '{type, subtype, is_error, duration_ms, session_id, request_id, usage}' "${OUTPUT_FILE}"
