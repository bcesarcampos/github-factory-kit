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

write_fakes() {
  cat > "${home_dir}/.local/bin/agent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [[ "${arg}" == "--version" ]]; then
    echo "2026.12.23-045d656"
    exit 0
  fi
done
# shellcheck disable=SC1091
source "${TMPDIR}/fake-agent-edit.sh"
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
# shellcheck disable=SC1091
source "${TMPDIR}/fake-agent-edit.sh"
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
# shellcheck disable=SC1091
source "${TMPDIR}/fake-agent-edit.sh"
if [[ -n "${out}" ]]; then
  printf "codex-ok\n" > "${out}"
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
# shellcheck disable=SC1091
source "${TMPDIR}/fake-agent-edit.sh"
cat <<'JSON'
{"conversation_id":"gemini-session","status":"SUCCESS","response":"gemini-ok","duration_seconds":0.02,"usage":{"input_tokens":19,"output_tokens":6,"thinking_tokens":4}}
JSON
EOF
  chmod +x "${home_dir}/.local/bin/agy"
}

write_edit_script() {
  local runner_temp="$1"
  cat > "${runner_temp}/fake-agent-edit.sh" <<'EOF'
# Shared fake-agent edits for retry-round tests. Sourced, not executed.
round_file="${TMPDIR}/agent-call-count"
round=1
if [[ -f "${round_file}" ]]; then
  round="$(cat "${round_file}")"
  round=$((round + 1))
fi
printf '%s\n' "${round}" > "${round_file}"

scenario="ok"
if [[ -f "${TMPDIR}/scenario" ]]; then
  scenario="$(cat "${TMPDIR}/scenario")"
fi

case "${scenario}" in
  protected-retry)
    printf 'agent edit\n' >> README.md
    if [[ "${round}" -eq 1 ]]; then
      mkdir -p .github
      printf 'protected edit\n' > .github/oops.txt
    else
      rm -f .github/oops.txt
    fi
    ;;
  protected-persist)
    printf 'agent edit\n' >> README.md
    mkdir -p .github
    printf 'protected edit\n' > .github/oops.txt
    ;;
  newline-repair)
    printf 'agent edit\n' >> README.md
    printf 'missing newline' > "my notes.txt"
    printf 'a\0b' > newblob.bin
    ln -sfn legacy.txt alias-legacy.txt
    : > empty.txt
    ;;
  newline-retry)
    printf 'agent edit\n' >> README.md
    if [[ "${round}" -eq 1 ]]; then
      printf 'still missing newline' > leftover.txt
      chmod a-w leftover.txt
    else
      chmod u+w leftover.txt 2>/dev/null || true
      printf 'still missing newline\n' > leftover.txt
    fi
    ;;
  huge-log|compiler-error|ok)
    printf 'agent edit\n' >> README.md
    ;;
  *)
    echo "unknown fake-agent scenario: ${scenario}" >&2
    exit 1
    ;;
esac
EOF
}

prepare_repo() {
  local repo="$1"
  local verify_mode="${2:-pass}"
  install_kit "${repo}"

  printf 'legacy without newline' > "${repo}/legacy.txt"
  printf 'a\0b' > "${repo}/blob.bin"
  ln -sfn README.md "${repo}/alias-readme.txt"
  : > "${repo}/empty.txt"

  case "${verify_mode}" in
    pass)
      cat > "${repo}/.factory/verify.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
test -s README.md
echo "VERIFY-PASS-MARKER"
EOF
      ;;
    huge-fail-once)
      cat > "${repo}/.factory/verify.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ ! -f "${RUNNER_TEMP}/verify-seen" ]]; then
  touch "${RUNNER_TEMP}/verify-seen"
  i=1
  while [[ "${i}" -le 5000 ]]; do
    printf 'verify-line-%s-padding-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\n' "${i}"
    i=$((i + 1))
  done
  echo "UNIQUE-END-MARKER-VERIFY-FAILED"
  exit 1
fi
test -s README.md
echo "VERIFY-PASS-MARKER"
EOF
      ;;
    compiler-error-once)
      cat > "${repo}/.factory/verify.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ ! -f "${RUNNER_TEMP}/verify-seen" ]]; then
  touch "${RUNNER_TEMP}/verify-seen"
  i=1
  while [[ "${i}" -le 200 ]]; do
    printf 'padding-before-error-%s-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\n' "${i}"
    i=$((i + 1))
  done
  echo "Foo.swift:12:5: error: cannot find 'bar' in scope"
  echo "Foo.swift:12:5: ERROR: cannot find 'bar' in scope"
  echo "Foo.swift:12:5: error: cannot find 'bar' in scope"
  i=1
  while [[ "${i}" -le 4000 ]]; do
    printf 'CompileSwift normal arm64 /tmp/VeryLongCompilerCommandLine-%s-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\n' "${i}"
    i=$((i + 1))
  done
  echo "UNIQUE-END-MARKER-COMPILER-FAILED"
  exit 1
fi
test -s README.md
echo "VERIFY-PASS-MARKER"
EOF
      ;;
    *)
      fail "unknown verify mode: ${verify_mode}"
      ;;
  esac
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

