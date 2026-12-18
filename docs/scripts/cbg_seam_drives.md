# cbg_seam_drives.sh — the probe drives the A5 gates use to call cbg_validate_waiver

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means](#what-a-fail-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A sourced library (no side effects) that defines seven strings `CBG_D1` to `CBG_D7` and `CBG_DRIVE_COUNT=7`. Each string is a snippet of bash that the runtime oracle runs inside its sandbox to CALL `cbg_validate_waiver` of `scripts/lib/critical_blocker_gate.sh` under a different input: no register, a missing register, an empty register, a header-only register, a row with no roster, a row with a header-only roster, and a valid row with a rostered authoriser. The seven inputs reach the seven refusal arms and the accepting arm, so a seam that prints a code only on one arm is still observed. The snippets write only under `$CN_W`, the private scratch directory of the oracle.

## Usage examples

```sh
. scripts/gates/lib/cbg_seam_drives.sh
cn_certified_emission cbg_validate_waiver -E "$needle" "$query" "$token" "$reader" "$CBG_D1" "$CBG_D2" "$CBG_D3" "$CBG_D4" "$CBG_D5" "$CBG_D6" "$CBG_D7"
```

## Exit-code contract

Sourcing returns 0 and prints nothing.

## What a FAIL means

Not applicable (a library). If a drive stops reaching its arm because the validator changed, the A5 verdicts narrow without a visible failure: re-run the arm check in the oracle test notes and update the drive.

## Related scripts

- `scripts/gates/cm_control_needle_required.sh`, `scripts/gates/cm_mechanism_observed_refusing.sh` — the consumers.
- `scripts/gates/lib/chain_control_needle.sh` — `cn_certified_emission`.

## Last verified

2026-12-18 — executed: each of the seven drives was run against the real reader and produced a distinct arm (register-absent, register-unreadable, register-header-malformed, waiver-not-found, roster-unbound, authoriser-not-rostered, and the accepting arm with a rostered authoriser and tracked item `CON-001`).
