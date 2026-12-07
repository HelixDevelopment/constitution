# test_gate_shard_r1_regression.sh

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

T085 Round 1 regression test (SpecKit-004, User Story 2) guarding
`constitution/scripts/fastcycle/gates/lib/gate_runner_shard.py`'s `_union_find_clusters()`.

It proves, **against the REAL tool** — never against the `tests/lib/shard_ref.py` mock that T063's own evidence text
wrongly credited with covering this — that `_union_find_clusters()` genuinely co-schedules **both**:

- **`I4`** — two gates whose **write** sets intersect. The Round-1 finding proved the mock-only
  `test_gate_shard_red.sh`'s own Section B never actually exercises this against the real tool: a
  **reviewer-reverted `union()` at the write-write pass survived T055 12/12 PASS ×3**.
- **`I3`** — a gate that **reads** a path another gate **writes**. The Round-1 finding identified this class as
  **entirely unimplemented** before that round: reads were never consulted at all.

Each mechanism is proven load-bearing by a **REAL mutation applied to a SCRATCH COPY** of the real source file —
never the tracked file itself: the specific `union()` call line the mechanism depends on is **commented out**, the
**real tool is invoked again from that mutated copy**, and the test asserts the expected verdict flip.

## Prerequisites

- A POSIX `sh`.
- `python3`.
- A writable scratch directory (`mktemp -d`, else `exit 2`).
- `fixtures/gate_shard/` and the real `gates/lib/gate_runner_shard.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_gate_shard_r1_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held. |
| `1`..`N` | `exit "$FAIL"` where `FAIL` is the **failure count**, plus `1` for an early input-missing failure. |
| `2` | `mktemp -d` failed. |

**Deviation from C-001:** the final `exit "$FAIL"` returns the **number of failures**, so three failures exit `3`
— which C-001 reserves for "self-test failed, no result document written" — and two failures exit `2`, C-001's
usage/config code. A caller must treat the status as zero/non-zero; the `FAIL -- see NOT ok lines above` / `exit 0`
banner pair is the authoritative verdict.

## Internal behaviour

- **Mutation against the real tool, not the reference.** The mutated copy is a scratch copy of
  `gate_runner_shard.py` with one `union()` call line commented out, and the **real tool is re-invoked from that
  copy**. This is what distinguishes the file from `test_gate_shard_red.sh`: that suite's Section B runs only the
  Python reference sharder, which is why a reverted `union()` could survive it 12/12 ×3.
- **Two separate mutations**, one per mechanism (`I4` write-write, `I3` read-after-write). A single mutation
  exercise would let one mechanism's correct behaviour mask the other's regression — the same masking shape the
  `kill_tree` / `descendants` split was created for.
- The tracked file is **never** edited (§11.4.84): the mutation lives only in the scratch copy, so a crashed run
  cannot leave the repository in a mutated state.
- The verdict is the **cluster assignment**, not a hash or a count, so a mutation that changes *which* gates
  co-schedule is caught even when the number of shards is unchanged.

## Edge cases

- `I3` (read-after-write) was **entirely unimplemented** before this round. A test that only asserted `I4` would have
  reported the tool correct while reads were ignored — the reason both classes are named explicitly in the header.
- The mutation is a **line-level comment-out**, so it depends on the `union()` call still being a separate statement
  on its own line. A refactor that inlines it makes the mutation target disappear, and the test fails at mutation
  application rather than at the mechanism.
- The `exit "$FAIL"` count collides with C-001 `2` and `3`; a caller cannot distinguish "two failures" from a config
  error.
- This file closes the mock-only gap for `_union_find_clusters()`. It does **not** assert anything about the
  protected-path scheduling logic (tracker DB / agent registry) — that is
  `test_gate_shard_r3_regression.sh` — nor that protected shards run serially, which is the r5 suite.

## Related scripts

- `scripts/fastcycle/tests/test_gate_shard_red.sh` — T055; the mock-only predecessor whose Section B gap this file
  closes.
- `scripts/fastcycle/tests/test_gate_shard_r3_regression.sh` — protected-path scheduling, unexercised by the
  `gs_*` fixtures.
- `scripts/fastcycle/tests/test_gate_shard_protected_serial_r5_regression.sh` — serial execution of protected
  shards, end to end.
- `scripts/fastcycle/gates/lib/gate_runner_shard.py` — the module under test; `_union_find_clusters()`.
- `scripts/fastcycle/tests/lib/shard_ref.py` — the reference sharder this file deliberately does **not** rely on.
