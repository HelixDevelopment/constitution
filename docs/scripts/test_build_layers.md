# tests/context/test_build_layers.sh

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
The suite for `build_layers.py`, written before the tool (RED recorded in `docs/qa/ctx_wp1/red_run.txt`). 73 checks after round 2 (card quality, ceiling, extra files, triggers, census); the original 36: the canon heading count against the catalog, each card a byte-exact substring of its rule file, every id literally in exactly one L1 row, the budgets, three-run hash identity, named drift messages, stale-rule and trigger-data cases.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_build_layers.sh
BUILD=/path/to/other/build_layers.py bash tests/context/test_build_layers.sh
```

## Output and exit codes
One PASS or FAIL line per check and a final count. Exit 0 only when no check fails.

## Edge cases
`BUILD` points the suite at a mutant copy; the real tool is never edited.

## Internal behaviour
The independent python checks do not call the tool's own parser for the counts. Each drift case copies the generated tree to a temporary directory, edits one file and requires `--check` to name it.

## Related scripts
[build_layers](build_layers.md), [test_build_layers_mutation](test_build_layers_mutation.md).

## Last verified
2026-12-25: 36 passed, 0 failed (`docs/qa/ctx_wp1/green_run.txt`).
