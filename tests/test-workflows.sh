#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

factory_yml="${ROOT}/template/.github/workflows/factory.yml"
verify_yml="${ROOT}/template/.github/workflows/factory-verify.yml"
config_file="${ROOT}/template/.factory/factory.config"

grep -q "runs-on: \${{ vars.FACTORY_RUNNER_AUTHORIZE || 'ubuntu-latest' }}" "${factory_yml}" \
  || fail "authorize must read FACTORY_RUNNER_AUTHORIZE and default to ubuntu-latest"
grep -q "runs-on: \${{ vars.FACTORY_RUNNER_CONFIG || 'ubuntu-latest' }}" "${verify_yml}" \
  || fail "Factory verify config must read FACTORY_RUNNER_CONFIG and default to ubuntu-latest"
grep -q "if: startsWith(github.head_ref, needs.config.outputs.branch_prefix)" "${verify_yml}" \
  || fail "Factory verify job must run only for Factory pull requests"
if grep -Eq '^[[:space:]]*push:' "${verify_yml}"; then
  fail "Factory verify must not run on push"
fi
if grep -Eq '^RUNNER_AUTHORIZE=' "${config_file}"; then
  fail "factory.config must not keep a RUNNER_AUTHORIZE key that cannot select the authorize runner"
fi
grep -q 'FACTORY_RUNNER_AUTHORIZE' "${config_file}" \
  || fail "factory.config comments must document FACTORY_RUNNER_AUTHORIZE"
grep -q 'FACTORY_RUNNER_CONFIG' "${config_file}" \
  || fail "factory.config comments must document FACTORY_RUNNER_CONFIG"

grep -q "BASE_SHA: \${{ github.event.pull_request.base.sha }}" "${verify_yml}" \
  || fail "Factory verify must guard with the pull request base SHA"
grep -q "copy-trusted-scripts.sh \"\${RUNNER_TEMP}/trusted-scripts\" \"\${BASE_SHA}\"" "${verify_yml}" \
  || fail "Factory verify must copy trusted scripts from the PR base SHA"
grep -q "assert-commit-paths.sh\" \"\${BASE_SHA}\" HEAD" "${verify_yml}" \
  || fail "Factory verify must assert commit paths against the PR base SHA"
grep -q "assert-final-newline.sh\" \"\${BASE_SHA}\" HEAD" "${verify_yml}" \
  || fail "Factory verify must assert final newlines against the PR base SHA"
if grep -Eq 'origin/\$\{BASE_REF\}|origin/\$\{?github\.base_ref' "${verify_yml}"; then
  fail "Factory verify must not use a moving origin/<base> ref for the PR guard"
fi

# Fail if a job checks out with persist-credentials: false and later runs an
# unauthenticated git network command. Authenticated extraheader calls are
# allowed: dry-run ls-remote and the publish push.
assert_no_unauthenticated_git_network() {
  local file="$1"
  local job=""
  local persist_false=0
  local step=""
  local line stripped
  local network_re='git([[:space:]]+-c[[:space:]]+[^[:space:]]+)*[[:space:]]+(fetch|pull|ls-remote|push)([[:space:]]|$)'

  flush_step() {
    if [[ "${persist_false}" -eq 1 && -n "${step}" ]]; then
      if printf '%s\n' "${step}" | grep -Eq "${network_re}"; then
        if ! printf '%s\n' "${step}" | grep -q 'http.https://github.com/.extraheader='; then
          fail "${file} job '${job}' runs a git network command after persist-credentials: false without authenticating that command"
        fi
      fi
    fi
    step=""
  }

  flush_job() {
    flush_step
    job=""
    persist_false=0
  }

  while IFS= read -r line || [[ -n "${line}" ]]; do
    stripped="${line#"${line%%[![:space:]]*}"}"
    if [[ "${line}" =~ ^[[:space:]]{2}[A-Za-z0-9_-]+:[[:space:]]*$ ]] && [[ ! "${line}" =~ ^[[:space:]]{4} ]]; then
      flush_job
      job="${stripped%:}"
      continue
    fi
    if [[ "${line}" =~ ^[[:space:]]{6}-[[:space:]] ]]; then
      flush_step
    fi
    if [[ "${stripped}" == "persist-credentials: false" ]]; then
      persist_false=1
    fi
    if [[ -n "${job}" ]]; then
      step+="${line}"$'\n'
    fi
  done < "${file}"
  flush_job
}

