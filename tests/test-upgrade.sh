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
printf 'REPO_OWNED=1\n' > "${target}/.factory/factory.config"
printf '#!/bin/sh\necho repo-verify\n' > "${target}/.factory/verify.sh"
printf 'holdout-secret-name-only\n' > "${target}/.factory/holdout/custom.txt"

# Unmodified upgrade should succeed and keep repo-owned files.
bash "${ROOT}/scripts/upgrade.sh" "${target}" >/dev/null
grep -q 'REPO_OWNED=1' "${target}/.factory/factory.config" || fail "upgrade overwrote factory.config"
grep -q 'repo-verify' "${target}/.factory/verify.sh" || fail "upgrade overwrote verify.sh"
grep -q 'holdout-secret-name-only' "${target}/.factory/holdout/custom.txt" || fail "upgrade overwrote holdout"
[[ -f "${target}/.factory/scripts/agents/cursor.sh" ]] || fail "upgrade must install provider adapters"
[[ -f "${target}/.factory/scripts/agents/gemini.sh" ]] || fail "upgrade must install the Gemini adapter"

# Local kit edit must be flagged and left in place.
printf '\n# local edit\n' >> "${target}/.factory/scripts/assert-safe-branch.sh"
if bash "${ROOT}/scripts/upgrade.sh" "${target}" >/dev/null 2>&1; then
  fail "upgrade.sh should fail when a kit file was modified locally"
fi
grep -q 'local edit' "${target}/.factory/scripts/assert-safe-branch.sh" || fail "upgrade overwrote a locally modified kit file"

pass "upgrade.sh updates clean kit files and leaves local edits plus repo-owned files"
