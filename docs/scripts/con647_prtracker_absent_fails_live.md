# con647_prtracker_absent_fails_live.sh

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

The LIVE regression guard for CON-647 (Task). Subject: `scripts/gates/cm_production_readiness_tracker_present.sh`; RED origin: mutant GM3 (`CON647-GM3`).
the gate `CM-PRODUCTION-READINESS-TRACKER-PRESENT` must exit 1 on a project root that has no `docs/PRODUCTION_READINESS.md`; the catalogued mutant GM3 reports such a root as a pass. The guard runs the deployed gate as a real process against two real git work trees (no tracker: exit 1 naming C1; a complete tracked tracker: exit 0 as the positive needle).

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`, `sha256sum`; the repository it belongs to, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
bash scripts/custody/guards/con647_prtracker_absent_fails_live.sh
bash scripts/custody/guards/con647_prtracker_absent_fails_live.sh --artifact <path-to-other-version>
bash scripts/custody/record_custody_pairs.sh --check --item CON-647 --evidence-class source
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
