# con443_pr_landing_drift_check_live.sh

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

The LIVE regression guard for CON-443 (Task). Subject: `scripts/release/land_vehicle.sh (the release tooling directory)`; RED origin: `prefix_ref 695de4d91` (the parent tree has no PR-side landing check).
a pull-request merge ran none of the derived-file drift checks. The guard installs the artifact's `scripts/release/` directory and runs `pr_landing_check.sh` against a real git repository: a PR head failing the base's badge check must be refused (exit 1), a clean head accepted (exit 0). The badge check in the fixture is a stand-in (gate-logic class, §11.4.289(C)(2)). The nested sandbox probe of the judge needs a host where `bwrap` may nest; where it cannot, the run is BLIND (exit 2), never a pass.

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`, `sha256sum`; the repository it belongs to, resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
bash scripts/custody/guards/con443_pr_landing_drift_check_live.sh
bash scripts/custody/guards/con443_pr_landing_drift_check_live.sh --artifact <path-to-other-version>
bash scripts/custody/record_custody_pairs.sh --check --item CON-443 --evidence-class source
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
