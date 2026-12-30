#!/usr/bin/env bash
# Install a pinned Antigravity CLI after SHA-256 verification for this OS/arch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ -z "${GEMINI_CLI_VERSION}" ]]; then
  echo "GEMINI_CLI_VERSION is not set in factory.config." >&2
  exit 1
fi

read -r OS ARCH <<< "$(factory_cli_platform)"
EXPECTED_SHA256="$(factory_provider_sha256 gemini "${OS}" "${ARCH}")"
if factory_is_placeholder_sha "${EXPECTED_SHA256}"; then
  echo "SHA-256 pin for Antigravity CLI ${OS}/${ARCH} is missing. Set it in .factory/factory.config." >&2
  exit 1
fi

case "${OS}/${ARCH}" in
  linux/x64) PACKAGE="agy_cli_linux_x64.tar.gz" ;;
  linux/arm64) PACKAGE="agy_cli_linux_arm64.tar.gz" ;;
  darwin/arm64) PACKAGE="agy_cli_mac_arm64.tar.gz" ;;
  *)
    echo "Unsupported Antigravity CLI platform: ${OS}/${ARCH}." >&2
    exit 1
    ;;
esac

DOWNLOAD_URL="https://github.com/google-antigravity/antigravity-cli/releases/download/${GEMINI_CLI_VERSION}/${PACKAGE}"

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

ARCHIVE="${WORKDIR}/${PACKAGE}"
EXTRACT_DIR="${WORKDIR}/extract"
mkdir -p "${EXTRACT_DIR}"

echo "Downloading Antigravity CLI ${GEMINI_CLI_VERSION} (${OS}/${ARCH})..."
# GitHub release downloads redirect to objects.githubusercontent.com.
curl -fsSL --proto '=https' --proto-redir '=https' \
  "${DOWNLOAD_URL}" -o "${ARCHIVE}"

ACTUAL_SHA256="$(factory_sha256 "${ARCHIVE}")"
if [[ "${ACTUAL_SHA256}" != "${EXPECTED_SHA256}" ]]; then
  echo "Checksum verification failed for Antigravity CLI ${GEMINI_CLI_VERSION} (${OS}/${ARCH})." >&2
  echo "Expected ${EXPECTED_SHA256}, got ${ACTUAL_SHA256}." >&2
  exit 1
fi
echo "SHA-256 verified for Antigravity CLI ${GEMINI_CLI_VERSION} (${OS}/${ARCH})."

tar -xzf "${ARCHIVE}" -C "${EXTRACT_DIR}"
if [[ ! -x "${EXTRACT_DIR}/antigravity" ]]; then
  echo "Antigravity package did not contain antigravity." >&2
  exit 1
fi

INSTALL_DIR="${HOME}/.local/share/antigravity-cli/versions/${GEMINI_CLI_VERSION}"
mkdir -p "${HOME}/.local/share/antigravity-cli/versions" "${HOME}/.local/bin"
rm -rf "${INSTALL_DIR}"
mv "${EXTRACT_DIR}" "${INSTALL_DIR}"
ln -sfn "${INSTALL_DIR}/antigravity" "${HOME}/.local/bin/agy"

export PATH="${HOME}/.local/bin:${PATH}"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${HOME}/.local/bin" >> "${GITHUB_PATH}"
fi

AGY_CLI_DISABLE_AUTO_UPDATE=true "${INSTALL_DIR}/antigravity" --version
