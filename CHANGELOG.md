# Changelog

## v0.1.0

Initial public kit.

- Vendored install and upgrade scripts with a SHA-256 manifest
- Single `.factory/factory.config` for model, CLI pins, runners, paths, and timeouts
- Headless Cursor CLI workflow: authorize, dry-run, implement, verify_patch, publish
- Trusted guard scripts, secret scan, path assertions, and branch prefix checks
- Repo-supplied `verify.sh` and `holdout/`
- Kit CI: shellcheck, script tests, manifest check, actionlint, and gitleaks
