#!/usr/bin/env bash
# Write Antigravity CLI settings for a Gemini API key session.
# Settings stay outside the workspace. modelProvider must be gemini or the
# CLI ignores GEMINI_API_KEY and asks for a Google login.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

SETTINGS_DIR="${GEMINI_CONFIG_DIR:-${HOME}/.gemini/antigravity-cli}"
WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"
MODE="${1:-implement}"
VERIFY_CMD="${VERIFY_SCRIPT:-.factory/verify.sh}"

case "${SETTINGS_DIR}" in
  "${WORKSPACE}"|"${WORKSPACE}"/*)
    echo "GEMINI_CONFIG_DIR must be outside the workspace." >&2
    exit 1
    ;;
esac

mkdir -p "${SETTINGS_DIR}"

# Deny common exploratory commands so headless mode returns a permission
# error and the run continues. Do not deny bash: that would also block
# `bash <VERIFY_SCRIPT>`. Skip a deny rule when it is the verify command
# itself or the first token of a custom VERIFY_SCRIPT.
deny_commands=(
  git gh sudo curl wget ssh
  ls cat head tail find grep rg sed awk tree pwd cd echo
  mkdir touch cp mv rm
  node npm npx pnpm yarn python python3 make sh
)

verify_base="${VERIFY_CMD%% *}"
verify_base="${verify_base##*/}"

deny_json=""
for cmd in "${deny_commands[@]}"; do
  if [[ "${cmd}" == "${VERIFY_CMD}" || "${cmd}" == "${verify_base}" ]]; then
    continue
  fi
  if [[ -n "${deny_json}" ]]; then
    deny_json="${deny_json},"$'\n'
  fi
  deny_json="${deny_json}      \"command(${cmd})\""
done
deny_json="${deny_json},
      \"write_file(.github)\",
      \"write_file(.factory)\",
      \"read_file(.factory/holdout)\",
      \"write_file(.env)\",
      \"read_file(.env)\""

allow_json='
      "read_file(*)"'

if [[ "${MODE}" != "dry-run" ]]; then
  allow_json="${allow_json},
      \"write_file(*)\",
      \"command(${VERIFY_CMD})\",
      \"command(bash ${VERIFY_CMD})\""
fi

cat > "${SETTINGS_DIR}/settings.json" <<EOF
{
  "modelProvider": "gemini",
  "toolPermission": "request-review",
  "agentMode": "accept-edits",
  "permissions": {
    "allow": [${allow_json}
    ],
    "deny": [${deny_json}
    ]
  }
}
EOF

echo "Wrote Antigravity CLI settings to ${SETTINGS_DIR}/settings.json"
