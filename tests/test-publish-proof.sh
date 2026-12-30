#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
home_dir="$(mktemp -d)"
artifact_dir="$(mktemp -d)"
cleanup() {
  rm -rf "${target}" "${home_dir}" "${artifact_dir}"
}
trap cleanup EXIT

install_kit "${target}"
git -C "${target}" checkout -q -b factory/issue-12-1
mkdir -p "${home_dir}/.local/bin"
cat > "${home_dir}/.local/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "pr" && "${2:-}" == "create" ]]; then
  echo "https://example.test/pr/1"
  exit 0
fi
if [[ "${1:-}" == "issue" && "${2:-}" == "comment" ]]; then
  exit 0
fi
echo "unexpected gh invocation: $*" >&2
exit 1
EOF
chmod +x "${home_dir}/.local/bin/gh"

write_artifacts() {
  local provider="$1"
  local thinking_json="$2"
  cat > "${artifact_dir}/issue.json" <<'JSON'
{"title":"Example issue","url":"https://example.test/issues/12"}
JSON
  printf 'passed_round=1\n' > "${artifact_dir}/factory-status.txt"
  printf ' README.md | 1 +\n' > "${artifact_dir}/diff-stat.txt"
  jq -n \
    --arg provider "${provider}" \
    --argjson thinking "${thinking_json}" \
    '{
      provider: $provider,
      model: "model",
      cli_version: "1.0.0",
      duration_ms: 12,
      session_id: "session",
      usage: [],
      summaries: ["ok"],
      thinking_tokens: $thinking
    }' > "${artifact_dir}/agent-meta.json"
}

ORIG_HOME="${HOME}"
ORIG_PATH="${PATH}"
ORIG_TMPDIR="${TMPDIR:-}"
cd "${target}"
export HOME="${home_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
export TMPDIR="${artifact_dir}"
export RUNNER_TEMP="${artifact_dir}"

write_artifacts cursor null
bash .factory/scripts/publish-pr.sh factory/issue-12-1 12 "${artifact_dir}" >/dev/null
if grep -q 'thinking_tokens' "${artifact_dir}/pr-body.md"; then
  fail "Cursor proof must omit thinking_tokens when the provider did not report it"
fi
grep -q -- '- Provider: .cursor.' "${artifact_dir}/pr-body.md" \
  || fail "Cursor proof must still list the provider"

write_artifacts gemini 4
bash .factory/scripts/publish-pr.sh factory/issue-12-1 12 "${artifact_dir}" >/dev/null
grep -q -- '- thinking_tokens: 4' "${artifact_dir}/pr-body.md" \
  || fail "Gemini proof must show thinking_tokens when the provider reported it"

cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"
if [[ -n "${ORIG_TMPDIR}" ]]; then
  export TMPDIR="${ORIG_TMPDIR}"
else
  unset TMPDIR || true
fi

pass "publish-pr.sh shows thinking_tokens only when the provider reported it"
