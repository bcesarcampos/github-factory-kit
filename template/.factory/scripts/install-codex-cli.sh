#!/usr/bin/env bash
# Install a pinned Codex CLI package after SHA-256 verification for this OS/arch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

if [[ -z "${CODEX_CLI_VERSION}" ]]; then
  echo "CODEX_CLI_VERSION is not set in factory.config." >&2
  exit 1
fi

read -r OS ARCH <<< "$(factory_cli_platform)"
EXPECTED_SHA256="$(factory_provider_sha256 codex "${OS}" "${ARCH}")"
if factory_is_placeholder_sha "${EXPECTED_SHA256}"; then
  echo "SHA-256 pin for Codex CLI ${OS}/${ARCH} is missing. Set it in .factory/factory.config." >&2
  exit 1
fi

case "${OS}/${ARCH}" in
  linux/x64) PACKAGE="codex-package-x86_64-unknown-linux-musl.tar.gz" ;;
  linux/arm64) PACKAGE="codex-package-aarch64-unknown-linux-musl.tar.gz" ;;
  darwin/arm64) PACKAGE="codex-package-aarch64-apple-darwin.tar.gz" ;;
  *)
    echo "Unsupported Codex CLI platform: ${OS}/${ARCH}." >&2
    exit 1
    ;;
esac

DOWNLOAD_URL="https://github.com/openai/codex/releases/download/rust-v${CODEX_CLI_VERSION}/${PACKAGE}"

WORKDIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

ARCHIVE="${WORKDIR}/${PACKAGE}"
EXTRACT_DIR="${WORKDIR}/extract"
mkdir -p "${EXTRACT_DIR}"

echo "Downloading Codex CLI ${CODEX_CLI_VERSION} (${OS}/${ARCH})..."
# GitHub release downloads redirect to objects.githubusercontent.com.
curl -fsSL --proto '=https' --proto-redir '=https' \
  "${DOWNLOAD_URL}" -o "${ARCHIVE}"

ACTUAL_SHA256="$(factory_sha256 "${ARCHIVE}")"
if [[ "${ACTUAL_SHA256}" != "${EXPECTED_SHA256}" ]]; then
  echo "Checksum verification failed for Codex CLI ${CODEX_CLI_VERSION} (${OS}/${ARCH})." >&2
  echo "Expected ${EXPECTED_SHA256}, got ${ACTUAL_SHA256}." >&2
  exit 1
fi
echo "SHA-256 verified for Codex CLI ${CODEX_CLI_VERSION} (${OS}/${ARCH})."

tar -xzf "${ARCHIVE}" -C "${EXTRACT_DIR}"
if [[ ! -x "${EXTRACT_DIR}/bin/codex" ]]; then
  echo "Codex package did not contain bin/codex." >&2
  exit 1
fi

INSTALL_DIR="${HOME}/.local/share/codex/versions/${CODEX_CLI_VERSION}"
mkdir -p "${HOME}/.local/share/codex/versions" "${HOME}/.local/bin"
rm -rf "${INSTALL_DIR}"
mv "${EXTRACT_DIR}" "${INSTALL_DIR}"
ln -sfn "${INSTALL_DIR}/bin/codex" "${HOME}/.local/bin/codex"

export PATH="${HOME}/.local/bin:${PATH}"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${HOME}/.local/bin" >> "${GITHUB_PATH}"
fi

codex -c check_for_update_on_startup=false --version
