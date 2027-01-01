# con446_drift_checks_trusted_base_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T13:30:00Z |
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

The LIVE regression guard for CON-446. The landing drift-check runner ran each check script from the landing candidate, so a candidate could weaken the check it is judged by (section 11.4.240). The fix runs the checks from the trusted base commit and reports a changed check as `FAIL-check-changed`.

The guard judges only the bytes it is handed (`--artifact`), never a revision it chose itself: the custody harness points it at the artifact the live deployment target installed, so the DEPLOYED bytes are what run. Observations: C1 an honest candidate passes; C2 a stale candidate keeping the strict check fails; A1 a candidate that overwrote the check script with `exit 0` is still refused (pre-fix: PASS); A2 a candidate that weakened only a sourced library is still refused; D0 repeatability.

## Prerequisites

- `bash`, `git`, `sha256sum`, `mktemp`.
- The artifact sources `ldc_judge.sh`, `ldc_sandbox.sh` and `scripts/lib/safe_rm.sh` beside itself; the custody row mirrors `scripts/release/lib,scripts/lib`.
- `bubblewrap` and a bounded scope (systemd-run) for the fixed runner sandbox.

## Usage examples

```bash
bash scripts/custody/guards/con446_drift_checks_trusted_base_live.sh # the repository's own artifact
bash scripts/custody/guards/con446_drift_checks_trusted_base_live.sh --artifact /path/to/landing_drift_checks.sh
```

Exit codes: 0 every observation passed, 1 an observation failed, 2 the artifact or a prerequisite is unusable (never a PASS).

## Edge cases

- A scratch base under `/home` makes the fixed runner's sandbox probe fail (the judge is BLIND, rc 2): the guard therefore uses `/tmp` when `TMPDIR` sits under `/home`.
- A host where the sandbox cannot be proven makes the guard FAIL on the controls, never PASS.

## Internal behaviour

Each case builds throw-away repositories under one `mktemp` station, runs the artifact as a real bash process and reads its exit status, output and resulting repository state. Verdict lines carry case ids only, no temp path, so three iterations are byte-identical apart from the `ARTIFACT_SHA256` evidence line (section 11.4.50). The station is removed on exit through `safe_rm_rf` (section 11.4.287). The pre-fix artifact is `49d410e9^:scripts/release/lib/landing_drift_checks.sh`; the custody row is in `scripts/custody/probes/live_items.tsv`.

## Related scripts

- `tests/release/test_con446_516_517.sh` (the gate-logic tests of the same three items)
- `scripts/custody/probes/live_artifact_probe.sh`, `scripts/custody/record_custody_pairs.sh`
- [con515_gitea_token_binding_live](con515_gitea_token_binding_live.md) (sibling guard of the same release tooling)

## Last verified

2027-01-01: observed with `record_custody_pairs.sh --check` (nothing written): RED rc 1 on the pre-fix artifact, GREEN on the fixed one.
