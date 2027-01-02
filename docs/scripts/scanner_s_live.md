# scanner_s_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-02 |
| Last modified | 2027-01-02T00:00:00Z |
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

The one shared harness of the LIVE custody guards that drive `scripts/gitleaks/gitleaks_run_scan.sh` ("S") as a real bash process with the real pinned gitleaks against real throwaway git repositories (CON-453, CON-585, CON-586, CON-589). It exists so the four guards do not each carry a copy of the station, fixture and invocation code (§11.4.251). The guards judge the deployed scan by its exit status, the one observable the pre-fix and the fixed artifact share: 0 clean, 1 finding, 2 refused or errored, 3 inconclusive.

## Prerequisites

- `bash`, `git`, `python3`, `timeout`, `mktemp`, `sha256sum`.
- A real `gitleaks` (`$GITLEAKS` or `PATH`).
- The caller sets `REPO` (the repository root that holds `scripts/lib/safe_rm.sh`) and `ARTIFACT` (the deployed scan under test) before sourcing.

## Usage examples

```bash
# inside a guard (after REPO and ARTIFACT are set)
. "${HERE}/lib/scanner_s_live.sh"
ss_init con585 || exit 2        # station + prerequisites
# ... build fixture repositories ...
ss_scan "$repo_dir"             # run the deployed scan, capture its exit status
ss_expect "L2a" 1               # compare with the wanted status (or a set)
ss_finish                       # CASES + VERDICT, exit 0 or 1
```

The library is sourced, never run; `bash scripts/custody/guards/con585_scanner_noncommit_ref_live.sh` exercises it end to end.

## Edge cases

- `ss_init` returns non-zero after printing a `VERDICT:` line when a prerequisite or gitleaks is missing; the guard must exit 2.
- The station lives under `$TMPDIR` and is removed through `safe_rm_rf` on exit; nothing is written outside it.
- A wrong exit status is recorded with `ss_bad` and turns the final verdict to FAIL; it never aborts mid-run.

## Internal behaviour

1. `ss_init <name>` checks the tools, locates gitleaks and creates the station.
2. `ss_scan` runs the deployed artifact on a repository with optional `ENV=V` pairs and `-- args`, recording the exit status.
3. `ss_expect` grades the status; `ss_finish` prints `CASES` and `VERDICT` and exits.

## Related scripts

- `scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh`, `con585_scanner_noncommit_ref_live.sh`, `con586_scanner_logopts_narrowing_live.sh`, `con589_scanner_config_single_source_live.sh` — its callers.
- `scripts/gitleaks/gitleaks_run_scan.sh` — the scan they observe.
- `scripts/lib/safe_rm.sh` — the only deletion path.

## Last verified

2027-01-02 — exercised through the four guards above: each recorded a complete CON-453 / CON-585 / CON-586 / CON-589 custody chain (RED exit 1, control exit 0, GREEN exit 0 three times) with this harness on the path.
