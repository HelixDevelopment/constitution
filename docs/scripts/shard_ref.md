# shard_ref.py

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

`shard_ref.py` is the **reference sharder** for T055's `test_gate_shard_red.sh` (SpecKit-004, plan.md T-C05:
*"shards built from T-C02 write sets (no shard writes what another reads)"*). It is this test file's own,
independently-authored implementation of the write-set-intersection grouping rule, used **only** to prove the
`gs_bad_shared_temp_split/` and `gs_negctrl_disjoint_temp/` fixtures under `fixtures/gate_shard/` are
non-vacuous — before any claim is made about what the (today absent) real `gates/gate_runner.sh` should do with
them.

The ordering matters and is stated in the header: a reference computed **before** the implementation exists is
what makes the self-check meaningful — the `dec07_key_ref.py` precedent. It never claims to *be*
`gate_runner.sh`'s sharding algorithm and never seeds a future implementer's code (§11.4.240).

## Prerequisites

- `python3`.
- Gate definitions carrying declared **write sets** (the paths each gate writes), since the whole rule is
  write-set intersection.
- A shard count `N`.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/shard_ref.py fixtures/gate_shard/gates.json 3
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A shard assignment was computed and printed (line 97 `return 0`). |
| `2` | Malformed input / usage (line 90). |

Exit `0` is a successful *computation*, never a judgement that the sharding is safe; the assignment is the
output. Codes `1`, `3` and `4` are never emitted.

## Internal behaviour

- **Step 1 — must-cosschedule.** Two gates are "must-cosschedule" iff their declared write sets intersect
  (share at least one path). That is plan.md line 812's *"no shard writes what another reads"* reduced to the
  pair condition.
- **Step 2 — transitive closure by union-find** produces disjoint clusters, each with its own union write-set.
  Transitivity matters: A∩B and B∩C puts A, B and C in one cluster even though A and C are disjoint, because
  B's write set couples them.
- **Step 3 — deterministic round-robin** cluster-to-shard assignment, sorted by cluster id. The header is
  explicit that a real implementation may load-balance by cost, and this reference does not: *"the contract
  does not name a load-balance assertion"*. So correctness of co-scheduling is proven, efficiency is not.
- **The golden-bad fixture (`gs_bad_shared_temp_split`) is the load-bearing one**: a planted section pair
  sharing a temp file must land in one shard, so a sharder that splits them is caught. The negative control
  (`gs_negctrl_disjoint_temp`) proves the check does not collapse everything into a single shard.

## Edge cases

- **A gate with an empty write set** intersects nothing and is its own cluster; it can then land anywhere.
- **Reads-only declarations are ignored** — the rule as stated is about writes, so a read-write pair across
  shards is out of scope here even though it is the real hazard.
- **Fewer clusters than shards** leaves shards empty, which is correct but not load-balanced.
- **Not covered:** cost balancing, shard-count tuning, or execution. `gates/gate_runner.sh` owns those.

## Related scripts

- `scripts/fastcycle/gates/gate_runner.sh` — the absent real tool (T-C05) these fixtures were authored for.
- `bb_ref_bisect.py`, `dec07_key_ref.py`, `dec17_drift_ref.py`, `guard_freshness_ref.py` — the sibling
  references in this family.
- `test_gate_shard_red.sh` — the only caller and the consumer of `fixtures/gate_shard/`.
