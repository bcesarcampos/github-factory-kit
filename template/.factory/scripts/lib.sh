#!/usr/bin/env bash
# Shared helpers for github-factory-kit scripts.

factory_sha256() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "${file}" | awk '{print tolower($1)}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "${file}" | awk '{print tolower($1)}'
  else
    echo "Neither sha256sum nor shasum is available." >&2
    return 1
  fi
}

factory_trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "${value}"
}

factory_unquote() {
  local value
  value="$(factory_trim "$1")"
  if [[ "${value}" == \"*\" && "${value}" == *\" ]]; then
    value="${value:1:${#value}-2}"
  elif [[ "${value}" == \'*\' && "${value}" == *\' ]]; then
    value="${value:1:${#value}-2}"
  fi
  printf '%s' "${value}"
}

factory_config_path() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -n "${FACTORY_CONFIG:-}" && -f "${FACTORY_CONFIG}" ]]; then
    printf '%s' "${FACTORY_CONFIG}"
    return 0
  fi
  if [[ -f "${script_dir}/factory.config" ]]; then
    printf '%s' "${script_dir}/factory.config"
    return 0
  fi
  if [[ -n "${GITHUB_WORKSPACE:-}" && -f "${GITHUB_WORKSPACE}/.factory/factory.config" ]]; then
    printf '%s' "${GITHUB_WORKSPACE}/.factory/factory.config"
    return 0
  fi
  if [[ -f ".factory/factory.config" ]]; then
    printf '%s' ".factory/factory.config"
    return 0
  fi
  echo "Could not find .factory/factory.config." >&2
  return 1
}

factory_apply_defaults() {
  AGENT_PROVIDER="${AGENT_PROVIDER:-cursor}"
  FACTORY_MODEL="${FACTORY_MODEL:-composer-2.5}"
  CURSOR_CLI_VERSION="${CURSOR_CLI_VERSION:-}"
  CURSOR_CLI_SHA256_LINUX_X64="${CURSOR_CLI_SHA256_LINUX_X64:-}"
  CURSOR_CLI_SHA256_LINUX_ARM64="${CURSOR_CLI_SHA256_LINUX_ARM64:-}"
  CURSOR_CLI_SHA256_DARWIN_ARM64="${CURSOR_CLI_SHA256_DARWIN_ARM64:-}"
  CLAUDE_MODEL="${CLAUDE_MODEL:-sonnet}"
  CLAUDE_CLI_VERSION="${CLAUDE_CLI_VERSION:-2.1.352}"
  CLAUDE_CLI_SHA256_LINUX_X64="${CLAUDE_CLI_SHA256_LINUX_X64:-8bc94a846d365351c589c3e249b3c15de0f4fa7b17e32b903ad137d9cfdfa2fa}"
  CLAUDE_CLI_SHA256_LINUX_ARM64="${CLAUDE_CLI_SHA256_LINUX_ARM64:-c8cb45c2b0d99c8ff8c8d5c82bee3164a367da500de74635afb656278edf8588}"
  CLAUDE_CLI_SHA256_DARWIN_ARM64="${CLAUDE_CLI_SHA256_DARWIN_ARM64:-366bea1a9845844a54b928f99fb746a1c1924c3eaceac684b9f601e7a65d5148}"
  CLAUDE_MAX_TURNS="${CLAUDE_MAX_TURNS:-40}"
  CODEX_MODEL="${CODEX_MODEL:-gpt-6.2-sol}"
  CODEX_CLI_VERSION="${CODEX_CLI_VERSION:-0.180.0}"
  CODEX_CLI_SHA256_LINUX_X64="${CODEX_CLI_SHA256_LINUX_X64:-2cb8bcc392ab7d5a18e767bbd7350fbd88d499ada25d6ba7baaf33dc10b70cb2}"
  CODEX_CLI_SHA256_LINUX_ARM64="${CODEX_CLI_SHA256_LINUX_ARM64:-bb96fb69894e0047233cb116a231cb14048c48245dd3a78cc4133925e5c580d8}"
  CODEX_CLI_SHA256_DARWIN_ARM64="${CODEX_CLI_SHA256_DARWIN_ARM64:-5f97f7d00c22de7823bfd2da5561a0f76c444749b7b0917fd6ffaa33831934b1}"
  GEMINI_MODEL="${GEMINI_MODEL:-gemini-4-hydrogen}"
  GEMINI_CLI_VERSION="${GEMINI_CLI_VERSION:-1.6.6}"
  GEMINI_CLI_SHA256_LINUX_X64="${GEMINI_CLI_SHA256_LINUX_X64:-8a08c31c539213dea27050f72fc2cb040c22c98c7ad16a21d3c392b6fd76a163}"
  GEMINI_CLI_SHA256_LINUX_ARM64="${GEMINI_CLI_SHA256_LINUX_ARM64:-5b29ea903b311672f3fc9cd36f53869a4cd8fe61cc31f4682394bf80425e9cdd}"
  GEMINI_CLI_SHA256_DARWIN_ARM64="${GEMINI_CLI_SHA256_DARWIN_ARM64:-1fd3af21a26eea3b43843e65047cc7be3d8fe6b4abb937ee561184bcb1745c8a}"
  RUNNER_AUTHORIZE="${RUNNER_AUTHORIZE:-ubuntu-latest}"
  RUNNER_DRY_RUN="${RUNNER_DRY_RUN:-ubuntu-latest}"
  RUNNER_IMPLEMENT="${RUNNER_IMPLEMENT:-ubuntu-latest}"
  RUNNER_VERIFY_PATCH="${RUNNER_VERIFY_PATCH:-ubuntu-latest}"
  RUNNER_PUBLISH="${RUNNER_PUBLISH:-ubuntu-latest}"
  RUNNER_VERIFY="${RUNNER_VERIFY:-ubuntu-latest}"
  SETUP_COMMAND="${SETUP_COMMAND:-}"
  VERIFY_SCRIPT="${VERIFY_SCRIPT:-.factory/verify.sh}"
  PROTECTED_PATH_REGEX="${PROTECTED_PATH_REGEX:-^(\\.github/|\\.factory/)}"
  ALLOWED_PATH_REGEX="${ALLOWED_PATH_REGEX:-}"
  BRANCH_PREFIX="${BRANCH_PREFIX:-factory/}"
  BASE_BRANCH="${BASE_BRANCH:-main}"
  TRIGGER_LABEL="${TRIGGER_LABEL:-factory}"
  AUTHORIZED_USERS="${AUTHORIZED_USERS:-}"
  MAX_AGENT_ROUNDS="${MAX_AGENT_ROUNDS:-2}"
  TIMEOUT_AUTHORIZE="${TIMEOUT_AUTHORIZE:-10}"
  TIMEOUT_DRY_RUN="${TIMEOUT_DRY_RUN:-15}"
  TIMEOUT_IMPLEMENT="${TIMEOUT_IMPLEMENT:-30}"
  TIMEOUT_VERIFY_PATCH="${TIMEOUT_VERIFY_PATCH:-20}"
  TIMEOUT_PUBLISH="${TIMEOUT_PUBLISH:-15}"
  TIMEOUT_VERIFY="${TIMEOUT_VERIFY:-20}"
  SENSITIVE_ENV_NAMES="${SENSITIVE_ENV_NAMES:-CURSOR_API_KEY,ANTHROPIC_API_KEY,OPENAI_API_KEY,CODEX_API_KEY,GEMINI_API_KEY,GITHUB_TOKEN,GH_TOKEN}"
  case ",${SENSITIVE_ENV_NAMES}," in
    *,GEMINI_API_KEY,*) ;;
    *) SENSITIVE_ENV_NAMES="${SENSITIVE_ENV_NAMES},GEMINI_API_KEY" ;;
  esac
}

