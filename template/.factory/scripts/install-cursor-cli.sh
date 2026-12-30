#!/usr/bin/env bash
# Install a pinned Cursor CLI after SHA-256 verification for this OS/arch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ -z "${CURSOR_CLI_VERSION}" ]]; then
  echo "CURSOR_CLI_VERSION is not set in factory.config." >&2
  exit 1
fi

read -r OS ARCH <<< "$(factory_cli_platform)"
EXPECTED_SHA256="$(factory_cli_sha256 "${OS}" "${ARCH}")"
if factory_is_placeholder_sha "${EXPECTED_SHA256}"; then
  echo "SHA-256 pin for ${OS}/${ARCH} is missing. Set it in .factory/factory.config." >&2
  exit 1
fi

DOWNLOAD_URL="https://downloads.cursor.com/lab/${CURSOR_CLI_VERSION}/${OS}/${ARCH}/agent-cli-package.tar.gz"

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

ARCHIVE="${WORKDIR}/agent-cli-package.tar.gz"
EXTRACT_DIR="${WORKDIR}/extract"
mkdir -p "${EXTRACT_DIR}"

echo "Downloading Cursor CLI ${CURSOR_CLI_VERSION} (${OS}/${ARCH})..."
curl -fsSL --proto '=https' --proto-redir '=https' --max-redirs 0 \
  "${DOWNLOAD_URL}" -o "${ARCHIVE}"

ACTUAL_SHA256="$(factory_sha256 "${ARCHIVE}")"
if [[ "${ACTUAL_SHA256}" != "${EXPECTED_SHA256}" ]]; then
  echo "Checksum verification failed for Cursor CLI ${CURSOR_CLI_VERSION} (${OS}/${ARCH})." >&2
  echo "Expected ${EXPECTED_SHA256}, got ${ACTUAL_SHA256}." >&2
  exit 1
fi
echo "SHA-256 verified for Cursor CLI ${CURSOR_CLI_VERSION} (${OS}/${ARCH})."

tar --strip-components=1 -xzf "${ARCHIVE}" -C "${EXTRACT_DIR}"

INSTALL_DIR="${HOME}/.local/share/cursor-agent/versions/${CURSOR_CLI_VERSION}"
mkdir -p "${HOME}/.local/share/cursor-agent/versions" "${HOME}/.local/bin"
rm -rf "${INSTALL_DIR}"
mv "${EXTRACT_DIR}" "${INSTALL_DIR}"
ln -sfn "${INSTALL_DIR}/cursor-agent" "${HOME}/.local/bin/agent"
ln -sfn "${INSTALL_DIR}/cursor-agent" "${HOME}/.local/bin/cursor-agent"

export PATH="${HOME}/.local/bin:${PATH}"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${HOME}/.local/bin" >> "${GITHUB_PATH}"
fi

agent --disable-auto-update --version
