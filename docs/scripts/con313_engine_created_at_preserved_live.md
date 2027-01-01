# con313_engine_created_at_preserved_live.sh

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

The LIVE regression guard for CON-313 (Bug). Subject: `scripts/workable-items/cmd/workable-items/crud.go`; RED origin `5da395081`.
the workable-items engine overwrote created_at on close and on a db/md sync round trip; the guard builds the engine from the artifact and drives add, update, close and both sync directions on scratch SQLite databases.

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`, `sha256sum`; the repository it belongs to, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
bash scripts/custody/guards/con313_engine_created_at_preserved_live.sh
bash scripts/custody/guards/con313_engine_created_at_preserved_live.sh --artifact <path-to-other-version>
bash scripts/custody/record_custody_pairs.sh --check --item CON-313 --evidence-class runtime --runtime-probe "env CUSTODY_LIVE_ITEM=CON-313 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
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
