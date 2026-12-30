# Choosing a coding agent

Factory can run one coding agent per run:

| Provider | Default | CLI | Secret |
| --- | --- | --- | --- |
| `cursor` | yes | Cursor CLI | `CURSOR_API_KEY` |
| `claude` | no | Claude Code CLI | `ANTHROPIC_API_KEY` |
| `codex` | no | OpenAI Codex CLI | `OPENAI_API_KEY` |
| `gemini` | no | Antigravity CLI (`agy`) | `GEMINI_API_KEY` |

Set the repository default in `.factory/factory.config`:

```bash
AGENT_PROVIDER=cursor
```

A config that lacks `AGENT_PROVIDER` behaves as `cursor`, matching v0.1.2.
Existing Cursor installs can upgrade from 0.1.2 to 0.2.0 with no config change.

## Per-issue override

An authorized user may add one of these labels to an issue:

- `agent:cursor`
- `agent:claude`
- `agent:codex`
- `agent:gemini`

That label overrides `AGENT_PROVIDER` for the run. The Factory never applies
labels. Unknown `agent:` labels, an unknown `AGENT_PROVIDER`, or more than one
`agent:` label fail in `authorize` and dry-run with a clear error.

Create the labels in the target repository before using them. Apply the
provider label before or together with the `factory` trigger label. If you add
the provider label after `factory`, dispatch Factory with the issue number.

## Secrets

Store only names in docs and config. Never commit secret values.

Each run receives only the selected provider's secret:

- `cursor` uses `CURSOR_API_KEY`
- `claude` uses `ANTHROPIC_API_KEY`
- `codex` uses `OPENAI_API_KEY`, mapped to `CODEX_API_KEY` only on the step
  that runs the agent
- `gemini` uses `GEMINI_API_KEY` only on the step that runs the agent

Do not set `OPENAI_API_KEY`, `CODEX_API_KEY`, or `GEMINI_API_KEY` at GitHub
Actions job level. Gemini runs do not use a Google login or a cloud project.
The adapter writes `modelProvider: gemini` into the Antigravity settings
file; the environment variable alone has no effect.
The agent job still has no contents or pull-request write token. Publish stays
a separate job.


See [ADOPTION.md](ADOPTION.md) for repository setup and
[../docs/.env.example](.env.example) for secret names.

## Models and CLI pins

| Provider | Model key | CLI pin |
| --- | --- | --- |
| `cursor` | `FACTORY_MODEL` | `CURSOR_CLI_VERSION` and SHA-256 pins |
| `claude` | `CLAUDE_MODEL` | `CLAUDE_CLI_VERSION` and SHA-256 pins |
| `codex` | `CODEX_MODEL` | `CODEX_CLI_VERSION` and SHA-256 pins |
| `gemini` | `GEMINI_MODEL` | `GEMINI_CLI_VERSION` and SHA-256 pins |

Installers download an exact version and fail closed if the SHA-256 does not
match. Do not use `@latest`.

Each adapter then checks the CLI version again immediately before the agent
starts, in every round. If the reported version differs from the configured
pin, the run fails with a mismatch error and the agent is not started.

Cursor runs pass `--disable-auto-update` and invoke the versioned install
under `~/.local/share/cursor-agent/versions/<pin>/`. Claude runs set
`DISABLE_AUTOUPDATER=1` and `DISABLE_UPDATES=1`. Codex runs set
`check_for_update_on_startup=false`. Gemini runs set
`AGY_CLI_DISABLE_AUTO_UPDATE=true` and invoke the versioned install under
`~/.local/share/antigravity-cli/versions/<pin>/`.

The default Gemini model is `gemini-4-hydrogen`. The Antigravity CLI accepts
that slug with a Gemini API key. `agy models` also lists effort-suffixed
names such as `gemini-4-hydrogen-high`.

Claude runs are also bounded by `CLAUDE_MAX_TURNS`.

## Proof

The Factory pull request proof lists provider, model, and CLI version for
every provider. `thinking_tokens` appears only when the selected provider
reported that field. Secret scan, path guards, and holdout tests still run
after the agent finishes, independent of provider.

Gemini denies common exploratory commands such as `ls` and `npm`. Those
denials return a permission error to the model and the run continues. A
command that is on neither the allow list nor the deny list is soft-denied
and `agy` stops at that point, still exiting 0. The adapter keeps any edits
already made. Verification and patch guards still decide whether the result
is acceptable. A denied write inside the allowed workspace, or a run whose
edits were all blocked, fails the round. Factory Gemini runs do not honour
`GOOGLE_GEMINI_BASE_URL`. The Gemini prompt tells the agent that the only
allowed shell command is `bash <VERIFY_SCRIPT>`.
