# Upgrade

Target repositories vendor a pinned kit version. Upgrade by copying a newer
kit checkout into the target repository and opening a pull request.

## Steps

1. Check out the kit version you intend to install.
2. From that kit checkout, run:

   ```bash
   bash scripts/upgrade.sh /path/to/target-repo
   ```

3. If `upgrade.sh` reports locally modified kit files, resolve those files by
   hand. The script leaves them unchanged and does not rewrite `MANIFEST` until
   every kit-owned file matches the installed manifest.
4. Review the diff. Confirm that `.factory/factory.config`, `.factory/verify.sh`,
   and `.factory/holdout/` are unchanged unless you edited them on purpose.
5. Open an upgrade pull request, run a Factory dry run after merge, and keep
   the previous version available for rollback.

## 0.1.0 to 0.1.1

This is a plain kit-owned file update. `upgrade.sh` adds
`.factory/scripts/assert-final-newline.sh` and updates the Factory workflows,
`implement-rounds.sh`, `write-prompt.sh`, `VERSION`, and `MANIFEST`.
Repo-owned files stay unchanged. No config keys change.

## What upgrade changes

Kit-owned files:

- `.github/workflows/factory.yml`
- `.github/workflows/factory-verify.yml`
- `.github/ISSUE_TEMPLATE/factory-task.md`
- `.factory/scripts/`
- `.factory/VERSION`
- `.factory/MANIFEST`

Repo-owned files, never overwritten:

- `.factory/factory.config`
- `.factory/verify.sh`
- `.factory/holdout/`

## Rollback

Revert the upgrade pull request. The previous vendored files return with that
revert. No runtime service in this kit repository needs to be rolled back,
because target repositories do not call it.
