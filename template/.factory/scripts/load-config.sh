#!/usr/bin/env bash
# Load .factory/factory.config and print selected values for GitHub Actions.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ "${1:-}" == "--github-output" ]]; then
  if [[ -z "${GITHUB_OUTPUT:-}" ]]; then
    echo "GITHUB_OUTPUT is required with --github-output." >&2
    exit 1
  fi
  {
    echo "runner_authorize=${RUNNER_AUTHORIZE}"
    echo "runner_dry_run=${RUNNER_DRY_RUN}"
    echo "runner_implement=${RUNNER_IMPLEMENT}"
    echo "runner_verify_patch=${RUNNER_VERIFY_PATCH}"
    echo "runner_publish=${RUNNER_PUBLISH}"
    echo "runner_verify=${RUNNER_VERIFY}"
    echo "timeout_authorize=${TIMEOUT_AUTHORIZE}"
    echo "timeout_dry_run=${TIMEOUT_DRY_RUN}"
    echo "timeout_implement=${TIMEOUT_IMPLEMENT}"
    echo "timeout_verify_patch=${TIMEOUT_VERIFY_PATCH}"
    echo "timeout_publish=${TIMEOUT_PUBLISH}"
    echo "timeout_verify=${TIMEOUT_VERIFY}"
    echo "base_branch=${BASE_BRANCH}"
    echo "branch_prefix=${BRANCH_PREFIX}"
    echo "trigger_label=${TRIGGER_LABEL}"
    echo "factory_model=${FACTORY_MODEL}"
    echo "cursor_cli_version=${CURSOR_CLI_VERSION}"
    echo "claude_model=${CLAUDE_MODEL}"
    echo "claude_cli_version=${CLAUDE_CLI_VERSION}"
    echo "codex_model=${CODEX_MODEL}"
    echo "codex_cli_version=${CODEX_CLI_VERSION}"
    echo "gemini_model=${GEMINI_MODEL}"
    echo "gemini_cli_version=${GEMINI_CLI_VERSION}"
    echo "max_agent_rounds=${MAX_AGENT_ROUNDS}"
    echo "verify_script=${VERIFY_SCRIPT}"
  } >> "${GITHUB_OUTPUT}"
  exit 0
fi

echo "Loaded Factory config."
echo "provider=${AGENT_PROVIDER}"
echo "model=${FACTORY_MODEL}"
echo "cli_version=${CURSOR_CLI_VERSION}"
echo "base_branch=${BASE_BRANCH}"
echo "branch_prefix=${BRANCH_PREFIX}"
echo "max_agent_rounds=${MAX_AGENT_ROUNDS}"
