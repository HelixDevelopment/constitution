# tests/context/test_router_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T22:00:00Z |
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
Paired mutants of `router.py` and its tables (see the script's own count; MUT_DRY=1 only checks that every pattern matches once, MUT_ONLY=glob runs a subset): each is a one-line change that removes a protection (for example dropping the push row, treating unresolved input as empty, substring matching, logging prompt text, accepting enforce mode, ordering classes by name). Each must make `test_router.sh` fail.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
TMPDIR=/mnt/DATA7TB/claude-tmp nice -n 15 bash tests/context/test_router_mutation.sh
```

## Output and exit codes
`KILLED`/`SURVIVED`/`BROKEN` per mutant and a summary; exit 0 only when all are killed.

## Edge cases
Takes several hours (about 3 minutes per mutant, one suite run each). A mutant whose pattern no longer matches is BROKEN, not skipped.

## Internal behaviour
Copies the tree to a mktemp directory, applies one replacement, runs the suite with `ROUTER` pointing at the copy.

## Related scripts
[test_router](test_router.md), [router](router.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.
