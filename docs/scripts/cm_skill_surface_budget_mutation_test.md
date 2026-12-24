# scripts/gates/cm_skill_surface_budget_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T22:10:00Z |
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
Paired §1.1 test of [cm_skill_surface_budget](cm_skill_surface_budget.md): six verdict cases on scratch projects, then four
mutants of the wrapper, each of which must change at least one verdict.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_skill_surface_budget_mutation_test.sh
```

## Edge cases
Mutants are edited copies under a `mktemp -d` directory; the real wrapper is never changed. A mutant whose anchor text
does not occur exactly once is reported `BROKEN` and counts as a failure.

## Internal behaviour
The mutants map FAIL to PASS, an absent directory to PASS, ignore `HELIX_SKILL_SURFACE_REQUIRED`, and map BLIND to PASS.

## Related scripts
[cm_skill_surface_budget](cm_skill_surface_budget.md).

## Last verified
2026-12-24: 6 cases pass, 4 of 4 mutants killed (`docs/qa/ctx_wp7/gate_wrapper_mutation_run.txt`).
