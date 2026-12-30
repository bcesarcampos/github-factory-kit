#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

home_dir="$(mktemp -d)"
cleanup_home() {
  rm -rf "${home_dir}"
}
trap cleanup_home EXIT

mkdir -p "${home_dir}/.local/bin" "${home_dir}/.cursor-config"

write_edit_fakes() {
  cat > "${home_dir}/.local/bin/agent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2026.12.23-045d656"
    exit 0
  fi
done
printf 'cursor edit\n' >> README.md
cat <<'JSON'
{"type":"result","subtype":"success","is_error":false,"duration_ms":12,"session_id":"cursor-session","result":"cursor-ok","usage":{"input_tokens":11,"output_tokens":7}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/agent"
  cp "${home_dir}/.local/bin/agent" "${home_dir}/.local/bin/cursor-agent"

  cat > "${home_dir}/.local/bin/claude" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2.1.352 (Claude Code fake)"
    exit 0
  fi
done
seen_multi=0
saw_ddash=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --)
      saw_ddash=1
      break
      ;;
    --allowedTools|--allowed-tools|--disallowedTools|--disallowed-tools|--tools)
      seen_multi=1
      shift
      while [[ $# -gt 0 && "$1" != -* ]]; do
        shift
      done
      ;;
    -*)
      shift
      if [[ $# -gt 0 && "$1" != -* ]]; then
        shift
      fi
      ;;
    *)
      shift
      ;;
  esac
done
if [[ "${seen_multi}" -eq 1 && "${saw_ddash}" -eq 0 ]]; then
  echo "prompt was read as a value of --allowedTools" >&2
  exit 1
fi
printf 'claude edit\n' >> README.md
cat <<'JSON'
{"type":"result","subtype":"success","is_error":false,"duration_ms":21,"session_id":"claude-session","result":"claude-ok","usage":{"input_tokens":13,"output_tokens":8}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/claude"

  cat > "${home_dir}/.local/bin/codex" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "codex-cli 0.180.0"
    exit 0
  fi
done
if [[ ! -t 0 ]]; then
  cat >/dev/null || true
fi
out=""
prev=""
for arg in "$@"; do
  if [[ "${prev}" == "--output-last-message" || "${prev}" == "-o" ]]; then
    out="${arg}"
  fi
  prev="${arg}"
done
if [[ -f "${TMPDIR}/codex-fake-two-round" ]]; then
  if grep -q 'codex round 1' README.md 2>/dev/null; then
    printf 'codex round 2\n' >> README.md
  else
    printf 'codex round 1\n' >> README.md
  fi
else
  printf 'codex edit\n' >> README.md
fi
if [[ -n "${out}" ]]; then
  printf "codex-ok\n" > "${out}"
fi
if [[ -f "${TMPDIR}/codex-fake-transient" ]]; then
  cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"error","message":"Reconnecting... 2/5"}
{"type":"turn.completed","usage":{"input_tokens":17,"output_tokens":9}}
JSON
  exit 0
fi
if [[ -f "${TMPDIR}/codex-fake-fail" ]]; then
  cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"turn.failed","error":{"message":"codex fake failed"}}
JSON
  exit 1
fi
cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"codex-ok"}}
{"type":"turn.completed","usage":{"input_tokens":17,"output_tokens":9}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/codex"

  cat > "${home_dir}/.local/bin/agy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "1.6.6"
    exit 0
  fi
done
printf 'gemini edit\n' >> README.md
cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","duration_seconds":0.02,"usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/agy"
}

prepare_repo() {
  local repo="$1"
  install_kit "${repo}"
  cat > "${repo}/.factory/verify.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ -f "${RUNNER_TEMP}/verify-require-round2" ]]; then
  grep -q 'codex round 2' README.md
  exit 0
fi
test -s README.md
EOF
  chmod +x "${repo}/.factory/verify.sh"
  git -C "${repo}" add .
  git -C "${repo}" commit -q -m "install kit"
}

