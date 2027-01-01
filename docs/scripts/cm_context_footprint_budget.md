# scripts/gates/cm_context_footprint_budget.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-27T16:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Gate `CM-CONTEXT-FOOTPRINT-BUDGET` (retires `OWED-GATE-144` for the generated layers): the GENERATED layers (L0, L1, cards) have declared, enforced byte budgets and a control-needled measuring instrument; every rule in `config/context/core_required.json` must still have its core line and its required phrases. The four root carriers are measured and printed, not judged: their ceiling and a FAIL on a missing carrier are owed as `OWED-GATE-213` (`CM-CONTEXT-CARRIER-FOOTPRINT-CEILING`) until WP9. It wraps `scripts/context/footprint.py` and maps its exit code to a verdict.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_footprint_budget.sh
nice -n 15 bash scripts/gates/cm_context_footprint_budget.sh /path/to/root --out measurement.json
```

## Output and exit codes
The last line is `VERDICT<TAB>PASS|FAIL|BLIND`. Exit 0 PASS, 1 FAIL, 2 BLIND. With `--out FILE` the engine writes the machine-readable measurement there.

## Edge cases
A missing engine or no `python3` is BLIND, never PASS. `CM_CONTEXT_FOOTPRINT_ENGINE` and `CM_CONTEXT_FOOTPRINT_BUILDER` replace the engine and the builder, for the paired test only. These overrides are routed through `cm_gate_env_set` (scripts/lib/gate_env_override.sh): honoured only with `HELIX_TEST_MODE=1` and a path under the temp root, otherwise ignored with a stderr note; the mutation test sets that switch.

## Internal behaviour
The wrapper calls the engine with `python3 -I` and `nice -n 15` and maps the status; limits are data in `config/context/layer_limits.json` (L0 6,144 B, core form 12,288 B, cards form measured + 10 %).

## Related scripts
[footprint](footprint.md), [cm_context_footprint_budget_mutation_test](cm_context_footprint_budget_mutation_test.md), [cm_context_layers](cm_context_layers.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp2/README.md`.
