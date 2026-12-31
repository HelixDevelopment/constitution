# deferrals_load.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T16:30:00Z |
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

Switched readers (this change): `cm_gate_ledger_ratchet.sh`, `cm_antimess_reconcile_or_refuse.sh`, `cm_gate_reconciled_not_fake_passed.sh`, `cm_unreferenced_gate_bound_or_retired.sh`. The readers NOT switched (they read the baseline file `gate_ledger_deferrals.tsv` directly or a path handed to them, so a fragment is invisible to them; until they are switched do not add a fragment): `scripts/gates/gate_ledger.sh` (the engine, reads the path it is given), the seven `*_anchor_wired` gates (`cm_github_issues_source_anchor_wired.sh`, `cm_repro_first_anchor_wired.sh`, `cm_release_gate_anchor_wired.sh`, `cm_scope_and_image_noworse_anchor_wired.sh`, `cm_state_fields_anchor_wired.sh`, `cm_pr_delivery_anchor_wired.sh`, `cm_geo_substitute_anchor_wired.sh`), `cm_anchor_seam_coverage.sh`, `cm_pr_delivery_account_name_free.sh` (it only lists the file among the files it scans), `scripts/audit/zero_findings_sweep.sh`, `scripts/fastcycle/verify/plan_struct_check.py`, `scripts/fastcycle/gates/gate_audit.py`, `scripts/gates/test_289_clause_d_not_overbroad.sh`, `docs/mission/v74/p2_anchor_enforcement_audit.py` (reads the baseline path, line 458), and `scripts/lib/owed_accounted.sh` with its path-as-argument callers (the repro-first and state-fields gates). `cm_zero_findings_monotone_ratchet.sh` mentions the registry in a comment only and reads no deferral rows. Switching them is separate tracked follow-up work (placeholder, no id minted here).

## Prerequisites
bash, awk, find, sort, mktemp. Read-only.

## Usage examples
```bash
scripts/gates/lib/deferrals_load.sh scripts/gates            # the whole registry on stdout
. scripts/gates/lib/deferrals_load.sh; deferrals_load scripts/gates
```

## Edge cases
- Exit 2 BLIND: unreadable gates directory, unreadable baseline, a dangling-symlink baseline, a `deferrals.d` that is a symlink, not a directory, or not readable and searchable, a failing scan of `deferrals.d` (the status of `find` and `sort` is checked), an unreadable fragment, a symlinked fragment (refused, never followed), or no baseline file and no fragment data row. The message is on stderr and the callers show it.
- A root with NO registry at all (no baseline, no `deferrals.d`) is the caller's decision: `cm_antimess_reconcile_or_refuse.sh` treats it as zero deferral rows (as before the loader) and does not call the loader; a registry that exists but cannot be loaded is BLIND there. The reconciled and unreferenced gates treat a missing or non-executable loader as BLIND (exit 2).
- A header-only (or empty) baseline file is a legal registry: exit 0, the file printed. An empty `deferrals.d` next to a baseline adds nothing.
- Switched gates never swallow a loader failure: each exits 2 (BLIND/refusal) with the loader's message, so one tree state gives one verdict in every reader. `cm_unreferenced_gate_bound_or_retired.sh` hashes the default registry under its logical path, so its `--fingerprint` is stable across runs.
- Fragment comment lines and blank lines are dropped; the baseline is not filtered.
- A baseline without a final newline does not fuse with the first fragment row.

## Internal behaviour
Rows are copied through a private temporary file that is removed before return. Test: `tests/gates/test_deferrals_load.sh` (control needle, byte-identity on the real registry, three paired mutations, a synthetic two-branch merge before and after).

## Related scripts
[`gate_ledger`](gate_ledger.md) · [`cm_gate_ledger_ratchet`](cm_gate_ledger_ratchet.md) · [`owed_accounted`](owed_accounted.md)
