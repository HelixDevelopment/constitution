# cm_wrapper_stale_lock_auto_reap.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-WRAPPER-STALE-LOCK-AUTO-REAP` asserts the three properties that make an owner/checkout lock
usable rather than a project-wide stall. §11.4.180 requires a lock to be reaped only on PROVEN
staleness; §11.4.233's forensics record the opposite failure ("multiple provably-stale
VCS/wrapper locks were held by dead holders with no acquisition attempt to reap them"); and
§11.4.196(D) records a liveness probe that believes a substring match. The wrapper exists
(`scripts/multitrack/multitrack_checkout_owner_lock.sh`) and nothing checked that its liveness
proof, its KEPT branch and its discipline citation survive a refactor.

## Prerequisites
`bash`, `python3`, `mktemp`; `scripts/multitrack/multitrack_checkout_owner_lock.sh` present and
executable.

## Usage
```bash
bash scripts/gates/cm_wrapper_stale_lock_auto_reap.sh [--repo DIR] [--wrapper FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (each unmet clause printed), `2` BLIND.

## What it does NOT check
A text instrument cannot prove the reap path is race-free, nor that `kill -0` is immune to PID
reuse — §11.4.180's own text records that `kill -0` alone is not a liveness oracle, which is why
the wrapper also probes `/proc`. What the gate proves is that neither half silently disappears;
the behavioural half lives in the wrapper's own fixtures.

## Edge cases
* An age/TTL-only reaper FAILs: it would reap a live holder whose work simply took long.
* Losing the KEPT outcome FAILs even when REAPED remains: a live holder must be distinguishable in
  the wrapper's own output.
* Removing the `§11.4.180` citation FAILs: the never-steal-a-live-lock rule must reach the next
  editor, not just the code shape.
* A non-executable wrapper FAILs: no seam can call it.

## Internal behaviour
One embedded Python comparator, shared by the real run and the needle (the needle is an
age-only reaper the comparator must flag). The measured file is read-only.

## Related
`scripts/multitrack/multitrack_checkout_owner_lock.sh`,
`scripts/gates/cm_process_ownership_verified.sh` (§11.4.196(D) liveness by real identity). Paired
suite: `cm_wrapper_stale_lock_auto_reap_mutation_test.sh`.

## Last verified
2026-12-08 — `PASS` on this tree (wrapper probes liveness, emits both REAPED and KEPT, cites
§11.4.180; needle PASS); paired suite 10/10.
