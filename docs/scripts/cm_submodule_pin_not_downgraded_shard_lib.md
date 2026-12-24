# cm_submodule_pin_not_downgraded_shard_lib.sh — which shard runs a mutant of the pin proof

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

A sourced library with two functions: `pin_shard_hash <string>` (djb2: `h = 5381; h = (h*33 + byte) mod 2147483647`)
and `pin_shard_of <root> <N>` (`hash mod N + 1`). The pin mutation test uses it so that a mutant belongs to exactly one
of N shards, decided by the root of its connected group (see `cm_submodule_pin_not_downgraded_shards.py`).

## Prerequisites

`bash` >= 4. No files, no environment, no processes.

## Usage examples

```bash
. scripts/gates/cm_submodule_pin_not_downgraded_shard_lib.sh
pin_shard_of downgrade-never-detected 6
```

## Edge cases

An empty string or a non-decimal / zero `N` returns 2 and prints nothing. The python function of the same name in
`shards.py` must give the same value; `shards.py check` compares them for every group root.

## Internal behaviour

Pure arithmetic in a loop over the string's bytes under `LC_ALL=C`; no subprocess.

## Related scripts

`cm_submodule_pin_not_downgraded_shards.py`, `cm_submodule_pin_not_downgraded_mutation_test.sh`, `tests/gates/test_pin_mutation_shards.sh`.

## Last verified

2026-12-24 by `tests/gates/test_pin_mutation_shards.sh` (hash agreement for 351 group roots, paired mutation M1).
