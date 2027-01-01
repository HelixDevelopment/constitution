# tests/context/test_skill_budget_gate.sh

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
The behaviour test of [skill_budget_gate](skill_budget_gate.md), written before the change (WP7 of the context-efficiency
plan; RED run in `docs/qa/ctx_wp7/red_run.txt`, GREEN in `green_run.txt`). It builds scratch projects and checks that a
root without `.claude/skills` is BLIND (exit 2), that three links are counted as three, that a dangling link is reported
and not counted, that an unreadable directory or `SKILL.md` is BLIND, that the "not counted" disclosure is printed, that
the byte limits still fail with exit 1, that a project with a declared core of 2 out of 6 sources has exactly 2 active
skills after `session-init`, and that the settings fragment is valid and names a real script.

## Prerequisites
`bash`, `python3`. Runs the real engine `skill_activate.sh` with a fixture `CLAUDE_CONFIG_DIR`; `HOME` is not changed.

## Usage examples
```bash
nice -n 15 bash tests/context/test_skill_budget_gate.sh
GATE=/tmp/copy/skill_budget_gate.sh FRAG=/tmp/frag.json bash tests/context/test_skill_budget_gate.sh   # another copy
```

## Edge cases
The two permission checks (T8, T9) are skipped when the test runs as root, because permissions do not bind there.

## Internal behaviour
Each check prints `PASS`/`FAIL`; the exit status is non-zero when any check fails.

## Related scripts
[test_skill_budget_gate_mutation](test_skill_budget_gate_mutation.md), [skill_budget_gate](skill_budget_gate.md).

## Last verified
2026-12-24: 27 checks pass. Round 2 (PR #140 review): 49 checks pass (exact bytes with five skills, both default-limit boundaries, non-numeric limits, block scalars, unsearchable subdirectory, byte units, fragment matcher); RED run in docs/qa/ctx_wp7/red_run_r2.txt.
