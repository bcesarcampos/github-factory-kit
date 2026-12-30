# Changelog

## v0.3.2

- Treat a failed protected-path, final-newline, or verify check as a failed
  agent round, skip the expensive verify when an earlier guard already failed,
  and retry up to `MAX_AGENT_ROUNDS`. The retry prompt includes the message of
  the check that failed.
- After each agent round, append one newline to changed or new non-empty text
  files that lack it. Binary files, symlinks, deleted files, empty files,
  unchanged files, and paths the agent may not change are left untouched. The
  final-newline guard still fails on anything left over.
- Bound the failure log copied into a retry prompt to 65536 bytes, keep the
  guard messages, unique `error:` lines from the whole log, and the end of the
  log, and say in the prompt that the log was shortened. Each of those blocks
  has its own line and byte cap. The job output still prints the full log.

## v0.3.1

- Scan both legacy `AIza` Google API keys and current AI Studio
  authorization keys that start with `AQ.`.
- Deny common Gemini shell commands such as `ls` and `npm` so a denied
  exploratory command returns a permission error and the run continues.
  A command on neither list still stops `agy` at that point; the adapter
  keeps any edits already made. Fail clearly when a file write inside the
  allowed workspace is denied, or when every attempted edit was blocked by
  a permission denial. Ordinary tool errors such as a missed `edit_file`
  target do not fail the round.
- Tell the Gemini agent that the only allowed shell command is
  `bash <VERIFY_SCRIPT>` and that listing, search, read, and edit should
  use the built-in file tools.
- Show `thinking_tokens` in the pull request proof only when the provider
  reported that field.

## v0.3.0

- Add Gemini as a fourth agent provider. `AGENT_PROVIDER=gemini` and the
  per-issue label `agent:gemini` select Google's Antigravity CLI (`agy`)
  with `GEMINI_API_KEY`. Cursor remains the default.
- Pin Antigravity CLI 1.6.6 by SHA-256 for linux/x64, linux/arm64, and
  darwin/arm64, disable auto-update, run the versioned install path, and
  fail closed on a version mismatch before every round.
- Authenticate Gemini runs with `modelProvider: gemini` plus
  `GEMINI_API_KEY` only. Deny git, gh, sudo, curl, wget, and ssh, keep
  protected-path guards, and fail a round whose status is not SUCCESS or
  whose tool actions were denied.
- Record Gemini input, output, and thinking tokens in the pull request proof.
- Keep upgraded repositories working when their repo-owned `factory.config`
  does not yet contain the new Gemini keys.

## v0.2.3

- Keep every agent round on the checksum-verified CLI pin. Cursor runs pass
  `--disable-auto-update` and invoke the versioned install path. Claude runs
  set `DISABLE_AUTOUPDATER=1` and `DISABLE_UPDATES=1`. Codex runs set
  `check_for_update_on_startup=false`.
- Fail before the agent starts if the CLI version about to run differs from
  the configured pin. A mismatch is no longer recorded as a successful round.

## v0.2.2

- Pass the Claude prompt after `--` so `--allowedTools` does not swallow it.
- Build Factory round metadata from `agent-round-1.json` through the passing
  round instead of globbing `agent-round-*.json`. Codex now writes its slurped
  event file as `agent-round-N.json.raw.events`, which that glob no longer
  matches.
- Print Claude and Codex error fields when the CLI exits non-zero. Codex
  ignores a transient `error` event if the turn later completes.

## v0.2.1

- Keep the authorize job `agent_provider` output as the resolved provider.
  v0.2.0 wrote the label override first, then `load-config.sh` wrote the
  repository default again. GitHub Actions keeps the last value, so an
  `agent:claude` or `agent:codex` label did not change the implement job.

## v0.2.0

- Add `AGENT_PROVIDER` (`cursor`, `claude`, or `codex`). The default is
  `cursor`. A config that lacks the key still runs the Cursor CLI, so a
  0.1.2 install can upgrade with no config change.
- Allow one human-applied issue label, `agent:cursor`, `agent:claude`, or
  `agent:codex`, to override the repository default for that run. Unknown
  providers and multiple `agent:` labels fail in authorize and dry-run.
- Move the Cursor CLI invocation into `.factory/scripts/agents/cursor.sh`
  and add Claude Code and Codex adapters with a shared contract. Each run
  writes a normalized usage JSON file that the pull request proof renders
  with provider, model, and CLI version.
- Pin Claude Code `2.1.352` and Codex `0.180.0` to verified SHA-256 hashes.
  Install only the selected provider CLI. Pass only that provider's secret
  to the agent step. Map `OPENAI_API_KEY` to `CODEX_API_KEY` only on the
  Codex agent step.
- Keep secret scan, path guards, holdout tests, and the provider-agnostic
  `verify_patch` / publish path unchanged in behavior.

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
