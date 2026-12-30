#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
out_dir="$(mktemp -d)"
cleanup() {
  rm -rf "${target}" "${out_dir}"
}
trap cleanup EXIT

install_kit "${target}"
printf 'Implement a small README edit.\n' > "${out_dir}/issue.md"

write_prompt() {
  local provider="$1"
  local outfile="$2"
  (
    cd "${target}"
    export FACTORY_AGENT_PROVIDER="${provider}"
    bash .factory/scripts/write-prompt.sh 12 1 "${out_dir}/issue.md" "${outfile}"
  )
}

write_prompt cursor "${out_dir}/cursor.txt"
write_prompt claude "${out_dir}/claude.txt"
write_prompt codex "${out_dir}/codex.txt"
write_prompt gemini "${out_dir}/gemini.txt"

cmp -s "${out_dir}/cursor.txt" "${out_dir}/claude.txt" \
  || fail "Claude prompt must stay byte-identical to the Cursor prompt"
cmp -s "${out_dir}/cursor.txt" "${out_dir}/codex.txt" \
  || fail "Codex prompt must stay byte-identical to the Cursor prompt"
if grep -q 'only shell command allowed' "${out_dir}/cursor.txt"; then
  fail "Cursor prompt must not gain the Gemini shell-command constraint"
fi
grep -Fq "The only shell command allowed is \`bash .factory/verify.sh\`" "${out_dir}/gemini.txt" \
  || fail "Gemini prompt must allow only bash VERIFY_SCRIPT"
grep -q 'built-in file tools to list, search, read and edit files' "${out_dir}/gemini.txt" \
  || fail "Gemini prompt must tell the agent to use built-in file tools"

# Other providers must keep the previous prompt bytes. Rebuild the expected
# Cursor/Claude/Codex prompt from the current template rules.
{
  echo "You are the Factory implementation agent for issue #12."
  echo "Round: 1 of 2."
  echo
  echo "Hard constraints:"
  echo "- Edit files only. Do not commit, push, create branches, or open pull requests."
  echo "- Do not run git, gh, sudo, curl, wget, or ssh."
  echo "- Do not modify paths matching: ^(\.github/|\.factory/)"
  echo "- Do not read or write secrets, .env files, or API keys."
  echo "- Files must end with a newline."
  echo "- Keep the change limited to the issue scope."
  echo
  echo "Issue:"
  cat "${out_dir}/issue.md"
} > "${out_dir}/expected-other.txt"
cmp -s "${out_dir}/cursor.txt" "${out_dir}/expected-other.txt" \
  || fail "Non-Gemini prompts must stay byte-identical to the previous Factory prompt"

pass "write-prompt.sh adds the Gemini command constraint and leaves other providers unchanged"