factory_load_config() {
  local config_file line key value
  config_file="$(factory_config_path)"

  AGENT_PROVIDER=""
  FACTORY_MODEL=""
  CURSOR_CLI_VERSION=""
  CURSOR_CLI_SHA256_LINUX_X64=""
  CURSOR_CLI_SHA256_LINUX_ARM64=""
  CURSOR_CLI_SHA256_DARWIN_ARM64=""
  CLAUDE_MODEL=""
  CLAUDE_CLI_VERSION=""
  CLAUDE_CLI_SHA256_LINUX_X64=""
  CLAUDE_CLI_SHA256_LINUX_ARM64=""
  CLAUDE_CLI_SHA256_DARWIN_ARM64=""
  CLAUDE_MAX_TURNS=""
  CODEX_MODEL=""
  CODEX_CLI_VERSION=""
  CODEX_CLI_SHA256_LINUX_X64=""
  CODEX_CLI_SHA256_LINUX_ARM64=""
  CODEX_CLI_SHA256_DARWIN_ARM64=""
  GEMINI_MODEL=""
  GEMINI_CLI_VERSION=""
  GEMINI_CLI_SHA256_LINUX_X64=""
  GEMINI_CLI_SHA256_LINUX_ARM64=""
  GEMINI_CLI_SHA256_DARWIN_ARM64=""
  RUNNER_AUTHORIZE=""
  RUNNER_DRY_RUN=""
  RUNNER_IMPLEMENT=""
  RUNNER_VERIFY_PATCH=""
  RUNNER_PUBLISH=""
  RUNNER_VERIFY=""
  SETUP_COMMAND=""
  VERIFY_SCRIPT=""
  PROTECTED_PATH_REGEX=""
  ALLOWED_PATH_REGEX=""
  BRANCH_PREFIX=""
  BASE_BRANCH=""
  TRIGGER_LABEL=""
  AUTHORIZED_USERS=""
  MAX_AGENT_ROUNDS=""
  TIMEOUT_AUTHORIZE=""
  TIMEOUT_DRY_RUN=""
  TIMEOUT_IMPLEMENT=""
  TIMEOUT_VERIFY_PATCH=""
  TIMEOUT_PUBLISH=""
  TIMEOUT_VERIFY=""
  SENSITIVE_ENV_NAMES=""

  while IFS= read -r line || [[ -n "${line}" ]]; do
    line="${line%$'\r'}"
    [[ -z "$(factory_trim "${line}")" ]] && continue
    [[ "$(factory_trim "${line}")" == \#* ]] && continue
    if [[ ! "${line}" =~ ^([A-Z][A-Z0-9_]*)=(.*)$ ]]; then
      echo "Invalid config line in ${config_file}: ${line}" >&2
      return 1
    fi
    key="${BASH_REMATCH[1]}"
    value="$(factory_unquote "${BASH_REMATCH[2]}")"
    case "${key}" in
      AGENT_PROVIDER|FACTORY_MODEL|CURSOR_CLI_VERSION|CURSOR_CLI_SHA256_LINUX_X64|CURSOR_CLI_SHA256_LINUX_ARM64|CURSOR_CLI_SHA256_DARWIN_ARM64|CLAUDE_MODEL|CLAUDE_CLI_VERSION|CLAUDE_CLI_SHA256_LINUX_X64|CLAUDE_CLI_SHA256_LINUX_ARM64|CLAUDE_CLI_SHA256_DARWIN_ARM64|CLAUDE_MAX_TURNS|CODEX_MODEL|CODEX_CLI_VERSION|CODEX_CLI_SHA256_LINUX_X64|CODEX_CLI_SHA256_LINUX_ARM64|CODEX_CLI_SHA256_DARWIN_ARM64|GEMINI_MODEL|GEMINI_CLI_VERSION|GEMINI_CLI_SHA256_LINUX_X64|GEMINI_CLI_SHA256_LINUX_ARM64|GEMINI_CLI_SHA256_DARWIN_ARM64|RUNNER_AUTHORIZE|RUNNER_DRY_RUN|RUNNER_IMPLEMENT|RUNNER_VERIFY_PATCH|RUNNER_PUBLISH|RUNNER_VERIFY|SETUP_COMMAND|VERIFY_SCRIPT|PROTECTED_PATH_REGEX|ALLOWED_PATH_REGEX|BRANCH_PREFIX|BASE_BRANCH|TRIGGER_LABEL|AUTHORIZED_USERS|MAX_AGENT_ROUNDS|TIMEOUT_AUTHORIZE|TIMEOUT_DRY_RUN|TIMEOUT_IMPLEMENT|TIMEOUT_VERIFY_PATCH|TIMEOUT_PUBLISH|TIMEOUT_VERIFY|SENSITIVE_ENV_NAMES)
        ;;
      *)
        echo "Unknown config key in ${config_file}: ${key}" >&2
        return 1
        ;;
    esac
    if printf '%s' "${value}" | grep -Eq '\$\(|`|\$\{'; then
      echo "Config value for ${key} must be a literal, not a shell expansion." >&2
      return 1
    fi
    printf -v "${key}" '%s' "${value}"
  done < "${config_file}"

  factory_apply_defaults

  if [[ ! "${MAX_AGENT_ROUNDS}" =~ ^[1-5]$ ]]; then
    echo "MAX_AGENT_ROUNDS must be an integer from 1 to 5." >&2
    return 1
  fi
  if [[ "${BRANCH_PREFIX}" != */ ]]; then
    echo "BRANCH_PREFIX must end with '/'." >&2
    return 1
  fi
  if ! factory_is_known_provider "${AGENT_PROVIDER}"; then
    echo "Unknown AGENT_PROVIDER '${AGENT_PROVIDER}'. Use cursor, claude, codex, or gemini." >&2
    return 1
  fi
  if [[ ! "${CLAUDE_MAX_TURNS}" =~ ^[1-9][0-9]*$ ]]; then
    echo "CLAUDE_MAX_TURNS must be a positive integer." >&2
    return 1
  fi
}

