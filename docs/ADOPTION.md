# Adoption

This guide installs a pinned copy of github-factory-kit into one target
repository. Repeat it for each repository. Do not share secrets across repos.

## 1. Install the template

From a checkout of this kit:

```bash
bash scripts/install.sh /path/to/target-repo
```

`install.sh` copies `template/` into the target checkout. It refuses to
overwrite existing kit-owned files. If `.factory/factory.config`,
`.factory/verify.sh`, or `.factory/holdout/` already exist, they are kept.

Open a pull request with the copied files. Do not push the install directly to
the default branch if your process requires review.

## 2. Fill in repo-owned files

Edit `.factory/factory.config`:

- set `SETUP_COMMAND` to the repository's install command, for example `npm ci`
- set runner labels per job if some jobs need macOS. The `authorize` job and
  the Factory verify `config` job cannot read this file before GitHub chooses
  a runner. They default to `ubuntu-latest`. To change them, set the optional
  repository Actions variables `FACTORY_RUNNER_AUTHORIZE` and
  `FACTORY_RUNNER_CONFIG`.
- set `PROTECTED_PATH_REGEX` and optional `ALLOWED_PATH_REGEX`
- confirm Cursor CLI version and SHA-256 pins for every OS/arch you will use
- leave `AGENT_PROVIDER=cursor` unless this repository should default to
  Claude, Codex, or Gemini. See [PROVIDERS.md](PROVIDERS.md).
- if you select `claude`, `codex`, or `gemini`, confirm that provider's model
  and CLI pins
- leave `AUTHORIZED_USERS` empty to allow only the repository owner

Edit `.factory/verify.sh` so it runs lint, typecheck, test, and build.

Add hidden tests under `.factory/holdout/` if the repository needs them, and
invoke those tests from `verify.sh`.

## 3. Manual repository setup

These steps are not performed by the kit.

1. Add the Actions secret for the provider this repository will run:
   `CURSOR_API_KEY` for `cursor`, `ANTHROPIC_API_KEY` for `claude`,
   `OPENAI_API_KEY` for `codex`, or `GEMINI_API_KEY` for `gemini`. A
   Cursor-only install still needs only `CURSOR_API_KEY`. Store names in
   docs and config; never commit the value.
   See [PROVIDERS.md](PROVIDERS.md) and [.env.example](.env.example).
2. Create the `factory` label, or the label named by `TRIGGER_LABEL`.
   If humans will override the provider per issue, also create `agent:cursor`,
   `agent:claude`, `agent:codex`, and `agent:gemini`. The Factory never
   applies labels.
3. In repository settings, allow GitHub Actions to create pull requests:
   Settings → Actions → General → Workflow permissions. Choose read and write
   permissions if your process uses that setting, and enable
   "Allow GitHub Actions to create and approve pull requests".
4. After the Factory opens a pull request, approve the workflow runs. Pull
   requests opened by `github-actions[bot]` stay in `action_required` until a
   user with write access approves them.
5. Factory verify runs the expensive `verify` job only on pull requests whose
   head branch starts with `BRANCH_PREFIX`. Non-Factory pull requests and
   pushes to the default branch are covered by the repository's own CI. Do
   not mark the Factory verify `verify` job as a required status check for
   all pull requests. GitHub reports a skipped job as success, so a skipped
   `verify` job does not block merges, but it is the wrong merge gate for
   ordinary pull requests. Require the repository's own CI instead. Keep the
   Factory verify workflow running on every pull request; do not add path or
   branch filters that skip the whole workflow, or a required check can stay
   pending.

### Optional GitHub App token

The default publish job uses `GITHUB_TOKEN`. That keeps the provider secret
count at one for a single-provider repository and requires manual approval of
bot-created pull request workflows.

A GitHub App installation token created only in the `publish` job can open pull
requests that start CI without that approval. The tradeoff is operational: you
create and install the App, grant contents and pull-request permissions on the
target repository only, and store the App private key as a secret in that
repository. v0.1.0 does not ship App-token wiring. Prefer `GITHUB_TOKEN` unless
the approval step is too costly.

A long-lived personal access token is a weaker option: it is tied to a user
account, needs rotation, and acts as that user if it leaks.

## 4. Dry run

On the default branch, run **Actions → Factory → Run workflow**:

- `dry_run`: true
- `issue_number`: empty

The dry run installs the pinned CLI for the selected provider, checks that the
matching secret is present without printing it, runs a read-only prompt, and
checks pull-request API and Git-over-HTTPS read access. It does not create a
branch or pull request. If you pass an issue number, `agent:` labels on that
issue override `AGENT_PROVIDER`.

## 5. First task

1. Open an issue from the Factory task template.
2. Review the scope and acceptance criteria.
3. An authorized user adds the `factory` label, or dispatches Factory with
   `dry_run: false` and the issue number. To override the repository default
   agent, add exactly one of `agent:cursor`, `agent:claude`, `agent:codex`,
   or `agent:gemini`
   before the run starts.

The workflow opens a pull request with a proof summary. Review it, approve CI,
and merge manually if the change is acceptable.

## Rollback

Close the Factory pull request and delete the `factory/...` branch. The default
branch is unchanged. To remove the kit, revert the install pull request.
