# test_gate_shard_r3_regression.sh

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

T085 US2 **Round 3 remediation** regression (`R3-B2`, **BLOCKING**, 2026-10-02).

`R3-B2` (independent review): `ADDENDUM 121` claimed *"ALL 5 Blocking"* findings from the Round-2 review were
fixed, but `B-R2-4` — **tracker-DB / agent-registry shard-protection has ZERO test coverage**, against `tasks.md`
T071's own text *"tracker DB and registry never written by gates running in parallel"* — was never even mentioned.
Confirmed independently: **none** of this project's `gate_shard` fixtures (`gs_good_independent_determinism`,
`gs_bad_shared_temp_split`, `gs_negctrl_disjoint_temp`), nor either existing test file, ever declares a gate writing
to a path ending in `docs/workable_items.db` or `docs/requests/agent_registry.jsonl`. So the
`PROTECTED_PATH_SUFFIXES` scheduling logic in `gate_runner_shard.py`, **while present in the source**, was
completely **unexercised** by any test: a mutation that disables it entirely (Round 2's own `M3c` — treat protected
clusters as ordinary parallel clusters) leaves every existing shard test **fully green**.

## Prerequisites

- A POSIX `sh`.
- `python3`.
- A writable scratch directory (`mktemp -d`, else `exit 2`).
- The real `gates/lib/gate_runner_shard.py` and the `gate_shard` fixtures.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_gate_shard_r3_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held. |
| `1`..`N` | `exit "$FAIL"` where `FAIL` is the **failure count**; `1` is also the early input-missing code. |
| `2` | `mktemp -d` failed. |

Same C-001 deviation as the r1 sibling: the status is a **count**, so `2` and `3` collide with C-001's
usage/config and self-test rows. Treat the status as zero/non-zero and read the `FAIL -- see NOT ok lines above`
banner.

## Internal behaviour

The header states the gap is closed at **three layers**. The mechanism that makes the third layer possible is the
one worth knowing: the fixtures must **declare** gates writing to the protected suffixes, because the previous
fixtures' silence was the whole defect — an unexercised code path in a green suite.

- The scheduling input is the **path suffix** of a gate's declared writes; `docs/workable_items.db` and
  `docs/requests/agent_registry.jsonl` are the two protected suffixes named in the header. A gate writing either
  lands in a protected cluster, which is scheduled differently from an ordinary parallel cluster.
- The mutation that must be caught is Round 2's `M3c`: **treat protected clusters as ordinary parallel clusters**.
  That mutation is the falsifier — if the suite still passes under it, the protection is decoration, which is exactly
  what Round 2's green run demonstrated.
- The suite is designed as three layers rather than one assertion: the fixture-level declaration, the scheduling
  outcome, and the runtime consequence. A single layer would let a fixture that declares the suffix but never
  reaches the scheduler report success.

## Edge cases

- The defect this file closes is a **coverage** defect, not a behaviour defect: the source was correct while tests
  were green and blind. A future change could restore the same shape by adding a new protected suffix to the source
  and not to the fixtures — this file pins the two named suffixes only.
- `ADDENDUM 121`'s false "ALL 5 Blocking fixed" claim is the reason the header records the verification trail
  (no commits after `78c7a34` in the affected files). That is documentation of a **process** failure, and it is not
  re-checked at run time — a reader who wants the current commit state must check it independently.
- `exit "$FAIL"` count semantics as in `r1`.
- The suite asserts scheduling behaviour; it does not measure **wall-clock** serialisation of protected shards. That
  end-to-end runtime property is `test_gate_shard_protected_serial_r5_regression.sh`, which the header explicitly
  says this file **complements rather than duplicates**.

## Related scripts

- `scripts/fastcycle/tests/test_gate_shard_protected_serial_r5_regression.sh` — proves protected shards run **one at
  a time**, via the real `--mode shard` CLI; complements this file's scheduling-level assertions.
- `scripts/fastcycle/tests/test_gate_shard_r1_regression.sh` — the `_union_find_clusters()` suite; different
  mechanisms, different masking risks.
- `scripts/fastcycle/tests/test_gate_shard_red.sh` — T055; whose fixtures never declare a protected path (the gap).
- `scripts/fastcycle/gates/lib/gate_runner_shard.py` — `PROTECTED_PATH_SUFFIXES`.
- `scripts/fastcycle/gates/gate_runner.sh` — the `--mode shard` entry point.
