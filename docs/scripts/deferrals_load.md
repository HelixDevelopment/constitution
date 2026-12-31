# deferrals_load.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
Presents the §11.4.227(A) deferral registry as one stream so that concurrent pull requests no longer edit one shared file (speed wave S8, deferrals part). The stream is the baseline file `scripts/gates/gate_ledger_deferrals.tsv`, printed verbatim, followed by the data rows of every fragment `scripts/gates/deferrals.d/*.tsv` in C-locale file-name order. A new deferral row is one fragment file (suggested name `<seq>-<OWED-GATE-id>.tsv`, the id coming from the allocator). No rule is relaxed: readers see the same registry.

Switched readers (this change): `cm_gate_ledger_ratchet.sh`, `cm_antimess_reconcile_or_refuse.sh`, `cm_gate_reconciled_not_fake_passed.sh`, `cm_unreferenced_gate_bound_or_retired.sh`. The remaining readers are listed in the pull request and stay on the baseline file until their own change; until then do not add a fragment.

## Prerequisites
bash, awk, find, sort, mktemp. Read-only.

## Usage examples
```bash
scripts/gates/lib/deferrals_load.sh scripts/gates            # the whole registry on stdout
. scripts/gates/lib/deferrals_load.sh; deferrals_load scripts/gates
```

## Edge cases
- Exit 2 BLIND: unreadable gates directory, no baseline and no fragment data row, or a `deferrals.d` directory that yields no data row (an empty fragment directory is never a clean registry, even when the baseline holds rows).
- Fragment comment lines and blank lines are dropped; the baseline is not filtered.
- A baseline without a final newline does not fuse with the first fragment row.

## Internal behaviour
Rows are copied through a private temporary file that is removed before return. Test: `tests/gates/test_deferrals_load.sh` (control needle, byte-identity on the real registry, three paired mutations, a synthetic two-branch merge before and after).

## Related scripts
[`gate_ledger`](gate_ledger.md) · [`cm_gate_ledger_ratchet`](cm_gate_ledger_ratchet.md) · [`owed_accounted`](owed_accounted.md)
