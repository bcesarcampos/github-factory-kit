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

cat > "${home_dir}/.local/bin/agent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2026.12.23-045d656"
    exit 0
  fi
done
{
  echo "CURSOR_API_KEY=${CURSOR_API_KEY:+set}"
  echo "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:+set}"
  echo "OPENAI_API_KEY=${OPENAI_API_KEY:+set}"
  echo "CODEX_API_KEY=${CODEX_API_KEY:+set}"
  echo "GEMINI_API_KEY=${GEMINI_API_KEY:+set}"
  echo "GITHUB_TOKEN=${GITHUB_TOKEN:+set}"
} > "${TMPDIR}/agent-env.txt"
printf "%s\n" "$@" > "${TMPDIR}/agent-args.txt"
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
{
  echo "CURSOR_API_KEY=${CURSOR_API_KEY:+set}"
  echo "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:+set}"
  echo "OPENAI_API_KEY=${OPENAI_API_KEY:+set}"
  echo "CODEX_API_KEY=${CODEX_API_KEY:+set}"
  echo "GEMINI_API_KEY=${GEMINI_API_KEY:+set}"
  echo "GITHUB_TOKEN=${GITHUB_TOKEN:+set}"
} > "${TMPDIR}/agent-env.txt"
printf "%s\n" "$@" > "${TMPDIR}/agent-args.txt"
# Real Claude Code 2.1.352 treats values after --allowedTools/--disallowedTools/--tools
# as more flag values unless the prompt is separated with --.
seen_multi=0
saw_ddash=0
prompt=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --)
      saw_ddash=1
      shift
      prompt="${1:-}"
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
      prompt="$1"
      shift
      ;;
  esac
done
if [[ "${seen_multi}" -eq 1 && "${saw_ddash}" -eq 0 ]]; then
  echo "\"${prompt}\" was read as a value of --allowedTools, not as a prompt - put a prompt before --allowedTools, or after -- on its own" >&2
  exit 1
fi
if [[ -z "${prompt}" ]]; then
  echo "Claude fake did not receive a prompt." >&2
  exit 1
fi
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
{
  echo "CURSOR_API_KEY=${CURSOR_API_KEY:+set}"
  echo "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:+set}"
  echo "OPENAI_API_KEY=${OPENAI_API_KEY:+set}"
  echo "CODEX_API_KEY=${CODEX_API_KEY:+set}"
  echo "GEMINI_API_KEY=${GEMINI_API_KEY:+set}"
  echo "GITHUB_TOKEN=${GITHUB_TOKEN:+set}"
} > "${TMPDIR}/agent-env.txt"
printf "%s\n" "$@" > "${TMPDIR}/agent-args.txt"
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
cat <<'JSON'
{"type":"thread.started","thread_id":"codex-session"}
{"type":"turn.started"}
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
{
  echo "CURSOR_API_KEY=${CURSOR_API_KEY:+set}"
  echo "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:+set}"
  echo "OPENAI_API_KEY=${OPENAI_API_KEY:+set}"
  echo "CODEX_API_KEY=${CODEX_API_KEY:+set}"
  echo "GEMINI_API_KEY=${GEMINI_API_KEY:+set}"
  echo "GITHUB_TOKEN=${GITHUB_TOKEN:+set}"
  echo "AGY_CLI_DISABLE_AUTO_UPDATE=${AGY_CLI_DISABLE_AUTO_UPDATE:-}"
  echo "GOOGLE_GEMINI_BASE_URL=${GOOGLE_GEMINI_BASE_URL:-}"
} > "${TMPDIR}/agent-env.txt"
printf "%s\n" "$@" > "${TMPDIR}/agent-args.txt"
if [[ -f "${TMPDIR}/gemini-fake-fail" ]]; then
  cat <<'JSON'
{"conversation_id":"gemini-session","status":"ERROR","response":"","error":"gemini fake auth failed","usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0}}
JSON
  exit 1
fi
if [[ -f "${TMPDIR}/gemini-fake-denied" ]]; then
  echo 'agy: no output produced — a tool required the "command" permission that headless mode cannot prompt for, so it was auto-denied.' >&2
  cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4},"denied_actions":[{"action":"command","display_name":"Bash"}]}
