#!/usr/bin/env bash
# Shared helpers for kit tests.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

pass() {
  echo "PASS: $*"
}

make_temp_repo() {
  local dir
  dir="$(mktemp -d)"
  git -C "${dir}" init -q
  git -C "${dir}" config user.name "kit-test"
  git -C "${dir}" config user.email "kit-test@example.com"
  printf 'hello\n' > "${dir}/README.md"
  git -C "${dir}" add README.md
  git -C "${dir}" commit -q -m "init"
  printf '%s' "${dir}"
}

install_kit() {
  local target="$1"
  bash "${ROOT}/scripts/install.sh" "${target}" >/dev/null
}
