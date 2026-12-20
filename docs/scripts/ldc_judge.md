# ldc_judge — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T22:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/lib/ldc_judge.sh`.

## Overview

The child process that **judges** a landing candidate (CON-446 round 3). `ldc_run` extracts `scripts/` of the base commit and starts the base's copy of
this file with a cleared environment, so the code that decides the verdict is read from the base, not from the candidate. It sources only the base's
`landing_drift_checks.sh` (the check list and timeout), runs each required check from the extracted base tree, and writes `drift_checks.tsv` and
`drift_<check>.log`. If a base copy fails and the candidate's changed copy passes, the row is `FAIL-check-changed` (the candidate copy runs for
information only) unless the check name is in `LDC_ACCEPT_CHECK_CHANGES`, which gives `PASS-candidate-check`.

## Usage

`bash ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir>`; started by `ldc_run`, not by hand.

## Exit codes / failure contract

`0` every required check passed and the clone stayed clean and `<ref>` stayed on `<head>`; `1` otherwise; `2` usage or library load failure. Rows:
`PASS`, `FAIL`, `FAIL-timeout`, `FAIL-script-missing`, `FAIL-check-changed`, `PASS-candidate-check`, `FAIL-no-checks`, `not-applicable`.

## Related scripts

[`landing_drift_checks`](landing_drift_checks.md), [`pr_landing_check`](pr_landing_check.md), [`land_vehicle`](land_vehicle.md).

## Last verified date

2026-12-20 (gate-logic evidence: `tests/release/test_con446_516_517.sh`).
