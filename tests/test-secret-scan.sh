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

printf 'GEMINI_API_KEY=not-a-real-value\n' > "${target}/gemini.env"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a non-empty GEMINI_API_KEY assignment"
fi
rm -f "${target}/gemini.env"

# Build a fake Google API key at runtime so the repository never stores a secret-shaped literal.
fake_google_key="AIza$(printf 'B%.0s' {1..35})"
printf 'key=%s\n' "${fake_google_key}" > "${target}/google-key.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a Google API key pattern"
fi
rm -f "${target}/google-key.txt"

printf '%s\n' "${fake_google_key}" > "${target}/bare-google-key.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a bare Google API key without a variable name"
fi
rm -f "${target}/bare-google-key.txt"

# Authorization keys issued by Google AI Studio since May 28, 2026 start with AQ.
fake_auth_key="AQ.Ab$(printf 'C%.0s' {1..50})"
printf 'key=%s\n' "${fake_auth_key}" > "${target}/google-auth-key.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a Google AI Studio authorization key"
fi
rm -f "${target}/google-auth-key.txt"

printf '%s\n' "${fake_auth_key}" > "${target}/bare-google-auth-key.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a bare authorization key without a variable name"
fi
rm -f "${target}/bare-google-auth-key.txt"

printf 'The AQ. prefix is documented, and FAQ.short is ordinary text.\n' > "${target}/prose.txt"
if ! (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should allow ordinary text that mentions AQ."
fi
rm -f "${target}/prose.txt"

printf 'A sentence can start with Questions about AQ. keys without a token.\n' > "${target}/sentence.txt"
if ! (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should allow a sentence that mentions AQ. without a key"
fi
rm -f "${target}/sentence.txt"

printf 'DATABASE=postgres://user:pass@localhost/db\n' > "${target}/db.txt"
if (cd "${target}" && bash .factory/scripts/secret-scan-diff.sh HEAD); then
  fail "secret scan should reject a credentialed connection string"
fi

pass "secret-scan-diff.sh flags credential material and allows empty example assignments"
