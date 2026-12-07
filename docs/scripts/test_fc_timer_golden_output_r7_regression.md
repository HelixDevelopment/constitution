# test_fc_timer_golden_output_r7_regression.sh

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

T048 round-7 regression guard for `test_fc_timer_golden_output.sh`, covering the round-6 independent review's
`R6-I1`, `R6-I3`, `R6-M1..M3` and the `R6-B1` isolation refusal.

It also shows what happens to a guard when its subject disappears. **Round 21 (`R20-I1`, §11.4.124)** removed the
noise-floor multiset classifier `_fc_classify_against()` and the whole registry-accounting cascade it belonged
to — see the ROUND-21 ARCHITECTURE note in the golden test. This file's `(R9)`/`(M-M4)` cases tested **only**
that removed mechanism, so they were removed **in the same commit**, not quietly deleted later. `(M-M2a)` /
`(M-M2a2)` were trimmed the same way: the round-19 member-internal-consistency rule they tested as a *second*
independent catch is also gone, and `(M-M2a)` was rewritten to prove that `validate_triplet()`'s own
exit-integer check is now the **sole** defence.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` (the real harness) and `lib/golden_triplet_fixture.sh` (the stand-in pre-build).
- No arguments, no environment configuration; `TMP="$(mktemp -d)"` is the whole setup.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r7_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== T048 ROUND-7 GOLDEN REGRESSION GUARD: ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks** — **not** C-001's row 1. |

This is the same contract deviation as every sibling guard in the family: a run with three failures exits `3`,
which under C-001 means "self-test failed" and under the sibling `r1restart` guard could also be read as
"3 checks failed". Only the printed banner is authoritative. `1` is additionally emitted by the `mktemp` guard and
by the `harness failed for $out` early return before any check runs.

## Internal behaviour

- **Fixture edits are made to the harness's own output**, not to a hand-written file: the case captures a real
  triplet and then edits the recorded manifest, so the fixtures cannot drift from the real format.
- `(R1)` is the reviewer's `R6-I1` repro A1: an **older same** triplet plus a **newer** triplet present together
  must not be silently mis-selected.
- `(R7b)` is the commit-result channel: `FC1` exit `0` versus `FC0a` exit `1` **with identical verdicts** is a
  **FAIL**, because the commit result differs. The verdict set agreeing is not enough when the process outcome
  disagrees — that is `FR-002`'s other half.
- Each fix is then proven load-bearing by re-running its case against a **mutated copy** of the golden test that
  **restores the round-6 behaviour**; the case's verdict must flip. A mutant that leaves the case green is reported
  as a surviving mutant, not as a warning.
- The `control needle` helper requires each mutation anchor to be found **exactly once**; a `sed` that matched
  nothing (or matched twice) fails the case rather than producing a phantom "mutant survived".
- The file header carries a file-wide `# shellcheck disable=SC2015,SC2016,SC1091` with a written justification:
  the `cond && ok "..." || bad "..."` idiom is safe only because `ok`/`bad` are print-only reporters that always
  return `0`, so the `||` branch never spuriously fires. That justification is part of the file, so a future change
  that makes `ok` return non-zero invalidates the disable comment — a lint suppression with an argument attached,
  not a blanket silencing.

## Edge cases

- The `SC2015` justification is load-bearing: if `ok`/`bad` ever gain a meaningful return value, the control-needle
  idiom silently inverts, and every case in the file would report PASS regardless of the mutation.
- `exit "$fail"` collapses "N failures" and "exit code N" into one value; a caller cannot distinguish 2 failures
  from a config error, nor 3 failures from the family's own "self-test" meaning.
- The file proves the golden test's behaviour **against the round-6 code**, restored by mutation. It does not prove
  the current golden test has no *other* unfixed behaviour — that is what the later guards (`r8`, `r10`, `r14`,
  `r22`) exist for, and round 22 found a rule whose four reviewer mutations survived all of them.
- `SKIP` is not counted anywhere in this file; a case that declines to run leaves no trace.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard, including its ROUND-21
  ARCHITECTURE note.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r5_regression.sh` — the immediately preceding guard.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r8_regression.sh` — the next guard, and the one whose
  `set_key()` manifest-editing technique this file's own `set_key()` predates.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — the harness that produces the fixtures.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the stand-in pre-build.
