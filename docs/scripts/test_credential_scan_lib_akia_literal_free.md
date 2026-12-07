# test_credential_scan_lib_akia_literal_free — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:55:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The two-directional requirement](#the-two-directional-requirement)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_credential_scan_lib_akia_literal_free.sh` (121 lines).
Tests under test: [`credential_scan_lib`](credential_scan_lib.md) — its own source text.

## Overview

Proves that `credential_scan_lib.sh` carries **no contiguous AWS-access-key-id-shaped literal** — the
shape `AKIA` followed by 16 of `[0-9A-Z]` — in its own source, **without weakening the scanner it
defines**.

The header states why (lines 5-10): the review precheck gate's secret scan is a plain regex scan of
every changed file with **no allowlist**, and it flagged the scanner's own placeholder `AKIA` literal
— in its doc comments and in `HELIX_CRED_AKIA_PLACEHOLDER_CARRIER`. The scanner that catches AWS key
leaks could not be committed, because committing it tripped the same class of scan.

## Prerequisites

- `bash`; the library as a sibling file.

## Usage

```sh
bash scripts/hooks/test_credential_scan_lib_akia_literal_free.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | no contiguous key-shaped literal in the library source |
| `1` | one was found (the library would trip a plain secret scan) |

## The two-directional requirement

The phrase "without weakening the scanner" is the whole difficulty. Two escaping strategies are
tempting and both are wrong:

- **Deleting the AWS-key fixture** makes the literal test pass and removes detector-1's AWS coverage.
- **Relaxing the detector** so it no longer matches `AKIA…` makes both tests pass and silently
  un-scans the most commonly leaked cloud credential.

The compliant shape is to keep the *carrier* non-contiguous in the source (assembled at run time)
while the *detector pattern* still matches the assembled value. The paired mutation for this is
[`test_credential_scan_lib_subsuite_mutation_test`](test_credential_scan_lib_subsuite_mutation_test.md),
which records the mutant (MX1b) that widened the placeholder carrier from one named value to a
16-digit class and thereby weakened the scanner.

## Edge cases

- The scan must read the file's **bytes**, not a normalised version: a `\u0041KIA` escape in the
  source is not a literal, and a test that decoded escapes first would report a false positive.
- A case asserting only "the scan finds nothing" cannot tell a clean file from a broken instrument —
  the counter-check (that the same instrument finds a planted contiguous literal) is what makes the
  zero meaningful (§11.4.273 control needle).

## Internal behaviour

Read the library source → apply the key-shape regex → assert no match → (control) apply the same
regex to a planted string and assert a match.

## Related scripts

- [`credential_scan_lib`](credential_scan_lib.md) — the library.
- [`test_credential_scan_lib`](test_credential_scan_lib.md) — the behavioural fixture suite.
- [`test_credential_scan_lib_subsuite_mutation_test`](test_credential_scan_lib_subsuite_mutation_test.md)
  — the wiring mutation.

## Last verified date

2026-12-05 — header rationale and the two-directional requirement read at this revision. Not
executed.
