# test_fc_timer_golden_output_r22_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T048 round-22 independent review finding `R22-I1` regression guard for **section (d)** of
`test_fc_timer_golden_output.sh` — the **strict 3-rule** `FC0a`/`FC0b`/`FC1` comparison landed in round 21 with the
§11.4.250 heuristic-tower removal. It is the guard that exists because a rule had **no guard at all**.

Round 22's reviewer wrote **four mutations** against that rule, and **each survived the whole existing battery**
(`r5` / `r7` / `r8` / `r10` / `r14`) with **0 `NOT ok`**:

| Mutation | Effect on the golden test |
| --- | --- |
| `MA` | always treat the noise floor as clean |
| `MB` | drop the exit-code half of the twin comparison |
| `MC` | turn the twin-disagreement SKIP into a PASS |
| `MD` | drop the verdict-set half of the twin comparison |

Each made the golden test report **PASS on a fixture the real file correctly SKIPs**. That is the family's
characteristic failure mode stated as sharply as it gets: five rounds of guards, and a whole rule with no coverage.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` and `lib/golden_triplet_fixture.sh`.
- No arguments, no environment configuration.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r22_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== T048 ROUND-22 FINDINGS REGRESSION GUARD (R22-I1): ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks**. |

Family-wide deviation: the status is a failure **count**, colliding with C-001 rows 1/2/3; only zero/non-zero and
the banner are meaningful.

## Internal behaviour

- Six fixtures exercise **every branch** of the round-21 3-rule comparison: verdict-set equality, exit-code equality,
  and the twin noise floor. The four surviving mutations map onto those branches, so each branch has at least one
  fixture whose verdict flips when the branch is removed.
- The block is located by its **ANCHOR TEXT** — `if [ "$TRIPLET_STATE" = valid ]` through its closing `fi` — never
  by a line-number range. That decision is itself the fix for two successive review findings, quoted in the header:
  two hand-typed citations in the same comment (`lines ~693-751`, then `lines 708-757`) each **drifted the very next
  time an unrelated comment edit shifted lines earlier in the file** (round-22's own edits, then round-23's own
  `M2` fix four lines above the note). The header no longer cites a line range at all; it locates the block the same
  way the file's own `mutate()` / `mrun()` pattern locates every other anchor.
- Each mutation is applied through `mutate()`, the case is run through `mrun()`, and the verdict must flip. A
  mutation that leaves the case green is reported, not ignored.

## Edge cases

- The anchor-by-text approach is robust to line drift but **coupled to the anchor's exact text**: a reflow of the
  `if [ "$TRIPLET_STATE" = valid ]` condition breaks location of the block, and the case fails with a
  location error rather than a verdict. That is intentional — a silent no-op mutation is worse.
- The suite covers the **3-rule comparison only**. Whether the round-21 removal of the registry-accounting cascade
  left other rules unguarded is `UNCONFIRMED:` — round 22 found this one by writing mutations, not by auditing
  coverage, so the same technique would have to be repeated to answer it.
- The `0 NOT ok` result of the four mutations across the five prior guards is a **recorded reviewer measurement**,
  reproduced in the header; it is not re-measured by this file on every run.
- Non-zero exit is a count; there is no `SKIP` counter.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard; section (d) is the subject and
  the ROUND-21 ARCHITECTURE note is its context.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r10_regression.sh` — the last guard before this one.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r14_regression.sh` — closes `VERDICT_RE`, the base extraction
  regex the 3-rule comparison reads.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh`, `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the
  harness and stand-in pre-build.