assert_no_unauthenticated_git_network "${verify_yml}"
assert_no_unauthenticated_git_network "${factory_yml}"

if grep -Ev '^[[:space:]]*#' "${verify_yml}" | grep -Eq '(^|[[:space:]])git[[:space:]]+fetch([[:space:]]|$)'; then
  fail "factory-verify.yml must not run git fetch; its checkout sets persist-credentials: false"
fi

# Existing repo-owned configs may still contain RUNNER_AUTHORIZE after upgrade.
target="$(make_temp_repo)"
cleanup() {
  rm -rf "${target}"
}
trap cleanup EXIT
install_kit "${target}"
printf '\nRUNNER_AUTHORIZE=ubuntu-latest\n' >> "${target}/.factory/factory.config"
if ! (cd "${target}" && bash .factory/scripts/load-config.sh >/dev/null); then
  fail "load-config.sh must still accept a leftover RUNNER_AUTHORIZE key"
fi

# The PR guard must work from a local base SHA with no git remote credentials.
git -C "${target}" add .
git -C "${target}" commit -q -m "install kit"
base_sha="$(git -C "${target}" rev-parse HEAD)"
git -C "${target}" checkout -q -b factory/issue-12-99
printf 'product change\n' >> "${target}/README.md"
git -C "${target}" add README.md
git -C "${target}" commit -q -m "product change"
trusted="${target}/trusted-scripts"
(
  cd "${target}"
  bash .factory/scripts/copy-trusted-scripts.sh "${trusted}" "${base_sha}"
  bash "${trusted}/assert-commit-paths.sh" "${base_sha}" HEAD
  bash "${trusted}/assert-final-newline.sh" "${base_sha}" HEAD
  [[ -x "${trusted}/agents/cursor.sh" ]] || fail "trusted scripts must include provider adapters"
) || fail "Factory PR guard scripts must run against the base SHA without git fetch"

# Agent secrets must stay off the job environment and be limited to the
# selected provider step. Codex maps OPENAI_API_KEY only on the agent step.
if grep -Eq '^[[:space:]]{4}env:' "${factory_yml}"; then
  fail "Factory jobs must not set job-level env that could leak provider secrets"
fi
grep -q "CURSOR_API_KEY: \${{ secrets.CURSOR_API_KEY }}" "${factory_yml}" \
  || fail "Cursor steps must read CURSOR_API_KEY from secrets"
grep -q "ANTHROPIC_API_KEY: \${{ secrets.ANTHROPIC_API_KEY }}" "${factory_yml}" \
  || fail "Claude steps must read ANTHROPIC_API_KEY from secrets"
grep -q "OPENAI_API_KEY: \${{ secrets.OPENAI_API_KEY }}" "${factory_yml}" \
  || fail "Codex agent steps must read OPENAI_API_KEY from secrets"
grep -q "GEMINI_API_KEY: \${{ secrets.GEMINI_API_KEY }}" "${factory_yml}" \
  || fail "Gemini agent steps must read GEMINI_API_KEY from secrets"
if grep -q "CODEX_API_KEY: \${{ secrets\." "${factory_yml}"; then
  fail "CODEX_API_KEY must not be a GitHub secret mapping"
fi
# shellcheck disable=SC2016
grep -qF 'export CODEX_API_KEY="${OPENAI_API_KEY}"' "${factory_yml}" \
  || fail "Codex agent steps must export CODEX_API_KEY from OPENAI_API_KEY"
if grep -n "OPENAI_API_KEY:" "${factory_yml}" | grep -v 'secrets.OPENAI_API_KEY'; then
  fail "OPENAI_API_KEY must only be assigned from secrets.OPENAI_API_KEY"
fi

pass "workflow runners, Factory verify gating, credential-safe git usage, and provider secret isolation match the kit contract"
