# scripts/gates/cm_skill_surface_budget.sh — CM-SKILL-SURFACE-BUDGET

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-24 |
| Last modified | 2026-12-27T16:30:00Z |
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
The named gate site of the skill-surface budget (§11.4.272(F)). The measuring engine is
[skill_budget_gate](skill_budget_gate.md); this wrapper maps its result to the verdicts the gate ledger and the
sweep read: `0` PASS, `1` FAIL (budget exceeded), `2` BLIND (the skills directory cannot be read, or the counter failed
its control needle), `3` SKIP (the project has no `.claude/skills` at all). A SKIP is never a PASS. It is listed as
`needs-runtime-topology` in `config/constitution_rules_sweep_unregistered.tsv`, because `.claude/` is gitignored in this
repository and no tracked fixture can carry a skills directory.

## Prerequisites
`bash` and the engine next to it (`scripts/skill_activation/skill_budget_gate.sh`).

## Usage examples
```bash
bash scripts/gates/cm_skill_surface_budget.sh /path/to/consumer/project
HELIX_SKILL_SURFACE_REQUIRED=1 bash scripts/gates/cm_skill_surface_budget.sh /path/to/project   # absent dir = BLIND
```

## Edge cases
With `HELIX_SKILL_SURFACE_REQUIRED=1` an absent `.claude/skills` is BLIND (2) instead of SKIP (3); a consumer that
must have a wired surface sets it. A skills path that exists but is a file is BLIND. A `.claude` that cannot be searched (no read or search permission) is BLIND too: the wrapper cannot see whether a skills directory is there, and "cannot see" is never reported as "absent" (SKIP). `CM_SKILL_SURFACE_ENGINE` points
the wrapper at another copy of the engine (the paired test uses it). The override is routed through `cm_gate_env_set`: honoured only with `HELIX_TEST_MODE=1` and a path under the temp root, otherwise ignored with a stderr note.

## Internal behaviour
It checks for the absent directory itself (the only case that is SKIP), runs the engine, and maps exit 0/1/other. It
prints one `VERDICT<TAB><word>` line last.

## Related scripts
[skill_budget_gate](skill_budget_gate.md), [cm_skill_surface_budget_mutation_test](cm_skill_surface_budget_mutation_test.md).

## Last verified
2026-12-24: six verdict cases pass, four wrapper mutants killed.
