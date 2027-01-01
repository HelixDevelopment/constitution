# scripts/gates/cm_context_layers_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T10:00:00Z |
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
Paired §1.1 test of `cm_context_layers.sh`: seven verdict cases (clean tree, drifted card, drifted index, missing card, stale limits, absent engine, engine failure) and six mutants of the wrapper (verdict mapping, the BLIND branch, the engine call) that must each make the cases fail.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_layers_mutation_test.sh
```

## Output and exit codes
Exit 0 only when every case holds and every mutant is killed.

## Edge cases
Runs on temporary copies; the tracked files are never edited.

## Internal behaviour
Each case builds a small tree, edits one generated file and requires the named verdict.

## Related scripts
[cm_context_layers](cm_context_layers.md), [build_layers](build_layers.md).

## Last verified
2026-12-25: 7 cases pass, 6 of 6 wrapper mutants killed (`docs/qa/ctx_wp1/gate_mutation_run.txt`).
