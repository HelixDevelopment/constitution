# test_fc_timer_golden_output_r10_regression.sh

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

T048 round-10 independent review findings `R10-M3` / `R10-M4` regression guard for
`test_fc_timer_golden_output.sh` (round-11 remediation).

- **`R10-M3`** — only the `FC0a`-vs-`FC0b` overlap pairing (case `Q4` in the round-8 guard) had a forged-overlap
  fixture. The `FC0a`-vs-`FC1` and `FC0b`-vs-`FC1` pairs were *logically* covered (a pairwise check, since any
  genuine three-way overlap implies a pairwise one) but **untested**. This file parameterises `Q4` over the other
  two pairs (`Q6`, `Q7`) with their own guard-viability mutations.
- **`R10-M4`** — `concurrency` was never validated against its own closed set `{concurrent, sequential}`. A
  missing, duplicated or garbled value made **both** the per-member-isolation refusal *and* the
  sequential-tree-changed refusal never fire, since both compare against the literal string `"sequential"`. A
  tree-changed capture with an unresolvable `concurrency` value therefore sailed through to `TRIPLET_STATE=valid`,
  printing the false "ran concurrently" claim. The fix validates the closed set **once, early**, before anything
  downstream relies on the value.

`R10-B1` (the known-flaky-gate registry's verdict-line exclusion) and `R10-I1` (the exit-code noise floor) were
**removed** with the rest of the registry-accounting / noise-floor cascade in round 21 — see the ROUND-21
ARCHITECTURE note in the golden test. The two registered flaky gates that mechanism worked around are now fixed at
their own source, and this file's `(B1-B5)` and `(E1/E2/M-E/M-E1)` cases went with them.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` and `lib/golden_triplet_fixture.sh` (the stand-in pre-build).
- No arguments, no environment configuration.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r10_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== T048 ROUND-10 FINDINGS REGRESSION GUARD (R10-M3/M4): ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks**. |

Family-wide deviation from C-001: `2` here means "two checks failed", not "usage/config"; `3` means "three checks
failed", not "self-test failed". Nothing in the C-001 table can be inferred from this file's status beyond
zero/non-zero.

## Internal behaviour

- Each of `Q6` and `Q7` is a **forged-overlap fixture** for one member pair: the two members' evidence windows are
  made to overlap synthetically, and the golden test must treat that as a non-comparable triplet rather than a
  clean noise floor.
- Each pair carries its **own guard-viability mutation**: the mutation removes the overlap check for that pair and
  the case's verdict must flip. That is what distinguishes `Q6`/`Q7` from the round-8 `Q4` — a parameterised check
  with one fixture per pair, each proven load-bearing, rather than one fixture standing for all three.
- `R10-M4`'s cases feed a manifest whose `concurrency` key is **absent**, **duplicated** and **garbled**; the golden
  test must refuse early in every case, with the sequential-tree-changed and per-member-isolation rules never
  reached. The mutation restores the pre-fix ordering (compare first, validate never) and the case flips.
- The reason `R10-M3` existed at all is worth keeping in view: the pairwise argument was **sound** — a three-way
  overlap does imply a pairwise one — and it was still a finding, because a check covered only by a logical
  implication has no fixture proving the implication's implementation.

## Edge cases

- The removed `(B1-B5)` and `(E1/E2/M-E/M-E1)` cases are gone **with their mechanism**, not skipped. Anyone auditing
  the removal should read the ROUND-21 note; a future re-introduction of a registry-accounting layer would need new
  cases, not restored ones.
- `UNCONFIRMED:` whether the closed-set validation of `concurrency` is enforced anywhere other than the golden
  test's own early block — this file proves the golden test refuses, not that the *harness* cannot write a bad
  value.
- No `SKIP` counter; declined cases are invisible in the summary line (there is none beyond the PASS/FAILURES
  banner).
- Non-zero exit is a count, so a caller cannot distinguish "1 failure" from the family's `1`-means-mktemp-failed
  early path.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard, and its ROUND-21 ARCHITECTURE
  note.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r8_regression.sh` — supplies `Q4`, the single-pair fixture
  this file parameterises.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r14_regression.sh` — the next guard; its `VERDICT_RE` work
  survived the round-21 cascade.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh`, `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the
  harness and stand-in pre-build.