factory_is_authorized() {
  local sender="$1"
  local owner="$2"
  local allowed item
  sender="$(printf '%s' "${sender}" | tr '[:upper:]' '[:lower:]')"
  owner="$(printf '%s' "${owner}" | tr '[:upper:]' '[:lower:]')"
  allowed="$(factory_trim "${AUTHORIZED_USERS}")"
  if [[ -z "${allowed}" ]]; then
    [[ "${sender}" == "${owner}" ]]
    return
  fi
  IFS=',' read -r -a _factory_users <<< "${allowed}"
  for item in "${_factory_users[@]}"; do
    item="$(printf '%s' "$(factory_trim "${item}")" | tr '[:upper:]' '[:lower:]')"
    if [[ -n "${item}" && "${sender}" == "${item}" ]]; then
      return 0
    fi
  done
  return 1
}

factory_collect_changed_paths() {
  local base_ref="$1"
  {
    git diff --name-only "${base_ref}"
    git diff --name-only --cached
    git ls-files --others --exclude-standard
  } | sed '/^$/d' | sort -u
}

factory_path_is_protected() {
  local path="$1"
  [[ "${path}" =~ ${PROTECTED_PATH_REGEX} ]]
}

factory_path_is_allowed() {
  local path="$1"
  if [[ -z "${ALLOWED_PATH_REGEX}" ]]; then
    return 0
  fi
  [[ "${path}" =~ ${ALLOWED_PATH_REGEX} ]]
}

