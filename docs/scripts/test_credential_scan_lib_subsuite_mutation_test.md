# test_credential_scan_lib_subsuite_mutation_test — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:57:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The lesson worth carrying to any suite](#the-lesson-worth-carrying-to-any-suite)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_credential_scan_lib_subsuite_mutation_test.sh` (180 lines).
Tests under test: the sub-suite wiring of [`test_credential_scan_lib`](test_credential_scan_lib.md).

## Overview

A §1.1 paired-mutation test for a test suite's own **wiring** — not for the library it exercises.
The forensic record in the header (lines 4-9) is the reason it exists:

- Round-3 review finding **N2**: the sub-suite wiring had no mutation guard.
- Reviewer mutant **RM4** neutralised the exit-code capture in `_sub_run` (`|| rc=$?` → `|| true`).
- With the exit code as the only channel, the library mutant **MX1b** — the AKIA placeholder carrier
  widened from its one named value to a 16-digit class — then scored **95/0**: every case passed
  while the scanner had been weakened.

The fix: `_sub_run` now reads **two** channels (the exit code and the sub-suite's own PASS/FAIL
lines), and this test holds each channel and the wiring in place.

## Prerequisites

- `bash`; the sub-suite as a sibling file.

## Usage

```sh
bash scripts/hooks/test_credential_scan_lib_subsuite_mutation_test.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant was killed (the wiring detects each injected defect) |
| `1` | a mutant survived — the wiring is decoration |

That inversion is the point of a mutation test: success means a *defect was detected*.

## The lesson worth carrying to any suite

A test suite whose only failure signal is an exit code can be silenced by a one-character edit
(`|| true`). The mutation surfaced it as a **false green**, not as a failure — the hardest class to
notice, because the suite kept reporting 95 passes. Two independent channels (exit status and the
suite's own textual verdicts) make a single-point neutralisation insufficient.

## Edge cases

- A surviving mutant is a finding, not a flake. Re-running to get a kill would be
  retry-until-green on a mutation; the correct response is to fix the wiring or record why the
  mutant is equivalent.
- Mutants must be applied to a **copy**, never to the checked-in file; a mutation left behind turns
  the next real run into a false red.
- Each mutant's expected outcome must be stated before it runs; "we'll see what happens" is not a
  mutation test.

## Internal behaviour

Copy the sub-suite to a temp path → apply one mutant → execute → assert the suite reports FAIL (or
the specific expected signal) → restore → next mutant → aggregate. Every mutant is listed by id in
the output so a survivor is named.

## Related scripts

- [`test_credential_scan_lib`](test_credential_scan_lib.md) — the suite whose wiring is mutated.
- [`test_credential_scan_lib_akia_literal_free`](test_credential_scan_lib_akia_literal_free.md) —
  the literal-free check that mutant MX1b targeted.
- [`credential_scan_lib`](credential_scan_lib.md) — the library.

## Last verified date

2026-12-05 — the RM4/MX1b record, the two-channel fix and the exit semantics read at this revision.
Not executed.
