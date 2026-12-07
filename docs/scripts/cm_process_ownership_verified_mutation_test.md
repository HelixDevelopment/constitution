# cm_process_ownership_verified_mutation_test.sh — user guide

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
Paired §1.1 mutation suite for `CM-PROCESS-OWNERSHIP-VERIFIED` (§11.4.196(D)). §1.1 forbids a gate that cannot fail and
§11.4.115(F) forbids trusting a guard never observed failing; D43 requires the CONDITION to be
mutated, never a bare literal. Every case below changes the asserted condition in a SCRATCH TREE,
and a single-site gate mutant is expected to go BLIND (the control needle runs the same
comparator) with a two-site mutant then PASSing — which is what proves the check itself is
load-bearing.

## Prerequisites
`bash`, `python3`, `git`, `mktemp`. No network; nothing is written outside `$(mktemp -d)`.

## Usage
```bash
bash scripts/gates/cm_process_ownership_verified_mutation_test.sh
```
Exit `0` = every assertion passed (`SUMMARY passed=N failed=0`, then `MUTATION-TEST: PASS`);
exit `1` = at least one assertion failed.

## Cases
G0 real tree PASS; M1 the guard losing its `/proc/<pid>/cmdline` read; M2 the guard reading cmdline but excluding nothing; M3 the RB-02 test removed; M4 a guard deciding on bare `pgrep`; M5 a non-executable RB-02 test; M6 the single-site mutant (still FAILs — C2 is an independent assertion) and M6c the neutralised clause set (PASS, proving load-bearing); M7 `--help`.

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
`scripts/gates/cm_process_ownership_verified.sh`, `docs/scripts/cm_process_ownership_verified.md`.

## Last verified
2026-12-08T00:00:00Z — `SUMMARY passed=10 failed=0`, `MUTATION-TEST: PASS`.
