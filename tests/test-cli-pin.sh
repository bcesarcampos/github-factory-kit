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
mkdir -p "${home_dir}/.local/bin" "${home_dir}/.cursor-config"
printf 'pin prompt\n' > "${dump_dir}/prompt.txt"

write_fakes() {
  local cursor_version="$1"
  local claude_version="$2"
  local codex_version="$3"
  local gemini_version="${4:-1.6.6}"

  cat > "${home_dir}/.local/bin/agent" <<EOF
#!/usr/bin/env bash
set -euo pipefail
for arg in "\$@"; do
  if [[ "\${arg}" == "--version" ]]; then
    echo "${cursor_version}"
    exit 0
  fi
done
printf "%s\n" "\$@" > "\${TMPDIR}/agent-args.txt"
{
  echo "DISABLE_AUTOUPDATER=\${DISABLE_AUTOUPDATER:-}"
  echo "DISABLE_UPDATES=\${DISABLE_UPDATES:-}"
} > "\${TMPDIR}/agent-env.txt"
cat <<'JSON'
{"type":"result","subtype":"success","is_error":false,"duration_ms":12,"session_id":"cursor-session","result":"cursor-ok","usage":{"input_tokens":11,"output_tokens":7}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/agent"
  cp "${home_dir}/.local/bin/agent" "${home_dir}/.local/bin/cursor-agent"

  cat > "${home_dir}/.local/bin/claude" <<EOF
#!/usr/bin/env bash
set -euo pipefail
for arg in "\$@"; do
  if [[ "\${arg}" == "--version" ]]; then
    echo "${claude_version}"
    exit 0
  fi
done
printf "%s\n" "\$@" > "\${TMPDIR}/agent-args.txt"
{
  echo "DISABLE_AUTOUPDATER=\${DISABLE_AUTOUPDATER:-}"
  echo "DISABLE_UPDATES=\${DISABLE_UPDATES:-}"
} > "\${TMPDIR}/agent-env.txt"
cat <<'JSON'
{"type":"result","subtype":"success","is_error":false,"duration_ms":21,"session_id":"claude-session","result":"claude-ok","usage":{"input_tokens":13,"output_tokens":8}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/claude"

  cat > "${home_dir}/.local/bin/codex" <<EOF
#!/usr/bin/env bash
set -euo pipefail
for arg in "\$@"; do
  if [[ "\${arg}" == "--version" ]]; then
    echo "${codex_version}"
    exit 0
  fi
done
printf "%s\n" "\$@" > "\${TMPDIR}/agent-args.txt"
if [[ ! -t 0 ]]; then
  cat >/dev/null || true
fi
out=""
prev=""
for arg in "\$@"; do
  if [[ "\${prev}" == "--output-last-message" || "\${prev}" == "-o" ]]; then
    out="\${arg}"
  fi
  prev="\${arg}"
done
if [[ -n "\${out}" ]]; then
  printf "codex-ok\n" > "\${out}"
fi
cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"codex-ok"}}
{"type":"turn.completed","usage":{"input_tokens":17,"output_tokens":9}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/codex"

  cat > "${home_dir}/.local/bin/agy" <<EOF
#!/usr/bin/env bash
set -euo pipefail
for arg in "\$@"; do
  if [[ "\${arg}" == "--version" ]]; then
    echo "${gemini_version}"
    exit 0
  fi
done
printf "%s\n" "\$@" > "\${TMPDIR}/agent-args.txt"
{
  echo "AGY_CLI_DISABLE_AUTO_UPDATE=\${AGY_CLI_DISABLE_AUTO_UPDATE:-}"
} > "\${TMPDIR}/agent-env.txt"
cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/agy"
}

run_adapter() {
  local provider="$1"
  local output="$2"
  (
    cd "${target}"
    export HOME="${home_dir}"
    export TMPDIR="${dump_dir}"
    export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
    export GITHUB_WORKSPACE="${target}"
    export CURSOR_CONFIG_DIR="${home_dir}/.cursor-config"
    export FACTORY_AGENT_PROVIDER="${provider}"
    unset CURSOR_API_KEY ANTHROPIC_API_KEY OPENAI_API_KEY CODEX_API_KEY GEMINI_API_KEY GITHUB_TOKEN || true
    export GEMINI_CONFIG_DIR="${home_dir}/.gemini-config"
    case "${provider}" in
      cursor) export CURSOR_API_KEY="cursor-test-key" ;;
      claude) export ANTHROPIC_API_KEY="claude-test-key" ;;
      codex) export CODEX_API_KEY="codex-test-key" ;;
      gemini) export GEMINI_API_KEY="gemini-test-key" ;;
    esac
    bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${output}"
  )
}

