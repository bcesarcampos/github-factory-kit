#!/usr/bin/env bash
# Antigravity CLI adapter for Gemini API key runs.
# Input: mode, prompt file, workspace dir, JSON output path.
# Output: edits in the working tree and a normalized usage JSON file.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/../lib.sh"

factory_load_config

MODE="${1:-}"
PROMPT_FILE="${2:-}"
WORKSPACE="${3:-}"
OUTPUT_FILE="${4:-}"

if [[ -z "${MODE}" || -z "${PROMPT_FILE}" || -z "${WORKSPACE}" || -z "${OUTPUT_FILE}" ]]; then
  echo "Usage: agents/gemini.sh <implement|retry|dry-run> <prompt-file> <workspace-dir> <json-output>" >&2
  exit 1
fi

factory_require_provider_secret gemini

SAFE_PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"
SAFE_HOME="${HOME}"
SAFE_KEY="${GEMINI_API_KEY}"
GEMINI_BIN="$(factory_provider_cli_bin gemini)"
SETTINGS_DIR="${GEMINI_CONFIG_DIR:-${SAFE_HOME}/.gemini/antigravity-cli}"
SETTINGS_FILE="${SETTINGS_DIR}/settings.json"

bash "${SCRIPT_DIR}/../write-gemini-config.sh" "${MODE}"

run_agent() {
  env -i \
    HOME="${SAFE_HOME}" \
    USER="${USER:-runner}" \
    PATH="${SAFE_PATH}" \
    LANG="${LANG:-C.UTF-8}" \
    TMPDIR="${TMPDIR:-/tmp}" \
    GEMINI_API_KEY="${SAFE_KEY}" \
    AGY_CLI_DISABLE_AUTO_UPDATE=true \
    "$@"
}

redact_secret() {
  local text="$1"
  if [[ -n "${SAFE_KEY}" ]]; then
    text="${text//${SAFE_KEY}/[redacted]}"
  fi
  printf '%s' "${text}"
}

PROMPT="$(cat "${PROMPT_FILE}")"
RAW_FILE="${OUTPUT_FILE}.raw"
ERR_FILE="${OUTPUT_FILE}.err"
CLI_VERSION="$(run_agent "${GEMINI_BIN}" --version 2>/dev/null | tr -d '\r' | awk 'NF {print; exit}' || true)"
factory_assert_cli_pin gemini "${CLI_VERSION}"

AGENT_MODE="accept-edits"
if [[ "${MODE}" == "dry-run" ]]; then
  AGENT_MODE="plan"
elif [[ "${MODE}" != "implement" && "${MODE}" != "retry" ]]; then
  echo "Unknown agent mode: ${MODE}" >&2
  exit 1
fi

cd "${WORKSPACE}"
START_MS="$(factory_now_ms)"

print_gemini_error() {
  echo "Antigravity CLI reported an error result." >&2
  if [[ -s "${ERR_FILE}" ]]; then
    redact_secret "$(cat "${ERR_FILE}")" >&2
    echo >&2
  fi
  if [[ -s "${RAW_FILE}" ]] && jq -e . "${RAW_FILE}" >/dev/null 2>&1; then
    jq '{status, error, response}' "${RAW_FILE}" >&2
  fi
}

set +e
run_agent "${GEMINI_BIN}" \
  --settings "${SETTINGS_FILE}" \
  --mode "${AGENT_MODE}" \
  -p "${PROMPT}" \
  --model "${GEMINI_MODEL}" \
  --output-format json \
  --print-timeout 20m \
  > "${RAW_FILE}" 2> "${ERR_FILE}"
cli_status=$?
set -e

END_MS="$(factory_now_ms)"
DURATION_MS=$((END_MS - START_MS))

if [[ -s "${ERR_FILE}" ]]; then
  redact_secret "$(cat "${ERR_FILE}")" >&2
  echo >&2
fi

if [[ "${cli_status}" -ne 0 ]]; then
  print_gemini_error
  exit "${cli_status}"
fi

if ! jq -e . "${RAW_FILE}" >/dev/null; then
  echo "Antigravity CLI did not return JSON." >&2
  exit 1
fi

STATUS="$(jq -r '.status // empty' "${RAW_FILE}")"
if [[ "${STATUS}" != "SUCCESS" ]]; then
  echo "Antigravity CLI status was '${STATUS:-missing}', not SUCCESS." >&2
  print_gemini_error
  exit 1
fi

# Headless mode soft-denies blocked tools and can still exit 0. Treat that as
# a failed round so a silently denied edit cannot count as success.
if [[ -s "${ERR_FILE}" ]] && grep -Eiq 'soft-denied|permission denied|tool call denied|denied by|not allowed' "${ERR_FILE}"; then
  echo "Antigravity CLI denied a required tool action." >&2
  print_gemini_error
  exit 1
fi

jq -c \
  --arg provider "gemini" \
  --arg model "${GEMINI_MODEL}" \
  --arg cli_version "${CLI_VERSION}" \
  --argjson duration_ms "${DURATION_MS}" \
  '{
    provider: $provider,
    model: $model,
    cli_version: $cli_version,
    duration_ms: ((.duration_seconds // 0) * 1000 | floor),
    session_id: (.conversation_id // null),
    input_tokens: (.usage.input_tokens // null),
    output_tokens: (.usage.output_tokens // null),
    thinking_tokens: (.usage.thinking_tokens // null),
    usage: (.usage // {}),
    result: (.response // ""),
    raw: .
  }' "${RAW_FILE}" > "${OUTPUT_FILE}"

echo "Agent round '${MODE}' finished."
jq '{provider, model, cli_version, duration_ms, session_id, input_tokens, output_tokens, thinking_tokens, usage}' "${OUTPUT_FILE}"
