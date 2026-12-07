# test_gate_shard_protected_serial_r5_regression.sh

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

T085 US2 **Round 5** remediation regression (Minor finding 2, 2026-10-02).

T085 Round 4's independent review, Minor finding 2, verbatim: *"Serial-shard coverage: nothing tests that the
protected serial shards run one at a time. Making them concurrent (`&` + `wait`) passes `test_gate_shard_r3` 9/9;
the source itself is correct."*

That is a precise statement of the gap and of the shape it takes: the **source** was right and the **suite** was
blind, so the mutation "make the serial loop concurrent" survived. `gate_runner.sh`'s own protected-shard loop
(`for i in $serial_idx; do ... done`, a plain sequential shell `for`-loop) is genuinely correct; this file closes
the **coverage** gap.

It is a **real end-to-end runtime proof**, via `gate_runner.sh`'s own `--mode shard` CLI, that **two PROTECTED
(tracker-DB-writing) gates' own execution windows never overlap** — not merely that a protected gate runs after the
parallel batch. The latter is `test_gate_shard_r3_regression.sh`'s own Section C, and the header states plainly that
this file **complements rather than duplicates** it.

## Prerequisites

- A POSIX `sh`.
- `gate_runner.sh` runnable with `--mode shard`, plus fixtures with two protected gates.
- Per §11.4.199, a **real invocation of the real tool**, never a bare unit-level stand-in.
- No root, no network.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_gate_shard_protected_serial_r5_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held. |
| `1` | Any `FAIL` — the file ends with an explicit `if ...; then exit 1; fi` then `exit 0`. |

This one is **C-001-compatible**: it does not use the `exit "$FAIL"` count pattern of its r1/r3 siblings, so a
failure is always `1`. That inconsistency across three files guarding the same module is worth noting — a sweep
runner cannot treat the three uniformly.

## Internal behaviour

- The assertion is on **execution windows**, not on ordering: each protected gate records its own start and end, and
  the check is that the two intervals **never overlap**. A fix that ran them sequentially but in the wrong relative
  order to the parallel batch would still pass, and correctly so — the property being proven is non-overlap.
- The natural mutation this defends against is `&` + `wait` on the serial loop: that keeps both gates running, keeps
  their verdicts identical, and only breaks the interval property. Because the r3 suite asserts verdicts and
  assignments, that mutation passes r3 9/9; only an interval assertion catches it. The header records the measured
  9/9 specifically because it is the evidence that the two suites are not redundant.
- It drives the **real CLI** (`--mode shard`), so the loop under test is the one the tool actually executes, not a
  reimplementation of it.

## Edge cases

- **Interval arithmetic is wall-clock-sensitive.** Two genuinely non-overlapping windows can appear to overlap if the
  recorded timestamps are coarse (second granularity) and the gates are very fast. The measured 9/9 figure and the
  design assume the windows are long enough to be distinguishable; on a very fast host a false overlap is possible.
- The assertion proves non-overlap for the fixtures' two gates. A third protected gate, or a protected gate that
  writes a *different* protected suffix, is not covered by this pair.
- Unlike r1/r3, this file exits `1` on failure rather than the count — consistent with C-001 but inconsistent with
  its siblings.
- It complements r3's scheduling-level assertion; running only one of the two leaves either the scheduling logic or
  the runtime serialisation unproven. The header says so explicitly, which is why both files exist.

## Related scripts

- `scripts/fastcycle/tests/test_gate_shard_r3_regression.sh` — protected-path **scheduling** (Section C: a protected
  gate runs after the parallel batch); the complement, not a duplicate.
- `scripts/fastcycle/tests/test_gate_shard_r1_regression.sh` — `_union_find_clusters()` co-scheduling.
- `scripts/fastcycle/tests/test_gate_shard_red.sh` — T055; the fixtures that never declare a protected path.
- `scripts/fastcycle/gates/gate_runner.sh` — `--mode shard` and the protected-shard `for` loop.