# Matching pins must run, keep auto-update off, and record the pin.
write_fakes "2026.12.23-045d656" "2.1.352 (Claude Code fake)" "codex-cli 0.180.0"
rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/agent-env.txt" "${dump_dir}/cursor.json"
run_adapter cursor "${dump_dir}/cursor.json" \
  || fail "Cursor adapter must accept the configured CLI pin"
grep -qx -- '--disable-auto-update' "${dump_dir}/agent-args.txt" \
  || fail "Cursor adapter must pass --disable-auto-update"
jq -e '.cli_version == "2026.12.23-045d656"' "${dump_dir}/cursor.json" >/dev/null \
  || fail "Cursor adapter must record the pinned CLI version"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/agent-env.txt" "${dump_dir}/claude.json"
run_adapter claude "${dump_dir}/claude.json" \
  || fail "Claude adapter must accept the configured CLI pin"
grep -q 'DISABLE_AUTOUPDATER=1' "${dump_dir}/agent-env.txt" \
  || fail "Claude adapter must set DISABLE_AUTOUPDATER=1"
grep -q 'DISABLE_UPDATES=1' "${dump_dir}/agent-env.txt" \
  || fail "Claude adapter must set DISABLE_UPDATES=1"
jq -e '.cli_version | test("2\\.1\\.352")' "${dump_dir}/claude.json" >/dev/null \
  || fail "Claude adapter must record the pinned CLI version"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/codex.json"
run_adapter codex "${dump_dir}/codex.json" \
  || fail "Codex adapter must accept the configured CLI pin"
grep -qx -- 'check_for_update_on_startup=false' "${dump_dir}/agent-args.txt" \
  || fail "Codex adapter must disable the startup update check"
jq -e '.cli_version | test("0\\.180\\.0")' "${dump_dir}/codex.json" >/dev/null \
  || fail "Codex adapter must record the pinned CLI version"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/agent-env.txt" "${dump_dir}/gemini.json"
run_adapter gemini "${dump_dir}/gemini.json" \
  || fail "Gemini adapter must accept the configured CLI pin"
grep -q 'AGY_CLI_DISABLE_AUTO_UPDATE=true' "${dump_dir}/agent-env.txt" \
  || fail "Gemini adapter must set AGY_CLI_DISABLE_AUTO_UPDATE=true"
jq -e '.cli_version == "1.6.6"' "${dump_dir}/gemini.json" >/dev/null \
  || fail "Gemini adapter must record the pinned CLI version"

# A version that differs from the pin must fail before the agent starts.
write_fakes "2026.12.29-c9d2c23" "2.1.358 (Claude Code fake)" "codex-cli 0.181.0" "1.6.7"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/cursor-mismatch.json"
set +e
cursor_mismatch_out="$(run_adapter cursor "${dump_dir}/cursor-mismatch.json" 2>&1)"
cursor_mismatch_status=$?
set -e
[[ "${cursor_mismatch_status}" -ne 0 ]] \
  || fail "Cursor adapter must fail when the CLI version differs from CURSOR_CLI_VERSION"
printf '%s\n' "${cursor_mismatch_out}" | grep -q '2026.12.23-045d656' \
  || fail "Cursor mismatch error must name the configured pin"
printf '%s\n' "${cursor_mismatch_out}" | grep -q '2026.12.29-c9d2c23' \
  || fail "Cursor mismatch error must name the version about to run"
[[ ! -f "${dump_dir}/agent-args.txt" ]] \
  || fail "Cursor adapter must not start the agent after a version mismatch"
[[ ! -f "${dump_dir}/cursor-mismatch.json" ]] \
  || fail "Cursor adapter must not write usage JSON after a version mismatch"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/claude-mismatch.json"
