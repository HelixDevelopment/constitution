# test_multitrack_owner_lock_probe_race.sh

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
- [The three cases](#the-three-cases)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.201(1) / §11.4.50 / §11.4.119 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_owner_lock_probe_race.sh`

## Overview

Guards the probe-vs-acquire race in
[`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md).

`check` transiently acquires the exclusive flock for the fork+exec window of
`true`. `run` used single-shot `flock -n`, so a would-be owner whose acquire landed
inside a concurrent probe's held window was **permanently** refused — quoting the
stale `.holder` metadata (a dead pid) as its "owner". Measured on the pre-fix tool:
2/30 stress iterations plus 1/3 full suite runs. The fix is `flock -w 2`.

## Prerequisites

- `bash`, `flock` (util-linux), `readlink`, `sha256sum`, `mktemp`.
- Hermetic: everything under a fresh `mktemp -d`; it starts and reaps its own
  short-lived lock holders.

## How to run

```text
test_multitrack_owner_lock_probe_race.sh
```

No arguments, no environment inputs, no RED_MODE switch.

## The three cases

| Case | Shape | Assertion |
| --- | --- | --- |
| T1 | golden-good: a 0.5 s transient holder | `run` MUST acquire |
| T2 | negative control: a genuine live owner | `run` MUST still be refused |
| T3 | §1.1 mutation: revert `-w 2` → `-n` in a COPY | T1's case MUST fail on the mutated copy |

T2 is what stops the "fix" from degenerating into "never refuse anything". T3 is
what proves the bound — not incidental timing — is what makes T1 pass.

## Exit codes

`0` iff every case passed; `1` otherwise.

## Edge cases and failure modes

- **This is a timing-sensitive guard, and that is the point.** Widening the lock
  hold or reverting the bounded wait makes it fail; do not "stabilise" it by
  removing the transient holder.
- It mutates a **copy**, never the working tree.
- It refuses nothing on a healthy tool: T2's expected refusal is the *tool's*
  verdict, not the test's.

## Related scripts

- [`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md) — unit
  under test.
- [`test_multitrack_cwd_hook_owner_guard.sh`](test_multitrack_cwd_hook_owner_guard.md)
  — the suite whose `hold_lock` flake exposed the race.

## Last verified

2026-12-04 — the three cases, the measured flake rate and the `-w 2` fix re-read
from the working tree.
