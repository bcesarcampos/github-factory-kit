#!/usr/bin/env bash
# OpenAI Codex CLI adapter.
# Input: mode, prompt file, workspace dir, JSON output path.
# Output: edits in the working tree and a normalized usage JSON file.
# CODEX_API_KEY is required here. The workflow maps OPENAI_API_KEY to
# CODEX_API_KEY only on the step that runs this adapter.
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
  echo "Usage: agents/codex.sh <implement|retry|dry-run> <prompt-file> <workspace-dir> <json-output>" >&2
  exit 1
fi

if [[ -z "${CODEX_API_KEY:-}" ]]; then
  echo "CODEX_API_KEY is not set." >&2
  exit 1
fi

SAFE_PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"
SAFE_HOME="${HOME}"
SAFE_KEY="${CODEX_API_KEY}"
CODEX_HOME_DIR="${CODEX_HOME:-${SAFE_HOME}/.codex-factory}"
CODEX_BIN="$(factory_provider_cli_bin codex)"
mkdir -p "${CODEX_HOME_DIR}"

run_agent() {
  env -i \
    HOME="${SAFE_HOME}" \
    USER="${USER:-runner}" \
    PATH="${SAFE_PATH}" \
    LANG="${LANG:-C.UTF-8}" \
    TMPDIR="${TMPDIR:-/tmp}" \
    CODEX_HOME="${CODEX_HOME_DIR}" \
    CODEX_API_KEY="${SAFE_KEY}" \
    "$@"
}

RAW_FILE="${OUTPUT_FILE}.raw"
LAST_MESSAGE_FILE="${OUTPUT_FILE}.last-message"
CLI_VERSION="$(run_agent "${CODEX_BIN}" --version 2>/dev/null | tr -d '\r' | awk 'NF {print; exit}' || true)"
factory_assert_cli_pin codex "${CLI_VERSION}"

SANDBOX="workspace-write"
if [[ "${MODE}" == "dry-run" ]]; then
  SANDBOX="read-only"
elif [[ "${MODE}" != "implement" && "${MODE}" != "retry" ]]; then
  echo "Unknown agent mode: ${MODE}" >&2
  exit 1
fi

cd "${WORKSPACE}"
START_MS="$(factory_now_ms)"

# --ask-for-approval is a global Codex flag on 0.180.0; `codex exec -a` is rejected.
# Do not pass --trust: project .codex config stays unloaded unless the project is trusted.
# Prompt is read from stdin so large issue text is not limited by argv length.
print_codex_error() {
  echo "Codex CLI reported an error result." >&2
  if [[ -s "${RAW_FILE}" ]]; then
    jq -c 'select(.type == "turn.failed" or .type == "error")' "${RAW_FILE}" >&2 || true
  fi
}

set +e
run_agent "${CODEX_BIN}" --ask-for-approval never -c check_for_update_on_startup=false exec \
  --sandbox "${SANDBOX}" \
  --json \
  --ignore-user-config \
  --cd "${WORKSPACE}" \
  --model "${CODEX_MODEL}" \
  --output-last-message "${LAST_MESSAGE_FILE}" \
  - < "${PROMPT_FILE}" > "${RAW_FILE}"
cli_status=$?
set -e

END_MS="$(factory_now_ms)"
DURATION_MS=$((END_MS - START_MS))

if [[ "${cli_status}" -ne 0 ]]; then
  print_codex_error
  exit "${cli_status}"
fi

if [[ ! -s "${RAW_FILE}" ]] || ! jq -s -e 'length > 0' "${RAW_FILE}" >/dev/null; then
  echo "Codex CLI did not return JSON events." >&2
  exit 1
fi

if jq -s -e 'map(select(.type == "turn.failed")) | length > 0' "${RAW_FILE}" >/dev/null; then
  print_codex_error
  exit 1
fi

if ! jq -s -e 'map(select(.type == "turn.completed")) | length > 0' "${RAW_FILE}" >/dev/null; then
  echo "Codex CLI did not complete a turn." >&2
  print_codex_error
  exit 1
fi

SESSION_ID="$(jq -r 'select(.type == "thread.started") | .thread_id' "${RAW_FILE}" | awk 'NF {print; exit}')"
USAGE_JSON="$(jq -c 'select(.type == "turn.completed") | .usage' "${RAW_FILE}" | awk 'NF {line=$0} END {print line}')"
if [[ -z "${USAGE_JSON}" ]]; then
  USAGE_JSON="{}"
fi
RESULT_TEXT=""
if [[ -f "${LAST_MESSAGE_FILE}" ]]; then
  RESULT_TEXT="$(cat "${LAST_MESSAGE_FILE}")"
fi
if [[ -z "${RESULT_TEXT}" ]]; then
  RESULT_TEXT="$(jq -r 'select(.type == "item.completed" and .item.type == "agent_message") | .item.text' "${RAW_FILE}" | awk 'NF {line=$0} END {print line}')"
fi

RAW_JSON_FILE="${OUTPUT_FILE}.raw.events"
jq -s '.' "${RAW_FILE}" > "${RAW_JSON_FILE}"

jq -n -c \
  --arg provider "codex" \
  --arg model "${CODEX_MODEL}" \
  --arg cli_version "${CLI_VERSION}" \
  --argjson duration_ms "${DURATION_MS}" \
  --arg session_id "${SESSION_ID}" \
  --arg result "${RESULT_TEXT}" \
  --argjson usage "${USAGE_JSON}" \
  --slurpfile raw_events "${RAW_JSON_FILE}" \
  '{
    provider: $provider,
    model: $model,
    cli_version: $cli_version,
    duration_ms: $duration_ms,
    session_id: (if $session_id == "" then null else $session_id end),
    input_tokens: ($usage.input_tokens // $usage.inputTokens // null),
    output_tokens: ($usage.output_tokens // $usage.outputTokens // null),
    usage: $usage,
    result: $result,
    raw: $raw_events[0]
  }' > "${OUTPUT_FILE}"

echo "Agent round '${MODE}' finished."
jq '{provider, model, cli_version, duration_ms, session_id, input_tokens, output_tokens, usage}' "${OUTPUT_FILE}"
