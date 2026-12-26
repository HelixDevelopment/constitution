# tests/context/test_core_layer_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T23:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Paired mutation test for the core-layer part of `scripts/context/build_layers.py`. It copies the builder, applies one mutation at a time (date check off, host-path check off, generated-core scan off, invalid JSON exiting 0, ISO-only dates, narrow paths, L0 budget off, duplicate anchor allowed, empty status check allowed, core not compared by `--check`, span verbatim check off, reviewed_sha check off, wrong L0 bytes or core-form limit in the limits file, missing core data passing) and runs `tests/context/test_core_layer.sh` against each. A mutant that survives is a test gap.

## Prerequisites
`bash`, `python3`, a scratch `TMPDIR` with room for a copy of the tree.

## Usage examples
```bash
env HOME="$(mktemp -d)" TMPDIR=/mnt/DATA7TB/claude-tmp nice -n 15 bash tests/context/test_core_layer_mutation.sh
```

## Output and exit codes
One `CONTROL`, then one `KILLED` / `SURVIVED` / `BROKEN` line per mutant and `killed N, survived M`. Exit 0 only when every mutant is killed and the control passes.

## Edge cases
`BROKEN` means the anchor text of the mutation was not found in the builder (the mutation did not apply, so nothing was proven). The unknown-anchor check is not listed: it is checked twice in the builder, so removing one copy is an equivalent mutant.

## Internal behaviour
One full run of `test_core_layer.sh` per mutant (about 20 s each), sequential. The real tree is never modified.

## Related scripts
[test_core_layer](test_core_layer.md), [build_layers](build_layers.md).

## Last verified
2026-12-25 (round 2): 15 killed, 0 survived (`docs/qa/ctx_wp2/core_layer_mutation_run.txt`).