factory_assert_paths() {
  local path
  local violations=()
  local disallowed=()
  while IFS= read -r path; do
    [[ -z "${path}" ]] && continue
    if factory_path_is_protected "${path}"; then
      violations+=("${path}")
    elif ! factory_path_is_allowed "${path}"; then
      disallowed+=("${path}")
    fi
  done
  if [[ "${#violations[@]}" -gt 0 ]]; then
    echo "Protected paths were modified:" >&2
    printf '  %s\n' "${violations[@]}" >&2
    return 1
  fi
  if [[ "${#disallowed[@]}" -gt 0 ]]; then
    echo "Paths outside ALLOWED_PATH_REGEX were modified:" >&2
    printf '  %s\n' "${disallowed[@]}" >&2
    return 1
  fi
}

factory_unset_secrets() {
  local name
  unset CURSOR_API_KEY ANTHROPIC_API_KEY OPENAI_API_KEY CODEX_API_KEY GEMINI_API_KEY GITHUB_TOKEN GH_TOKEN || true
  IFS=',' read -r -a _factory_secret_names <<< "${SENSITIVE_ENV_NAMES}"
  for name in "${_factory_secret_names[@]}"; do
    name="$(factory_trim "${name}")"
    if [[ -n "${name}" ]]; then
      unset "${name}" || true
    fi
  done
}

