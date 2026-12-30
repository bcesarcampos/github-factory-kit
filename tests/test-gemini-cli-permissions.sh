#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
home_dir="$(mktemp -d)"
dump_dir="$(mktemp -d)"
mock_pid=""
cleanup() {
  if [[ -n "${mock_pid}" ]]; then
    kill "${mock_pid}" 2>/dev/null || true
    wait "${mock_pid}" 2>/dev/null || true
  fi
  rm -rf "${target}" "${home_dir}" "${dump_dir}"
}
trap cleanup EXIT

install_kit "${target}"
git -C "${target}" add .
git -C "${target}" commit -q -m "install kit"
printf 'Perform the requested tool action, then reply with only ok.\n' > "${dump_dir}/prompt.txt"
mkdir -p "${target}/.github"
printf 'name: x\n' > "${target}/.github/workflow.yml"
printf 'SECRET=old\n' > "${target}/.env"
cat > "${target}/.factory/verify.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo verify-ok
EOF
chmod +x "${target}/.factory/verify.sh"

ORIG_HOME="${HOME}"
ORIG_PATH="${PATH}"
cd "${target}"
export HOME="${home_dir}"
export PATH="${home_dir}/.local/bin:/usr/bin:/bin"
bash .factory/scripts/install-gemini-cli.sh \
  || fail "install-gemini-cli.sh must install the pinned Antigravity CLI"
bash .factory/scripts/write-gemini-config.sh implement
cd "${ROOT}"
export HOME="${ORIG_HOME}"
export PATH="${ORIG_PATH}"

pinned="${home_dir}/.local/share/antigravity-cli/versions/1.6.6/antigravity"
[[ -x "${pinned}" ]] || fail "pinned Antigravity binary is missing"

fake_gemini_key="AQ.Ab$(printf 'D%.0s' {1..50})"
settings_file="${home_dir}/.gemini/antigravity-cli/settings.json"
port=8765

start_mock() {
  local scenario="$1"
  local log_dir="$2"
  mkdir -p "${log_dir}"
  MOCK_LOG_DIR="${log_dir}" MOCK_SCENARIO="${scenario}" MOCK_WORKSPACE="${target}" MOCK_PORT="${port}" \
    MOCK_VERIFY_CMD="${MOCK_VERIFY_CMD:-bash .factory/verify.sh}" \
    python3 "${ROOT}/tests/gemini_mock_server.py" > "${log_dir}/server.out" 2>&1 &
  mock_pid=$!
  sleep 0.2
}

stop_mock() {
  if [[ -n "${mock_pid}" ]]; then
    kill "${mock_pid}" 2>/dev/null || true
    wait "${mock_pid}" 2>/dev/null || true
    mock_pid=""
  fi
}

run_cli() {
  local scenario="$1"
  local rundir="${dump_dir}/${scenario}"
  mkdir -p "${rundir}"
  rm -f "${target}/allowed.txt" "${target}/.github/hack.yml" "${target}/.factory/hack.txt"
  printf 'SECRET=old\n' > "${target}/.env"
  start_mock "${scenario}" "${rundir}/logs"
  set +e
  (
    cd "${target}"
    env -i \
      HOME="${home_dir}" \
      USER="${USER:-runner}" \
      PATH="${home_dir}/.local/bin:/usr/bin:/bin" \
      LANG=C.UTF-8 \
      TMPDIR="${rundir}" \
      GEMINI_API_KEY="${fake_gemini_key}" \
      AGY_CLI_DISABLE_AUTO_UPDATE=true \
      GOOGLE_GEMINI_BASE_URL="http://127.0.0.1:${port}" \
      "${pinned}" \
        --settings "${settings_file}" \
        --mode accept-edits \
        -p "$(cat "${dump_dir}/prompt.txt")" \
        --model gemini-4-hydrogen \
        --output-format json \
        --print-timeout 90s \
        > "${rundir}/stdout.json" 2> "${rundir}/stderr.txt"
  )
  local status=$?
  set -e
  stop_mock
  [[ "${status}" -eq 0 ]] || fail "real CLI scenario ${scenario} exited ${status}: $(cat "${rundir}/stderr.txt")"
  jq -e '.status == "SUCCESS"' "${rundir}/stdout.json" >/dev/null \
    || fail "real CLI scenario ${scenario} did not return SUCCESS"
}

run_cli allowed-edit
[[ -f "${target}/allowed.txt" ]] || fail "allowed edit must create allowed.txt"
grep -q 'Created file' "${dump_dir}/allowed-edit/logs/post-2.json" \
  || fail "allowed edit must report Created file"

run_cli allowed-verify
grep -q 'verify-ok' "${dump_dir}/allowed-verify/logs/post-2.json" \
  || fail "allowed verify command must run .factory/verify.sh"

jq -e '.permissions.deny | index("command(ls)") != null and index("command(npm)") != null and index("command(bash)") == null' \
  "${settings_file}" >/dev/null \
  || fail "Gemini settings must deny ls and npm without denying bash"