JSON
  exit 0
fi
cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","duration_seconds":0.02,"usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4,"cache_read_tokens":0,"total_tokens":29}}
JSON
EOF
chmod +x "${home_dir}/.local/bin/agy"

# Provider selection: missing AGENT_PROVIDER defaults to cursor.
python3 - <<'PY' "${target}/.factory/factory.config"
from pathlib import Path
import sys
p = Path(sys.argv[1])
text = p.read_text()
text = "\n".join(line for line in text.splitlines() if not line.startswith("AGENT_PROVIDER=")) + "\n"
p.write_text(text)
PY
provider="$(
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  factory_resolve_provider
)"
[[ "${provider}" == "cursor" ]] || fail "missing AGENT_PROVIDER must default to cursor"

# Restore a complete config for later adapter runs.
install_kit_config() {
  cp "${ROOT}/template/.factory/factory.config" "${target}/.factory/factory.config"
}
install_kit_config

# Label override.
provider="$(
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  ISSUE_LABELS=$'factory\nagent:claude'
  export ISSUE_LABELS
  factory_resolve_provider
)"
[[ "${provider}" == "claude" ]] || fail "agent:claude must override the repo default"

provider="$(
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  ISSUE_LABELS=$'agent:codex'
  export ISSUE_LABELS
  factory_resolve_provider
)"
[[ "${provider}" == "codex" ]] || fail "agent:codex must override the repo default"

if (
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  ISSUE_LABELS=$'agent:claude\nagent:codex'
  export ISSUE_LABELS
  factory_resolve_provider
); then
  fail "multiple agent: labels must fail"
fi

provider="$(
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  ISSUE_LABELS=$'agent:gemini'
  export ISSUE_LABELS
  factory_resolve_provider
)"
[[ "${provider}" == "gemini" ]] || fail "agent:gemini must override the repo default"

if (
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  ISSUE_LABELS=$'agent:unknown'
  export ISSUE_LABELS
  factory_resolve_provider
); then
  fail "unknown agent: labels must fail"
fi

# authorize fails fast on invalid labels without calling GitHub.
auth_out="$(mktemp)"
if (
  cd "${target}"
  GITHUB_OUTPUT="${auth_out}"
  SENDER=owner
  OWNER=owner
  EVENT_NAME=workflow_dispatch
  DISPATCH_DRY_RUN=true
  DISPATCH_ISSUE=12
  ISSUE_LABELS=$'agent:claude\nagent:codex'
  export GITHUB_OUTPUT SENDER OWNER EVENT_NAME DISPATCH_DRY_RUN DISPATCH_ISSUE ISSUE_LABELS
  bash .factory/scripts/authorize.sh
); then
  fail "authorize must fail on multiple agent: labels"
fi
rm -f "${auth_out}"