factory_is_known_provider() {
  case "$1" in
    cursor|claude|codex|gemini) return 0 ;;
    *) return 1 ;;
  esac
}

factory_provider_model() {
  case "$1" in
    cursor) printf '%s' "${FACTORY_MODEL}" ;;
    claude) printf '%s' "${CLAUDE_MODEL}" ;;
    codex) printf '%s' "${CODEX_MODEL}" ;;
    gemini) printf '%s' "${GEMINI_MODEL}" ;;
    *)
      echo "Unknown agent provider: $1" >&2
      return 1
      ;;
  esac
}

factory_provider_cli_version() {
  case "$1" in
    cursor) printf '%s' "${CURSOR_CLI_VERSION}" ;;
    claude) printf '%s' "${CLAUDE_CLI_VERSION}" ;;
    codex) printf '%s' "${CODEX_CLI_VERSION}" ;;
    gemini) printf '%s' "${GEMINI_CLI_VERSION}" ;;
    *)
      echo "Unknown agent provider: $1" >&2
      return 1
      ;;
  esac
}

factory_provider_secret_name() {
  case "$1" in
    cursor) printf '%s' "CURSOR_API_KEY" ;;
    claude) printf '%s' "ANTHROPIC_API_KEY" ;;
    codex) printf '%s' "OPENAI_API_KEY" ;;
    gemini) printf '%s' "GEMINI_API_KEY" ;;
    *)
      echo "Unknown agent provider: $1" >&2
      return 1
      ;;
  esac
}

factory_now_ms() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import time; print(int(time.time() * 1000))'
  else
    echo $(( $(date +%s) * 1000 ))
  fi
}

# Resolve the provider for this run. ISSUE_LABELS is a newline-separated list.
# A missing AGENT_PROVIDER key defaults to cursor. One agent:<provider> label
# overrides the repo default. Unknown providers and multiple agent: labels fail.
factory_resolve_provider() {
  local default_provider label provider
  local matches=()
  default_provider="${AGENT_PROVIDER:-cursor}"
  if ! factory_is_known_provider "${default_provider}"; then
    echo "Unknown AGENT_PROVIDER '${default_provider}'. Use cursor, claude, codex, or gemini." >&2
    return 1
  fi

  if [[ -n "${ISSUE_LABELS:-}" ]]; then
    while IFS= read -r label || [[ -n "${label}" ]]; do
      label="$(factory_trim "${label}")"
      [[ -z "${label}" ]] && continue
      if [[ "${label}" == agent:* ]]; then
        provider="${label#agent:}"
        if ! factory_is_known_provider "${provider}"; then
          echo "Unknown agent label '${label}'. Use agent:cursor, agent:claude, agent:codex, or agent:gemini." >&2
          return 1
        fi
        matches+=("${provider}")
      fi
    done <<< "${ISSUE_LABELS}"
  fi

  if [[ "${#matches[@]}" -gt 1 ]]; then
    echo "Multiple agent: labels are set (${matches[*]}). Apply only one of agent:cursor, agent:claude, agent:codex, or agent:gemini." >&2
    return 1
  fi
  if [[ "${#matches[@]}" -eq 1 ]]; then
    printf '%s' "${matches[0]}"
    return 0
  fi
  printf '%s' "${default_provider}"
}

factory_require_provider_secret() {
  local provider="$1"
  case "${provider}" in
    cursor)
      if [[ -z "${CURSOR_API_KEY:-}" ]]; then
        echo "CURSOR_API_KEY is not set." >&2
        return 1
      fi
      ;;
    claude)
      if [[ -z "${ANTHROPIC_API_KEY:-}" ]]; then
        echo "ANTHROPIC_API_KEY is not set." >&2
        return 1
      fi
      ;;
    codex)
      if [[ -z "${CODEX_API_KEY:-}" && -z "${OPENAI_API_KEY:-}" ]]; then
        echo "OPENAI_API_KEY is not set." >&2
        return 1
      fi
      ;;
    gemini)
      if [[ -z "${GEMINI_API_KEY:-}" ]]; then
        echo "GEMINI_API_KEY is not set." >&2
        return 1
      fi
      ;;
    *)
      echo "Unknown agent provider: ${provider}" >&2
      return 1
      ;;
  esac
}

