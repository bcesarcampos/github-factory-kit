#!/usr/bin/env bash
# Repo-supplied verification. Replace the commands below with this repository's
# lint, typecheck, test, and build steps. Kit upgrades never overwrite this file.
set -euo pipefail

echo "Edit .factory/verify.sh with this repository's verification commands." >&2
echo "Expected steps: lint, typecheck, test, and build." >&2
echo "If this repository has hidden tests, run them from .factory/holdout/ here." >&2
exit 1
