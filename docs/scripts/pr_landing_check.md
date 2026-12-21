# pr_landing_check — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-21T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/pr_landing_check.sh` (128 lines).
Tests: `tests/release/test_pr_landing_check.sh`.
Library: [`landing_drift_checks`](landing_drift_checks.md) — the same check list and runner that
`land_vehicle.sh` publish step 6b uses.

## Overview

Derived-file drift checks for the **pull-request landing path** (CON-443).

The defect it closes (header): "a §11.4.297 pull-request merge lands on `main` on the forge and never
passes through `land_vehicle.sh publish`, so before 2026-11-16 nothing ran the drift checks on that
path and a PR could land a stale derived file (the CON-144 / CON-379 symptom class)."

The merging agent runs this on the **reviewed PR head, before it merges**. A non-zero exit means:
**do not merge.**

## Prerequisites

- `bash`, `git`, and the sourced [`landing_drift_checks`](landing_drift_checks.md).
- A clean checkout able to resolve both `--base` and `--head` to commits in `--repo` (neither is
  changed).

## Usage

```sh
bash scripts/release/pr_landing_check.sh --repo DIR --base REF --head REF [--evidence DIR] [--accept-check-change NAME]...
```

Start it from a checkout of `main` (CON-446 round 3): the verdict is judged by the base commit's own judge and checks. `--accept-check-change NAME` accepts, after review,
a check that the candidate changed together with the data it judges (row `PASS-candidate-check`); without it that row is `FAIL-check-changed`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | no drift — the head may merge |
| non-zero | drift or blindness — **do not merge** |

A check that cannot run is a **FAIL** (`2 = BLIND` included by the library's rule), never a pass. That
is the whole point of running the checks on the merge path: "we could not check" and "we checked and
it is clean" produce identical quiet output if blindness is scored as success.

## Edge cases

- **The check-out is not modified.** Both refs resolve to commits; the tool reads them and leaves the
  working tree as it found it, so running it cannot itself create the drift it measures.
- **A required script missing from `--head` is a FAIL**, not a skip. A PR that deletes a gate script
  would otherwise pass the check by removing the checker.
- Timeouts count as failures (`DRIFT_TIMEOUT` seconds per check): a hung drift check on the merge path
  is indistinguishable from a silent one, and both must block.
- The check list lives in the library, so adding a check here means adding it to
  [`landing_drift_checks`](landing_drift_checks.md) and having it apply to **both** landing paths.
- Evidence is written to `<evidence dir>/drift_checks.tsv` so a merge decision can be reviewed after
  the fact.

## Internal behaviour

Resolve `--base` / `--head` → require a clean tree and an unchanged candidate ref → for each check
script present in either tree, run it with `--root` → record `check / result / detail` to the evidence
TSV → exit 0 only if every required check passed.

## `--accept-check-change NAME@<full id>` (CON-446 structural)

The value is the check name, `@`, and the FULL lowercase id (40 or 64 hex) of the reviewed head commit (`--head`) or of its tree. A bare name, a short or an uppercase id is a
usage error (exit 2, BLIND). The judge's BLIND (no sandbox, path overlap, unbound acceptance) also ends with exit 2. The candidate passed to the judge is the merge result that lands; the
acceptance still binds to the reviewed head.

## Related scripts

- [`landing_drift_checks`](landing_drift_checks.md) — the shared list and runner.
- [`land_vehicle`](land_vehicle.md) — the vehicle landing path that runs the same checks.
- [`tag_and_release`](tag_and_release.md) — the step after a successful landing.

## Last verified date

2026-12-05 — header rationale, the do-not-merge semantics and the shared-library note read at this
revision. Not executed.
