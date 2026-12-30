#!/usr/bin/env bash
# Fail if the working tree diff contains secrets or credential values.
# Bare names and empty assignments in .env.example are allowed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

BASE_REF="${1:-HEAD}"

CHANGED=()
while IFS= read -r path; do
  [[ -z "${path}" ]] && continue
  CHANGED+=("${path}")
done < <(factory_collect_changed_paths "${BASE_REF}")

for path in "${CHANGED[@]+"${CHANGED[@]}"}"; do
  case "${path}" in
    .env|.env.*|*/.env|*/.env.*)
      if [[ "${path}" != ".env.example" && "${path}" != */.env.example ]]; then
        echo "Refusing to publish env file: ${path}" >&2
        exit 1
      fi
      ;;
  esac
done

strip_quotes() {
  factory_unquote "$1"
}

line_has_real_secret() {
  local line="$1"
  if grep -Eq 'BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY' <<<"${line}"; then
    return 0
  fi
  if grep -Eq 'ghp_[A-Za-z0-9]{20,}' <<<"${line}"; then
    return 0
  fi
  if grep -Eq 'github_pat_[A-Za-z0-9_]{20,}' <<<"${line}"; then
    return 0
  fi
  if grep -Eq 'sk-ant-[A-Za-z0-9_-]{10,}' <<<"${line}"; then
    return 0
  fi
  if grep -Eq 'sk-[A-Za-z0-9]{20,}' <<<"${line}"; then
    return 0
  fi
  if grep -Eq 'AIza[0-9A-Za-z_-]{35}' <<<"${line}"; then
    return 0
  fi
  # Google AI Studio authorization keys issued since May 28, 2026 start with AQ.
  # Require a token boundary so ordinary prose is not treated as a key.
  if grep -Eq '(^|[^A-Za-z0-9_])AQ\.[A-Za-z0-9_-]{20,}' <<<"${line}"; then
    return 0
  fi
  if grep -Eq '[A-Za-z][A-Za-z0-9+.-]*://[^/@[:space:]]+:[^/@[:space:]]+@' <<<"${line}"; then
    return 0
  fi
  return 1
}

sensitive_name_regex() {
  local names=()
  local name
  IFS=',' read -r -a sensitive_names <<< "${SENSITIVE_ENV_NAMES}"
  for name in "${sensitive_names[@]}"; do
    name="$(factory_trim "${name}")"
    if [[ -n "${name}" ]]; then
      names+=("${name}")
    fi
  done
  if [[ "${#names[@]}" -eq 0 ]]; then
    printf '%s' 'CURSOR_API_KEY'
    return
  fi
  local joined
  joined="$(IFS='|'; printf '%s' "${names[*]}")"
  printf '%s' "${joined}"
}

SENSITIVE_RE="$(sensitive_name_regex)"

sensitive_assignment_value() {
  local line="$1"
  local raw="${line#+}"
  raw="${raw#-}"
  raw="${raw#"${raw%%[![:space:]]*}"}"
  if [[ "${raw}" =~ ^(export[[:space:]]+)?(${SENSITIVE_RE})[[:space:]]*=(.*)$ ]]; then
    strip_quotes "${BASH_REMATCH[3]}"
    return 0
  fi
  return 1
}

scan_line() {
  local path="$1"
  local line="$2"

  if line_has_real_secret "${line}"; then
    echo "Secret-like material detected in ${path}: real key or credentialed connection string." >&2
    return 1
  fi

  local value=""
  if value="$(sensitive_assignment_value "${line}")"; then
    if [[ -n "${value}" ]]; then
      echo "Secret-like material detected in ${path}: non-empty credential assignment." >&2
      return 1
    fi
    return 0
  fi

  return 0
}

scan_diff_for_path() {
  local path="$1"
  local diff_text="$2"
  local line
  while IFS= read -r line; do
    [[ "${line}" == +++* || "${line}" == ---* ]] && continue
    if [[ "${line}" == +* ]]; then
      scan_line "${path}" "${line:1}" || return 1
    fi
  done <<<"${diff_text}"
}

for path in "${CHANGED[@]+"${CHANGED[@]}"}"; do
  if git ls-files --error-unmatch "${path}" >/dev/null 2>&1; then
    scan_diff_for_path "${path}" "$(git diff -U0 "${BASE_REF}" -- "${path}")" || exit 1
    scan_diff_for_path "${path}" "$(git diff -U0 --cached -- "${path}")" || exit 1
  else
    file_contents="$(cat "${path}")"
    while IFS= read -r line || [[ -n "${line}" ]]; do
      scan_line "${path}" "${line}" || exit 1
    done <<<"${file_contents}"
  fi
done

echo "Secret scan of the Factory diff passed."
