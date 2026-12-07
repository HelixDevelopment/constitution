# cm_multitrack_bootstrap_idempotent.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:31:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it checks](#what-it-checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT` for **§11.4.187(4)**.

The ruler must wire itself out of the box with ONE idempotent bootstrap command, auto-invoked on every
constitution pull. Idempotence is mechanical, not a claim: a second run must be a byte-stable no-op.
Two script-level conditions decide it — repeatable creation (`mkdir -p`; a bare `mkdir` fails EEXIST on
the second run) and an existence/no-op guard (work already done is recognised, not reapplied).

## Prerequisites
bash, POSIX `grep`. Read-only: the gate does NOT execute the bootstrap (which installs a cwd-hook
symlink and validates a consumer config — running it from a gate would mutate the host, §11.4.287).

## Usage
```
scripts/gates/cm_multitrack_bootstrap_idempotent.sh [--engine-dir <dir>] [--quiet]
```

## What it checks
`mkdir -p`, `no-op`, `already` in `multitrack_bootstrap.sh`, plus `bash -n` parseability (a bootstrap
that does not parse cannot run twice at all), behind a control needle.

## Edge cases
- Missing/empty bootstrap → **BLIND (exit 2)**.
- An unparsable body FAILs the parseability leg.
- A benign comment still PASSes.

## Internal behaviour
Three fixed-string checks + one parse check + needle; `VERDICT:` line; no side-effects.

## Honest boundary
Static over the script: it proves the idempotence MECHANISMS are present, not that a second run is
byte-identical. The behavioural proof is `scripts/multitrack/test_multitrack_bootstrap.sh`, which builds
its own sandbox and asserts the second-run no-op; this gate does not replace it.

## Related scripts
- `scripts/gates/cm_multitrack_bootstrap_idempotent_mutation_test.sh` — §1.1 pair (8 cases).
- `scripts/multitrack/multitrack_bootstrap.sh` — the bootstrap under test.

## Last verified
2026-12-06T21:31:49Z — gate PASS, mutation test 8/8 PASS.
