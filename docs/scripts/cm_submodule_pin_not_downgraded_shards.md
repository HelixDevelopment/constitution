# cm_submodule_pin_not_downgraded_shards.py — shard map and partition check of the pin mutation proof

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

`map` prints the connected groups of the mutation proof (the names one guard-inventory row names together, and a
generated member with the proof that claims it equivalent): `name TAB root`, root = smallest name of the group.
`names` lists every statically registered mutant and proof (registrations in the test, viable generated members,
the two self-tests). `check N` proves, without running a mutant, that N shards partition all names exactly once, that
no inventory row or members_eq pair is split, that no shard is empty and that the bash and python hashes agree.

## Prerequisites

`python3` (run with `-I`), `bash` (for the hash cross-check), the test and the three tables next to the script.

## Usage examples

```bash
python3 -I scripts/gates/cm_submodule_pin_not_downgraded_shards.py check 6
python3 -I scripts/gates/cm_submodule_pin_not_downgraded_shards.py map
python3 -I scripts/gates/cm_submodule_pin_not_downgraded_shards.py check 6 --dir /path/to/a/copy
```

## Edge cases

Exit 0 clean, 1 findings (`HASH`, `EMPTY`, `COVER`, `SPLIT`, `UNREG` lines), 2 usage or unreadable input. Names created
only at run time (not registered in the text or the ledger) are not seen by `names`; the shard run can record every
name it is asked about with `MUT_SHARD_NAMES_OUT=<file>` to compare.

## Internal behaviour

Union-find over the inventory rows and `members_eq`; the shard of a name is `pin_shard_hash(root) mod N + 1`, computed
for the check by the bash library (one bash process) so a drift between the two implementations is a finding.

## Related scripts

`cm_submodule_pin_not_downgraded_shard_lib.sh`, `cm_submodule_pin_not_downgraded_mutation_test.sh`, `tests/gates/test_pin_mutation_shards.sh`.

## Last verified

2026-12-24: `check 6` clean, names 578, groups 351, per shard 118 100 93 93 95 79.
