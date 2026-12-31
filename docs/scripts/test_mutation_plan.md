# tests/review/test_mutation_plan.sh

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
Acceptance suite for `mutation_plan.py` on a fixture repository: the mapping rules, smoke versus long, unmapped paths, unclassified units, BLIND exits on unreadable or malformed input, pass, fail and hung units (the hung process must be gone), the EMPTY outcome, tampered plan and record, a killed runner (INCOMPLETE), determinism over 3 runs, a real-repository mapping, and the unwired check (no other file refers to the tool). Override the program with `MUTATION_PLAN=<path>`. Run alone, with `nice`; it needs about 15 seconds.

## Related scripts
[mutation_plan.md](mutation_plan.md), [test_mutation_plan_mutation.md](test_mutation_plan_mutation.md).
