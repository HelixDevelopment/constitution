# test_fc_timer_golden_output_r8_regression.sh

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

T048 round-8 independent review findings `R8-I3` + `R8-M2` regression guard for
`test_fc_timer_golden_output.sh`. It is the smallest guard in the family (216 lines) and it closes a finding about
a **false statement**, not about a wrong verdict.

`R8-I3` (verbatim, 2026-10-02): *"a sequential triplet is accepted across a mid-capture tree change, and the INFO
line states something false. … `FC0a` and `FC1` therefore ran against different source trees… The golden test
still PASSes 13/13 and prints 'tree CHANGED … all three members ran concurrently against the same changing tree,
so the FC0a/FC0b noise floor carries that drift too'. For a sequential triplet that statement is false (§11.4.6).
In sequential mode the drift is not symmetric across members, so the noise floor cannot carry it."*

The fix, same round: a **sequential** triplet whose `tree_head`/`tree_status` changed between start and end is
**REFUSED** (`TRIPLET_STATE=refused`), exactly as any other non-trustworthy triplet is refused — never compared
under a note that is false for the sequential case. A **concurrent** triplet's tree-changed note is unaffected, and
because the sequential-changed case is now refused *before* reaching it, its "ran concurrently" claim is always
accurate at that point.

## Prerequisites

- `bash`, `git`, `mktemp`.
- `capture_fc_timer_triplet.sh` plus `lib/golden_triplet_fixture.sh` (the stand-in pre-build).
- No arguments, no environment configuration.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_timer_golden_output_r8_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; prints `=== T048 ROUND-8 GOLDEN REGRESSION GUARD (R8-I3): ALL CHECKS PASS ===`. |
| `1`..`N` | `exit "$fail"` with `fail` = the **number of failed checks**. |

Same family-wide deviation: the exit status is a **count**, so it collides with C-001 rows 1/2/3. `1` is also the
`mktemp` guard and the `harness failed for $out` early return.

## Internal behaviour

- The case runs the **real harness** and the **real golden test** end to end, then edits the manifest's own
  `tree_head_start` / `tree_head_end` and `tree_status_sha256_start` / `tree_status_sha256_end` keys **post-capture**
  to simulate a mid-capture tree change.
- Why editing rather than mutating: the harness's own brief test-fixture window is **too short to force a real git
  tree mutation deterministically**. Editing the manifest's own recorded fields is the same technique
  `test_fc_timer_golden_output_r7_regression.sh`'s `set_key()` already uses for other manifest fields — a
  deliberate, documented substitution, not a shortcut.
- The fix is proven load-bearing by re-running the case against a **mutated copy** of the golden test that restores
  the pre-fix behaviour; the verdict must flip from refused to accepted.
- The `control needle` helper (`($1) control needle: anchor found $hits times (want 1)`) requires each mutation
  anchor to appear **exactly once**, so a `sed` that silently matched nothing cannot be reported as "the mutant
  survived" — the failure mode round 22 later found elsewhere.

## Edge cases

- Because the tree change is **simulated by editing the manifest**, this guard proves the golden test's reaction to
  a recorded tree change, not that a real mid-capture change is detectable in the first place. Whether the harness
  can *observe* a tree change during a real capture is `UNCONFIRMED` by this file — the header says the window is
  too short, which is a statement about the fixture, not about the harness.
- The distinction under test is `concurrent` versus `sequential`, so the `concurrency` value is the load-bearing
  input. `R10-M4` (guarded in `test_fc_timer_golden_output_r10_regression.sh`) later found that a missing,
  duplicated or garbled `concurrency` value made **both** refusals never fire — this file's case would have been
  silently vacuous under such a value, which is why the closed-set validation was added in round 10.
- No `SKIP` counting; a declined case is invisible.
- Non-zero exit is a count, not a verdict class.

## Related scripts

- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the file under guard.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r7_regression.sh` — supplies the `set_key()` manifest-editing
  technique this file reuses.
- `scripts/fastcycle/tests/test_fc_timer_golden_output_r10_regression.sh` — closes the `concurrency` closed-set gap
  that could make this file's refusal never fire.
- `scripts/fastcycle/tests/capture_fc_timer_triplet.sh` — the harness that records the tree fields.
- `scripts/fastcycle/lib/golden_triplet_fixture.sh` — the stand-in pre-build.