write_fakes

# Guard failure in round 1 with a passing verify must start round 2, and the
# retry prompt must contain the guard message. Cover protected paths and a
# leftover newline failure that repair is not allowed to rewrite.
for provider in cursor claude codex gemini; do
  repo="$(make_temp_repo)"
  runner_temp="$(mktemp -d)"
  prepare_repo "${repo}" pass
  write_edit_script "${runner_temp}"
  printf 'protected-retry\n' > "${runner_temp}/scenario"
  if ! run_rounds "${repo}" "${provider}" "${runner_temp}"; then
    fail "${provider}: protected-path failure in round 1 should retry and then pass"
  fi
  [[ -s "${runner_temp}/factory.patch" ]] || fail "${provider}: successful retry must write factory.patch"
  [[ -f "${runner_temp}/prompt-round-2.txt" ]] || fail "${provider}: round 2 prompt was not written"
  grep -q 'Protected paths were modified:' "${runner_temp}/prompt-round-2.txt" \
    || fail "${provider}: retry prompt must contain the protected-path guard message"
  grep -q '.github/oops.txt' "${runner_temp}/prompt-round-2.txt" \
    || fail "${provider}: retry prompt must name the protected path"
  if grep -q 'VERIFY-PASS-MARKER' "${runner_temp}/verify-round-1.log"; then
    fail "${provider}: verify must be skipped when the protected-path guard already failed"
  fi
  grep -q 'passed_round=2' "${runner_temp}/factory-status.txt" \
    || fail "${provider}: protected-path retry should pass on round 2"
  rm -rf "${repo}" "${runner_temp}"
done

repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}" pass
write_edit_script "${runner_temp}"
printf 'newline-retry\n' > "${runner_temp}/scenario"
if ! run_rounds "${repo}" cursor "${runner_temp}"; then
  fail "leftover newline failure in round 1 should retry and then pass"
fi
[[ -f "${runner_temp}/prompt-round-2.txt" ]] || fail "newline retry prompt was not written"
grep -q 'Text files must end with a newline:' "${runner_temp}/prompt-round-2.txt" \
  || fail "retry prompt must contain the final-newline guard message"
grep -q 'leftover.txt' "${runner_temp}/prompt-round-2.txt" \
  || fail "retry prompt must name the file that still lacks a newline"
if grep -q 'VERIFY-PASS-MARKER' "${runner_temp}/verify-round-1.log"; then
  fail "verify must be skipped when the final-newline guard already failed"
fi
grep -q 'passed_round=2' "${runner_temp}/factory-status.txt" \
  || fail "leftover newline retry should pass on round 2"
rm -rf "${repo}" "${runner_temp}"

# A missing final newline on a writable text file is repaired before checks.
repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}" pass
write_edit_script "${runner_temp}"
printf 'newline-repair\n' > "${runner_temp}/scenario"
if ! run_rounds "${repo}" cursor "${runner_temp}"; then
  fail "a missing final newline on a writable text file should be repaired in one round"
fi
grep -q 'passed_round=1' "${runner_temp}/factory-status.txt" \
  || fail "newline repair should pass on round 1"
[[ -s "${runner_temp}/factory.patch" ]] || fail "newline repair must write factory.patch"
inspect="$(mktemp -d)"
git -C "${repo}" archive HEAD | tar -x -C "${inspect}"
(
  cd "${inspect}"
  git init -q
  git apply --binary "${runner_temp}/factory.patch"
)
python3 - <<'PY' "${inspect}" || fail "newline repair patch did not match the expected file states"
import os, sys
root = sys.argv[1]
notes = os.path.join(root, "my notes.txt")
data = open(notes, "rb").read()
if data != b"missing newline\n":
    raise SystemExit("spaced text file was not repaired: %r" % data)
blob = open(os.path.join(root, "newblob.bin"), "rb").read()
if blob != b"a\0b":
    raise SystemExit("binary file was modified: %r" % blob)
unchanged_blob = open(os.path.join(root, "blob.bin"), "rb").read()
if unchanged_blob != b"a\0b":
    raise SystemExit("unchanged binary file was modified: %r" % unchanged_blob)
legacy = open(os.path.join(root, "legacy.txt"), "rb").read()
if legacy != b"legacy without newline":
    raise SystemExit("unchanged file was modified: %r" % legacy)
empty = open(os.path.join(root, "empty.txt"), "rb").read()
if empty != b"":
    raise SystemExit("empty file was modified: %r" % empty)
alias = os.path.join(root, "alias-legacy.txt")
if not os.path.islink(alias):
    raise SystemExit("symlink was replaced")
if os.readlink(alias) != "legacy.txt":
    raise SystemExit("symlink target changed")
PY
rm -rf "${inspect}" "${repo}" "${runner_temp}"

# A guard that keeps failing exhausts MAX_AGENT_ROUNDS and writes no patch.
repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}" pass
write_edit_script "${runner_temp}"
printf 'protected-persist\n' > "${runner_temp}/scenario"
if run_rounds "${repo}" cursor "${runner_temp}"; then
  fail "a persistently failing protected-path guard must fail the job"
