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

## 0.3.1 to 0.3.2

`upgrade.sh` updates `implement-rounds.sh`, `write-prompt.sh`, `lib.sh`,
`assert-final-newline.sh`, `VERSION`, and `MANIFEST`. It adds
`.factory/scripts/repair-final-newline.sh`. Repo-owned files stay unchanged.

v0.3.1 ran each round's checks in a subshell without `errexit`, so a failed
protected-path or final-newline guard was ignored when verify later passed.
The job then stopped at the final guards and did not start the next round.
v0.3.2 fails the round when any of those checks fail, retries up to
`MAX_AGENT_ROUNDS`, repairs a missing final newline on writable text files
the agent may change, and bounds the failure log copied into the retry
prompt. The shortened prompt keeps guard messages, unique `error:` lines
from the whole log, and the end of the log. Final guards after the last
round stay in place.

## 0.3.0 to 0.3.1

`upgrade.sh` updates the Gemini adapter, secret scan, proof output, `VERSION`,
and `MANIFEST`. Repo-owned files stay unchanged.

v0.3.0 scanned only legacy `AIza` Google API keys, failed a Gemini round for
any denied tool action, and printed `thinking_tokens: 0` for providers that
never reported that field. v0.3.1 also scans current `AQ.` authorization
keys, denies common exploratory commands so those runs can continue, keeps
edits already made if `agy` stops on an unlisted command, ignores ordinary
tool errors such as a missed `edit_file` target, and shows thinking tokens
only when the provider reported them.

## 0.2.3 to 0.3.0

`upgrade.sh` updates the Factory workflow, kit scripts, `VERSION`, and
`MANIFEST`. It adds the Gemini adapter and the pinned Antigravity CLI
installer. Repo-owned files stay unchanged.

An upgraded repository whose `.factory/factory.config` has no Gemini keys
keeps running Cursor, Claude, or Codex. Missing `GEMINI_MODEL`,
`GEMINI_CLI_VERSION`, and Gemini SHA-256 pins use kit defaults. To run
Gemini after the upgrade:

1. Add the `GEMINI_API_KEY` Actions secret.
2. Optionally set `AGENT_PROVIDER=gemini`, or create the `agent:gemini`
   label for a per-issue override.
3. Optionally add `GEMINI_MODEL`, `GEMINI_CLI_VERSION`, and the Gemini
   SHA-256 pins if you want those values in the repo-owned config.
4. Add `GEMINI_API_KEY` to `SENSITIVE_ENV_NAMES` if that key is set in the
   repo-owned config. The kit also appends the name when it is missing.

See [PROVIDERS.md](PROVIDERS.md).

## 0.2.2 to 0.2.3

`upgrade.sh` updates the provider adapters, CLI installers, Factory workflow,
`VERSION`, and `MANIFEST`. Repo-owned files stay unchanged.

v0.2.2 verified the Cursor CLI checksum at install time, then launched
whatever `agent` resolved to later in the same job. The Cursor CLI can
auto-update in the background during an agent session and retarget
`~/.local/bin/agent`, so a later round could run a version nobody verified.
v0.2.3 disables that auto-update, runs the versioned install path, and fails
before each round if the CLI version does not match the configured pin.
Claude and Codex runs get the same fail-closed version check. Claude native
installs can auto-update, so those runs disable updates. The Codex package
layout used by the kit did not replace its own binary in local checks; the
startup update check is still turned off.

## 0.2.1 to 0.2.2

`upgrade.sh` updates the Claude and Codex adapters, `implement-rounds.sh`,
`VERSION`, and `MANIFEST`. Repo-owned files stay unchanged.

v0.2.1 Claude runs could fail because the prompt was parsed as another
`--allowedTools` value. Codex runs could pass verification and then fail
while writing `agent-meta.json`, because a Codex intermediate file matched
the `agent-round-*.json` glob. v0.2.2 fixes both.

## 0.2.0 to 0.2.1

`upgrade.sh` updates `authorize` output handling, `VERSION`, and `MANIFEST`.
Repo-owned files stay unchanged.

In v0.2.0, `authorize` wrote the resolved `agent_provider` and then
`load-config.sh` wrote the repository default `AGENT_PROVIDER` to the same
output key. GitHub Actions keeps the last value, so a per-issue
`agent:claude` or `agent:codex` label did not select that provider. v0.2.1
writes `agent_provider` once, using the resolved value.

## 0.1.2 to 0.2.0

`upgrade.sh` updates the Factory workflows, kit scripts, `VERSION`, and
`MANIFEST`. It adds provider adapters under `.factory/scripts/agents/` and
pinned installers for Claude Code and Codex. Repo-owned files stay unchanged.

Cursor users need no config change. A `.factory/factory.config` that lacks
`AGENT_PROVIDER` still runs the Cursor CLI with `CURSOR_API_KEY`, matching
v0.1.2. Keep the existing `CURSOR_API_KEY` secret.

To use Claude or Codex after the upgrade, add the matching secret, optionally
set `AGENT_PROVIDER`, and optionally create the `agent:claude` or
`agent:codex` labels. See [PROVIDERS.md](PROVIDERS.md). New Claude and Codex
pins have kit defaults, so an upgraded Cursor config can select those
providers later without rewriting every pin. Cursor CLI pins stay in the
repo-owned config as before.

## 0.1.1 to 0.1.2

`upgrade.sh` updates `.github/workflows/factory-verify.yml`,
`.github/workflows/factory.yml`, `VERSION`, and `MANIFEST`. Repo-owned files
stay unchanged.

Factory verify no longer runs `git fetch` after checkout. Private repositories
need this: checkout sets `persist-credentials: false`, so a later fetch has no
credentials. The Factory PR guard copies trusted scripts and asserts paths
against `github.event.pull_request.base.sha`. Keep `fetch-depth: 0` on that
job so the base commit is present locally.

## 0.1.0 to 0.1.1

`upgrade.sh` adds `.factory/scripts/assert-final-newline.sh` and updates the
Factory workflows, `implement-rounds.sh`, `write-prompt.sh`, `VERSION`, and
`MANIFEST`. Repo-owned files stay unchanged.

Factory verify now runs the expensive `verify` job only for pull requests
whose head branch starts with `BRANCH_PREFIX`. It no longer runs on
non-Factory pull requests or on pushes to the default branch.

The `authorize` and Factory verify `config` runners default to
`ubuntu-latest`. To override them, set the optional repository Actions
variables `FACTORY_RUNNER_AUTHORIZE` and `FACTORY_RUNNER_CONFIG`.
`RUNNER_AUTHORIZE` in an existing `.factory/factory.config` is ignored and
may be deleted. The loader still accepts that leftover key so upgrades do
not fail on a repo-owned config file.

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
