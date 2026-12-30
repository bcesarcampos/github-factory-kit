#!/usr/bin/env bash
# Install the pinned CLI for the selected agent provider.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

PROVIDER="${FACTORY_AGENT_PROVIDER:-}"
if [[ -z "${PROVIDER}" ]]; then
  PROVIDER="$(factory_resolve_provider)"
fi
if ! factory_is_known_provider "${PROVIDER}"; then
  echo "Unknown agent provider '${PROVIDER}'. Use cursor, claude, codex, or gemini." >&2
  exit 1
fi

case "${PROVIDER}" in
  cursor)
    bash "${SCRIPT_DIR}/install-cursor-cli.sh"
    ;;
  claude)
    bash "${SCRIPT_DIR}/install-claude-cli.sh"
    ;;
  codex)
    bash "${SCRIPT_DIR}/install-codex-cli.sh"
    ;;
  gemini)
    bash "${SCRIPT_DIR}/install-gemini-cli.sh"
    ;;
esac