factory_provider_sha256() {
  local provider="$1"
  local os="$2"
  local arch="$3"
  local key=""
  case "${provider}" in
    cursor) key="CURSOR_CLI_SHA256" ;;
    claude) key="CLAUDE_CLI_SHA256" ;;
    codex) key="CODEX_CLI_SHA256" ;;
    gemini) key="GEMINI_CLI_SHA256" ;;
    *)
      echo "Unknown agent provider: ${provider}" >&2
      return 1
      ;;
  esac
  case "${os}/${arch}" in
    linux/x64) key="${key}_LINUX_X64" ;;
    linux/arm64) key="${key}_LINUX_ARM64" ;;
    darwin/arm64) key="${key}_DARWIN_ARM64" ;;
    *)
      echo "No SHA-256 pin is configured for ${os}/${arch}." >&2
      return 1
      ;;
  esac
  printf '%s' "${!key}"
}

factory_cli_platform() {
  local os arch
  os="$(uname -s)"
  arch="$(uname -m)"
  case "${os}" in
    Linux) os="linux" ;;
    Darwin) os="darwin" ;;
    *)
      echo "Unsupported operating system: ${os}" >&2
      return 1
      ;;
  esac
  case "${arch}" in
    x86_64|amd64) arch="x64" ;;
    arm64|aarch64) arch="arm64" ;;
    *)
      echo "Unsupported architecture: ${arch}" >&2
      return 1
      ;;
  esac
  printf '%s %s' "${os}" "${arch}"
}

factory_cli_sha256() {
  factory_provider_sha256 cursor "$1" "$2"
}

factory_is_placeholder_sha() {
  local value="$1"
  [[ -z "${value}" || "${value}" == "PLACEHOLDER" || "${value}" == "TODO" ]]
}

# Prefer the checksum-verified install path. Fall back to PATH for tests that
# provide a fake CLI and do not unpack a real pinned release.
factory_provider_cli_bin() {
  local provider="$1"
  local pinned=""
  case "${provider}" in
    cursor)
      pinned="${HOME}/.local/share/cursor-agent/versions/${CURSOR_CLI_VERSION}/cursor-agent"
      if [[ -n "${CURSOR_CLI_VERSION}" && -x "${pinned}" ]]; then
        printf '%s' "${pinned}"
      else
        printf '%s' "agent"
      fi
      ;;
    claude)
      pinned="${HOME}/.local/share/claude-code/versions/${CLAUDE_CLI_VERSION}/claude"
      if [[ -n "${CLAUDE_CLI_VERSION}" && -x "${pinned}" ]]; then
        printf '%s' "${pinned}"
      else
        printf '%s' "claude"
      fi
      ;;
    codex)
      pinned="${HOME}/.local/share/codex/versions/${CODEX_CLI_VERSION}/bin/codex"
      if [[ -n "${CODEX_CLI_VERSION}" && -x "${pinned}" ]]; then
        printf '%s' "${pinned}"
      else
        printf '%s' "codex"
      fi
      ;;
    gemini)
      pinned="${HOME}/.local/share/antigravity-cli/versions/${GEMINI_CLI_VERSION}/antigravity"
      if [[ -n "${GEMINI_CLI_VERSION}" && -x "${pinned}" ]]; then
        printf '%s' "${pinned}"
      else
        printf '%s' "agy"
      fi
      ;;
    *)
      echo "Unknown agent provider: ${provider}" >&2
      return 1
      ;;
  esac
}

factory_cli_output_has_pin() {
  local reported="$1"
  local pin="$2"
  local token
  local tokens=()
  read -r -a tokens <<< "${reported}"
  for token in "${tokens[@]}"; do
    token="${token#(}"
    token="${token%)}"
    token="${token%,}"
    if [[ "${token}" == "${pin}" ]]; then
      return 0
    fi
  done
  return 1
}

