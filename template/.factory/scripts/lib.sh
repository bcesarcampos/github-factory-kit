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
  FACTORY_MODEL="${FACTORY_MODEL:-composer-2.5}"
  CURSOR_CLI_VERSION="${CURSOR_CLI_VERSION:-}"
  CURSOR_CLI_SHA256_LINUX_X64="${CURSOR_CLI_SHA256_LINUX_X64:-}"
  CURSOR_CLI_SHA256_LINUX_ARM64="${CURSOR_CLI_SHA256_LINUX_ARM64:-}"
  CURSOR_CLI_SHA256_DARWIN_ARM64="${CURSOR_CLI_SHA256_DARWIN_ARM64:-}"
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
  SENSITIVE_ENV_NAMES="${SENSITIVE_ENV_NAMES:-CURSOR_API_KEY,GITHUB_TOKEN,GH_TOKEN}"
}

factory_load_config() {
  local config_file line key value
  config_file="$(factory_config_path)"

  FACTORY_MODEL=""
  CURSOR_CLI_VERSION=""
  CURSOR_CLI_SHA256_LINUX_X64=""
  CURSOR_CLI_SHA256_LINUX_ARM64=""
  CURSOR_CLI_SHA256_DARWIN_ARM64=""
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
      FACTORY_MODEL|CURSOR_CLI_VERSION|CURSOR_CLI_SHA256_LINUX_X64|CURSOR_CLI_SHA256_LINUX_ARM64|CURSOR_CLI_SHA256_DARWIN_ARM64|RUNNER_AUTHORIZE|RUNNER_DRY_RUN|RUNNER_IMPLEMENT|RUNNER_VERIFY_PATCH|RUNNER_PUBLISH|RUNNER_VERIFY|SETUP_COMMAND|VERIFY_SCRIPT|PROTECTED_PATH_REGEX|ALLOWED_PATH_REGEX|BRANCH_PREFIX|BASE_BRANCH|TRIGGER_LABEL|AUTHORIZED_USERS|MAX_AGENT_ROUNDS|TIMEOUT_AUTHORIZE|TIMEOUT_DRY_RUN|TIMEOUT_IMPLEMENT|TIMEOUT_VERIFY_PATCH|TIMEOUT_PUBLISH|TIMEOUT_VERIFY|SENSITIVE_ENV_NAMES)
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
  unset CURSOR_API_KEY GITHUB_TOKEN GH_TOKEN || true
  IFS=',' read -r -a _factory_secret_names <<< "${SENSITIVE_ENV_NAMES}"
  for name in "${_factory_secret_names[@]}"; do
    name="$(factory_trim "${name}")"
    if [[ -n "${name}" ]]; then
      unset "${name}" || true
    fi
  done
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
  local os="$1"
  local arch="$2"
  case "${os}/${arch}" in
    linux/x64) printf '%s' "${CURSOR_CLI_SHA256_LINUX_X64}" ;;
    linux/arm64) printf '%s' "${CURSOR_CLI_SHA256_LINUX_ARM64}" ;;
    darwin/arm64) printf '%s' "${CURSOR_CLI_SHA256_DARWIN_ARM64}" ;;
    *)
      echo "No SHA-256 pin is configured for ${os}/${arch}." >&2
      return 1
      ;;
  esac
}

factory_is_placeholder_sha() {
  local value="$1"
  [[ -z "${value}" || "${value}" == "PLACEHOLDER" || "${value}" == "TODO" ]]
}
