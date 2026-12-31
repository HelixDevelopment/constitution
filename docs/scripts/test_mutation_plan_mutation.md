# tests/review/test_mutation_plan_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T15:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Paired mutants of `mutation_plan.py` applied to a scratch copy: the unmutated copy must pass the suite (control) and each mutant (a dropped mapping rule, swapped smoke and long classes, unclassified units accepted, plan or record hash not checked, empty selection passing, failure exit dropped, timeout or process-group kill removed, a landing claim made, unsorted output, and others) must make the suite fail. Slow: it runs the whole suite once per mutant.

## Related scripts
[mutation_plan.md](mutation_plan.md), [test_mutation_plan.md](test_mutation_plan.md).
