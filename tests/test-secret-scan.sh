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

printf 'CURSOR_API_KEY=\n' > "${target}/.env.example"
if ! (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "empty assignment in .env.example should be allowed"
fi
rm -f "${target}/.env.example"

# Build a fake token at runtime so the repository never stores a secret-shaped literal.
fake_token="ghp_$(printf 'A%.0s' {1..24})"
printf 'token=%s\n' "${fake_token}" > "${target}/leak.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a GitHub token pattern"
fi
rm -f "${target}/leak.txt"

printf 'CURSOR_API_KEY=not-a-real-value\n' > "${target}/config.env"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a non-empty CURSOR_API_KEY assignment"
fi
rm -f "${target}/config.env"

printf 'DATABASE=postgres://user:pass@localhost/db\n' > "${target}/db.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a credentialed connection string"
fi

pass "secret-scan-diff.sh flags credential material and allows empty example assignments"
