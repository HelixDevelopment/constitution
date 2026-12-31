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

Switched readers (this change): `cm_gate_ledger_ratchet.sh`, `cm_antimess_reconcile_or_refuse.sh`, `cm_gate_reconciled_not_fake_passed.sh`, `cm_unreferenced_gate_bound_or_retired.sh`. The readers NOT switched (they read the baseline file or a path handed to them, so a fragment is invisible to them; until they are switched do not add a fragment): `scripts/gates/gate_ledger.sh` and the other direct readers listed in the pull request, `docs/mission/v74/p2_anchor_enforcement_audit.py` (reads the baseline path, line 458), and `scripts/lib/owed_accounted.sh` with its path-as-argument callers (the repro-first and state-fields gates). `cm_zero_findings_monotone_ratchet.sh` mentions the registry in a comment only and reads no deferral rows.

## Prerequisites
bash, awk, find, sort, mktemp. Read-only.

## Usage examples
```bash
scripts/gates/lib/deferrals_load.sh scripts/gates            # the whole registry on stdout
. scripts/gates/lib/deferrals_load.sh; deferrals_load scripts/gates
```

## Edge cases
- Exit 2 BLIND: unreadable gates directory, unreadable baseline, an unreadable fragment, a symlinked fragment (refused, never followed), or no baseline file and no fragment data row. The message is on stderr and the callers show it.
- A header-only (or empty) baseline file is a legal registry: exit 0, the file printed. An empty `deferrals.d` next to a baseline adds nothing.
- Switched gates never swallow a loader failure: each exits 2 (BLIND/refusal) with the loader's message, so one tree state gives one verdict in every reader. `cm_unreferenced_gate_bound_or_retired.sh` hashes the default registry under its logical path, so its `--fingerprint` is stable across runs.
- Fragment comment lines and blank lines are dropped; the baseline is not filtered.
- A baseline without a final newline does not fuse with the first fragment row.

## Internal behaviour
Rows are copied through a private temporary file that is removed before return. Test: `tests/gates/test_deferrals_load.sh` (control needle, byte-identity on the real registry, three paired mutations, a synthetic two-branch merge before and after).

## Related scripts
[`gate_ledger`](gate_ledger.md) · [`cm_gate_ledger_ratchet`](cm_gate_ledger_ratchet.md) · [`owed_accounted`](owed_accounted.md)
