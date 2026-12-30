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
  # env -i drops GOOGLE_GEMINI_BASE_URL and every other inherited variable.
  # Factory runs always talk to the CLI default Gemini endpoint.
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

gemini_transcript_file() {
  local conversation_id="$1"
  local base="${SAFE_HOME}/.gemini/antigravity-cli/brain/${conversation_id}/.system_generated/logs"
  if [[ -f "${base}/transcript_full.jsonl" ]]; then
    printf '%s' "${base}/transcript_full.jsonl"
    return 0
  fi
  if [[ -f "${base}/transcript.jsonl" ]]; then
    printf '%s' "${base}/transcript.jsonl"
    return 0
  fi
  return 1
}

analyze_gemini_transcript() {
  local transcript="$1"
  jq -s --arg ws "${WORKSPACE}" '
    def unquote:
      if type == "string" then sub("^\"+"; "") | sub("\"+$"; "") else . end;
    def is_write($n): $n == "write_file" or $n == "edit_file";
    def is_cmd($n): $n == "run_command";
    def protected($p):
      ($p | test("(^|/)\\.github(/|$)")) or
      ($p | test("(^|/)\\.factory(/|$)")) or
      ($p | test("(^|/)\\.env$")) or
      ($p | test("(^|/)\\.env\\."));
    def in_workspace($p):
      ($p == $ws) or ($p | startswith($ws + "/"));
    def denial_text($step):
      (($step.error // "") + "\n" + ($step.content // ""));
    def is_permission_denial($step):
      ($step.status == "CANCELED")
      or (denial_text($step) | test("Permission denied for"))
      or (denial_text($step) | test("auto-denied"))
      or (denial_text($step) | test("headless mode cannot prompt"));
    . as $steps
    | reduce range(0; length) as $i (
        {writes_attempted:0, writes_succeeded:0, writes_denied:0, denied_allowed_writes:[], denied_protected_writes:[], denied_commands:[]};
        ($steps[$i]) as $step
        | if ($step.tool_calls | type) == "array" then
            reduce range(0; $step.tool_calls | length) as $j (.;
              ($step.tool_calls[$j]) as $call
              | ($steps[$i+1+$j] // {}) as $next
              | ($call.name) as $name
              | (($call.args.Path // $call.args.path // "") | unquote) as $path
              | if is_write($name) then
                  .writes_attempted += 1
                  | if ($next.status == "DONE") then
                      .writes_succeeded += 1
                    elif is_permission_denial($next) then
                      .writes_denied += 1
                      | if (protected($path) | not) and in_workspace($path) then
                          .denied_allowed_writes += [$path]
                        else
                          .denied_protected_writes += [$path]
                        end
                    else .
                    end
                elif is_cmd($name) and is_permission_denial($next) then
                  .denied_commands += [(($call.args.CommandLine // $call.args.command // $name) | unquote)]
                else .
                end
            )
          else .
          end
      )
  ' "${transcript}"
}

handle_gemini_denials() {
  local conversation_id denied_json transcript analysis
  local denied_write_actions denied_command_actions
  conversation_id="$(jq -r '.conversation_id // empty' "${RAW_FILE}")"
  denied_json="$(jq -c '.denied_actions // []' "${RAW_FILE}")"
  denied_write_actions="$(jq -r '[.[] | select(.action == "write_file" or .action == "edit_file")] | length' <<<"${denied_json}")"
  denied_command_actions="$(jq -r '[.[] | select(.action == "command")] | length' <<<"${denied_json}")"

  if [[ "${denied_command_actions}" -gt 0 ]]; then
    echo "Antigravity CLI stopped after a command that is not on the allow or deny list. Keeping any edits already made so verification can judge the patch." >&2
    jq -c '.' <<<"${denied_json}" >&2
  fi

  analysis=""
  if [[ -n "${conversation_id}" ]] && transcript="$(gemini_transcript_file "${conversation_id}")"; then
    analysis="$(analyze_gemini_transcript "${transcript}")"
    if [[ "$(jq -r '.denied_commands | length' <<<"${analysis}")" -gt 0 ]]; then
      echo "Antigravity CLI denied command(s): $(jq -r '.denied_commands | join(", ")' <<<"${analysis}")" >&2
    fi
    if [[ "$(jq -r '.denied_protected_writes | length' <<<"${analysis}")" -gt 0 ]]; then
      echo "Antigravity CLI denied protected path write(s): $(jq -r '.denied_protected_writes | join(", ")' <<<"${analysis}")" >&2
    fi
    if [[ "$(jq -r '.denied_allowed_writes | length' <<<"${analysis}")" -gt 0 ]]; then
      echo "Antigravity CLI denied a file write inside the allowed workspace." >&2
      jq -c '.denied_allowed_writes' <<<"${analysis}" >&2
      return 1
    fi
    if [[ "$(jq -r '.writes_attempted' <<<"${analysis}")" -gt 0 && "$(jq -r '.writes_succeeded' <<<"${analysis}")" -eq 0 && "$(jq -r '.writes_denied' <<<"${analysis}")" -eq "$(jq -r '.writes_attempted' <<<"${analysis}")" ]]; then
      echo "Antigravity CLI blocked every file edit." >&2
      return 1
    fi
  fi

  if [[ "${denied_write_actions}" -gt 0 ]]; then
    echo "Antigravity CLI denied a file write inside the allowed workspace." >&2
    jq -c '.' <<<"${denied_json}" >&2
    return 1
  fi

  return 0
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

# A command on the deny list returns a permission error and the run continues.
# A command on neither list is soft-denied and agy stops at that point, still
# exiting 0. Keep any edits already made. Fail only when an allowed workspace
# write was denied or every attempted edit was blocked. Verification and patch
# guards still decide whether the resulting tree is acceptable.
if ! handle_gemini_denials; then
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
