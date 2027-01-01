# con009_replay_stop_mask_rows_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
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

The LIVE regression guard for CON-009 (Task). Subject: `scripts/fastcycle/cycle/baseline_replay.sh`; RED origin: reviewer mutant A (`CON009-A`, mask 0x4007 to 0x4003).
the suite rows that kill the ATM-1220 r4 reviewer mutants A, C, G, H and I of `baseline_replay.sh` (R7N6MASK, MASKQUIT, PROBEST, PSIG, MALF, BASH, BASHENV, 17 rows) are run against the deployed artifact with real bash processes and real signals; all 17 must hold.

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`, `sha256sum`; the repository it belongs to, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
bash scripts/custody/guards/con009_replay_stop_mask_rows_live.sh
bash scripts/custody/guards/con009_replay_stop_mask_rows_live.sh --artifact <path-to-other-version>
bash scripts/custody/record_custody_pairs.sh --check --item CON-009 --evidence-class source
```

## Edge cases

- Exit 0 pass, 1 an assertion failed, 2 the artifact is unusable.
- Control needles (a positive control, a golden-FALSE case and a determinism repeat) run on every invocation; a failed control is reported, never read as absence.

## Internal behaviour

Works in a private `mktemp -d` station removed with `safe_rm_rf`; prints `PASS/FAIL <id>` per assertion, an `ARTIFACT_SHA256:` line and a final `VERDICT:` line.

## Related scripts

- `scripts/custody/record_custody_pairs.sh`, `scripts/custody/probes/live_artifact_probe.sh`

## Last verified

2027-01-01: current artifact PASS; the pre-fix artifact (or mutant) FAIL, observed through `record_custody_pairs.sh --check`.
