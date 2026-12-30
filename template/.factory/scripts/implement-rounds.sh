#!/usr/bin/env bash
# Run up to MAX_AGENT_ROUNDS of edit-only implementation and local verification.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

ISSUE_NUMBER="${1:-}"
BASE_SHA="${2:-}"
TRUSTED_DIR="${3:-}"
ISSUE_FILE="${4:-}"

if [[ -z "${ISSUE_NUMBER}" || -z "${BASE_SHA}" || -z "${TRUSTED_DIR}" || -z "${ISSUE_FILE}" ]]; then
  echo "Usage: implement-rounds.sh <issue-number> <base-sha> <trusted-dir> <issue-file>" >&2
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
export FACTORY_AGENT_PROVIDER="${PROVIDER}"

if [[ "${PROVIDER}" == "codex" ]]; then
  if [[ -z "${CODEX_API_KEY:-}" ]]; then
    echo "CODEX_API_KEY is not set." >&2
    exit 1
  fi
else
  factory_require_provider_secret "${PROVIDER}"
fi

export PATH="${HOME}/.local/bin:${PATH}"
WORKDIR="${RUNNER_TEMP:-/tmp}"
passed_round=""
round=1
prev_log=""

while [[ "${round}" -le "${MAX_AGENT_ROUNDS}" ]]; do
  prompt_file="${WORKDIR}/prompt-round-${round}.txt"
  result_file="${WORKDIR}/agent-round-${round}.json"
  verify_log="${WORKDIR}/verify-round-${round}.log"
  mode="implement"
  if [[ "${round}" -gt 1 ]]; then
    mode="retry"
  fi

  if [[ "${PROVIDER}" == "cursor" ]]; then
    bash "${TRUSTED_DIR}/write-agent-config.sh"
  fi
  bash "${TRUSTED_DIR}/write-prompt.sh" \
    "${ISSUE_NUMBER}" "${round}" "${ISSUE_FILE}" "${prompt_file}" "${prev_log}"
  bash "${TRUSTED_DIR}/run-agent.sh" "${mode}" "${prompt_file}" "${result_file}"

  set +e
  (
    # The parent turns errexit off so this status can be captured. The
    # subshell must turn it back on, or only the last check decides the round.
    set -euo pipefail
    factory_unset_secrets
    bash "${TRUSTED_DIR}/repair-final-newline.sh" "${BASE_SHA}" HEAD
    bash "${TRUSTED_DIR}/assert-protected-paths.sh" "${BASE_SHA}"
    bash "${TRUSTED_DIR}/assert-final-newline.sh" "${BASE_SHA}" HEAD
    bash "${TRUSTED_DIR}/run-verify.sh"
  ) > "${verify_log}" 2>&1
  verify_status=$?
  set -e
  cat "${verify_log}"

  if [[ "${verify_status}" -eq 0 ]]; then
    passed_round="${round}"
    break
  fi

  prev_log="${verify_log}"
  round=$((round + 1))
done

if [[ -z "${passed_round}" ]]; then
  echo "Verification failed after ${MAX_AGENT_ROUNDS} rounds."
  exit 1
fi

factory_unset_secrets
bash "${TRUSTED_DIR}/assert-protected-paths.sh" "${BASE_SHA}"
bash "${TRUSTED_DIR}/assert-final-newline.sh" "${BASE_SHA}" HEAD
bash "${TRUSTED_DIR}/secret-scan-diff.sh" "${BASE_SHA}"

if git diff --quiet "${BASE_SHA}" && [[ -z "$(git ls-files --others --exclude-standard)" ]]; then
  echo "Agent produced no file changes."
  exit 1
fi

git add -A
git diff --cached --binary > "${WORKDIR}/factory.patch"
git diff --cached --stat > "${WORKDIR}/diff-stat.txt"
git reset --hard "${BASE_SHA}"

echo "passed_round=${passed_round}" > "${WORKDIR}/factory-status.txt"

round_files=()
round_index=1
while [[ "${round_index}" -le "${passed_round}" ]]; do
  round_file="${WORKDIR}/agent-round-${round_index}.json"
  if [[ ! -f "${round_file}" ]]; then
    echo "Missing agent round output: ${round_file}" >&2
    exit 1
  fi
  round_files+=("${round_file}")
  round_index=$((round_index + 1))
done
jq -s '{
  rounds: .,
  provider: (.[-1].provider // "cursor"),
  model: (.[-1].model // null),
  cli_version: (.[-1].cli_version // null),
  duration_ms: (map(.duration_ms // 0) | add),
  session_id: (.[-1].session_id // null),
  input_tokens: (map(.input_tokens // 0) | add),
  output_tokens: (map(.output_tokens // 0) | add),
  thinking_tokens: (if (map(.thinking_tokens // empty) | length) > 0 then (map(.thinking_tokens // 0) | add) else null end),
  usage: (map(.usage // empty)),
  summaries: (map(.result // ""))
}' "${round_files[@]}" > "${WORKDIR}/agent-meta.json"

echo "Implementation passed on round ${passed_round}."
