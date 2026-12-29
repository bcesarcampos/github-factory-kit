# Holdout tests

This directory belongs to the target repository. Kit upgrades never overwrite it.

Put hidden tests here that the implementation agent must not read or edit. The
default protected-path rule covers `.factory/`, so Factory patches cannot change
these files.

Invoke the holdout suite from `.factory/verify.sh` so the same checks run during
agent rounds, in `verify_patch`, and in the Factory verify workflow.

Do not commit secrets, credentials, or production data in this directory.
