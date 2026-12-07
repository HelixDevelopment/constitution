# test_credential_scan_lib — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:54:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Golden-GOOD fixtures (must all be CLEAN — no false positive on a legitimate carrier)](#golden-good-fixtures-must-all-be-clean-no-false-positive-on-a-legitimate-carrier)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_credential_scan_lib.sh` (1327 lines).
Tests under test: [`credential_scan_lib`](credential_scan_lib.md).

## Overview

The self-validating fixture suite for the project-agnostic credential scanner. Its premise is the
§11.4.201 / §11.4.107(10) rule stated in the header: "a guard that false-POSITIVEs is a FAIL-bluff
exactly as a false-NEGATIVE pass is a PASS-bluff" — so the suite pins **both** directions with
golden fixtures.

## Prerequisites

- `bash`; the library as a sibling file.
- `git` for the staged-content idiom.

## Usage

```sh
bash scripts/hooks/test_credential_scan_lib.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every fixture matched its expected verdict |
| `1` | at least one disagreed |

## Golden-GOOD fixtures (must all be CLEAN — no false positive on a legitimate carrier)

| # | Carrier |
| --- | --- |
| a | a `git@github.com:org/repo` SSH remote line |
| b | a `user@1000.service was SIGKILLed (status=9/KILL)` forensic note (§12) |
| c | an Android `clientId=…AudioManager@…AudioManager$$Synthetic…@hex` logcat object reference |
| d | a **binary** `*.db` blob embedding an email plus a password-shaped token (proves the binary skip prevents the detector-2 false positive) |

These four are not arbitrary: each one is a shape that a naive email+password adjacency rule refuses,
and each refusal would block a legitimate commit — the false-positive FAIL-bluff the header names.

## Edge cases

- The `.db` case is the reason `helix_cred_is_binary_skip` exists; a suite run with that helper
  stubbed out would look green while the real hook refuses every committed SQLite file.
- A golden-BAD case (a genuine `password: <value>` leak) must still be found **after** every strip
  is applied. Strips are only acceptable when the real hit survives them, which is what the
  two-direction design measures.
- The suite never prints a matched credential value. If a new case needs the match for debugging, it
  prints the file and line, not the text.

## Internal behaviour

Source the library → run the detector-1 pattern and the detector-2 `awk` program against each
fixture → compare the verdict against the fixture's declared expectation → emit PASS/FAIL and an
aggregate status. The sub-suite helper `_sub_run` captures **two** channels (exit code and the
sub-suite's own PASS/FAIL lines); see
[`test_credential_scan_lib_subsuite_mutation_test`](test_credential_scan_lib_subsuite_mutation_test.md).

## Related scripts

- [`credential_scan_lib`](credential_scan_lib.md) — the library under test.
- [`test_credential_scan_lib_akia_literal_free`](test_credential_scan_lib_akia_literal_free.md) —
  proves the library's own source carries no AWS-key-shaped literal.
- [`test_credential_scan_lib_subsuite_mutation_test`](test_credential_scan_lib_subsuite_mutation_test.md)
  — the §1.1 paired mutation for this suite's wiring.
- `scripts/credscan/` — the standalone scanner.

## Last verified date

2026-12-05 — header, the four golden-good carriers and the two-channel `_sub_run` note read at this
revision. Not executed.
