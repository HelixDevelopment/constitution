# scripts/gates/cm_live_ab_harness.sh — gate CM-LIVE-AB-HARNESS-GUARDED

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Checks the guard values of the WP8 harness without starting a run: the engine's dry plan gives 246 runs, `hard_cap` is between 246 and 260, the engine keeps its code ceiling `HARD_CAP_MAX = 260`, the alias class is subscription, the credential variable is not an API-key variable, no tier is fable or haiku, every tier has a unique integer `cost_rank` with sonnet cheaper than opus, the pay-as-you-go variable list names the two Anthropic variables, no subscription token prefix is API-key shaped, the engine keeps its code floor of the pay-as-you-go guard and rejects abbreviated flags, the operator confirmation is recorded, and no file under `tests/` passes the live flag.

Also: a flag split by quotes or joined by `+` is seen (quotes, backslashes and plus signs are removed before a second search); a limits file with no `claude-sonnet-` tier, or with `max_consecutive_invalid` or `max_consecutive_failed` outside 1 to 10, fails. Stated limits: a flag built by printf or from a variable is not seen, and a test that passes another tool's own `--live` argument gets a false refusal (rename that argument).

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
bash scripts/gates/cm_live_ab_harness.sh [PROJECT_ROOT]
```

## Output and exit codes
Also checks `per_run_timeout_s` (positive, at most 3600) and that the engine keeps `MAX_TIMEOUT_S = 3600`; the live flag is also searched in assembled forms (spaces around a plus, adjacent literals, backslash-newline) and a dash-dash fragment in a file that names the harness is refused conservatively; a flag built by a call or an environment variable is NOT seen (lint, not proof).

Findings, then `VERDICT<TAB>PASS|FAIL|BLIND`; exit 0 / 1 / 2 (BLIND: an input or the engine is unreadable).

## Edge cases
The check of the live flag is a text scan of every file under `tests/`, comment lines skipped: it finds the flag quoted, unquoted or abbreviated (`--live-evidence` and similar longer flags are not flagged). It proves no test names the flag, not that no other route to a live run exists (a flag assembled at run time passes the scan; the engine's own abbreviation rejection and dry-run default are the second defence).

## Related scripts
[cm_live_ab_harness_mutation_test](cm_live_ab_harness_mutation_test.md), [live_ab](live_ab.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.

## Environment override (PR 156 round 2)

The gate used to read `CM_LIVE_AB_ENGINE` straight from the environment, so one ambient variable could turn a FAIL on a broken tree into a PASS. It now goes through `cm_gate_env_set` (`scripts/lib/gate_env_override.sh`): the override is honoured only under `HELIX_TEST_MODE=1`, only for a path under the temp root, and only because the pair `cm_live_ab_harness.sh` / `CM_LIVE_AB_ENGINE` is listed in `CM_GATE_TM_SEAMS`; in every other case it is ignored with a note and the tree's own engine is checked. The paired test has three cases for this (no test mode, test mode with a path outside the temp root, and the declared seam) and the mutant `engine-override-read-raw`.
