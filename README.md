# github-factory-kit

github-factory-kit turns a labeled GitHub issue into a verified pull request.
A headless coding agent edits files in GitHub Actions. The default agent is the
Cursor CLI. A repository can also select Claude Code, OpenAI Codex, or
Gemini through the Antigravity CLI. Deterministic
scripts then check the patch, re-run the repository's own verification on a clean
base commit, and open a pull request for human review.

The kit is copied into each target repository at a pinned version. Nothing in a
target repository calls this repository at runtime. There are no cross-repo
reusable workflows and no shared secrets.

## Flow

```mermaid
flowchart TD
  issue[Owner labels a scoped issue] --> authorize[authorize]
  authorize -->|dry run| dry[dry-run]
  authorize -->|implement| implement[implement: agent edits files]
  implement --> verifyPatch[verify_patch: re-apply patch on base SHA]
  verifyPatch --> publish[publish: push factory branch and open PR]
  publish --> review[Human review and merge]
```

## Security model

Safety does not depend on hiding the guardrails. The scripts, workflows, and
deny rules are public and auditable. A run is constrained by:

- owner or configured-user authorization
- an edit-only agent started with `env -i` and only the selected provider secret
- deny rules for `git`, `gh`, `sudo`, `curl`, `wget`, `ssh`, and protected paths
- trusted guard scripts copied from the base commit
- a secret scan, path assertions, a final-newline check, and a dedicated branch prefix
- a `verify_patch` job that re-applies the patch on a clean checkout
- a `publish` job that is the only job with contents and pull-request write access

Credentials stay in each target repository's Actions secrets. The kit never
merges and never pushes to the base branch.

## Quickstart

1. Copy a pinned checkout of this repository.
2. Install the template into a target checkout:

   ```bash
   bash scripts/install.sh /path/to/target-repo
   ```

3. Edit `.factory/factory.config` and `.factory/verify.sh` in the target repo.
   Leave `AGENT_PROVIDER=cursor` unless you intend to use Claude or Codex.
   See [docs/PROVIDERS.md](docs/PROVIDERS.md).
4. Open an install pull request, then complete the manual setup in
   [docs/ADOPTION.md](docs/ADOPTION.md).
5. Run the Factory workflow with `dry_run: true`.
6. Write a scoped issue as described in [docs/WRITING-ISSUES.md](docs/WRITING-ISSUES.md)
   and add the `factory` label.

## Layout

| Path | Role |
| --- | --- |
| `template/` | Files copied into a target repository |
| `scripts/install.sh` | First-time vendored install |
| `scripts/upgrade.sh` | Upgrade kit-owned files |
| `scripts/make-manifest.sh` | Regenerate `template/.factory/MANIFEST` |
| `docs/` | Adoption, upgrade, provider, and issue-writing guides |

Repo-owned files in a target repository are `.factory/factory.config`,
`.factory/verify.sh`, and `.factory/holdout/`. Upgrades never overwrite them.

## Known limitations

- Pull requests opened by `github-actions[bot]` need a write-access user to
  approve workflow runs.
- Some GitHub plans do not offer native protection for the default branch. The
  kit still refuses to push there, and merge remains a human action.
- npm and general network access from inside the agent are unconfirmed. `curl`
  and `wget` are denied. Gemini runs also deny common package-manager
  commands such as `npm` and `npx`.
- The Cursor CLI sandbox is disabled because it is unavailable on hosted Linux
  runners and untested on macOS.
- Claude Code, Codex, and Antigravity CLI sandbox and permission flags have
  been checked against the pinned versions. Kit CI does not make paid
  provider API calls.
- The ESLint `eol-last` rule is deprecated. Keep files ending with a newline.

## License

Apache-2.0. See [LICENSE](LICENSE).
