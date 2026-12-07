# cm_safe_rm_protected_list_equals_guard_mutation_test.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Cases](#cases)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
Paired §1.1 mutation suite for `CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD` (§11.4.287). §1.1 forbids a gate that cannot fail and
§11.4.115(F) forbids trusting a guard never observed failing; D43 requires the CONDITION to be
mutated, never a bare literal. Every case below changes the asserted condition in a SCRATCH TREE,
and a single-site gate mutant is expected to go BLIND (the control needle runs the same
comparator) with a two-site mutant then PASSing — which is what proves the check itself is
load-bearing.

## Prerequisites
`bash`, `python3`, `git`, `mktemp`. No network; nothing is written outside `$(mktemp -d)`.

## Usage
```bash
bash scripts/gates/cm_safe_rm_protected_list_equals_guard_mutation_test.sh
```
Exit `0` = every assertion passed (`SUMMARY passed=N failed=0`, then `MUTATION-TEST: PASS`);
exit `1` = at least one assertion failed.

## Cases
G0 real list/guard PASS; M1 a list entry the guard lacks; M2 the guard losing a listed child; M3 a malformed line; M4 an absolute entry the guard never mentions; M5 a renamed `HOME_CHILDREN` → BLIND; M6 single-site mutant → BLIND via the needle; M6c the two-site mutant → PASS, proving the check load-bearing; M7 `--help`.

## What it does NOT check
It does not prove the gate catches every conceivable shape — only that the declared condition is
load-bearing and that the gate discriminates on each named fixture. Coverage of new shapes comes
from adding a case, which is the §1.1 ratchet.

## Edge cases
* A single-site gate mutant is expected to return `2` (BLIND), never `0`: the needle runs the same
  comparator, so deleting a check blinds the instrument too.
* Fixtures live under `$(mktemp -d)` and are removed by a guarded cleanup (§11.4.287: the variable
  is always set, never an unset expansion).
* The real repository is READ to build fixtures; it is never written.

## Related
`scripts/gates/cm_safe_rm_protected_list_equals_guard.sh`, `docs/scripts/cm_safe_rm_protected_list_equals_guard.md`.

## Last verified
2026-12-08T00:00:00Z — `SUMMARY passed=10 failed=0`, `MUTATION-TEST: PASS`.