# Cursor path: identical CLI flags, only CURSOR_API_KEY in the agent env.
printf 'cursor prompt\n' > "${dump_dir}/prompt.txt"
ORIG_HOME="${HOME}"
ORIG_PATH="${PATH}"
ORIG_TMPDIR="${TMPDIR:-}"
cd "${target}"
export HOME="${home_dir}"
export TMPDIR="${dump_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
export GITHUB_WORKSPACE="${target}"
export CURSOR_API_KEY="cursor-test-key"
export ANTHROPIC_API_KEY="should-not-leak"
export OPENAI_API_KEY="should-not-leak"
export GEMINI_API_KEY="should-not-leak"
export GITHUB_TOKEN="should-not-leak"
export CURSOR_CONFIG_DIR="${home_dir}/.cursor-config"
export FACTORY_AGENT_PROVIDER=cursor
bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/cursor.json"
grep -q 'CURSOR_API_KEY=set' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must receive CURSOR_API_KEY"
grep -q 'ANTHROPIC_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must not receive ANTHROPIC_API_KEY"
grep -q 'OPENAI_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must not receive OPENAI_API_KEY"
grep -q 'CODEX_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must not receive CODEX_API_KEY"
grep -q 'GEMINI_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must not receive GEMINI_API_KEY"
grep -q 'GITHUB_TOKEN=$' "${dump_dir}/agent-env.txt" || fail "Cursor adapter must not receive GITHUB_TOKEN"
grep -qx -- '-p' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep -p"
grep -qx -- '--trust' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep --trust"
grep -qx -- '--sandbox' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep --sandbox"
grep -qx -- 'disabled' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep sandbox disabled"
grep -qx -- '--output-format' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep --output-format"
grep -qx -- 'json' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep json output"
grep -qx -- '--model' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep --model"
grep -qx -- 'composer-2.5' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep FACTORY_MODEL"
grep -qx -- '--disable-project-configs' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must keep --disable-project-configs"
grep -qx -- '--disable-auto-update' "${dump_dir}/agent-args.txt" || fail "Cursor adapter must pass --disable-auto-update"
grep -qx -- '--force' "${dump_dir}/agent-args.txt" || fail "Cursor implement mode must keep --force"
jq -e '.provider == "cursor" and .model == "composer-2.5" and .session_id == "cursor-session" and .input_tokens == 11 and .output_tokens == 7 and .usage.input_tokens == 11' \
  "${dump_dir}/cursor.json" >/dev/null || fail "Cursor usage JSON must be normalized"

# Claude path: only ANTHROPIC_API_KEY, normalized usage.
unset CURSOR_API_KEY OPENAI_API_KEY GEMINI_API_KEY GITHUB_TOKEN || true
export ANTHROPIC_API_KEY="claude-test-key"
export FACTORY_AGENT_PROVIDER=claude
bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/claude.json"
grep -q 'ANTHROPIC_API_KEY=set' "${dump_dir}/agent-env.txt" || fail "Claude adapter must receive ANTHROPIC_API_KEY"
grep -q 'CURSOR_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Claude adapter must not receive CURSOR_API_KEY"
grep -q 'OPENAI_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Claude adapter must not receive OPENAI_API_KEY"
grep -q 'GEMINI_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Claude adapter must not receive GEMINI_API_KEY"
grep -qx -- '--bare' "${dump_dir}/agent-args.txt" || fail "Claude adapter must pass --bare"
grep -qx -- '-p' "${dump_dir}/agent-args.txt" || fail "Claude adapter must pass -p"
grep -qx -- '--output-format' "${dump_dir}/agent-args.txt" || fail "Claude adapter must pass --output-format"
grep -qx -- '--max-turns' "${dump_dir}/agent-args.txt" || fail "Claude adapter must bound --max-turns"
jq -e '.provider == "claude" and .model == "sonnet" and .session_id == "claude-session" and .input_tokens == 13 and .output_tokens == 8' \
  "${dump_dir}/claude.json" >/dev/null || fail "Claude usage JSON must be normalized"

# Codex path: only CODEX_API_KEY, normalized usage.
unset CURSOR_API_KEY ANTHROPIC_API_KEY OPENAI_API_KEY GEMINI_API_KEY GITHUB_TOKEN || true
export CODEX_API_KEY="codex-test-key"
export FACTORY_AGENT_PROVIDER=codex
bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/codex.json"
cp "${dump_dir}/agent-env.txt" "${dump_dir}/codex-env.txt"
cp "${dump_dir}/agent-args.txt" "${dump_dir}/codex-args.txt"

