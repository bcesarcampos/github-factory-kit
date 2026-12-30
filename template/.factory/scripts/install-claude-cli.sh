#!/usr/bin/env bash
# Install a pinned Claude Code CLI after SHA-256 verification for this OS/arch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ -z "${CLAUDE_CLI_VERSION}" ]]; then
  echo "CLAUDE_CLI_VERSION is not set in factory.config." >&2
  exit 1
fi

read -r OS ARCH <<< "$(factory_cli_platform)"
EXPECTED_SHA256="$(factory_provider_sha256 claude "${OS}" "${ARCH}")"
if factory_is_placeholder_sha "${EXPECTED_SHA256}"; then
  echo "SHA-256 pin for Claude CLI ${OS}/${ARCH} is missing. Set it in .factory/factory.config." >&2
  exit 1
fi

case "${OS}/${ARCH}" in
  linux/x64) PLATFORM="linux-x64" ;;
  linux/arm64) PLATFORM="linux-arm64" ;;
  darwin/arm64) PLATFORM="darwin-arm64" ;;
  *)
    echo "Unsupported Claude CLI platform: ${OS}/${ARCH}." >&2
    exit 1
    ;;
esac

DOWNLOAD_URL="https://downloads.claude.ai/claude-code-releases/${CLAUDE_CLI_VERSION}/${PLATFORM}/claude"

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

BINARY="${WORKDIR}/claude"
echo "Downloading Claude CLI ${CLAUDE_CLI_VERSION} (${PLATFORM})..."
curl -fsSL --proto '=https' --proto-redir '=https' --max-redirs 0 \
  "${DOWNLOAD_URL}" -o "${BINARY}"

ACTUAL_SHA256="$(factory_sha256 "${BINARY}")"
if [[ "${ACTUAL_SHA256}" != "${EXPECTED_SHA256}" ]]; then
  echo "Checksum verification failed for Claude CLI ${CLAUDE_CLI_VERSION} (${PLATFORM})." >&2
  echo "Expected ${EXPECTED_SHA256}, got ${ACTUAL_SHA256}." >&2
  exit 1
fi
echo "SHA-256 verified for Claude CLI ${CLAUDE_CLI_VERSION} (${PLATFORM})."

INSTALL_DIR="${HOME}/.local/share/claude-code/versions/${CLAUDE_CLI_VERSION}"
mkdir -p "${INSTALL_DIR}" "${HOME}/.local/bin"
chmod +x "${BINARY}"
mv "${BINARY}" "${INSTALL_DIR}/claude"
ln -sfn "${INSTALL_DIR}/claude" "${HOME}/.local/bin/claude"

export PATH="${HOME}/.local/bin:${PATH}"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${HOME}/.local/bin" >> "${GITHUB_PATH}"
fi

DISABLE_AUTOUPDATER=1 DISABLE_UPDATES=1 claude --version
