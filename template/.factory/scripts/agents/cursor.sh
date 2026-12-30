#!/usr/bin/env bash
# Cursor CLI adapter. Invocation matches github-factory-kit v0.1.2.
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
  echo "Usage: agents/cursor.sh <implement|retry|dry-run> <prompt-file> <workspace-dir> <json-output>" >&2
  exit 1
fi

factory_require_provider_secret cursor

CONFIG_DIR="${CURSOR_CONFIG_DIR:?CURSOR_CONFIG_DIR is required}"

SAFE_PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"
SAFE_HOME="${HOME}"
SAFE_KEY="${CURSOR_API_KEY}"
CURSOR_BIN="$(factory_provider_cli_bin cursor)"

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
RAW_FILE="${OUTPUT_FILE}.raw"
CLI_VERSION="$(run_agent "${CURSOR_BIN}" --disable-auto-update --version 2>/dev/null | tr -d '\r' | awk 'NF {print; exit}' || true)"
factory_assert_cli_pin cursor "${CLI_VERSION}"

COMMON_ARGS=(
  --disable-auto-update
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

cd "${WORKSPACE}"

case "${MODE}" in
  dry-run)
    run_agent "${CURSOR_BIN}" "${COMMON_ARGS[@]}" --mode ask "${PROMPT}" > "${RAW_FILE}"
    ;;
  implement|retry)
    run_agent "${CURSOR_BIN}" "${COMMON_ARGS[@]}" --force "${PROMPT}" > "${RAW_FILE}"
    ;;
  *)
    echo "Unknown agent mode: ${MODE}" >&2
    exit 1
    ;;
esac

if ! jq -e . "${RAW_FILE}" >/dev/null; then
  echo "Cursor CLI did not return JSON." >&2
  exit 1
fi

if jq -e '.is_error == true' "${RAW_FILE}" >/dev/null; then
  echo "Cursor CLI reported an error result." >&2
  jq '{type, subtype, is_error, result}' "${RAW_FILE}" >&2
  exit 1
fi

jq -c \
  --arg provider "cursor" \
  --arg model "${FACTORY_MODEL}" \
  --arg cli_version "${CLI_VERSION}" \
  '{
    provider: $provider,
    model: $model,
    cli_version: $cli_version,
    duration_ms: (.duration_ms // 0),
    session_id: (.session_id // null),
    input_tokens: (.usage.input_tokens // .usage.inputTokens // null),
    output_tokens: (.usage.output_tokens // .usage.outputTokens // null),
    usage: (.usage // {}),
    result: (.result // ""),
    raw: .
  }' "${RAW_FILE}" > "${OUTPUT_FILE}"

echo "Agent round '${MODE}' finished."
jq '{provider, model, cli_version, duration_ms, session_id, input_tokens, output_tokens, usage}' "${OUTPUT_FILE}"