# Gemini path: only GEMINI_API_KEY, auto-update disabled, usage includes thinking tokens.
unset CURSOR_API_KEY ANTHROPIC_API_KEY OPENAI_API_KEY CODEX_API_KEY GITHUB_TOKEN || true
export GEMINI_API_KEY="gemini-test-key"
export GEMINI_CONFIG_DIR="${home_dir}/.gemini-config"
export FACTORY_AGENT_PROVIDER=gemini
export GOOGLE_GEMINI_BASE_URL="http://127.0.0.1:9"
bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${dump_dir}/gemini.json"
cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"
if [[ -n "${ORIG_TMPDIR}" ]]; then
  export TMPDIR="${ORIG_TMPDIR}"
else
  unset TMPDIR || true
fi
grep -q 'CODEX_API_KEY=set' "${dump_dir}/codex-env.txt" || fail "Codex adapter must receive CODEX_API_KEY"
grep -q 'OPENAI_API_KEY=$' "${dump_dir}/codex-env.txt" || fail "Codex adapter must not receive OPENAI_API_KEY"
grep -q 'CURSOR_API_KEY=$' "${dump_dir}/codex-env.txt" || fail "Codex adapter must not receive CURSOR_API_KEY"
grep -q 'GEMINI_API_KEY=$' "${dump_dir}/codex-env.txt" || fail "Codex adapter must not receive GEMINI_API_KEY"
grep -qx -- '--ask-for-approval' "${dump_dir}/codex-args.txt" || fail "Codex adapter must set approval never"
grep -qx -- 'never' "${dump_dir}/codex-args.txt" || fail "Codex adapter must set approval never"
grep -qx -- 'exec' "${dump_dir}/codex-args.txt" || fail "Codex adapter must use codex exec"
grep -qx -- '--sandbox' "${dump_dir}/codex-args.txt" || fail "Codex adapter must pass --sandbox"
grep -qx -- 'workspace-write' "${dump_dir}/codex-args.txt" || fail "Codex implement must use workspace-write"
grep -qx -- '--json' "${dump_dir}/codex-args.txt" || fail "Codex adapter must pass --json"
jq -e '.provider == "codex" and .model == "gpt-6.2-sol" and .session_id == "codex-session" and .input_tokens == 17 and .output_tokens == 9' \
  "${dump_dir}/codex.json" >/dev/null || fail "Codex usage JSON must be normalized"
grep -q 'GEMINI_API_KEY=set' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must receive GEMINI_API_KEY"
grep -q 'CURSOR_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must not receive CURSOR_API_KEY"
grep -q 'ANTHROPIC_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must not receive ANTHROPIC_API_KEY"
grep -q 'CODEX_API_KEY=$' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must not receive CODEX_API_KEY"
grep -q 'AGY_CLI_DISABLE_AUTO_UPDATE=true' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must disable Antigravity auto-update"
grep -q 'GOOGLE_GEMINI_BASE_URL=$' "${dump_dir}/agent-env.txt" || fail "Gemini adapter must not honour GOOGLE_GEMINI_BASE_URL"
grep -qx -- '--model' "${dump_dir}/agent-args.txt" || fail "Gemini adapter must pass --model"
grep -qx -- 'gemini-4-hydrogen' "${dump_dir}/agent-args.txt" || fail "Gemini adapter must keep GEMINI_MODEL"
grep -qx -- '--settings' "${dump_dir}/agent-args.txt" || fail "Gemini adapter must pass --settings"
if grep -qx -- '--dangerously-skip-permissions' "${dump_dir}/agent-args.txt"; then
  fail "Gemini adapter must not pass --dangerously-skip-permissions"
fi
jq -e '.provider == "gemini" and .model == "gemini-4-hydrogen" and .session_id == "gemini-session" and .input_tokens == 19 and .output_tokens == 6 and .thinking_tokens == 4' \
  "${dump_dir}/gemini.json" >/dev/null || fail "Gemini usage JSON must be normalized"

pass "provider selection, secret isolation, usage normalization, and the Cursor adapter contract"
