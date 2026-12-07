# test_capture_fc_timer_triplet.sh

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

`test_capture_fc_timer_triplet.sh` tests `capture_fc_timer_triplet.sh` (T048 round 6) — the harness that produces
**the only evidence** `test_fc_timer_golden_output.sh` compares. It runs the **REAL harness** against a stand-in
pre-build (`lib/golden_triplet_fixture.sh`) and asserts what it wrote, then feeds its output to the **REAL golden
test**.

That "real harness → real golden test, nothing re-implemented" property is the whole design: a regression test
built on a hand-simulated capture would exercise a paraphrase of the shipped path, and the golden test's own
inputs would be unverified.

## Prerequisites

- `bash`, `python3`, `git`.
- `capture_fc_timer_triplet.sh`, `test_fc_timer_golden_output.sh` and `lib/golden_triplet_fixture.sh`.
- Fixtures under the `$GT_FIX` layout described in `golden_triplet_fixture.sh`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_capture_fc_timer_triplet.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== CAPTURE HARNESS TESTS: ALL CHECKS PASS ===` — `exit "$fail"` with `fail = 0`. |
| `1` | `=== CAPTURE HARNESS TESTS: FAILURES ABOVE ===` — `bad()` sets `fail=1`. |

`fail` is a **capped flag** (`bad() { echo "NOT ok $1"; fail=1; }`), so `exit "$fail"` never exceeds `1` and
cannot collide with the C-001 `2`/`3`/`4` rows. Worth noting because the tail reads like a count.

## Internal behaviour

The checks are numbered H1–H14 plus mutation rows, and several exist because of a specific review round:

- **H1** one run-id shared by all three logs and the manifest, and the manifest is written.
- **H2** each member really ran with its **labelled** `FC_TIMING` (the stand-in echoes the value it saw) and its
  own exact TSV path.
- **H3** manifest log `sha256` values match the files on disk.
- **H4** default concurrency — all three members **started before any finished**.
- **H5** `--sequential` — each member starts after the previous one finished. `H4`/`H5` bracket the concurrency
  claim from both sides; asserting only one would let a harness that always serialises (or always races) pass.
- **H6** a stand-in run is recorded `mode=stand-in`, **never "real"** — the evidence's provenance is asserted, so
  a fixture can never be mistaken for a production capture.
- **H7** refuses to overwrite an existing manifest; rejects a prefix containing `_`.
- **H8** end to end — harness output (promoted) is accepted by the golden test.
- **`M-timing`** a mutant harness that reports `FC0b` timers **ON** makes the golden test **refuse** the triplet,
  proving `(H2)` and `(H8)` together catch a mislabelled member. This is the row that proves the pair is
  load-bearing rather than self-consistent.
- **H9 (round 7, R6-B1)** each member gets its own **private `TMPDIR`**, recorded in the manifest as
  `tmpdir_isolation=per-member`.
- **H10** the R6-B1 **mechanism reproduced in the stand-in**: a fixed `${TMPDIR}/<name>` evidence directory
  `rm -rf`'d at start, so no member's evidence is clobbered.
- **H14** the reservation mechanism, with an `M-m3` control proving that **without** the reservation both
  captures start members — i.e. `(H14)` is load-bearing.

## Edge cases

- **An `ok()`/`bad()` returning non-zero would mis-fire `c && ok || bad`**; the header notes both always return
  `0` for exactly that reason, and mutation anchors follow the same discipline.
- **A shared `TMPDIR` between members** is the R6-B1 defect: concurrent members `rm -rf` the same fixed evidence
  directory, so one member silently destroys another's evidence. H9/H10 guard it twice (mechanism and assertion).
- **The stand-in can be made to lie** about its timer setting, which is how `M-timing` is built — a stand-in that
  could not lie could not prove the golden test catches a liar.
- **Not covered:** `fc_timer.sh`'s own behaviour (that is `fc_timer_selftest.sh`) and the golden test's internal
  comparisons beyond accepting/refusing the triplet.

## Related scripts

- `golden_triplet_fixture.sh` — the sourced fixture library this file drives; the two share the stand-in
  contract.
- `capture_fc_timer_triplet.sh` — the harness under test.
- `test_fc_timer_golden_output.sh` — the consumer of the harness's output, run for real by H8 and `M-timing`.
- `fc_timer_selftest.sh` — the separate self-test for the timer library itself.
