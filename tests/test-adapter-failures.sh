#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
home_dir="$(mktemp -d)"
dump_dir="$(mktemp -d)"
cleanup() {
  rm -rf "${target}" "${home_dir}" "${dump_dir}"
}
trap cleanup EXIT

install_kit "${target}"
git -C "${target}" add .
git -C "${target}" commit -q -m "install kit"
mkdir -p "${home_dir}/.local/bin"
printf 'adapter prompt\n' > "${dump_dir}/prompt.txt"

cat > "${home_dir}/.local/bin/claude" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2.1.352 (Claude Code fake)"
    exit 0
  fi
done
if [[ -f "${TMPDIR}/claude-fake-fail" ]]; then
  cat <<'JSON'
{"type":"result","subtype":"error","is_error":true,"result":"claude fake auth failed"}
JSON
  exit 1
fi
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
if [[ -n "${out}" ]]; then
  printf "codex-ok\n" > "${out}"
fi
if [[ -f "${TMPDIR}/codex-fake-transient" ]]; then
  cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"error","message":"Reconnecting... 2/5"}
{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"codex-ok"}}
{"type":"turn.completed","usage":{"input_tokens":17,"output_tokens":9}}
JSON
  exit 0
fi
if [[ -f "${TMPDIR}/codex-fake-fail" ]]; then
  cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"error","message":"codex fake failed"}
{"type":"turn.failed","error":{"message":"codex fake failed"}}
JSON
  exit 1
fi
if [[ -f "${TMPDIR}/codex-fake-no-complete" ]]; then
  cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"codex-ok"}}
JSON
  exit 0
fi
cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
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
if [[ -f "${TMPDIR}/gemini-fake-fail" ]]; then
  echo "gemini fake auth failed" >&2
  cat <<'JSON'
{"conversation_id":"gemini-session","status":"ERROR","response":"","error":"gemini fake auth failed","usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0}}
JSON
  exit 1
fi
if [[ -f "${TMPDIR}/gemini-fake-denied" ]]; then
  echo "tool call denied by permission rule" >&2
  cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4}}
JSON
  exit 0
fi
if [[ -f "${TMPDIR}/gemini-fake-nonsuccess" ]]; then
  cat <<'JSON'
{"conversation_id":"gemini-session","status":"CANCELED","response":"","error":"canceled","usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0}}
JSON
  exit 0
fi
cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4}}
JSON
EOF
chmod +x "${home_dir}/.local/bin/agy"

ORIG_HOME="${HOME}"
ORIG_PATH="${PATH}"
ORIG_TMPDIR="${TMPDIR:-}"
cd "${target}"
export HOME="${home_dir}"
export TMPDIR="${dump_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
export GITHUB_WORKSPACE="${target}"

# Transient Codex reconnect error followed by turn.completed must succeed.
export FACTORY_AGENT_PROVIDER=codex
export CODEX_API_KEY="codex-test-key"
touch "${dump_dir}/codex-fake-transient"
bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/codex-transient.json" \
  || fail "Codex adapter must ignore a transient error event followed by turn.completed"
jq -e '.provider == "codex" and .session_id == "codex-session"' "${dump_dir}/codex-transient.json" >/dev/null \
  || fail "transient Codex run must still write normalized usage JSON"
rm -f "${dump_dir}/codex-fake-transient"

# Codex non-zero exit must print error fields and fail.
touch "${dump_dir}/codex-fake-fail"
set +e
codex_fail_out="$(bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/codex-fail.json" 2>&1)"
codex_fail_status=$?
set -e
[[ "${codex_fail_status}" -ne 0 ]] || fail "Codex adapter must fail when the CLI exits non-zero"
printf '%s\n' "${codex_fail_out}" | grep -q 'turn.failed\|codex fake failed' \
  || fail "Codex adapter must print turn.failed or error event fields"
printf '%s\n' "${codex_fail_out}" | grep -q 'codex-test-key' \
  && fail "Codex adapter must not print the API key"
rm -f "${dump_dir}/codex-fake-fail"

# Codex success without turn.completed must fail.
touch "${dump_dir}/codex-fake-no-complete"
if bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/codex-incomplete.json" >/dev/null 2>&1; then
  fail "Codex adapter must fail when no turn.completed event is present"
fi
rm -f "${dump_dir}/codex-fake-no-complete"

# Claude non-zero exit must print error fields and fail.
unset CODEX_API_KEY
export FACTORY_AGENT_PROVIDER=claude
export ANTHROPIC_API_KEY="claude-test-key"
touch "${dump_dir}/claude-fake-fail"
set +e
claude_fail_out="$(bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/claude-fail.json" 2>&1)"
claude_fail_status=$?
set -e
[[ "${claude_fail_status}" -ne 0 ]] || fail "Claude adapter must fail when the CLI exits non-zero"
printf '%s\n' "${claude_fail_out}" | grep -q 'claude fake auth failed' \
  || fail "Claude adapter must print result from the raw error JSON"
printf '%s\n' "${claude_fail_out}" | grep -q 'claude-test-key' \
  && fail "Claude adapter must not print the API key"

# Gemini non-SUCCESS and silent permission denial must fail the round.
unset ANTHROPIC_API_KEY
export FACTORY_AGENT_PROVIDER=gemini
export GEMINI_API_KEY="gemini-test-key"
export GEMINI_CONFIG_DIR="${home_dir}/.gemini-config"
touch "${dump_dir}/gemini-fake-fail"
set +e
gemini_fail_out="$(bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/gemini-fail.json" 2>&1)"
gemini_fail_status=$?
set -e
[[ "${gemini_fail_status}" -ne 0 ]] || fail "Gemini adapter must fail when the CLI exits non-zero"
printf '%s\n' "${gemini_fail_out}" | grep -q 'gemini fake auth failed' \
  || fail "Gemini adapter must print the CLI error"
printf '%s\n' "${gemini_fail_out}" | grep -q 'gemini-test-key' \
  && fail "Gemini adapter must not print the API key"
rm -f "${dump_dir}/gemini-fake-fail"

touch "${dump_dir}/gemini-fake-nonsuccess"
if bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/gemini-nonsuccess.json" >/dev/null 2>&1; then
  fail "Gemini adapter must fail when status is not SUCCESS"
fi
rm -f "${dump_dir}/gemini-fake-nonsuccess"

touch "${dump_dir}/gemini-fake-denied"
if bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/gemini-denied.json" >/dev/null 2>&1; then
  fail "Gemini adapter must fail when a tool action was denied"
fi
rm -f "${dump_dir}/gemini-fake-denied"

cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"
if [[ -n "${ORIG_TMPDIR}" ]]; then
  export TMPDIR="${ORIG_TMPDIR}"
else
  unset TMPDIR || true
fi

pass "adapter failure output and transient Codex reconnect handling"
