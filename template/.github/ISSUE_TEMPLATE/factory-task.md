---
name: Factory task
about: Scoped implementation task for the Factory workflow
title: ""
labels: ""
---

## Goal

Describe the outcome in one or two sentences.

## Scope

List the files or directories that may change. Example: `src/parser/` and `tests/parser/`.

## Out of scope

List what must not change. Workflows, `.factory/`, deploy scripts, and secrets stay out of scope.

## Acceptance criteria

- [ ] Criterion 1 is observable in tests or a command
- [ ] Criterion 2 is observable in tests or a command
- [ ] No unrelated files change

## Verification

Name the commands that prove the change. The Factory runs `.factory/verify.sh`.

## Notes

Keep the task small enough for one pull request. A repository owner reviews this
issue, then adds the `factory` label to start a run.