fi
[[ ! -f "${runner_temp}/factory.patch" ]] || fail "failed rounds must not write factory.patch"
[[ -f "${runner_temp}/prompt-round-2.txt" ]] || fail "persistent guard failure should still attempt round 2"
[[ ! -f "${runner_temp}/prompt-round-3.txt" ]] || fail "must not exceed MAX_AGENT_ROUNDS"
rm -rf "${repo}" "${runner_temp}"

# A huge verify log is printed in full, but the retry prompt stays bounded and
# still includes the end of the log.
repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}" huge-fail-once
write_edit_script "${runner_temp}"
printf 'huge-log\n' > "${runner_temp}/scenario"
round_output="$(mktemp)"
if ! run_rounds "${repo}" cursor "${runner_temp}" > "${round_output}"; then
  fail "huge verify log on round 1 should retry and then pass"
fi
[[ -f "${runner_temp}/verify-round-1.log" ]] || fail "full verify log must be kept"
log_bytes="$(wc -c < "${runner_temp}/verify-round-1.log" | tr -d '[:space:]')"
[[ "${log_bytes}" -gt 200000 ]] || fail "test verify log should be large, got ${log_bytes} bytes"
grep -q 'UNIQUE-END-MARKER-VERIFY-FAILED' "${runner_temp}/verify-round-1.log" \
  || fail "full verify log must keep the end of the output"
grep -q 'verify-line-1-padding-' "${runner_temp}/verify-round-1.log" \
  || fail "full verify log must keep the start of the output"
grep -q 'UNIQUE-END-MARKER-VERIFY-FAILED' "${round_output}" \
  || fail "job output must still print the full verify log"
[[ -f "${runner_temp}/prompt-round-2.txt" ]] || fail "huge-log retry prompt was not written"
prompt_bytes="$(wc -c < "${runner_temp}/prompt-round-2.txt" | tr -d '[:space:]')"
[[ "${prompt_bytes}" -lt 80000 ]] || fail "retry prompt must stay bounded, got ${prompt_bytes} bytes"
grep -q 'UNIQUE-END-MARKER-VERIFY-FAILED' "${runner_temp}/prompt-round-2.txt" \
  || fail "bounded retry prompt must still include the end of the log"
grep -qi 'shortened' "${runner_temp}/prompt-round-2.txt" \
  || fail "retry prompt must say that the log was shortened"
grep -q 'Protected path guard passed.' "${runner_temp}/prompt-round-2.txt" \
  || fail "bounded retry prompt must keep the guard messages from the start of the log"
rm -f "${round_output}"
rm -rf "${repo}" "${runner_temp}"

# A compiler error in the middle of a huge log must survive shortening, along
# with the end of the log, and the retry prompt must stay inside the size limit.
repo="$(make_temp_repo)"
runner_temp="$(mktemp -d)"
prepare_repo "${repo}" compiler-error-once
write_edit_script "${runner_temp}"
printf 'compiler-error\n' > "${runner_temp}/scenario"
if ! run_rounds "${repo}" cursor "${runner_temp}"; then
  fail "compiler-error log on round 1 should retry and then pass"
fi
[[ -f "${runner_temp}/verify-round-1.log" ]] || fail "full compiler verify log must be kept"
log_bytes="$(wc -c < "${runner_temp}/verify-round-1.log" | tr -d '[:space:]')"
[[ "${log_bytes}" -gt 200000 ]] || fail "compiler verify log should be large, got ${log_bytes} bytes"
grep -q "Foo.swift:12:5: error: cannot find 'bar' in scope" "${runner_temp}/verify-round-1.log" \
  || fail "full verify log must keep the compiler error"
grep -q 'UNIQUE-END-MARKER-COMPILER-FAILED' "${runner_temp}/verify-round-1.log" \
  || fail "full verify log must keep the compiler end marker"
[[ -f "${runner_temp}/prompt-round-2.txt" ]] || fail "compiler-error retry prompt was not written"
prompt_bytes="$(wc -c < "${runner_temp}/prompt-round-2.txt" | tr -d '[:space:]')"
[[ "${prompt_bytes}" -lt 80000 ]] || fail "compiler-error retry prompt must stay bounded, got ${prompt_bytes} bytes"
grep -q "Foo.swift:12:5: error: cannot find 'bar' in scope" "${runner_temp}/prompt-round-2.txt" \
  || fail "bounded retry prompt must keep the compiler error from the middle of the log"
grep -q 'UNIQUE-END-MARKER-COMPILER-FAILED' "${runner_temp}/prompt-round-2.txt" \
  || fail "bounded retry prompt must still include the end of the compiler log"
grep -qi 'shortened' "${runner_temp}/prompt-round-2.txt" \
  || fail "compiler-error retry prompt must say that the log was shortened"
grep -q 'Protected path guard passed.' "${runner_temp}/prompt-round-2.txt" \
  || fail "compiler-error retry prompt must keep the guard messages"
rm -rf "${repo}" "${runner_temp}"

pass "implement rounds retry guard failures, repair missing newlines, and bound retry logs"
