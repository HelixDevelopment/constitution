# test_wiring_sweep_precondition.sh — the §11.4.231(F) wiring-sweep precondition behaves as specified

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A behaviour test (not a static check) for the *wiring-sweep precondition*
predicate. It exercises four paths and requires each to behave as its contract
specifies, distinguishing a genuinely unbound seam from a permissions problem —
because only one of those should be treated as a real precondition failure.

It ASSERTS: **the precondition predicate returns the specified verdict on all
four crafted sweep-result shapes, including the chmod-000 case, which must be
SKIPPED rather than reported as a violation.**

## Prerequisites

- `scripts/gates/lib/wiring_sweep_precondition.sh` readable; its absence is
  `REFUSE … exit 2`.
- `bash`, `mktemp`.

## Usage examples

```bash
bash scripts/gates/test_wiring_sweep_precondition.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all four paths observed as specified (`pass=N fail=M skip=K`, `fail=0`) |
| `1` | a path behaved differently than the contract requires |
| `2` | the harness could not run — predicate unreadable, or `mktemp` failed |

SKIP is a **counted line** (`SKIP  <name> — <reason>`), not an exit code; the run
still exits 0 if nothing failed. The chmod-000 variant is the case that skips: a
root-owned or permission-denied path genuinely cannot distinguish "unbound" from
"unreadable".

## What a FAIL means, and the top three causes

1. **A permission problem was reported as a violation.** That is a §11.4.201(1)
   false-positive refusal — the predicate is supposed to skip it. Fix the
   predicate, not the test.
2. **An unbound seam was not detected.** The `sweep-verdict`/`tree-fingerprint`
   fixture (built by `mk_result`) is no longer parsed structurally. This is the
   dangerous direction: a real unbound seam would then pass a release gate.
3. **The fingerprint binding broke.** The predicate must reject a verdict whose
   tree fingerprint does not match the `FP` under test; if it stops binding on the
   fingerprint, stale verdicts start counting as current.

## How §1.1 proves it is not decoration

The four paths are themselves the mutation set: golden-good (bound, matching
fingerprint), golden-bad (unbound), a stale-fingerprint case, and the permission
case that must skip. To confirm the test bites, flip the fixture's fingerprint and
verify the matching path starts failing.

## Control-needle aspect (§11.4.201(7)(b))

The chmod-000 variant is where a blind instrument can hide: if the predicate cannot
read the file and reports "unbound", the run looks like a detected violation. The
`SKIP` counter exists so that a skipped path is visible in the summary rather than
absorbed into `fail`. Read the `pass/fail/skip` line — `skip=0` with a chmod case
present means the skip path did not run.

## Internal behaviour

Sources the predicate, builds a `mktemp` sandbox with three files written by
`mk_result`, drives each path, and tallies `pass` / `fail` / `skip` via `ok`,
`bad`, `skp`. Cleans up with a trap that restores permissions before `rm -rf`.

## Related scripts

- `lib/wiring_sweep_precondition.sh` — the predicate under test.
- `docs/scripts/wiring_sweep_precondition.md` — the library guide.

## Last verified date

2026-12-04 (read against `scripts/gates/test_wiring_sweep_precondition.sh`, 135 lines).
