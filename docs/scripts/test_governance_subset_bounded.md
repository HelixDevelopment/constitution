# tests/context/test_governance_subset_bounded.sh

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
Suite for the bounded fallback of `scripts/fastcycle/context/governance_subset.py` (`select --fallback bounded --action-classes FILE`): on a missing or unreliable item record the selection is the core ids plus the ids of every action class instead of the whole corpus; the default stays the superset; `verify` re-derives it; ids absent from the index are an error.

## Prerequisites
`bash`, `python3`; env `GS` can point at another copy of the tool.

## Usage examples
```bash
nice -n 15 bash tests/context/test_governance_subset_bounded.sh
```

## Output and exit codes
`ok`/`FAIL` per check; exit 0 only when none failed (12 checks).

## Edge cases
Builds a small repository with a `constitution` symlink in a mktemp directory.

## Internal behaviour
Runs `select`, `verify` and the default path and compares sizes and ids.

## Related scripts
[governance_subset](governance_subset.md), [router](router.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