run_rounds() {
  local repo="$1"
  local provider="$2"
  local runner_temp="$3"
  local base_sha
  base_sha="$(git -C "${repo}" rev-parse HEAD)"
  printf 'Implement a small README edit.\n' > "${runner_temp}/issue.md"
  (
    cd "${repo}"
    export HOME="${home_dir}"
    export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
    export RUNNER_TEMP="${runner_temp}"
    export TMPDIR="${runner_temp}"
    export GITHUB_WORKSPACE="${repo}"
    export FACTORY_AGENT_PROVIDER="${provider}"
    export CURSOR_CONFIG_DIR="${home_dir}/.cursor-config"
    export GEMINI_CONFIG_DIR="${home_dir}/.gemini-config"
    case "${provider}" in
      cursor) export CURSOR_API_KEY="cursor-test-key" ;;
      claude) export ANTHROPIC_API_KEY="claude-test-key" ;;
      codex) export CODEX_API_KEY="codex-test-key" ;;
      gemini) export GEMINI_API_KEY="gemini-test-key" ;;
    esac
    bash .factory/scripts/implement-rounds.sh 12 "${base_sha}" "${repo}/.factory/scripts" "${runner_temp}/issue.md"
  )
}

assert_meta() {
  local runner_temp="$1"
  local provider="$2"
  local model="$3"
  local input_tokens="$4"
  local output_tokens="$5"
  local rounds="$6"
  [[ -s "${runner_temp}/factory.patch" ]] || fail "${provider} factory.patch must be non-empty"
  jq -e \
    --arg provider "${provider}" \
    --arg model "${model}" \
    --argjson input_tokens "${input_tokens}" \
    --argjson output_tokens "${output_tokens}" \
    --argjson rounds "${rounds}" \
    '.provider == $provider and .model == $model and .input_tokens == $input_tokens and .output_tokens == $output_tokens and (.rounds | length) == $rounds' \
    "${runner_temp}/agent-meta.json" >/dev/null \
    || fail "${provider} agent-meta.json has the wrong provider, model, tokens, or round count"
}

write_edit_fakes

for provider in cursor claude codex gemini; do
  repo="$(make_temp_repo)"
  runner_temp="$(mktemp -d)"
  prepare_repo "${repo}"
  run_rounds "${repo}" "${provider}" "${runner_temp}" \
    || fail "implement-rounds.sh failed for ${provider}"
  case "${provider}" in
    cursor) assert_meta "${runner_temp}" cursor composer-2.5 11 7 1 ;;
    claude) assert_meta "${runner_temp}" claude sonnet 13 8 1 ;;
    codex) assert_meta "${runner_temp}" codex gpt-6.2-sol 17 9 1 ;;
    gemini) assert_meta "${runner_temp}" gemini gemini-4-hydrogen 19 6 1 ;;
  esac
  if [[ "${provider}" == "gemini" ]]; then
    jq -e '.thinking_tokens == 4' "${runner_temp}/agent-meta.json" >/dev/null \
      || fail "gemini agent-meta.json must keep reported thinking_tokens"
  else
    jq -e '.thinking_tokens == null' "${runner_temp}/agent-meta.json" >/dev/null \
      || fail "${provider} agent-meta.json must leave thinking_tokens null when the provider did not report it"
  fi
  rm -rf "${repo}" "${runner_temp}"
done

# Two-round Codex case: first verify fails, second passes.
repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}"
touch "${runner_temp}/codex-fake-two-round"
touch "${runner_temp}/verify-require-round2"
run_rounds "${repo}" codex "${runner_temp}" \
  || fail "two-round Codex implement-rounds.sh failed"
assert_meta "${runner_temp}" codex gpt-6.2-sol 34 18 2
rm -rf "${repo}" "${runner_temp}"

pass "implement-rounds.sh writes a patch and agent-meta.json for cursor, claude, codex, and gemini"
