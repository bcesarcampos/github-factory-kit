# Contributing

## Development

1. Create a branch from `main`.
2. Change kit-owned files under `template/` or the install and upgrade scripts.
3. If any kit-owned template file changed, regenerate the manifest:

   ```bash
   bash scripts/make-manifest.sh
   ```

4. Run the same checks as CI:

   ```bash
   shellcheck -x scripts/*.sh template/.factory/verify.sh
   shellcheck -x -P template/.factory/scripts -P template/.factory/scripts/agents template/.factory/scripts/*.sh template/.factory/scripts/agents/*.sh
   shellcheck -x -P tests tests/*.sh
   bash tests/run.sh
   bash scripts/check-manifest.sh
   ```

5. Open a pull request against `main`. Do not commit secrets, tokens, or
   repository-specific private paths.

## Versioning

`VERSION` and `template/.factory/VERSION` use semantic versions. Record user
visible changes in `CHANGELOG.md`.

## Repo-owned files

Do not put target-repository verification commands or holdout tests into the
kit template beyond the examples. Those files belong to each adopting
repository.