# Fail closed unless the CLI about to run reports the configured pin.
factory_assert_cli_pin() {
  local provider="$1"
  local reported="$2"
  local pin
  pin="$(factory_provider_cli_version "${provider}")"
  if [[ -z "${pin}" ]]; then
    echo "${provider} CLI version pin is not set in factory.config." >&2
    return 1
  fi
  if [[ -z "${reported}" ]]; then
    echo "${provider} CLI did not report a version. Expected pinned version ${pin}." >&2
    return 1
  fi
  if ! factory_cli_output_has_pin "${reported}" "${pin}"; then
    echo "${provider} CLI version mismatch: about to run '${reported}', but the configured pin is ${pin}." >&2
    return 1
  fi
}

# Parse git --numstat -z records, including rename triples.
# Format: added TAB deleted TAB path NUL
# Rename: added TAB deleted TAB NUL old NUL new NUL
factory_parse_numstat_z() {
  local record added deleted path rest
  while IFS= read -r -d '' record; do
    added="${record%%$'\t'*}"
    rest="${record#*$'\t'}"
    deleted="${rest%%$'\t'*}"
    path="${rest#*$'\t'}"
    if [[ -z "${path}" ]]; then
      IFS= read -r -d '' _old || true
      IFS= read -r -d '' path || true
    fi
    printf '%s\t%s\t%s\n' "${added}" "${deleted}" "${path}"
  done
}

factory_collect_numstat() {
  local base_ref="$1"
  local head_ref="$2"
  git diff --numstat -z --diff-filter=d "${base_ref}...${head_ref}" | factory_parse_numstat_z
  git diff --numstat -z --diff-filter=d "${base_ref}" | factory_parse_numstat_z
  git diff --cached --numstat -z --diff-filter=d "${base_ref}" | factory_parse_numstat_z

  local path status
  while IFS= read -r -d '' path; do
    [[ -z "${path}" ]] && continue
    set +e
    git diff --no-index --numstat -z -- /dev/null "${path}" | factory_parse_numstat_z
    status=$?
    set -e
    # --no-index exits 1 when the files differ, which is expected for a new file.
    if [[ "${status}" -gt 1 ]]; then
      echo "Could not inspect untracked file: ${path}" >&2
      return 1
    fi
  done < <(git ls-files --others --exclude-standard -z)
}

factory_path_in_list() {
  local needle="$1"
  local item
  shift
  for item in "$@"; do
    if [[ "${item}" == "${needle}" ]]; then
      return 0
    fi
  done
  return 1
}

factory_file_ends_with_newline() {
  local file="$1"
  local last
  last="$(tail -c 1 -- "${file}" | od -An -tu1 | tr -d '[:space:]')"
  [[ "${last}" == "10" ]]
}

# Copy at most max_lines complete lines and max_bytes from the start of a log.
factory_retry_log_clip_head() {
  local log="$1"
  local max_lines="$2"
  local max_bytes="$3"
  awk -v max_lines="${max_lines}" -v max_bytes="${max_bytes}" '
    BEGIN { bytes = 0; lines = 0 }
    {
      if (lines >= max_lines) exit
      add = length($0) + 1
      if (bytes + add > max_bytes) exit
      print
      lines++
      bytes += add
    }
  ' "${log}"
}

# Copy the end of a log, limited by lines and bytes. BSD tail is enough here.
factory_retry_log_clip_tail() {
  local log="$1"
  local max_lines="$2"
  local max_bytes="$3"
  local tmp size
  tmp="$(mktemp)"
  tail -n "${max_lines}" -- "${log}" > "${tmp}"
  size="$(wc -c < "${tmp}" | tr -d '[:space:]')"
  if [[ "${size}" -le "${max_bytes}" ]]; then
    cat "${tmp}"
  else
    tail -c "${max_bytes}" -- "${tmp}"
  fi
  rm -f "${tmp}"
}

# Collect unique lines that contain "error:" (any case), in order. A log with
# no matches must not fail under set -e or pipefail.
factory_retry_log_collect_errors() {
  local log="$1"
  local out="$2"
  local status
  set +e
  grep -i -e 'error:' -- "${log}" > "${out}"
  status=$?
  set -e
  if [[ "${status}" -eq 0 || "${status}" -eq 1 ]]; then
    return 0
  fi
  echo "Could not scan the previous-round log for error lines." >&2
  return 1
}

