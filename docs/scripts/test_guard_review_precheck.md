# test_guard_review_precheck — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28 |
| Status | active |

## Overview

The test of [guard-review-precheck](guard-review-precheck.md): it drives the real hook with real receipts sealed by the real `precheck_run.py` module. Class: gate-logic unit test (§11.4.289(C)(2)); it proves how the hook decides, not that any reviewer was dispatched.

## Usage

`bash scripts/hooks/test_guard_review_precheck.sh`. Exit 0 when every assertion passes, 1 otherwise. `GRP_UNDER_TEST=<hook path>` points it at a mutated copy (the mutation suite does).

## Inputs

None besides the repository tree; payloads are built in Python from fragments.

## Outputs

`FAIL <label>` lines and a final `guard-review-precheck: pass=N fail=M`.

## Side effects

Creates and removes one scratch directory under `$TMPDIR`; no network.

## Cases

G1 no receipt line is blocked and the message names the line; G2 a green receipt is allowed; G3 a receipt for another head is blocked; G4 a red receipt is blocked; G5 an absent receipt file is blocked; G6 a non-review dispatch is allowed (golden-FALSE); G7 other tools are allowed; G8 an unparseable payload for an unknown tool passes; G9 the audited bypass allows and is logged.

## Honest boundary

The hook is not registered anywhere; this test says nothing about registration.
