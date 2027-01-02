# con423_exact_match_deadlock_live.sh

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

The LIVE regression guard for CON-423. The exact-match pass of `scripts/security/history_secret_scan.sh` wrote every blob id into the stdin pipe of `git cat-file --batch` before reading one reply; on a repository with a few thousand blobs both pipe buffers filled, git and the matcher waited for each other for ever, and the scan never ended. The defect is a property of two real processes and a real pipe, so the guard executes the deployed script as a real bash process against a real repository of many distinct blobs (default 8000), with the real pinned gitleaks on the scan path, under `timeout`.
Load-bearing assertions: `L2` the scan of the big repository ends inside the bound (exit 124/137 is the deadlock) and `L2b` the planted value is counted in exactly the blobs that hold it. Controls: `L0` the same bytes complete a one-blob scan, `L1`/`L1b` the planted value is counted and a random absent value is not, `L3` determinism on a second run.

## Prerequisites

- `bash`, `git`, `python3`, `sha256sum`, `timeout`, `mktemp`.
- The real pinned `gitleaks` on `PATH` or in `$GITLEAKS`; without it the guard exits 2.
- `scripts/lib/safe_rm.sh`, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con423_exact_match_deadlock_live.sh

# grade the pre-fix blob (the RED direction)
git show 5fed41df^:scripts/security/history_secret_scan.sh > "$(mktemp -d)/pre.sh"   # then pass it with --artifact <that file>
bash scripts/custody/guards/con423_exact_match_deadlock_live.sh --artifact <that file>

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-423 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-423 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

`CON423_BLOBS` and `CON423_TIMEOUT` override the repository size and the per-run bound (defaults 8000 and 120 seconds).

## Edge cases

- No artifact, or a missing prerequisite or `gitleaks` → exit 2, never a PASS.
- Exit 124 or 137 from the deployed scan on the big repository is the deadlock and fails `L2`.
- A control (`L0`, `L1`, `L1b`) that does not hold means the instrument is blind; the guard fails instead of reporting the polarity.

## Internal behaviour

1. Build a one-blob repository and a repository of `CON423_BLOBS` blobs in a `mktemp` station, plus a key file holding the planted value.
2. Run the deployed artifact on the small repository (`L0`, `L1`, `L1b`), then on the big one under `timeout` (`L2`, `L2b`).
3. Repeat `L2` once (`L3`, §11.4.50) and remove the station through `safe_rm_rf`.

## Related scripts

- `scripts/security/history_secret_scan.sh` — the subject.
- `tests/security/test_history_secret_scan_deadlock.sh` — the gate-logic suite.
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2027-01-02 — `record_custody_pairs.sh --item CON-423 --evidence-class runtime` (live target) wrote a complete chain: RED exit 1 on the pre-fix artifact, control exit 0, GREEN exit 0 three times, class `runtime`, fingerprints `e03c8098` (RED) and `e3611669` (GREEN) distinct. Re-run `bash scripts/custody/guards/con423_exact_match_deadlock_live.sh` to reproduce.
