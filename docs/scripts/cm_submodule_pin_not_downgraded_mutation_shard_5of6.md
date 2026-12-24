# cm_submodule_pin_not_downgraded_mutation_shard_5of6.sh — shard 5 of 6 of the pin-not-downgraded mutation proof

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T08:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A one-line wrapper that runs `MUT_SHARD=5/6` of `cm_submodule_pin_not_downgraded_mutation_test.sh`: the
mutants and equivalence proofs whose connected group hashes to shard 5 (about a sixth of the 578 names). It
exists because `config/full_suite_manifest.tsv` has no column for arguments and the whole proof does not finish in
the runner's 14400 s maximum (CON-PENDING-TRIAGE-B5, review F3 of PR 127). Every shard also runs Part 1 (real
vector under two dates, fixtures, static lints) and Part 3 (hook end to end) in full.

## Prerequisites

`bash` >= 4, `python3`, `git`, GNU `date` (see the test guide). Optional `MUT_JOBS` overrides the host-derived job count.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_shard_5of6.sh
MUT_JOBS=4 bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_shard_5of6.sh
```

## Edge cases

**All six shards are needed.** One shard proves one sixth of the mutants; the partition (every name in exactly one
shard, no group split) is checked by `tests/gates/test_pin_mutation_shards.sh` and the helper `cm_submodule_pin_not_downgraded_shards.py check 6`.
Exit codes are the test's: 0 = proof holds for this shard, 1 = a survivor, misclassification or lint finding, 2 = environment.
`MUT_ONLY` together with a shard is refused (exit 2).

## Internal behaviour

Clears the repository-locating git variables, resolves its own directory and `exec`s the test with `MUT_SHARD=5/6`.

## Related scripts

`cm_submodule_pin_not_downgraded_mutation_test.sh`, `cm_submodule_pin_not_downgraded_shard_lib.sh`, `cm_submodule_pin_not_downgraded_shards.py` and the five sibling wrappers.

## Last verified

2026-12-24 (see docs/qa/slow_mutation_tests_2026_12_24/shard_runs.txt for the measured shard run).
