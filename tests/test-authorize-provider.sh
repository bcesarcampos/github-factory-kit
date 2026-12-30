#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
cleanup() {
  rm -rf "${target}"
}
trap cleanup EXIT

install_kit "${target}"

# GitHub Actions keeps the last value written for a given output key.
github_output_get() {
  local file="$1"
  local key="$2"
  awk -F= -v want="${key}" '
    $1 == want { value = substr($0, length(want) + 2) }
    END { print value }
  ' "${file}"
}

assert_unique_output_keys() {
  local file="$1"
  local duplicates
  duplicates="$(cut -d= -f1 "${file}" | sed '/^$/d' | sort | uniq -d)"
  if [[ -n "${duplicates}" ]]; then
    fail "authorize.sh wrote duplicate GITHUB_OUTPUT keys: ${duplicates}"
  fi
}

set_default_provider() {
  local provider="$1"
  python3 - <<PY "${target}/.factory/factory.config" "${provider}"
from pathlib import Path
import sys
path = Path(sys.argv[1])
provider = sys.argv[2]
lines = []
found = False
for line in path.read_text().splitlines():
    if line.startswith("AGENT_PROVIDER="):
        lines.append(f"AGENT_PROVIDER={provider}")
        found = True
    else:
        lines.append(line)
if not found:
    lines.append(f"AGENT_PROVIDER={provider}")
path.write_text("\n".join(lines) + "\n")
PY
}

run_authorize() {
  local output_file="$1"
  local event_name="$2"
  local label_name="$3"
  local event_issue="$4"
  local dispatch_dry_run="$5"
  local dispatch_issue="$6"
  local issue_labels="$7"
  : > "${output_file}"
  (
    cd "${target}"
    export GITHUB_OUTPUT="${output_file}"
    export SENDER=owner
    export OWNER=owner
    export EVENT_NAME="${event_name}"
    export LABEL_NAME="${label_name}"
    export EVENT_ISSUE="${event_issue}"
    export DISPATCH_DRY_RUN="${dispatch_dry_run}"
    export DISPATCH_ISSUE="${dispatch_issue}"
    export ISSUE_LABELS="${issue_labels}"
    bash .factory/scripts/authorize.sh >/dev/null
  )
}

expect_provider() {
  local output_file="$1"
  local want="$2"
  local context="$3"
  local got
  assert_unique_output_keys "${output_file}"
  got="$(github_output_get "${output_file}" agent_provider)"
  if [[ "${got}" != "${want}" ]]; then
    fail "${context}: effective agent_provider is '${got}', want '${want}'"
  fi
}

out="$(mktemp)"

# Label override with the default Cursor config.
set_default_provider cursor
run_authorize "${out}" issues factory 12 "" "" $'factory\nagent:claude'
expect_provider "${out}" claude "issues event with agent:claude"

run_authorize "${out}" issues factory 12 "" "" $'factory\nagent:codex'
expect_provider "${out}" codex "issues event with agent:codex"

run_authorize "${out}" issues factory 12 "" "" $'factory\nagent:gemini'
expect_provider "${out}" gemini "issues event with agent:gemini"

# No agent label uses the repo default, for each supported default.
for provider in cursor claude codex gemini; do
  set_default_provider "${provider}"
  run_authorize "${out}" issues factory 12 "" "" factory
  expect_provider "${out}" "${provider}" "issues event with default ${provider}"
done

# workflow_dispatch with an issue number follows the same override rules.
set_default_provider cursor
run_authorize "${out}" workflow_dispatch "" "" false 12 agent:claude
expect_provider "${out}" claude "workflow_dispatch with agent:claude"

run_authorize "${out}" workflow_dispatch "" "" false 12 agent:codex
expect_provider "${out}" codex "workflow_dispatch with agent:codex"

run_authorize "${out}" workflow_dispatch "" "" false 12 agent:gemini
expect_provider "${out}" gemini "workflow_dispatch with agent:gemini"

for provider in cursor claude codex gemini; do
  set_default_provider "${provider}"
  run_authorize "${out}" workflow_dispatch "" "" false 12 factory
  expect_provider "${out}" "${provider}" "workflow_dispatch with default ${provider}"
done

# dry_run without an issue number uses the repo default.
for provider in cursor claude codex gemini; do
  set_default_provider "${provider}"
  run_authorize "${out}" workflow_dispatch "" "" true "" ""
  expect_provider "${out}" "${provider}" "dry_run without issue uses default ${provider}"
done

# dry_run with an issue number still honors a label override.
set_default_provider cursor
run_authorize "${out}" workflow_dispatch "" "" true 12 agent:claude
expect_provider "${out}" claude "dry_run with issue and agent:claude"

rm -f "${out}"

pass "authorize.sh emits a single effective agent_provider that honors labels and defaults"
