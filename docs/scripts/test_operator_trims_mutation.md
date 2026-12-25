# tests/context/test_operator_trims_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Paired mutants of `scripts/context/operator_trims.py`. A clean copy must pass the suite (control), then each mutant (skip the backup
check, skip the changed-after-plan check, wrong restore mode, print a setting value, miss aliases through a link, no rollback, a
plan that writes, world-readable backups, allow `--hooks`, disable a kept plugin, accept an odd fence line, unchecked manifest or backup
hashes, signals not ignored or dropped during apply or rollback, a failed rollback stopping the rest, a left-as-is state reported as rolled back, a project-name guard that skips unreadable or huge files or ignores walk errors, linked directories or FIFOs, apply without a target, unknown plugin accepted, fault injection honoured without the testing flag, and more) must make the
suite fail. It runs the whole suite once per mutant, so it is slow (tier heavy).

## Related scripts
[test_operator_trims.md](test_operator_trims.md), [operator_trims.md](operator_trims.md).
