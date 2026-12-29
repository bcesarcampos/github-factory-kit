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
base="$(git -C "${target}" rev-parse HEAD)"

# Pass case: added and modified text files already end with a newline.
printf 'hello\nworld\n' > "${target}/README.md"
printf 'new file\n' > "${target}/notes.txt"
if ! (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "text files that end with a newline should pass"
fi
git -C "${target}" checkout -q -- README.md
rm -f "${target}/notes.txt"

# Missing newline on an added file must fail and name the path.
printf 'func TestExample() {}' > "${target}/ExampleTests.swift"
if (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "an added text file without a trailing newline must be rejected"
fi
set +e
missing_output="$(cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD 2>&1)"
set -e
printf '%s\n' "${missing_output}" | grep -q 'ExampleTests.swift' || fail "failure output should list the offending path"
rm -f "${target}/ExampleTests.swift"

# Missing newline on a modified file must fail.
printf 'changed' > "${target}/README.md"
if (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "a modified text file without a trailing newline must be rejected"
fi
git -C "${target}" checkout -q -- README.md

# Deleted files are ignored, even when the remaining tree is otherwise clean.
rm -f "${target}/README.md"
if ! (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "deleted files should be ignored by the final newline guard"
fi
git -C "${target}" checkout -q HEAD -- README.md

# Binary files are ignored even when they do not end with a newline.
printf 'a\0b' > "${target}/blob.bin"
if ! (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "binary files should be ignored by the final newline guard"
fi
rm -f "${target}/blob.bin"

# Empty files are ignored.
: > "${target}/empty.txt"
if ! (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "empty files should be ignored by the final newline guard"
fi
rm -f "${target}/empty.txt"

# Committed range: a missing newline still fails after the change is committed.
printf 'committed without newline' > "${target}/committed.txt"
git -C "${target}" add committed.txt
git -C "${target}" commit -q -m "missing newline"
if (cd "${target}" && bash .factory/scripts/assert-final-newline.sh "${base}" HEAD); then
  fail "a committed text file without a trailing newline must be rejected"
fi

pass "final newline guard checks added and modified text files"
