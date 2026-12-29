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

pass "workflow runners and Factory verify gating match the v0.1.1 contract"
