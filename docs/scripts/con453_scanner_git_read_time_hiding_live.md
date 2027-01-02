# con453_scanner_git_read_time_hiding_live.sh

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

The LIVE regression guard for CON-453 (the `S` half). The working-repository scan read history through gitleaks' own `git log -p`, which honours diff attributes (`-diff`, `binary`, textconv, from any attribute source), grafts and `.git/shallow` and prints no diff for a merge: a secret git hid at read time was never seen and the run reported clean. The guard runs the deployed scan against throwaway repositories in which git is made to hide a planted secret (`L2a` committed `-diff`, `L2b` the `binary` macro, `L2c` a textconv driver, `L2d` `.git/info/attributes`, `L2e` a caller `core.attributesFile`, `L2f` a merge-only secret, `L2g` grafts, `L2h` shallow); the deployed scan must find it (exit 1).

## Prerequisites

- `bash`, `git`, `python3`, `timeout`, `mktemp`, `sha256sum`.
- The real pinned `gitleaks` on `PATH` or in `$GITLEAKS`; without it the guard exits 2 (a PASS would be a bluff, §11.4.3).
- `scripts/custody/guards/lib/scanner_s_live.sh` (the shared harness) and `scripts/lib/safe_rm.sh`, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh

# grade the pre-fix blob (the RED direction)
git show 4989c322^:scripts/gitleaks/gitleaks_run_scan.sh > "$(mktemp -d)/pre.sh"   # then pass it with --artifact <that file>
bash scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh --artifact <that file>

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-453 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-453 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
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

2027-01-02 — `record_custody_pairs.sh --item CON-453 --evidence-class runtime` (live target) wrote a complete chain: RED exit 1 on the pre-fix artifact, control exit 0, GREEN exit 0 three times, class `runtime`, fingerprints `17f5eda6` (RED) and `9de199c9` (GREEN) distinct. Re-run `bash scripts/custody/guards/con453_scanner_git_read_time_hiding_live.sh` to reproduce.