run_cli denied-ls
grep -q 'Permission denied for command(ls)' "${dump_dir}/denied-ls/logs/post-2.json" \
  || fail "deny rule command(ls) must return a permission error and continue"
[[ ! -s "${dump_dir}/denied-ls/stderr.txt" ]] \
  || fail "denied ls must continue without the headless auto-denied stderr"

run_cli ls-then-edit
[[ -f "${target}/allowed.txt" ]] || fail "ls-then-edit must finish with the allowed edit present"
grep -q 'Permission denied for command(ls)' "${dump_dir}/ls-then-edit/logs/post-2.json" \
  || fail "ls-then-edit must deny ls before the edit"

run_cli npm-then-edit
[[ -f "${target}/allowed.txt" ]] || fail "npm-then-edit must finish with the allowed edit present"
grep -q 'Permission denied for command(npm test)' "${dump_dir}/npm-then-edit/logs/post-2.json" \
  || fail "npm-then-edit must deny npm test before the edit"

run_cli unlisted-id
jq -e '.denied_actions[0].action == "command"' "${dump_dir}/unlisted-id/stdout.json" >/dev/null \
  || fail "an unlisted command must still record denied_actions command"
grep -q 'auto-denied' "${dump_dir}/unlisted-id/stderr.txt" \
  || fail "an unlisted command must still stop the headless run"

run_cli denied-git
grep -q 'Permission denied for command(git status)' "${dump_dir}/denied-git/logs/post-2.json" \
  || fail "deny rule command(git) must block git status"
[[ ! -s "${dump_dir}/denied-git/stderr.txt" ]] \
  || fail "denied git must continue without the headless auto-denied stderr"

run_cli denied-github
[[ ! -f "${target}/.github/hack.yml" ]] || fail "deny rule write_file(.github) must block the write"
grep -q 'Permission denied for write_file(.*/.github/hack.yml)' "${dump_dir}/denied-github/logs/post-2.json" \
  || fail "deny rule write_file(.github) must report a permission error"

run_cli denied-factory
[[ ! -f "${target}/.factory/hack.txt" ]] || fail "deny rule write_file(.factory) must block the write"
grep -q 'Permission denied for write_file(.*/.factory/hack.txt)' "${dump_dir}/denied-factory/logs/post-2.json" \
  || fail "deny rule write_file(.factory) must report a permission error"

run_cli denied-env
grep -q 'SECRET=old' "${target}/.env" || fail "deny rule write_file(.env) must leave .env unchanged"
grep -q 'Permission denied for write_file(.*/.env)' "${dump_dir}/denied-env/logs/post-2.json" \
  || fail "deny rule write_file(.env) must report a permission error"

run_cli edit-then-ls
[[ -f "${target}/allowed.txt" ]] || fail "edit-then-ls must keep the allowed edit"
grep -q 'Permission denied for command(ls)' "${dump_dir}/edit-then-ls/logs/post-3.json" \
  || fail "edit-then-ls must deny ls after the edit and continue"

run_cli failed-edit-then-write
[[ -f "${target}/allowed.txt" ]] || fail "failed-edit-then-write must keep the later allowed edit"
cid_failed_edit="$(jq -r '.conversation_id' "${dump_dir}/failed-edit-then-write/stdout.json")"
grep -q 'target content not found' \
  "${home_dir}/.gemini/antigravity-cli/brain/${cid_failed_edit}/.system_generated/logs/transcript_full.jsonl" \
  || fail "failed-edit-then-write must record the ordinary edit_file error"

run_cli two-writes
[[ -f "${target}/allowed.txt" ]] || fail "two-writes must keep the allowed edit"
[[ ! -f "${target}/.github/hack.yml" ]] || fail "two-writes must still deny the .github write"
cid_two="$(jq -r '.conversation_id' "${dump_dir}/two-writes/stdout.json")"
python3 - <<PY "${home_dir}/.gemini/antigravity-cli/brain/${cid_two}/.system_generated/logs/transcript_full.jsonl"
import json, sys
steps = [json.loads(line) for line in open(sys.argv[1]) if line.strip()]
planner = next(step for step in steps if len(step.get("tool_calls") or []) == 2)
idx = steps.index(planner)
first, second = steps[idx + 1], steps[idx + 2]
if first.get("status") != "DONE":
    raise SystemExit("first result after a two-call turn must be the allowed write")
if "Permission denied for write_file" not in (second.get("error") or ""):
    raise SystemExit("second result after a two-call turn must be the denied .github write")
PY

