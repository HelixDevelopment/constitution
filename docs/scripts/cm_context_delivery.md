# scripts/gates/cm_context_delivery.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T12:00:00Z |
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
Gate `CM-CONTEXT-DELIVERY`. On the tracked tree it asserts that the hook tables agree with the router tables (`--check-data`), that the behaviour suite passes with 0 failed in `CM_CONTEXT_DELIVERY_RUNS` runs (default 3) with byte-identical output, and that two control needles hold: a risky command with no rule read is blocked, a read-only command is not.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash scripts/gates/cm_context_delivery.sh [PROJECT_ROOT]
```

## Output and exit codes
Reports, then `VERDICT<TAB>PASS|FAIL|BLIND`; exit 0 / 1 / 2. BLIND means the hook, tables or suite could not run: the hook was NOT checked.

## Edge cases
`CM_CONTEXT_DELIVERY_ENGINE` overrides the hook for the needles and `--check-data`. Fake HOME and state directory; nothing real is read or written. About 18 s with 3 runs.

## Internal behaviour
Registered in `config/constitution_rules_sweep.tsv` with its mutation test; the manifest lists the mutation test as heavy.

## Related scripts
[cm_context_delivery_mutation_test](cm_context_delivery_mutation_test.md), [context_hook](context_hook.md), [cm_context_router](cm_context_router.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
