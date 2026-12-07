# test_gate_shard_red.sh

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

T055 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C05 "Bounded parallel sharding";
SC-002, FR-018, FR-021) for `constitution/scripts/fastcycle/gates/gate_runner.sh`'s **sharding mode**.

It proves, before the implementation exists:

- **(A)** the tool — and the `gates/` directory itself — is genuinely absent today (control needle: **measured, not
  assumed**, §11.4.6), **and** that this host's `xargs -P` mechanism — the runtime primitive the real tool will
  depend on per `plan.md` line 812 — **genuinely works today**. The second half matters: a sharding design resting on
  a primitive that does not work on this host would be unimplementable, and that is worth discovering before the
  implementation rather than during it.
- **(B)** this file's own **reference implementation** of the write-set-intersection sharding rule (*"no shard writes
  what another reads"*) is **non-vacuous**: it correctly co-schedules a genuinely shared write-set pair into one shard
  **and** correctly does **not** co-schedule a genuinely disjoint pair — proven by **real computation**
  (`tests/lib/shard_ref.py`), never merely asserted (§11.4.273: "these two gates should / should not co-schedule" is
  not evidence until it is computed).
- **(C)** once the real tool lands, invoking it through the **same** fixtures with the **same** contract-shaped CLI
  produces the shard assignment, verdict set and canonical evidence hash that this file's reference sharder plus
  Section D's hash formula **independently predict**.

## Prerequisites

- A POSIX `sh`.
- `python3` (for `tests/lib/shard_ref.py`).
- `xargs` with a working `-P` option (asserted, not assumed).
- `fixtures/gate_shard/` — `gs_good_independent_determinism`, `gs_bad_shared_temp_split`, `gs_negctrl_disjoint_temp`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_gate_shard_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every gate ran and the verdict-set line was emitted; `PASS=N FAIL=0`. |
| `1` | At least one section failed. The final line is `[ "$FAIL" -eq 0 ]`, with a zero-FAIL run exiting 0. |

Only two codes; no config code and no BLIND code. The summary line `== T055 summary: PASS=$PASS FAIL=$FAIL ==` is the
authoritative verdict, and the exit status is derived from it.

## Internal behaviour

- **Reference sharder, not a restatement.** `tests/lib/shard_ref.py` computes the co-scheduling decision from the
  fixtures' declared write/read sets. The positive fixture must come out **co-scheduled** and the disjoint fixture
  must come out **not** co-scheduled; either alone would be satisfiable by a constant answer (always-together or
  never-together), which is why both polarities are required.
- **Canonical evidence hash**: Section D defines the hash formula, and Section C compares the real tool's hash
  against it. Two independent computations of the same hash is the evidence that the tool's document is
  canonicalised the same way as the reference.
- The `xargs -P` assertion is a **host-capability probe**, not a product assertion. A host whose `xargs` lacks `-P`
  fails Section A for a reason that has nothing to do with the tool — and that is the honest outcome, since the
  planned implementation could not run there.
- The CLI shape is **contract-derived**, so a tool implementing a different flag spelling fails here for a naming
  reason rather than a behavioural one.

## Edge cases

- **This is the suite the round-1 regression later found insufficient.** `test_gate_shard_r1_regression.sh` records
  that `test_gate_shard_red.sh`'s own Section B never exercised the real tool: a reviewer-reverted `union()` at the
  write-write pass **survived T055 12/12 PASS ×3**, because Section B only runs the reference sharder. Treat a green
  here as "the reference is non-vacuous", never as "the real co-scheduling works".
- Likewise the **read-after-write** class was entirely unimplemented before round 1 — reads were never consulted at
  all — and this file cannot see that. The r1 regression exists precisely to cover it against the real tool.
- The `gates/` directory assertion (not just the file) means creating the directory for an unrelated reason breaks
  the absence finding. That is intentional coverage of "the tool is genuinely absent", but it couples the suite to
  directory-creation timing.
- The `xargs -P` probe makes the suite host-dependent in a way that a pure fixture test is not; a constrained
  container may fail Section A while the tool itself is fine.
- No BLIND code: an unreadable fixture is a section failure, not a distinct verdict.

## Related scripts

- `scripts/fastcycle/tests/test_gate_shard_r1_regression.sh` — proves `_union_find_clusters()` co-schedules
  **against the real tool**, closing the mock-only gap this file leaves.
- `scripts/fastcycle/tests/test_gate_shard_r3_regression.sh` — the protected-path (tracker DB / agent registry)
  scheduling logic this file's fixtures never declare.
- `scripts/fastcycle/tests/test_gate_shard_protected_serial_r5_regression.sh` — proves protected shards run one at a
  time, end to end through the real `--mode shard` CLI.
- `scripts/fastcycle/tests/test_gate_order_red.sh` — the T054 sibling covering AS-013 ordering, not sharding.
- `scripts/fastcycle/tests/lib/shard_ref.py` — the reference sharder.
- `scripts/fastcycle/gates/gate_runner.sh` — the tool under test (absent at the time of writing).
