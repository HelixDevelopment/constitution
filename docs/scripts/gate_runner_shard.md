# gate_runner_shard.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:03:00Z |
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

`gate_runner_shard.py` provides the three pieces `gate_runner.sh --mode shard` calls around a real `xargs -P N`
fan-out: `plan` (compute shard assignment and write per-shard job files), `run-shard` (execute one shard's
gates **serially** — an xargs worker invocation) and `finalize` (merge every shard's result, print the
contract's stdout lines, compute the canonical evidence hash).

It is **not a standalone CLI contract**; it is invoked only by the shell wrapper, and it exists so sharding is a
plan-then-merge operation instead of a race over shared output.

Plan.md T-C05 ("Bounded parallel sharding"); tasks.md T071; SC-002, FR-018, FR-021. Guard:
`tests/test_gate_shard_red.sh` (T055).

## Prerequisites

- `python3`, `xargs` with `-P`, a `manifest.json` of gates, and a writable shard working directory.
- The **real partition count is `gate_runner.sh`'s `--n-shards` flag**, not the manifest's `n_shards` field,
  which is informational. The RED test invokes the same manifest with different `--n-shards` values precisely
  to compare serial (`1`) against sharded (`3`) runs.

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/gate_runner_shard.py plan \
  --manifest manifest.json --n-shards 3 --workdir shards/
python3 scripts/fastcycle/gates/lib/gate_runner_shard.py run-shard \
  --workdir shards/ --shard 0
python3 scripts/fastcycle/gates/lib/gate_runner_shard.py finalize \
  --workdir shards/ --n-shards 3 --out verdicts.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `plan` wrote its job files / `run-shard` PASSed / `finalize` merged to an all-PASS verdict set. |
| `1` | A gate FAILed (a finding) — `finalize` still writes the merged document. |
| `2` | Usage/config error. |

The per-gate verdict vocabulary is the house one: `PASS` (exit `0`) or `FAIL` (nonzero exit), and `finalize`
folds shard results back into that single vocabulary so a sharded run and a serial run are comparable
documents.

## Internal behaviour

- **Shard assignment is dependency-aware, via union-find over each gate's `writes`/`reads`.** Two gates that
  write the same path cannot run in different shards, or one would observe the other's partial output; the
  cluster is placed in one shard. A gate that **omits** `reads` behaves exactly as before the field existed
  (T085 Round 1 I3), so the field is additive and never a new requirement.
- **`run-shard` executes serially inside a shard.** Parallelism comes only from several shards running at once
  under `xargs -P`; a worker that also forked would multiply the bound by itself.
- **`finalize` computes a canonical evidence hash** over the merged results, which is what lets a sharded run be
  compared with a serial run for equivalence rather than by eyeballing two sorted lists.

## Edge cases

- **`--n-shards 1`** is the serial comparison case and must produce document-equivalent output to a `3`-shard
  run; that is the whole point of the RED test's paired invocation.
- **More shards than gates** leaves empty shards, which `finalize` must treat as no results rather than as
  failures.
- **A gate writing a path another gate reads** lands both in one shard even if that unbalances the shard sizes;
  correctness wins over balance.
- **A missing shard result file** is an incomplete merge — not an implicit PASS.

## Related scripts

- `scripts/fastcycle/gates/gate_runner.sh` — the `--mode shard` entry point and the source of `--n-shards`.
- `gate_runner_order.py` — the default sequential mode; the document it writes is the same shape.
- `scripts/fastcycle/gates/io_trace.sh` — where the `reads`/`writes` sets come from in the first place.
