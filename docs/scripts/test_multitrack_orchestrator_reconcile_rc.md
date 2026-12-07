# test_multitrack_orchestrator_reconcile_rc.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What each leg asserts](#what-each-leg-asserts)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.292(E) / §11.4.50 / §11.4.135
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_orchestrator_reconcile_rc.sh`

## Overview

The **exit-status sibling** of
[`test_multitrack_orchestrator_reconcile.sh`](test_multitrack_orchestrator_reconcile.md).
That suite's own docstring honestly flags the second defect as out of its scope:
`cmd_reconcile` ran `awk '...' > tmp && mv -f tmp BIND` and then an
**unconditional** `echo "reconcile: ..."` as the subshell's last command. On a
genuine awk failure the `&&` correctly skipped the `mv` (no data loss) but the echo
still ran, so `cmd_reconcile` **always returned 0**.

This file closes that gap: `cmd_reconcile` now captures the awk pipeline's own
exit status, discards a partial tmp file, prints an `ERECONCILE:` error on stderr
and returns non-zero.

## Prerequisites

- POSIX `sh`, `bash`, an `awk`, `git`, `date`, `mktemp`, `diff`, `wc`, `grep`,
  `chmod`, `id`.
- The pinned pre-fix commit reachable for the RED leg.

## How to run

```text
sh test_multitrack_orchestrator_reconcile_rc.sh              # RED then GREEN
RED_MODE=1 sh test_multitrack_orchestrator_reconcile_rc.sh   # RED only
RED_MODE=0 sh test_multitrack_orchestrator_reconcile_rc.sh   # GREEN only
```

Default `RED_MODE=both`.

## What each leg asserts

**RED (pinned pre-fix copy, sentinel pre-seeded in `bindings.snapshot`):**

- stderr genuinely shows `syntax error` (the awk fatal fired);
- the snapshot is UNCHANGED — no data loss;
- stdout STILL prints the false-success message;
- **and the exit code is STILL 0** — the bug under test.

**GREEN (current copy), both directions:**

- **failure path** — the scratch registry dir is made read-only after
  `_ensure_dirs`, so `awk ... > tmp` genuinely fails at the redirection layer (a
  real failure, independent of the already-fixed `exp`/`xp` quirk). Asserts rc ≠ 0,
  no false-success message, an `ERECONCILE:` label on stderr, and the snapshot
  unchanged.
- **happy path** — a writable registry with a multi-event fixture reconciles with
  rc 0 and a byte-identical hand-computed snapshot, proving no regression.
- **sibling battery** — bind/heartbeat/fallback/status/unbind/reap still exit 0.

## Exit codes and evidence

Exit `0` iff FAIL is 0; three iterations must be byte-identical after
normalisation. Evidence under `$EV/results.log` (override
`MT_RECONCILE_RC_TEST_EVIDENCE_DIR`).

## Edge cases and failure modes

- The chmod-555 scratch subdirectory is restored to writable at the TOP of
  `cleanup()`, before removal — otherwise the trap leaves unremovable files.
- The RED leg needs the pinned commit; a shallow clone FAILs closed rather than
  pretending the defect was reproduced.

## Related scripts

- [`test_multitrack_orchestrator_reconcile.sh`](test_multitrack_orchestrator_reconcile.md)
  — the `exp`/`xp` guard.
- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) —
  `cmd_reconcile`.

## Last verified

2026-12-04 — the RED/GREEN assertions, the chmod technique and the cleanup order
re-read from the working tree.
