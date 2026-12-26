# scripts/gates/cm_context_delivery_mutation_test.sh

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
Paired §1.1 test of the gate: the real tree must PASS; a hook where a card satisfies a high-risk check, a table with a missing row, an unknown anchor in an agent type and a non-deterministic suite must FAIL; a missing or crashing suite, a missing or crashing hook and a hook that never blocks must be BLIND; a hook that blocks everything must FAIL. Wrapper mutants (ignored suite failure, unfinished suite not blind, determinism not compared, runs forced to one, each needle dropped) must each be killed.

## Prerequisites
`python3` (standard library only) and `bash`.

## Usage examples
```bash
bash scripts/gates/cm_context_delivery_mutation_test.sh
```

## Output and exit codes
One `ok` / `FAIL` line per case, one `KILLED` / `SURVIVED` line per mutant; exit 0 only when all pass.

## Edge cases
Runs the gate with one suite run per case; writes only inside a mktemp directory removed at the end.

## Internal behaviour
Roots are copies of config, scripts and tests with `progressive` and `Constitution.md` linked from the real tree.

## Related scripts
[cm_context_delivery](cm_context_delivery.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 147; independent review owed. No live Claude Code session has run this hook.
