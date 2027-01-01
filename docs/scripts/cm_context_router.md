# scripts/gates/cm_context_router.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2027-01-01T16:00:00Z |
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
Gate `CM-CONTEXT-ROUTER-SHADOW`: runs the router's `--check-data`, then the golden fixtures (dev, holdout and the separately labelled independent set) several times, with control needles, and maps the result to a verdict. Fails when a labelled anchor is missed, a table names a missing anchor, runs differ, fewer than 40 fixtures exist, or a fixture directory is missing.

## Prerequisites
`bash`, `python3`, the router and its fixtures.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_router.sh [ROOT]
```

## Output and exit codes
The last line is `VERDICT<TAB>PASS|FAIL|BLIND`. Exit 0 PASS, 1 FAIL, 2 BLIND (engine missing or crashing, a fixture directory missing, an instrument that selects nothing).

## Edge cases
`CM_CONTEXT_ROUTER_RUNS` (default 3) and `CM_CONTEXT_ROUTER_ENGINE` replace the run count and the engine, for the mutation test. Both are read through `cm_gate_env_set` (`scripts/lib/gate_env_override.sh`) since 2027-01-01: honoured only under `HELIX_TEST_MODE=1` (the mutation test sets it; the `(gate, variable)` pairs are rows of `CM_GATE_TM_SEAMS`), and the engine path only when it lies under the temp root; an ambient value in a normal run is ignored with a note. A full run takes about 26 s on the reference host, so it is registered in the sweep but not in the fast cycle.

## Internal behaviour
The wrapper calls `router.py --check-data`, then `tests/context/router_golden.py` once per fixture directory, and reads the SUMMARY lines; a blind or zero-selection engine is BLIND, never PASS.

## Related scripts
[router](router.md), [cm_context_router_mutation_test](cm_context_router_mutation_test.md), [router_golden](router_golden.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