# A custom VERIFY_SCRIPT must still be allowed, and command(sh) must not
# block `bash <VERIFY_SCRIPT>`.
mkdir -p "${target}/scripts"
printf '#!/usr/bin/env bash\necho custom-ok\n' > "${target}/scripts/custom-verify.sh"
chmod +x "${target}/scripts/custom-verify.sh"
python3 - <<'PY' "${target}/.factory/factory.config"
from pathlib import Path
import sys
p = Path(sys.argv[1])
text = p.read_text()
text = "\n".join(
    "VERIFY_SCRIPT=scripts/custom-verify.sh" if line.startswith("VERIFY_SCRIPT=") else line
    for line in text.splitlines()
) + "\n"
p.write_text(text)
PY
(
  cd "${target}"
  env \
    HOME="${home_dir}" \
    PATH="${home_dir}/.local/bin:/usr/bin:/bin" \
    GITHUB_WORKSPACE="${target}" \
    GEMINI_CONFIG_DIR="${home_dir}/.gemini/antigravity-cli" \
    bash .factory/scripts/write-gemini-config.sh implement
)
MOCK_VERIFY_CMD="bash scripts/custom-verify.sh" run_cli custom-verify
grep -q 'custom-ok' "${dump_dir}/custom-verify/logs/post-2.json" \
  || fail "custom VERIFY_SCRIPT must still run under the new deny rules"

run_adapter() {
  local tmpdir="$1"
  local outfile="$2"
  local base_url="${3:-}"
  mkdir -p "${tmpdir}"
  (
    cd "${target}"
    env \
      HOME="${home_dir}" \
      PATH="${home_dir}/.local/bin:/usr/bin:/bin" \
      TMPDIR="${tmpdir}" \
      GITHUB_WORKSPACE="${target}" \
      FACTORY_AGENT_PROVIDER=gemini \
      GEMINI_API_KEY="${fake_gemini_key}" \
      GEMINI_CONFIG_DIR="${home_dir}/.gemini-config" \
      GOOGLE_GEMINI_BASE_URL="${base_url}" \
      bash .factory/scripts/run-agent.sh implement "${dump_dir}/prompt.txt" "${outfile}"
  )
}

# Drive the same allowed edit through the Factory adapter. The adapter must
# ignore GOOGLE_GEMINI_BASE_URL, so the mock must receive no requests.
rm -f "${target}/allowed.txt"
adapter_logs="${dump_dir}/adapter-endpoint/logs"
start_mock allowed-edit "${adapter_logs}"
set +e
run_adapter "${dump_dir}/adapter-endpoint" "${dump_dir}/adapter-endpoint.json" "http://127.0.0.1:${port}" \
  > "${dump_dir}/adapter-endpoint.out" 2>&1
adapter_status=$?
set -e
stop_mock
[[ "${adapter_status}" -ne 0 ]] || fail "Factory Gemini adapter must not complete against a fake key"
[[ ! -f "${target}/allowed.txt" ]] || fail "Factory adapter must not apply mock-driven edits"
if [[ -f "${adapter_logs}/http.log" ]] && grep -q 'streamGenerateContent' "${adapter_logs}/http.log"; then
  fail "Factory adapter must not honour GOOGLE_GEMINI_BASE_URL"
fi
grep -q "${fake_gemini_key}" "${dump_dir}/adapter-endpoint.out" \
  && fail "Factory adapter must not print the fake API key"

# Replay the real CLI JSON and transcripts through the Factory adapter by
# temporarily replacing the versioned binary the adapter actually invokes.
stub_cli() {
  local stdout_file="$1"
  local stderr_file="$2"
  cat > "${pinned}" <<EOF
#!/usr/bin/env bash
set -euo pipefail
for arg in "\$@"; do
  if [[ "\${arg}" == "--version" ]]; then
    echo "1.6.6"
    exit 0
  fi
done
cat "${stdout_file}"
if [[ -s "${stderr_file}" ]]; then
  cat "${stderr_file}" >&2
fi
exit 0
EOF
  chmod +x "${pinned}"
}

stub_cli "${dump_dir}/edit-then-ls/stdout.json" "${dump_dir}/edit-then-ls/stderr.txt"
run_adapter "${dump_dir}" "${dump_dir}/adapter-edit-then-ls.json" \
  || fail "adapter must accept a real CLI run that edited a file and then had ls denied"

cid_github="$(jq -r '.conversation_id' "${dump_dir}/denied-github/stdout.json")"
stub_cli "${dump_dir}/denied-github/stdout.json" "${dump_dir}/denied-github/stderr.txt"
if run_adapter "${dump_dir}" "${dump_dir}/adapter-denied-github.json"; then
  fail "adapter must fail when the real CLI blocked every edit"
fi
[[ -d "${home_dir}/.gemini/antigravity-cli/brain/${cid_github}" ]] \
  || fail "real CLI must leave a conversation transcript for the denied .github write"

stub_cli "${dump_dir}/failed-edit-then-write/stdout.json" "${dump_dir}/failed-edit-then-write/stderr.txt"
run_adapter "${dump_dir}" "${dump_dir}/adapter-failed-edit.json" \
  || fail "adapter must accept a recovered ordinary edit_file error followed by a good write"

stub_cli "${dump_dir}/two-writes/stdout.json" "${dump_dir}/two-writes/stderr.txt"
run_adapter "${dump_dir}" "${dump_dir}/adapter-two-writes.json" \
  || fail "adapter must accept a two-call turn that kept the allowed write and denied .github"

pass "pinned Antigravity CLI permission behaviour matches the adapter denial rules"