set +e
claude_mismatch_out="$(run_adapter claude "${dump_dir}/claude-mismatch.json" 2>&1)"
claude_mismatch_status=$?
set -e
[[ "${claude_mismatch_status}" -ne 0 ]] \
  || fail "Claude adapter must fail when the CLI version differs from CLAUDE_CLI_VERSION"
printf '%s\n' "${claude_mismatch_out}" | grep -q '2.1.352' \
  || fail "Claude mismatch error must name the configured pin"
printf '%s\n' "${claude_mismatch_out}" | grep -q '2.1.358' \
  || fail "Claude mismatch error must name the version about to run"
[[ ! -f "${dump_dir}/agent-args.txt" ]] \
  || fail "Claude adapter must not start the agent after a version mismatch"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/codex-mismatch.json"
set +e
codex_mismatch_out="$(run_adapter codex "${dump_dir}/codex-mismatch.json" 2>&1)"
codex_mismatch_status=$?
set -e
[[ "${codex_mismatch_status}" -ne 0 ]] \
  || fail "Codex adapter must fail when the CLI version differs from CODEX_CLI_VERSION"
printf '%s\n' "${codex_mismatch_out}" | grep -q '0.180.0' \
  || fail "Codex mismatch error must name the configured pin"
printf '%s\n' "${codex_mismatch_out}" | grep -q '0.181.0' \
  || fail "Codex mismatch error must name the version about to run"
[[ ! -f "${dump_dir}/agent-args.txt" ]] \
  || fail "Codex adapter must not start the agent after a version mismatch"

rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/gemini-mismatch.json"
set +e
gemini_mismatch_out="$(run_adapter gemini "${dump_dir}/gemini-mismatch.json" 2>&1)"
gemini_mismatch_status=$?
set -e
[[ "${gemini_mismatch_status}" -ne 0 ]] \
  || fail "Gemini adapter must fail when the CLI version differs from GEMINI_CLI_VERSION"
printf '%s\n' "${gemini_mismatch_out}" | grep -q '1.6.6' \
  || fail "Gemini mismatch error must name the configured pin"
printf '%s\n' "${gemini_mismatch_out}" | grep -q '1.6.7' \
  || fail "Gemini mismatch error must name the version about to run"
[[ ! -f "${dump_dir}/agent-args.txt" ]] \
  || fail "Gemini adapter must not start the agent after a version mismatch"

# If the PATH launcher was retargeted, still run the checksum-verified install path.
write_fakes "2026.12.29-c9d2c23" "2.1.352 (Claude Code fake)" "codex-cli 0.180.0"
mkdir -p "${home_dir}/.local/share/cursor-agent/versions/2026.12.23-045d656"
cat > "${home_dir}/.local/share/cursor-agent/versions/2026.12.23-045d656/cursor-agent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2026.12.23-045d656"
    exit 0
  fi
done
printf "pinned-cursor\n" > "${TMPDIR}/cursor-bin.txt"
printf "%s\n" "$@" > "${TMPDIR}/agent-args.txt"
cat <<'JSON'
{"type":"result","subtype":"success","is_error":false,"duration_ms":12,"session_id":"cursor-session","result":"cursor-ok","usage":{"input_tokens":11,"output_tokens":7}}
JSON
EOF
chmod +x "${home_dir}/.local/share/cursor-agent/versions/2026.12.23-045d656/cursor-agent"
rm -f "${dump_dir}/agent-args.txt" "${dump_dir}/cursor-bin.txt" "${dump_dir}/cursor-pinned.json"
run_adapter cursor "${dump_dir}/cursor-pinned.json" \
  || fail "Cursor adapter must run the pinned install path when PATH reports another version"
grep -qx 'pinned-cursor' "${dump_dir}/cursor-bin.txt" \
  || fail "Cursor adapter must invoke the versioned install path, not a retargeted PATH launcher"
jq -e '.cli_version == "2026.12.23-045d656"' "${dump_dir}/cursor-pinned.json" >/dev/null \
  || fail "Cursor adapter must record the pinned install version"

pass "CLI pin checks fail closed and auto-update stays disabled"
