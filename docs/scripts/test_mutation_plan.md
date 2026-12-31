# tests/review/test_mutation_plan.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Acceptance suite for `mutation_plan.py` on a fixture repository: the mapping rules, smoke versus long, unmapped paths, unclassified units, BLIND exits on unreadable or malformed input, pass, fail and hung units (the hung process must be gone), the EMPTY outcome, tampered plan and record, a killed runner (INCOMPLETE), determinism over 3 runs, a real-repository mapping, the unwired check (no other executable or wiring file refers to the tool; docs may), code identity (stale head, new commit, dirty tree, different plan hash per commit), the fail-closed `check` (edited records with recomputed hashes, verdict whitelist, re-derived coverage), a refused rerun that removes the old record, TERM/INT and process-group kills (a hung unit with a child, a PASSing unit that leaves a child), malformed input (non-UTF-8, string plan entries, uncreatable out-dir), a `safe_pgid` unit test, round 4: a failing unit that dirties the tree, a single-unit plan, a unit that removes `.git` (all BLIND), plan `head_tree` and `base` shape, and a nohup-style run (HUP ignored) that completes, and a throwaway victim repository that must stay byte-identical when the caller sets `GIT_DIR`. Every `GIT_*` variable is removed at the top of the suite. Override the program with `MUTATION_PLAN=<path>`. Run alone, with `nice`; it needs about 30 seconds.

## Related scripts
[mutation_plan.md](mutation_plan.md), [test_mutation_plan_mutation.md](test_mutation_plan_mutation.md).
