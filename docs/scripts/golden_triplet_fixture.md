# golden_triplet_fixture.sh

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

`golden_triplet_fixture.sh` is a **sourced** shared fixture library for the T048 regression guards of
`test_fc_timer_golden_output.sh` and `capture_fc_timer_triplet.sh` (T048 round 6). It is never executed
directly.

Its design point is unusual and worth stating plainly: fixtures are produced **by the real harness**
(`capture_fc_timer_triplet.sh` driving a stand-in pre-build script) and consumed **by the real golden test**
run end-to-end. Nothing here re-implements either file's logic or extracts code fragments out of them, so a
regression test built on this library exercises the shipped code path rather than a paraphrase of it.
Callers may point `GT_HARNESS` / `GT_GOLDEN` at a **mutated copy** to prove a check is load-bearing.

## Prerequisites

- `bash` (sourced; not POSIX-`sh` safe, unlike `consumer_required.sh`).
- A stand-in pre-build script consuming the fixtures, plus `$GT_FIX/` populated per member.
- `FC_TIMER_RUN_ID` and `FC_TIMING` are read from the harness environment.

## Usage examples

```bash
. scripts/fastcycle/tests/lib/golden_triplet_fixture.sh
# fixtures are laid out under $GT_FIX/<member>.txt, .rows and .exit
```

```bash
# prove a golden check is load-bearing by pointing it at a mutated copy
GT_HARNESS=/tmp/mutant/capture_fc_timer_triplet.sh \
GT_GOLDEN=/tmp/mutant/test_fc_timer_golden_output.sh bash test_capture_fc_timer_triplet.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Never emitted by this file — it is a sourced library with no `exit` statement of its own. |
| (caller's) | Whatever the sourcing suite exits with. A defect in a helper surfaces as a failing assertion inside the caller, never as a status from this file. |

The absence of a contract is the contract: because nothing here exits, a bug in a fixture helper cannot be
mistaken for a verdict, and a caller cannot accidentally gate on this file's status.

## Internal behaviour

- **The stand-in encodes observations, not conclusions.** The member name is the suffix of
  `FC_TIMER_RUN_ID` (the harness sets it to `<run-id>_<prefix>_<member>`). The stand-in prints
  `$GT_FIX/<member>.txt` as its "pre_build output", writes a section TSV with `$GT_FIX/<member>.rows` data rows
  (absent file → 2 rows when `FC_TIMING != 0`, none when `FC_TIMING = 0`), and echoes the `FC_TIMING` it saw —
  so a fixture can make a member **lie** about its timer setting, and a test can confirm the harness passed
  the right value.
- **Round 19 (R18-I1) mirrored the real summary block.** The real `pre_build_verification.sh` prints
  `"  Failed:       N"` on straight-line top-level code *before* its only two exits (`exit 0` iff `N==0`, else
  `exit 1`), so every real member log carries exactly one such line. Since round 19 the golden test hard-FAILs
  a member whose exit is non-zero while its `Failed:` count is unreadable — exactly what a crash-before-summary
  looks like — so the stand-in now **mirrors the real script**: it exits with the code in
  `$GT_FIX/<member>.exit` when that file exists (`1` otherwise, the pre-round-19 constant), and when the
  fixture text has no full-line `Failed: N` of its own it appends one consistent with that exit code.
- **A fixture carrying its own `Failed:` line(s) is printed verbatim**, so a test can construct a *contradictory*
  member (exit 1 with `Failed: 0`) and prove the harness notices the inconsistency.
- Stating a member's exit code **before** capture (rather than editing a manifest afterwards) is the whole
  point: a post-hoc manifest edit can be contradicted by the member's own log, which is the defect R18-I1 named.

## Edge cases

- **`FC_TIMING = 0` with no `.rows` file** yields zero rows, which is how a "timer off" member is modelled.
- **A `.exit` file absent** keeps the legacy constant `1` so older fixtures do not silently become passes.
- **A fixture with multiple `Failed:` lines** is passed through unchanged; the golden test decides what that
  means.
- **Not covered:** the library does not validate that `$GT_FIX` exists, so a missing fixture directory fails
  inside the caller rather than with a clear setup message.

## Related scripts

- `capture_fc_timer_triplet.sh` — the real harness that produces the fixtures.
- `test_fc_timer_golden_output.sh` — the real golden test that consumes them.
- `test_capture_fc_timer_triplet.sh` — the suite built on this library.
- `triple_harness.sh` — a differently-shaped runner (CLI-arg invocation, golden-bad hardcoded at exit `1`),
  deliberately not used here.
