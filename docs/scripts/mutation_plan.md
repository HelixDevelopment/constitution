# scripts/review/mutation_plan.py

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview
Enumerates the paired mutation units that cover a change (rules M1 to M5 in the script header), splits them into a smoke set and a long set (a unit with a raised timer row in `config/full_suite_unit_timeouts.tsv` is long), runs the chosen set and writes a verdict record. Nothing is sampled. The tool is **unwired**: no gate, release step or runner calls it, and its record always says `landing_claim: none`. See [the guide](../guides/mutation_smoke_set_guide.md).

## Usage
- `plan --repo R (--base REF [--head REF] | --changed-file F) [--manifest M] [--timeouts T]` prints the plan as canonical JSON (`code` with the resolved base and head commit ids, head tree and dirty flag; `smoke`, `long`, `unmapped`, `unclassified`, `plan_sha256`).
- `run --plan FILE --repo R --out-dir D [--set smoke|long|all] [--unit-timeout S]` runs the selected units one at a time and writes `D/record.json` (atomically, after every unit) and `D/NN.log`. It refuses a dirty plan, a stale head or a dirty tree, re-checks the identity after every unit (BLIND when a unit changed it), removes an old record before every refusal the tool raises itself (an argparse option error keeps it) and kills each unit's process group on every exit path (descendants in their own group, for example via setsid, can survive); TERM/INT/HUP leave the record INCOMPLETE; a HUP inherited as ignored (nohup) is caught by a no-op handler, so such a run survives a closing terminal and completes while its units still see the default HUP (exec resets a caught signal); the tool's own git calls run in their own session, so a HUP to the runner's group cannot kill them. Known limit: a signal during the final record write ends exit 2 (internal error), not 129/130/143.
- `check RECORD` re-validates a record (hash, `landing_claim` none, coverage re-derived, verdict whitelist and consistency with the results) and validates the code identity and schema, and prints the recorded verdict, coverage, unmapped and not_run counts, landing_claim and head. `seconds` and `out_sha256` are outside the hash by design.

## Exit codes
- plan: 0 ok; 2 BLIND (unreadable or malformed input, empty change set, empty table, git failure).
- run: 0 all selected units PASS; 1 a unit FAILed or timed out; 2 BLIND (bad plan, plan hash mismatch, stale head, dirty tree or plan, identity changed during a unit, unclassified unit, bad option, unwritable out-dir, internal error); 3 nothing selected (never a pass); 129/130/143 interrupted by HUP/INT/TERM.
- check: 0 complete and PASS; 1 complete with a failure; 2 BLIND (unreadable, malformed, edited, inconsistent, unknown verdict, recorded BLIND); 3 recorded EMPTY; 4 INCOMPLETE (runner never finished: overdue, never a pass).

## Related scripts
[test_mutation_plan.md](test_mutation_plan.md), [test_mutation_plan_mutation.md](test_mutation_plan_mutation.md).
