#!/usr/bin/env bash
# Write user-level Cursor CLI deny config outside the workspace.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

factory_load_config

CONFIG_DIR="${CURSOR_CONFIG_DIR:?CURSOR_CONFIG_DIR must point outside the workspace}"
WORKSPACE="${GITHUB_WORKSPACE:-$(pwd)}"

case "${CONFIG_DIR}" in
  "${WORKSPACE}"|"${WORKSPACE}"/*)
    echo "CURSOR_CONFIG_DIR must be outside the workspace." >&2
    exit 1
    ;;
esac

mkdir -p "${CONFIG_DIR}"

deny_json='
      "Shell(git)",
      "Shell(git:*)",
      "Shell(gh)",
      "Shell(gh:*)",
      "Shell(sudo)",
      "Shell(sudo:*)",
      "Shell(curl)",
      "Shell(curl:*)",
      "Shell(wget)",
      "Shell(wget:*)",
      "Shell(ssh)",
      "Shell(ssh:*)",
      "Write(.github/**)",
      "Write(.factory/**)",
      "Read(.factory/holdout/**)",
      "Write(.env)",
      "Write(.env.local)",
      "Write(.env.*.local)",
      "Write(**/.env)",
      "Write(**/.env.local)",
      "Read(.env)",
      "Read(.env.local)",
      "Read(**/.env)",
      "Read(**/.env.local)"'

# Best-effort extra deny globs from a simple ^(prefix|prefix) regex.
protected_body="${PROTECTED_PATH_REGEX}"
protected_body="${protected_body#^}"
protected_body="${protected_body%\$}"
if [[ "${protected_body}" == '('*')' ]]; then
  protected_body="${protected_body#(}"
  protected_body="${protected_body%)}"
  IFS='|' read -r -a prefixes <<< "${protected_body}"
  for prefix in "${prefixes[@]}"; do
    prefix="${prefix//\\/}"
    prefix="${prefix%/}"
    if [[ -n "${prefix}" && "${prefix}" != ".github" && "${prefix}" != ".factory" ]]; then
      deny_json="${deny_json},
      \"Write(${prefix}/**)\",
      \"Read(${prefix}/**)\""
    fi
  done
fi

cat > "${CONFIG_DIR}/cli-config.json" <<EOF
{
  "version": 1,
  "editor": { "vimMode": false },
  "approvalMode": "unrestricted",
  "permissions": {
    "allow": [],
    "deny": [${deny_json}
    ]
  }
}
EOF

echo "Wrote Cursor CLI deny config to ${CONFIG_DIR}/cli-config.json"
