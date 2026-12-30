#!/usr/bin/env bash
# Claude Code CLI adapter.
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
  echo "Usage: agents/claude.sh <implement|retry|dry-run> <prompt-file> <workspace-dir> <json-output>" >&2
  exit 1
fi

factory_require_provider_secret claude

SAFE_PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"
SAFE_HOME="${HOME}"
SAFE_KEY="${ANTHROPIC_API_KEY}"
VERIFY_CMD="${VERIFY_SCRIPT:-.factory/verify.sh}"
CLAUDE_BIN="$(factory_provider_cli_bin claude)"

run_agent() {
  env -i \
    HOME="${SAFE_HOME}" \
    USER="${USER:-runner}" \
    PATH="${SAFE_PATH}" \
    LANG="${LANG:-C.UTF-8}" \
    TMPDIR="${TMPDIR:-/tmp}" \
    ANTHROPIC_API_KEY="${SAFE_KEY}" \
    DISABLE_AUTOUPDATER=1 \
    DISABLE_UPDATES=1 \
    "$@"
}

PROMPT="$(cat "${PROMPT_FILE}")"
RAW_FILE="${OUTPUT_FILE}.raw"
CLI_VERSION="$(run_agent "${CLAUDE_BIN}" --version 2>/dev/null | tr -d '\r' | awk 'NF {print; exit}' || true)"
factory_assert_cli_pin claude "${CLI_VERSION}"

# Pre-approve only the tools implement needs. Bash is limited to the repo
# verify command. Deny git/gh/sudo/curl/wget/ssh even if a broader Bash
# rule were added later. Unattended print mode denies anything that would
# otherwise prompt.
ALLOWED_BASH=(
  "Bash(${VERIFY_CMD})"
  "Bash(${VERIFY_CMD} *)"
  "Bash(bash ${VERIFY_CMD})"
  "Bash(bash ${VERIFY_CMD} *)"
)
DISALLOWED=(
  "Bash(git *)"
  "Bash(gh *)"
  "Bash(sudo *)"
  "Bash(curl *)"
  "Bash(wget *)"
  "Bash(ssh *)"
)

COMMON_ARGS=(
  --bare
  -p
  --output-format json
  --max-turns "${CLAUDE_MAX_TURNS}"
  --model "${CLAUDE_MODEL}"
  --permission-mode dontAsk
  --permission-prompts none
  --setting-sources ""
  --strict-mcp-config
  --disallowedTools "${DISALLOWED[@]}"
)

cd "${WORKSPACE}"
START_MS="$(factory_now_ms)"

print_claude_error() {
  echo "Claude CLI reported an error result." >&2
  if [[ -s "${RAW_FILE}" ]] && jq -e . "${RAW_FILE}" >/dev/null 2>&1; then
    jq '{type, subtype, is_error, result}' "${RAW_FILE}" >&2
  fi
}

set +e
case "${MODE}" in
  dry-run)
    run_agent "${CLAUDE_BIN}" "${COMMON_ARGS[@]}" \
      --tools "Read" \
      --allowedTools "Read" \
      -- "${PROMPT}" > "${RAW_FILE}"
    cli_status=$?
    ;;
  implement|retry)
    run_agent "${CLAUDE_BIN}" "${COMMON_ARGS[@]}" \
      --tools "Read,Edit,Write,Bash" \
      --allowedTools "Read,Edit,Write,$(IFS=','; printf '%s' "${ALLOWED_BASH[*]}")" \
      -- "${PROMPT}" > "${RAW_FILE}"
    cli_status=$?
    ;;
  *)
    echo "Unknown agent mode: ${MODE}" >&2
    exit 1
    ;;
esac
set -e

END_MS="$(factory_now_ms)"
DURATION_MS=$((END_MS - START_MS))

if [[ "${cli_status}" -ne 0 ]]; then
  print_claude_error
  exit "${cli_status}"
fi

if ! jq -e . "${RAW_FILE}" >/dev/null; then
  echo "Claude CLI did not return JSON." >&2
  exit 1
fi

if jq -e '.is_error == true' "${RAW_FILE}" >/dev/null; then
  print_claude_error
  exit 1
fi

jq -c \
  --arg provider "claude" \
  --arg model "${CLAUDE_MODEL}" \
  --arg cli_version "${CLI_VERSION}" \
  --argjson duration_ms "${DURATION_MS}" \
  '{
    provider: $provider,
    model: $model,
    cli_version: $cli_version,
    duration_ms: (.duration_ms // $duration_ms),
    session_id: (.session_id // null),
    input_tokens: (.usage.input_tokens // .usage.inputTokens // null),
    output_tokens: (.usage.output_tokens // .usage.outputTokens // null),
    usage: (.usage // {}),
    result: (.result // ""),
    raw: .
  }' "${RAW_FILE}" > "${OUTPUT_FILE}"

echo "Agent round '${MODE}' finished."
jq '{provider, model, cli_version, duration_ms, session_id, input_tokens, output_tokens, usage}' "${OUTPUT_FILE}"
