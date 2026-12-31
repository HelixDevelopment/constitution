# tests/review/test_mutation_plan_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Paired mutants of `mutation_plan.py` applied to a scratch copy: the unmutated copy must pass the suite (control) and each mutant (a dropped mapping rule, swapped smoke and long classes, unclassified units accepted, plan or record hash not checked, empty selection passing, failure exit dropped, timeout or process-group kill removed, a landing claim made, unsorted output, and others) must make the suite fail. It includes the fifteen mutants R1 to R15 of the round-1 review (group kill, pgid guard, raised timer, atomic write, coverage, member rows, three-dot diff, recorded BLIND, missing unit, timeout option, results and unmapped hashing, `--head`, per-unit save, run past a failure) mutants X01, X02, X03, X07, X08 of the round-3 review (re-check skipped after a failed or last unit, git error in the re-check ignored, plan `head_tree` and `base` shape unchecked), a mutant for the inherited-ignored HUP (R3-1), and mutants for the round-2 behaviours (code identity, stale head, dirty tree, old record kept, landing claim, coverage re-derivation, verdict whitelist, TERM/INT handler, leftover-group kill). Measured-equivalent mutants are listed in the script as comments. Slow: it runs the whole suite once per mutant.

## Related scripts
[mutation_plan.md](mutation_plan.md), [test_mutation_plan.md](test_mutation_plan.md).
