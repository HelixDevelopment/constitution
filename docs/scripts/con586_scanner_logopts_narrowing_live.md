# con586_scanner_logopts_narrowing_live.sh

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

The LIVE regression guard for CON-586. A caller `-- --log-opts "<value>"` could narrow what git reads, the scan placed its own forced options after the caller's `--` (where git reads them as paths) or accepted white space in the value, and a secret in history was never read. Load-bearing cases `L2a`–`L2e` pass a narrowing value (an impossible `--since`, `--max-count=1`, `--author`, `HEAD` only, white space with a smuggled second option); the deployed scan must not exit 0 (fixed: exit 2, the value is refused). Controls: `L0` no secret scans clean, `L1` the secret is found by default and with an explicit `--all`.

## Prerequisites

- `bash`, `git`, `python3`, `timeout`, `mktemp`, `sha256sum`.
- The real pinned `gitleaks` on `PATH` or in `$GITLEAKS`; without it the guard exits 2 (a PASS would be a bluff, §11.4.3).
- `scripts/custody/guards/lib/scanner_s_live.sh` (the shared harness) and `scripts/lib/safe_rm.sh`, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con586_scanner_logopts_narrowing_live.sh

# grade the pre-fix blob (the RED direction)
git show fb57b414^:scripts/gitleaks/gitleaks_run_scan.sh > "$(mktemp -d)/pre.sh"   # then pass it with --artifact <that file>
bash scripts/custody/guards/con586_scanner_logopts_narrowing_live.sh --artifact <that file>

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-586 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-586 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- No artifact, a missing prerequisite or no real `gitleaks` → exit 2, never a PASS.
- Exit status of the deployed scan is the observable: 0 clean, 1 finding, 2 refused, 3 inconclusive. A secret in scanned history with exit 0 is the false PASS.
- A control that does not hold (`N0`, `L0`, `L1`) means the fixture or the instrument is blind; the guard fails instead of reporting a polarity.

## Internal behaviour

1. `ss_init` builds the station and checks the prerequisites; fixtures are throwaway git repositories.
2. The control cases run first, then the load-bearing `L2*` cases through `ss_scan` / `ss_expect`.
3. `L3` repeats one `L2` case (§11.4.50); `ss_finish` prints `CASES` and `VERDICT` and the station is removed through `safe_rm_rf`.

## Related scripts

- `scripts/gitleaks/gitleaks_run_scan.sh` — the subject ("S").
- `scripts/custody/guards/lib/scanner_s_live.sh` — the shared harness.
- `tests/security/test_scanner_cluster.sh` and `tests/security/test_history_read_time_hiding.sh` — the gate-logic suites observed live.
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2027-01-02 — `record_custody_pairs.sh --item CON-586 --evidence-class runtime` (live target) wrote a complete chain: RED exit 1 on the pre-fix artifact, control exit 0, GREEN exit 0 three times, class `runtime`, fingerprints `18bc16ba` (RED) and `9de199c9` (GREEN) distinct. Re-run `bash scripts/custody/guards/con586_scanner_logopts_narrowing_live.sh` to reproduce.
