# scripts/gates/cm_context_router_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T22:00:00Z |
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
Paired §1.1 test of `cm_context_router.sh`: the real tree must PASS; a pin naming a missing anchor and a fixture the router cannot meet must FAIL; a missing fixture directory, a missing router, a crashing router and a router that selects nothing must be BLIND or FAIL; fewer than 40 fixtures must FAIL; eight mutants of the wrapper itself (check-data failure ignored, golden failure ignored, fixture minimum dropped or weakened, BLIND mapped to pass, independent failure ignored, runs forced to one, negative needle dropped) must each be killed (11 of 11 checks in the 2026-12-28 run, `docs/qa/ctx_wp3_allowlist/gate_mutation_run.txt`).

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_router_mutation_test.sh
```

## Output and exit codes
One `ok`/`FAIL` line per case and one `KILLED`/`SURVIVED` line per mutant. Exit 0 only when every case passes and every mutant is killed.

## Edge cases
Runs with one run per fixture (`CM_CONTEXT_ROUTER_RUNS=1`); still takes several minutes. Works only in its own `mktemp -d` directory.

## Internal behaviour
Builds copies of the tree (symlinked `progressive/`), breaks one thing in each, runs the gate and compares the exit code.

## Related scripts
[cm_context_router](cm_context_router.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
