# tests/context/test_skill_budget_gate_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T21:29:34Z |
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
Paired mutants of [skill_budget_gate](skill_budget_gate.md): each must make [test_skill_budget_gate](test_skill_budget_gate.md) fail, so the test
is not decoration. The clean copy is run first as the control.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_skill_budget_gate_mutation.sh
```

## Edge cases
A guard with two layers is mutated in both layers (an unreadable directory, an unreadable `SKILL.md`, a file in place
of the directory), because removing one layer shows nothing. The root check is a second layer whose removal cannot be
observed (a missing root still ends BLIND at the missing skills directory); that mutant is documented as equivalent in
the script and not counted. The control needle is proven by two direct checks: a counter broken only for linked skills
makes the gate BLIND on a project of real directories, and the same bug with the needle removed passes (`rc=0`).

## Internal behaviour
Mutants: the plan's three (a missing directory returns 0; only regular files counted; the uncounted-skills disclosure
hidden), the new guards (unreadable directory, unreadable `SKILL.md`, dangling link counted active, file accepted as
directory, either budget limit ignored), the control needle, and four edits of the settings fragment.

## Related scripts
[test_skill_budget_gate](test_skill_budget_gate.md).

## Last verified
2026-12-24: 16 of 16 killed, 1 confirmation (`docs/qa/ctx_wp7/mutation_run.txt`). Round 2: 32 killed, 0 survived, 1 confirmation (`docs/qa/ctx_wp7/mutation_run_r2.txt`), adding the review's survivors (name bytes, description length, wrong key, default limits x10, count cap, needle byte checks) and the new BLIND paths.
