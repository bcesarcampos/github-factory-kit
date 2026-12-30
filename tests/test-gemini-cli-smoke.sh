#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
home_dir="$(mktemp -d)"
dump_dir="$(mktemp -d)"
cleanup() {
  rm -rf "${target}" "${home_dir}" "${dump_dir}"
}
trap cleanup EXIT

install_kit "${target}"
git -C "${target}" add .
git -C "${target}" commit -q -m "install kit"
printf 'Reply with only ok.\n' > "${dump_dir}/prompt.txt"

# Install the real pinned CLI into an isolated HOME.
ORIG_HOME="${HOME}"
ORIG_PATH="${PATH}"
cd "${target}"
export HOME="${home_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
bash .factory/scripts/install-gemini-cli.sh \
  || fail "install-gemini-cli.sh must install the pinned Antigravity CLI"
cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"

pinned="${home_dir}/.local/share/antigravity-cli/versions/1.6.6/antigravity"
[[ -x "${pinned}" ]] || fail "pinned Antigravity binary is missing"
version="$(AGY_CLI_DISABLE_AUTO_UPDATE=true "${pinned}" --version | tr -d '\r' | awk 'NF {print; exit}')"
[[ "${version}" == "1.6.6" ]] || fail "pinned Antigravity CLI must report 1.6.6, got '${version}'"

set +e
cd "${target}"
export HOME="${home_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
export TMPDIR="${dump_dir}"
export GITHUB_WORKSPACE="${target}"
export GEMINI_CONFIG_DIR="${home_dir}/.gemini-config"
export FACTORY_AGENT_PROVIDER=gemini
fake_gemini_key="AQ.Ab$(printf 'C%.0s' {1..50})"
export GEMINI_API_KEY="${fake_gemini_key}"
smoke_out="$(bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/gemini-smoke.json" 2>&1)"
smoke_status=$?
cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"
set -e

[[ "${smoke_status}" -ne 0 ]] || fail "fake Gemini key must not complete a real Antigravity run"
printf '%s\n' "${smoke_out}" | grep -Eiq 'API key not valid|API_KEY_INVALID|authentication' \
  || fail "real Antigravity CLI must get past flags, settings, and the version check and fail at authentication"
printf '%s\n' "${smoke_out}" | grep -q "${fake_gemini_key}" \
  && fail "Gemini smoke run must not print the fake API key"
printf '%s\n' "${smoke_out}" | grep -q 'version mismatch' \
  && fail "Gemini smoke run must pass the version check"
printf '%s\n' "${smoke_out}" | grep -Eqi 'unknown option|invalid model|GEMINI_API_KEY is not set|modelProvider' \
  && fail "Gemini smoke run failed before authentication"

after="$(AGY_CLI_DISABLE_AUTO_UPDATE=true "${pinned}" --version | tr -d '\r' | awk 'NF {print; exit}')"
[[ "${after}" == "1.6.6" ]] || fail "Antigravity CLI auto-updated during the smoke run"

pass "real pinned Antigravity CLI accepts the adapter invocation and stops at authentication"
