#!/usr/bin/env bash
# Open a Factory pull request with a proof summary. Never merges.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BRANCH="${1:-}"
ISSUE_NUMBER="${2:-}"
ARTIFACT_DIR="${3:-}"

if [[ -z "${BRANCH}" || -z "${ISSUE_NUMBER}" || -z "${ARTIFACT_DIR}" ]]; then
  echo "Usage: publish-pr.sh <branch> <issue-number> <artifact-dir>" >&2
  exit 1
fi

bash "${SCRIPT_DIR}/assert-safe-branch.sh" "${BRANCH}"

issue_title="$(jq -r '.title' "${ARTIFACT_DIR}/issue.json")"
issue_url="$(jq -r '.url' "${ARTIFACT_DIR}/issue.json")"
summary="$(jq -r '.summaries | join("\n\n")' "${ARTIFACT_DIR}/agent-meta.json")"
duration_ms="$(jq -r '.duration_ms' "${ARTIFACT_DIR}/agent-meta.json")"
session_id="$(jq -r '.session_id' "${ARTIFACT_DIR}/agent-meta.json")"
usage="$(jq -c '.usage' "${ARTIFACT_DIR}/agent-meta.json")"
provider="$(jq -r '.provider // "cursor"' "${ARTIFACT_DIR}/agent-meta.json")"
model="$(jq -r '.model // empty' "${ARTIFACT_DIR}/agent-meta.json")"
cli_version="$(jq -r '.cli_version // empty' "${ARTIFACT_DIR}/agent-meta.json")"
if [[ -z "${model}" ]]; then
  model="$(factory_provider_model "${provider}")"
fi
if [[ -z "${cli_version}" ]]; then
  cli_version="$(factory_provider_cli_version "${provider}")"
fi
diff_stat="$(cat "${ARTIFACT_DIR}/diff-stat.txt")"
passed_round="$(sed -n 's/^passed_round=//p' "${ARTIFACT_DIR}/factory-status.txt")"
kit_version="$(tr -d '[:space:]' < .factory/VERSION)"

body_file="${RUNNER_TEMP:-/tmp}/pr-body.md"
{
  echo "## Factory proof"
  echo
  echo "- Linked issue: ${issue_url} (#${ISSUE_NUMBER})"
  echo "- Branch: \`${BRANCH}\`"
  echo "- Kit version: \`${kit_version}\`"
  echo "- Provider: \`${provider}\`"
  echo "- Model: \`${model}\`"
  echo "- CLI: \`${cli_version}\`"
  echo "- Verification: passed on round ${passed_round} of ${MAX_AGENT_ROUNDS}"
  echo "- duration_ms: ${duration_ms}"
  echo "- session_id: ${session_id}"
  echo "- usage: \`${usage}\`"
  thinking_tokens="$(jq -r '.thinking_tokens // empty' "${ARTIFACT_DIR}/agent-meta.json")"
  if [[ -n "${thinking_tokens}" && "${thinking_tokens}" != "null" ]]; then
    echo "- thinking_tokens: ${thinking_tokens}"
  fi
  echo "- Secret scan: Factory diff scan passed."
  echo "- Rollback: close this PR and delete \`${BRANCH}\`. \`${BASE_BRANCH}\` was not modified."
  echo
  echo "### Agent summary"
  echo
  echo "${summary}"
  echo
  echo "### Diff stat"
  echo
  echo '```'
  echo "${diff_stat}"
  echo '```'
  echo
  echo "Human review is required. This workflow never merges and never pushes to \`${BASE_BRANCH}\`."
} > "${body_file}"

pr_url="$(gh pr create \
  --base "${BASE_BRANCH}" \
  --head "${BRANCH}" \
  --title "factory: ${issue_title}" \
  --body-file "${body_file}")"
echo "Opened ${pr_url}"
gh issue comment "${ISSUE_NUMBER}" --body "Factory opened ${pr_url} for human review."
