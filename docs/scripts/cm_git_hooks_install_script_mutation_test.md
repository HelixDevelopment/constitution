# cm_git_hooks_install_script_mutation_test.sh — user guide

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
Paired §1.1 mutation suite for `CM-GIT-HOOKS-INSTALL-SCRIPT` (§11.4.164). §1.1 forbids a gate that cannot fail and
§11.4.115(F) forbids trusting a guard never observed failing; D43 requires the CONDITION to be
mutated, never a bare literal. Every case below changes the asserted condition in a SCRATCH TREE,
and a single-site gate mutant is expected to go BLIND (the control needle runs the same
comparator) with a two-site mutant then PASSing — which is what proves the check itself is
load-bearing.

## Prerequisites
`bash`, `python3`, `git`, `mktemp`. No network; nothing is written outside `$(mktemp -d)`.

## Usage
```bash
bash scripts/gates/cm_git_hooks_install_script_mutation_test.sh
```
Exit `0` = every assertion passed (`SUMMARY passed=N failed=0`, then `MUTATION-TEST: PASS`);
exit `1` = at least one assertion failed.

## Cases
G0 real tree PASS; M1 a seam that stopped sourcing the installer; M2 a second `chi_install_hook()`; M3 no refusal path; M4 no backup call; M5 no idempotent `unchanged` branch; M6 the single-site fork-check mutant (BLIND via the needle) and M6c the two-site mutant; M7 `--help`.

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
`scripts/gates/cm_git_hooks_install_script.sh`, `docs/scripts/cm_git_hooks_install_script.md`.

## Last verified
2026-12-08T00:00:00Z — `SUMMARY passed=10 failed=0`, `MUTATION-TEST: PASS`.
