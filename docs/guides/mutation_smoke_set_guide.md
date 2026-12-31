# Mutation Smoke Set Guide — enumerated smoke units, runner and verdict record (WP-S9, tooling part)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T15:10:00Z |
| Status | active |
| Status summary | Task-oriented guide for `scripts/review/mutation_plan.py`: plan the paired mutation units a change touches, run the smoke set, check the verdict record. Unwired tooling; no gate or release step calls it. |
| Authority | Work package S9 of the post-V74 speed plan (`docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`), tooling part only; trend and convenience tool, never a gate. |
| Scope | Universal (§11.4.17); the unit classes come from this repository's `config/full_suite_manifest.tsv` and `config/full_suite_unit_timeouts.tsv`. |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [What it is for](#what-it-is-for)
- [Plan](#plan)
- [Run](#run)
- [Check](#check)
- [What it deliberately does not do](#what-it-deliberately-does-not-do)
- [Honest limits](#honest-limits)

## What it is for

The plan asks for the changed gate's paired mutation to run before landing, with long mutation families kept apart. This tool is the mechanical half only: given the changed paths it **enumerates** the mutation units that cover them (nothing is sampled), classifies each as smoke or long from tracked data, runs the smoke set with a per-unit timer, and leaves a verdict record that cannot be mistaken for a pass when the runner was killed.

## Plan

```
python3 scripts/review/mutation_plan.py plan --repo . --base origin/main > plan.json
python3 scripts/review/mutation_plan.py plan --repo . --changed-file paths.txt > plan.json
```

The repository must be checked out at the change head. A changed path maps to a unit by these rules; a candidate must exist as a file:

| Rule | Changed path | Unit |
| --- | --- | --- |
| M1 | a `.sh` whose name contains `mutation` | itself |
| M2 | `scripts/gates/<s>.sh` | `scripts/gates/<s>_mutation_test.sh` |
| M3 | `scripts/<area>/<s>.py` or `.sh` | `tests/<area>/test_<s>_mutation.sh` |
| M4 | `tests/<area>/test_<s>.sh` | `tests/<area>/test_<s>_mutation.sh` |
| M5 | `<dir>/<s>.py` or `.sh` | `<dir>/test_<s>_mutation.sh` |

A path with no unit goes to `unmapped` (documents, data, anything without a paired unit). A unit with no `entry` row in the manifest goes to `unclassified`, and `run` refuses such a plan. A unit with a row in `config/full_suite_unit_timeouts.tsv` is `long` (its timer was raised because it is slow); every other unit is `smoke`. The plan carries its own sha256 and the same inputs give byte-identical output. An empty change set, an empty or malformed table, a duplicate row or a git failure is BLIND (exit 2).

## Run

```
python3 scripts/review/mutation_plan.py run --plan plan.json --repo . --out-dir "$SCRATCH/s9" [--set smoke|long|all] [--unit-timeout 900]
```

Units run one at a time with `bash`, each in its own process group; a unit over its timer is killed whole and recorded `TIMEOUT`. The default set is `smoke`; the long units are listed in `not_run` with the reason. `record.json` is rewritten atomically after every unit and starts as status `running`. Exit 0 all selected units PASS, 1 a unit FAILed or timed out, 2 BLIND (plan edited, unclassified unit), 3 nothing selected (verdict `EMPTY`, never a pass). Run it alone and under `nice`; the units are heavy.

## Check

```
python3 scripts/review/mutation_plan.py check "$SCRATCH/s9/record.json"
```

Re-computes the record hash. Exit 0 complete and PASS, 1 complete with a failure, 2 BLIND (unreadable or edited), 3 recorded EMPTY, 4 INCOMPLETE: a runner that was killed leaves status `running`, which is overdue, never a pass.

## What it deliberately does not do

It is not wired into the landing rules, any gate, `release_all.sh` or the full-suite runner (a test asserts that no other file refers to it). It does not decide whether a change may land while long families run, and it does not relax any rule: those need operator decisions D1 to D7 of the plan and are not implemented. Every record says `landing_claim: none` and `coverage: partial` unless every listed unit ran and nothing was unmapped.

## Honest limits

- A `SMOKE-PASS` says the smoke units passed. It says nothing about the long units, the unmapped paths, or whether the mutation units themselves are strong.
- The smoke/long split uses "has a raised timer row" as the only evidence of slowness. Whether that matches what an operator would call fast is UNCONFIRMED; no timing was measured for this tool and no speed-up is claimed.
- The plan text says "sharded by mutant"; this tool runs a unit whole. Mutant-level sharding is not implemented (UNCONFIRMED how the plan wants it split, since units are opaque scripts).
