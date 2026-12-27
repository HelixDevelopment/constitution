# scripts/gates/cm_context_layers.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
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
Gate `CM-CONTEXT-LAYERS-GENERATED`: runs `build_layers.py --check` against the tracked tree and maps the exit code to a verdict. The tracked L1 index, cards, catalog, manifest and rule files must be exactly what the generator produces from `Constitution.md` and `config/context/group_triggers.json`.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_layers.sh
```

## Output and exit codes
The last line is `VERDICT<TAB>PASS|FAIL|BLIND`. Exit 0 PASS, 1 FAIL, 2 BLIND (the engine could not run or an input is unreadable).

## Edge cases
A missing or unreadable engine is BLIND, never PASS. The env variable `CM_CONTEXT_LAYERS_ENGINE` replaces the engine, for the mutation test only. These overrides are routed through `cm_gate_env_set` (scripts/lib/gate_env_override.sh): honoured only with `HELIX_TEST_MODE=1` and a path under the temp root, otherwise ignored with a stderr note; the mutation test sets that switch. It runs in about 1.3 s, so it is registered in the §11.4.32 sweep.

## Internal behaviour
One implementation: the wrapper calls the engine with `python3 -I` and `nice -n 15` and maps the status.

## Related scripts
[build_layers](build_layers.md), [cm_context_layers_mutation_test](cm_context_layers_mutation_test.md).

## Last verified
2026-12-25: VERDICT PASS (`docs/qa/ctx_wp1/gate_run.txt`).
