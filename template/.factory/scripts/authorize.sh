#!/usr/bin/env bash
# Authorize a Factory trigger and emit GitHub Actions outputs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

SENDER="${SENDER:-}"
OWNER="${OWNER:-}"
EVENT_NAME="${EVENT_NAME:-}"
LABEL_NAME="${LABEL_NAME:-}"
DISPATCH_DRY_RUN="${DISPATCH_DRY_RUN:-}"
DISPATCH_ISSUE="${DISPATCH_ISSUE:-}"
EVENT_ISSUE="${EVENT_ISSUE:-}"

if [[ -z "${GITHUB_OUTPUT:-}" ]]; then
  echo "GITHUB_OUTPUT is required." >&2
  exit 1
fi

if ! factory_is_authorized "${SENDER}" "${OWNER}"; then
  echo "Only authorized users can trigger Factory runs." >&2
  exit 1
fi

dry_run="false"
issue_number=""
skip="false"

if [[ "${EVENT_NAME}" == "workflow_dispatch" ]]; then
  if [[ "${DISPATCH_DRY_RUN}" == "true" ]]; then
    dry_run="true"
  fi
  issue_number="${DISPATCH_ISSUE}"
elif [[ "${EVENT_NAME}" == "issues" ]]; then
  if [[ "${LABEL_NAME}" != "${TRIGGER_LABEL}" ]]; then
    echo "Ignoring label '${LABEL_NAME}'."
    skip="true"
  else
    issue_number="${EVENT_ISSUE}"
  fi
else
  echo "Unsupported event: ${EVENT_NAME}" >&2
  exit 1
fi

if [[ "${skip}" != "true" && "${dry_run}" != "true" && -z "${issue_number}" ]]; then
  echo "issue_number is required unless dry_run is true." >&2
  exit 1
fi

ISSUE_LABELS="${ISSUE_LABELS:-}"
if [[ "${skip}" != "true" && -n "${issue_number}" && -z "${ISSUE_LABELS}" ]]; then
  if [[ -z "${GITHUB_REPOSITORY:-}" ]]; then
    echo "GITHUB_REPOSITORY is required to read issue labels." >&2
    exit 1
  fi
  if [[ -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]]; then
    echo "GH_TOKEN is required to read issue labels." >&2
    exit 1
  fi
  ISSUE_LABELS="$(gh api "repos/${GITHUB_REPOSITORY}/issues/${issue_number}" --jq '.labels[].name')"
fi
export ISSUE_LABELS

agent_provider=""
if [[ "${skip}" != "true" ]]; then
  agent_provider="$(factory_resolve_provider)"
fi

{
  echo "dry_run=${dry_run}"
  echo "issue_number=${issue_number}"
  echo "skip=${skip}"
  echo "agent_provider=${agent_provider}"
} >> "${GITHUB_OUTPUT}"

bash "${SCRIPT_DIR}/load-config.sh" --github-output

echo "Authorized Factory trigger (dry_run=${dry_run}, issue=${issue_number:-none}, skip=${skip}, provider=${agent_provider:-none})."