# Keep the first unique error lines, each truncated, within a line and byte cap.
factory_retry_log_clip_errors() {
  local src="$1"
  local max_lines="$2"
  local max_bytes="$3"
  local max_line="$4"
  awk -v max_lines="${max_lines}" -v max_bytes="${max_bytes}" -v max_line="${max_line}" '
    {
      if (seen[$0]++) next
      line = $0
      if (length(line) > max_line) line = substr(line, 1, max_line)
      add = length(line) + 1
      if (count >= max_lines) exit
      if (bytes + add > max_bytes) exit
      print line
      count++
      bytes += add
    }
  ' "${src}"
}

# Bound the previous-round log copied into a retry prompt. Keep the start so
# guard messages survive, keep unique error: lines from the whole log, and keep
# the end. Each block has its own line and byte cap so none can crowd out the
# others. The job still prints the full log.
factory_write_retry_log() {
  local log="$1"
  local max_bytes=65536
  local head_lines=80
  local head_bytes=8192
  local error_lines=40
  local error_bytes=12288
  local error_line_max=240
  local tail_lines=400
  local tail_min_bytes=16384
  local size head_size error_size tail_bytes marker_bytes
  local head_file error_raw error_file tail_file
  size="$(wc -c < "${log}" | tr -d '[:space:]')"
  if [[ "${size}" -le "${max_bytes}" ]]; then
    cat "${log}"
    return 0
  fi

  head_file="$(mktemp)"
  error_raw="$(mktemp)"
  error_file="$(mktemp)"
  tail_file="$(mktemp)"

  factory_retry_log_clip_head "${log}" "${head_lines}" "${head_bytes}" > "${head_file}"
  factory_retry_log_collect_errors "${log}" "${error_raw}"
  factory_retry_log_clip_errors "${error_raw}" "${error_lines}" "${error_bytes}" "${error_line_max}" > "${error_file}"

  head_size="$(wc -c < "${head_file}" | tr -d '[:space:]')"
  error_size="$(wc -c < "${error_file}" | tr -d '[:space:]')"
  marker_bytes=80
  tail_bytes=$((max_bytes - head_size - error_size - marker_bytes))
  if [[ "${tail_bytes}" -lt "${tail_min_bytes}" ]]; then
    tail_bytes="${tail_min_bytes}"
  fi
  factory_retry_log_clip_tail "${log}" "${tail_lines}" "${tail_bytes}" > "${tail_file}"

  echo "The previous round log was shortened to ${max_bytes} bytes. The full log was printed in the job output."
  echo
  cat "${head_file}"
  printf '\n[... log shortened ...]\n'
  if [[ -s "${error_file}" ]]; then
    printf '[... error lines ...]\n'
    cat "${error_file}"
  fi
  printf '[... end of log ...]\n'
  cat "${tail_file}"

  rm -f "${head_file}" "${error_raw}" "${error_file}" "${tail_file}"
}

# Print NUL-delimited paths of added or modified non-empty text files that do
# not end with a newline. Binary files, symlinks, deleted files, empty files,
# and unchanged files are omitted.
factory_newline_offenders() {
  local base_ref="$1"
  local head_ref="${2:-HEAD}"
  local added deleted path
  local binary_paths=()
  local candidate_paths=()

  while IFS=$'\t' read -r added deleted path; do
    [[ -z "${path}" ]] && continue
    if ! factory_path_in_list "${path}" "${candidate_paths[@]+"${candidate_paths[@]}"}"; then
      candidate_paths+=("${path}")
    fi
    if [[ "${added}" == "-" && "${deleted}" == "-" ]]; then
      if ! factory_path_in_list "${path}" "${binary_paths[@]+"${binary_paths[@]}"}"; then
        binary_paths+=("${path}")
      fi
    fi
  done < <(factory_collect_numstat "${base_ref}" "${head_ref}")

  for path in "${candidate_paths[@]+"${candidate_paths[@]}"}"; do
    if factory_path_in_list "${path}" "${binary_paths[@]+"${binary_paths[@]}"}"; then
      continue
    fi
    if [[ ! -f "${path}" || -L "${path}" ]]; then
      continue
    fi
    if [[ ! -s "${path}" ]]; then
      continue
    fi
    if ! factory_file_ends_with_newline "${path}"; then
      printf '%s\0' "${path}"
    fi
  done
}
