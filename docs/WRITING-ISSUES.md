# Writing Factory issues

A Factory run is only as safe as the issue it implements. Write a small,
reviewable task with a clear finish line.

## Use the template

Open an issue from **Factory task**. Fill in every section before adding the
trigger label.

## Scope

Name the files or directories that may change. Prefer one behavior and one
area of the tree.

Good:

- Add a unit test for the CSV comment parser in `src/parse-csv` and `tests/`.
- Fix the empty-state copy on the settings page.

Too broad:

- Refactor the application.
- Improve performance.
- Update CI and deploy.

The agent is instructed to stay inside the issue. Path guards still apply even
if the issue asks for a protected file.

## Acceptance criteria

Write criteria that a command or test can check.

Good:

- [ ] `parseCsv` ignores lines that start with `#`
- [ ] Existing tests still pass
- [ ] No files outside `src/parse-csv` and `tests/` change

Weak:

- [ ] Code is cleaner
- [ ] Works better

## Out of scope

Say what must not change: workflows, `.factory/`, deploy scripts, generated
secrets, and unrelated features.

## Verification

Point at the repository checks that `.factory/verify.sh` already runs. If the
task needs a new test, say where that test should live. Hidden holdout tests
stay in `.factory/holdout/` and are not described in detail in the issue.

## Label last

An authorized user reviews the issue, then adds the `factory` label. The label
is the start signal, not a substitute for a scoped spec.

To run a different agent than the repository default, add exactly one of
`agent:cursor`, `agent:claude`, `agent:codex`, or `agent:gemini` before the
Factory starts.
Do not add more than one `agent:` label. The Factory never applies labels.
