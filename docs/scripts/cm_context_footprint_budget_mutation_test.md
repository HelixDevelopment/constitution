# scripts/gates/cm_context_footprint_budget_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T23:00:00Z |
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
Round 4 (PR 146 review): 34 cases and 22 mutants (round 2 had 32 cases; round 3 added the `trunc12` mutant, a rule cut at its twelfth word with the core regenerated, and the cut of §12.1 items 5 and 6). New cases: a rule dropped from the data with the core regenerated, a rule cut to two words, long-form dates, `~/` `/opt/` `/srv/`, L1 over its limit, `layer_limits.json` as an array, a builder traceback, an unwritable `--out`, a failing negative control and a missing oracle file.
Paired §1.1 test of the footprint gate. It builds scratch roots (good, a core rule removed, status check removed, timestamp added, core over budget, cards form over limit, empty core, missing core, missing limits, missing core data, stale versus canon, missing canon), checks the verdict AND the message of each, runs the real tree, checks the measurement JSON, and then mutates the wrapper and the engine 15 times; each mutant must be caught.

## Prerequisites
`bash`, `python3`; the real `Constitution.md` and layers.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_context_footprint_budget_mutation_test.sh
```

## Output and exit codes
One `ok`/`FAIL` line per case, one `KILLED`/`SURVIVED` line per mutant; exit 0 only when every case passes and every mutant is killed.

## Edge cases
A case checks the rc and a message pattern, so a mutant that keeps the rc but loses a message is still killed. It takes about 5 minutes (about 40 gate runs, each regenerates the layers). Writes only into a `mktemp -d` directory it removes.

## Internal behaviour
Mutants: verdict mappings, engine check, L0 budget, core-form limit, cards-form limit, core-anchor check, status-text check, date check, builder exit 2 read as clean, drift ignored, empty file accepted, absent counted as zero bytes, a failing control ignored.

## Related scripts
[cm_context_footprint_budget](cm_context_footprint_budget.md), [footprint](footprint.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp2/README.md`.
