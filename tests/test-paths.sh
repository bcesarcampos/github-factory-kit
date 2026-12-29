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
git -C "${target}" add .
git -C "${target}" commit -q -m "install kit"

# Safe product change.
printf 'change\n' > "${target}/README.md"
if ! (cd "${target}" && bash .factory/scripts/assert-protected-paths.sh HEAD); then
  fail "README.md should be allowed by the default path guard"
fi
git -C "${target}" checkout -q -- README.md

# Protected workflow change.
printf '# edited\n' >> "${target}/.github/workflows/factory.yml"
if (cd "${target}" && bash .factory/scripts/assert-protected-paths.sh HEAD); then
  fail "workflow edits must be rejected"
fi
git -C "${target}" checkout -q -- .github/workflows/factory.yml

# Allow-list rejects paths outside the configured scope.
python3 - <<'PY' "${target}/.factory/factory.config"
from pathlib import Path
import sys
p = Path(sys.argv[1])
text = p.read_text()
text = text.replace("ALLOWED_PATH_REGEX=\n", "ALLOWED_PATH_REGEX='^src/'\n")
p.write_text(text)
PY
git -C "${target}" add .factory/factory.config
git -C "${target}" commit -q -m "limit allowed paths"
printf 'nope\n' > "${target}/README.md"
if (cd "${target}" && bash .factory/scripts/assert-protected-paths.sh HEAD); then
  fail "ALLOWED_PATH_REGEX should reject README.md"
fi
git -C "${target}" checkout -q -- README.md
mkdir -p "${target}/src"
printf 'ok\n' > "${target}/src/app.txt"
if ! (cd "${target}" && bash .factory/scripts/assert-protected-paths.sh HEAD); then
  fail "ALLOWED_PATH_REGEX should allow src/app.txt"
fi

# Patch guard.
git -C "${target}" checkout -q -- .
rm -rf "${target}/src"
git -C "${target}" diff > /tmp/empty.patch || true
printf 'diff --git a/.github/workflows/factory.yml b/.github/workflows/factory.yml\n--- a/.github/workflows/factory.yml\n+++ b/.github/workflows/factory.yml\n' > "${target}/bad.patch"
if (cd "${target}" && bash .factory/scripts/assert-patch-paths.sh bad.patch); then
  fail "patch touching workflows must be rejected"
fi

# Branch guard.
if (cd "${target}" && bash .factory/scripts/assert-safe-branch.sh main); then
  fail "main must be rejected"
fi
git -C "${target}" checkout -q -b factory/issue-12-99
if ! (cd "${target}" && bash .factory/scripts/assert-safe-branch.sh factory/issue-12-99); then
  fail "factory/issue-12-99 should pass on a factory branch"
fi

pass "path, patch, and branch guards enforce protected and allowed paths"
