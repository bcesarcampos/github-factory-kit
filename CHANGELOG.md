# Changelog

## v0.1.2

- Stop Factory verify from running `git fetch` after `actions/checkout` with
  `persist-credentials: false`. On a private repository that fetch had no
  credentials and failed with `could not read Username`. The Factory PR guard
  now uses `github.event.pull_request.base.sha`, which a `fetch-depth: 0`
  checkout already contains. The dry-run `ls-remote` and the publish `git push`
  still authenticate with `GITHUB_TOKEN` for those commands only.

## v0.1.1

- Guard Factory patches so every added or modified text file ends with a newline.
  Deleted, binary, and empty files are skipped. The check runs in implement
  rounds, in `verify_patch` from trusted base-commit scripts, and on Factory
  pull requests.
- Run the expensive Factory verify `verify` job only for pull requests whose
  head branch starts with `BRANCH_PREFIX`. The workflow no longer runs on
  pushes, and non-Factory pull requests skip that job.
- Make the Factory `authorize` runner and the Factory verify `config` runner
  configurable through the optional repository Actions variables
  `FACTORY_RUNNER_AUTHORIZE` and `FACTORY_RUNNER_CONFIG`. Both still default
  to `ubuntu-latest`. `RUNNER_AUTHORIZE` is no longer a `factory.config` key.

## v0.1.0

Initial public kit.

- Vendored install and upgrade scripts with a SHA-256 manifest
- Single `.factory/factory.config` for model, CLI pins, runners, paths, and timeouts
- Headless Cursor CLI workflow: authorize, dry-run, implement, verify_patch, publish
- Trusted guard scripts, secret scan, path assertions, and branch prefix checks
- Repo-supplied `verify.sh` and `holdout/`
- Kit CI: shellcheck, script tests, manifest check, actionlint, and gitleaks
