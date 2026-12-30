#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
cleanup() {
  rm -rf "${target}"
}
trap cleanup EXIT

bash "${ROOT}/scripts/install.sh" "${target}" >/dev/null

[[ -f "${target}/.factory/MANIFEST" ]] || fail "MANIFEST missing after install"
[[ -f "${target}/.factory/factory.config" ]] || fail "factory.config missing after install"
[[ -f "${target}/.factory/verify.sh" ]] || fail "verify.sh missing after install"
[[ -f "${target}/.github/workflows/factory.yml" ]] || fail "factory.yml missing after install"
[[ -x "${target}/.factory/scripts/secret-scan-diff.sh" ]] || fail "kit scripts should be executable"
[[ -x "${target}/.factory/scripts/agents/cursor.sh" ]] || fail "cursor adapter should be executable"
[[ -x "${target}/.factory/scripts/agents/claude.sh" ]] || fail "claude adapter should be executable"
[[ -x "${target}/.factory/scripts/agents/codex.sh" ]] || fail "codex adapter should be executable"
[[ -x "${target}/.factory/scripts/agents/gemini.sh" ]] || fail "gemini adapter should be executable"

printf 'CUSTOM=1\n' > "${target}/.factory/factory.config"
if bash "${ROOT}/scripts/install.sh" "${target}" >/dev/null 2>&1; then
  fail "install.sh should refuse a checkout that already has a MANIFEST"
fi
grep -q 'CUSTOM=1' "${target}/.factory/factory.config" || fail "install.sh overwrote factory.config"

fresh="$(make_temp_repo)"
mkdir -p "${fresh}/.factory"
printf 'KEEP_ME=yes\n' > "${fresh}/.factory/factory.config"
printf '#!/bin/sh\necho keep\n' > "${fresh}/.factory/verify.sh"
bash "${ROOT}/scripts/install.sh" "${fresh}" >/dev/null
grep -q 'KEEP_ME=yes' "${fresh}/.factory/factory.config" || fail "install.sh overwrote existing factory.config"
grep -q 'echo keep' "${fresh}/.factory/verify.sh" || fail "install.sh overwrote existing verify.sh"
rm -rf "${fresh}"

pass "install.sh copies the template and preserves repo-owned files"
