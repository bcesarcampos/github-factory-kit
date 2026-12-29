# Security

## Reporting

Report vulnerabilities privately through GitHub Security Advisories on this
repository. Do not open a public issue for an unfixed vulnerability.

Include the kit version, the affected script or workflow, and a reproduction
that does not contain live credentials.

## Threat model summary

The kit assumes a public implementation and private credentials.

Trusted:

- the target repository's default branch at the start of a run
- guard scripts copied from that base commit
- human review before merge

Untrusted:

- the GitHub issue body
- files edited by the agent
- the patch artifact until `verify_patch` and trusted guards accept it

The agent receives only `CURSOR_API_KEY`. Publish is the only job with contents
and pull-request write permission, and it pushes only a prefixed branch.

Safety does not depend on hiding deny rules or scripts. Those controls are
deterministic and reviewable. Secret values must still stay in each target
repository's secret store.

## Known limitations

- Bot-created pull request workflows need manual approval.
- Some plans lack native default-branch protection.
- Agent network access through package managers is unconfirmed.
- The CLI sandbox is disabled on hosted Linux runners and untested on macOS.
