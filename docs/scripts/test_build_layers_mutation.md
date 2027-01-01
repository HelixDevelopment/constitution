# tests/context/test_build_layers_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T10:00:00Z |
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
Paired mutants of `build_layers.py`: each must make `test_build_layers.sh` fail, otherwise the suite is decoration. A clean copy runs first as the control.

## Prerequisites
`bash`, `python3`; about 12 minutes; run it alone.

## Usage examples
```bash
nice -n 15 bash tests/context/test_build_layers_mutation.sh
```

## Output and exit codes
`KILLED` or `SURVIVED` per mutant and `SUMMARY killed=N survived=M`. Exit 0 only when the control passes and none survive. A mutant whose anchor text is not found exactly once is `BROKEN` and counts as survived.

## Edge cases
The mutants run on a scratch tree of symlinks plus private copies of `build_layers.py`, `anchor_lib.py` and `generate_split.py`; the real files are never edited. 79 mutants (round 3 added 22: the `reviewed_sha` check, the governed-by note, the code-span and label shapes, the committed-file checks, the label expansion and the census checks C1/C2/C3/C7) cover card selection, the budgets, the id-in-one-row rule, the limits file, the ceiling, the stale-rule cleanup, trigger handling and the determinism guards.

## Internal behaviour
One exact-string replacement per mutant, checked to occur once; the suite is pointed at the copy with `BUILD=`.

## Related scripts
[build_layers](build_layers.md), [test_build_layers](test_build_layers.md).

## Last verified
2026-12-25: control passes; 26 killed, 0 survived (`docs/qa/ctx_wp1/mutation_run.txt`).
