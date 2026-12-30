#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/helpers.sh"

target="$(make_temp_repo)"
cleanup() {
  rm -rf "${target}"
}
trap cleanup EXIT

install_kit "${target}"

# Simulate a v0.2.3 repo-owned config that upgrades never overwrite.
python3 - <<'PY' "${target}/.factory/factory.config"
from pathlib import Path
import sys
path = Path(sys.argv[1])
keep = []
for line in path.read_text().splitlines():
    if line.startswith("GEMINI_") or line.startswith("# Gemini") or line.startswith("# Effort-suffixed"):
        continue
    if line.startswith("SENSITIVE_ENV_NAMES="):
        keep.append("SENSITIVE_ENV_NAMES=CURSOR_API_KEY,ANTHROPIC_API_KEY,OPENAI_API_KEY,CODEX_API_KEY,GITHUB_TOKEN,GH_TOKEN")
        continue
    if "agent:gemini" in line or "codex | gemini" in line:
        continue
    keep.append(line)
path.write_text("\n".join(keep) + "\n")
PY

provider="$(
  cd "${target}"
  # shellcheck disable=SC1091
  source .factory/scripts/lib.sh
  factory_load_config
  factory_resolve_provider
)"
[[ "${provider}" == "cursor" ]] || fail "upgraded config without AGENT_PROVIDER change must stay cursor"

# shellcheck disable=SC1091
source "${target}/.factory/scripts/lib.sh"
export FACTORY_CONFIG="${target}/.factory/factory.config"
factory_load_config
[[ "${GEMINI_MODEL}" == "gemini-4-hydrogen" ]] || fail "missing GEMINI_MODEL must default to gemini-4-hydrogen"
[[ "${GEMINI_CLI_VERSION}" == "1.6.6" ]] || fail "missing GEMINI_CLI_VERSION must default to the kit pin"
[[ "${SENSITIVE_ENV_NAMES}" == *GEMINI_API_KEY* ]] || fail "upgraded SENSITIVE_ENV_NAMES must still scan GEMINI_API_KEY"

# Other providers must still resolve.
for want in cursor claude codex; do
  python3 - <<PY "${target}/.factory/factory.config" "${want}"
from pathlib import Path
import sys
path = Path(sys.argv[1])
provider = sys.argv[2]
lines = []
found = False
for line in path.read_text().splitlines():
    if line.startswith("AGENT_PROVIDER="):
        lines.append(f"AGENT_PROVIDER={provider}")
        found = True
    else:
        lines.append(line)
if not found:
    lines.append(f"AGENT_PROVIDER={provider}")
path.write_text("\n".join(lines) + "\n")
PY
  got="$(
    cd "${target}"
    # shellcheck disable=SC1091
    source .factory/scripts/lib.sh
    factory_load_config
    factory_resolve_provider
  )"
  [[ "${got}" == "${want}" ]] || fail "upgraded config must still select ${want}"
done

pass "upgraded repo-owned config without Gemini keys still loads the other providers"
