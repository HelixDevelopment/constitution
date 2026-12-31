# Mutation Smoke Set Guide — enumerated smoke units, runner and verdict record (WP-S9, tooling part)

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T23:30:00Z |
| Status | active |
| Status summary | Task-oriented guide for `scripts/review/mutation_plan.py`: plan the paired mutation units a change touches, run the smoke set, check the verdict record. Unwired tooling; no gate or release step calls it. |
| Authority | Work package S9 of the post-V74 speed plan (`docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`), tooling part only; trend and convenience tool, never a gate. |
| Scope | Universal (§11.4.17); the unit classes come from this repository's `config/full_suite_manifest.tsv` and `config/full_suite_unit_timeouts.tsv`. |
| Issues | none |
| Issues summary | — |
| Fixed | round-1 findings I-1 to I-4, M-1 to M-5; round-2 findings F1 to F9 (identity re-checked after every unit, fail-closed paths tested, reviewer mutants N2 to N20 adopted, dirty plan refused, check validates the code identity, HUP handled); round-3 findings R3-1 to R3-4 (an inherited-ignored HUP is respected, mutants X01 to X03, X07, X08 killed, final-write signal documented, blind spot documented); round-4 findings R4-1 to R4-5 (units run by a nohup-style runner see the default HUP, final-write wording corrected, TERM/INT in a nohup-style run and a signal during the first write tested) |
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
# write the plan OUTSIDE the repository: a plan.json inside it makes the work tree dirty and run then exits 2
SCRATCH="$(mktemp -d)"
python3 scripts/review/mutation_plan.py plan --repo . --base origin/main > "$SCRATCH/plan.json"
python3 scripts/review/mutation_plan.py plan --repo . --changed-file "$SCRATCH/paths.txt" > "$SCRATCH/plan.json"
```

The plan is bound to the code it was made for: it carries `code` = the resolved base and head commit ids (`base` is null with `--changed-file`, where the head is the repository `HEAD`), the head tree id and whether the work tree was dirty, all inside `plan_sha256`. Two different changes to the same paths therefore give different plan hashes. The repository must be the top level of its work tree and checked out at the change head when you `run`. A changed path maps to a unit by these rules; a candidate must exist as a file:

| Rule | Changed path | Unit |
| --- | --- | --- |
| M1 | a `.sh` whose name contains `mutation` | itself |
| M2 | `scripts/gates/<s>.sh` | `scripts/gates/<s>_mutation_test.sh` |
| M3 | `scripts/<area>/<s>.py` or `.sh` | `tests/<area>/test_<s>_mutation.sh` |
| M4 | `tests/<area>/test_<s>.sh` | `tests/<area>/test_<s>_mutation.sh` |
| M5 | `<dir>/<s>.py` or `.sh` | `<dir>/test_<s>_mutation.sh` |

A path with no unit goes to `unmapped` (documents, data, anything without a paired unit). A unit with no `entry` row in the manifest goes to `unclassified`, and `run` refuses such a plan. A unit with a row in `config/full_suite_unit_timeouts.tsv` is `long` (its timer was raised because it is slow); every other unit is `smoke`. The plan carries its own sha256 and the same inputs give byte-identical output. An empty change set, an empty or malformed table, a duplicate row, a non-UTF-8 input or a git failure is BLIND (exit 2). Every git call of the tool runs with all `GIT_*` variables removed, so a `GIT_DIR` that names another repository cannot redirect it.

## Run

```
python3 scripts/review/mutation_plan.py run --plan "$SCRATCH/plan.json" --repo . --out-dir "$SCRATCH/s9" [--set smoke|long|all] [--unit-timeout 900]
```

`run` refuses (exit 2) when the plan itself was made on a dirty work tree (`code.dirty` true), when `HEAD` is not the plan's head (a stale plan), when the `HEAD` tree differs, or when the work tree is dirty. The same identity is checked again after **every** unit: a unit that moves `HEAD`, changes the tree or leaves a modified, staged or untracked file makes the record `BLIND` (exit 2) and stops the run, so `SMOKE-PASS` always names the commit the units really ran at. `run` removes an old `record.json` in the out-dir before every refusal the tool raises itself; an option error rejected by argparse (a bad `--set`, a non-integer `--unit-timeout`) happens before the tool starts and keeps the old record (that record is still the correct record of the run that wrote it). Units run one at a time with `bash`, each in its own process group; a unit over its timer is killed whole and recorded `TIMEOUT`, and the unit's whole group is killed when it ends on every path (a PASSing unit that leaves a background child behind included). TERM, INT and HUP kill the running unit's group (a HUP that was inherited as **ignored**, as under `nohup` or `trap '' HUP`, is caught by a no-op handler in the runner instead: such a run survives a closing terminal and completes, which is what `nohup` is for; units run by it see the default HUP, because an ignored signal would be inherited through exec; the tool's own git calls run in their own session, so a HUP to the runner's group cannot kill them), leave the record `running` (so `check` says INCOMPLETE) and exit 143, 130 or 129. The kill is of the **process group the runner started the unit in**, not of the whole process tree: a descendant that makes its own group survives it (a unit that calls `setsid`, or starts `timeout(1)` in the background; 38 entry-class units use `timeout`). Whole-tree kill is not claimed. Known limit: a signal that arrives in the few milliseconds of the final record write (after the last unit) ends the run with exit 2 (internal error) instead of 129/130/143; the record is never torn (atomic write): it is either the previous `running` record (`check` exit 4, INCOMPLETE) or the finished record, which `check` reports as written (a finished `SMOKE-PASS` record is a truthful record of a run that completed; the signal only changed the runner's exit code). A malformed plan (string entries, no code identity) or an uncreatable out-dir is exit 2, never a traceback. The default set is `smoke`; the long units are listed in `not_run` with the reason. `record.json` is rewritten atomically after every unit and starts as status `running`. Exit 0 all selected units PASS, 1 a unit FAILed or timed out, 2 BLIND (plan edited, dirty plan, unclassified unit, identity changed during a unit, unexpected internal error), 3 nothing selected (verdict `EMPTY`, never a pass). Run it alone and under `nice`; the units are heavy.

## Check

```
python3 scripts/review/mutation_plan.py check "$SCRATCH/s9/record.json"
```

`check` fails closed. It re-computes the record hash, then re-derives what the hash cannot protect (the hash is unkeyed, so someone who edits a record can recompute it): `landing_claim` must be `none`, `coverage` must equal what the `unmapped` and `not_run` lists imply, the verdict must be one of `SMOKE-PASS`, `PASS`, `FAIL`, `BLIND`, `EMPTY`, and it must agree with the results (a PASS needs non-empty results that all passed with rc 0 and the right set; a FAIL needs a failing row; an EMPTY has no results). Anything inconsistent is exit 2. Exit 0 complete, consistent and PASS, 1 complete with a failure, 2 BLIND (unreadable, edited, inconsistent, unknown verdict, recorded BLIND), 3 recorded EMPTY, 4 INCOMPLETE: a runner that was killed leaves status `running`, which is overdue, never a pass. `check` also refuses a record whose code identity is malformed or dirty, whose schema is not 1 or whose `plan_sha256` is empty. The output line prints the RECORDED values and the commit the units ran at, for example `SMOKE-PASS coverage=partial unmapped=1 not_run=0 landing_claim=none head=<40 hex>`.

The record hash covers schema, plan hash, code identity, set, results (path, verdict, rc), `not_run`, `unmapped`, `coverage`, `landing_claim`, status and verdict. `seconds` and `out_sha256` (the hash of a unit log) are deliberately **outside** it, because they differ between identical runs; editing them does not change what `check` reports.

## What it deliberately does not do

It is not wired into the landing rules, any gate, `release_all.sh` or the full-suite runner (a test asserts that no other file refers to it). It does not decide whether a change may land while long families run, and it does not relax any rule: those need operator decisions D1 to D7 of the plan and are not implemented. Every record says `landing_claim: none` and `coverage: partial` unless every listed unit ran and nothing was unmapped.

## Honest limits

- **Reach gap (measured 2026-12-31 on this checkout with the tool's own rules over `git ls-files`; the same instrument finds the real gate `cm_script_docs_ratchet.sh` mapped to its unit):** the manifest lists 487 entry-class `.sh` units whose name contains `mutation`; 380 are reachable from some source path by rules M2 to M5 and 107 (about 22 percent) are reachable only when the unit file itself changes (rule M1). Many of those 107 have a plural or shard name (`..._mutations.sh`, `..._shard_N.sh`) that the singular `test_<s>_mutation.sh` rule does not produce. A change that touches only the code those units cover is reported under `unmapped`, never as covered. A changed `.sh` whose name contains `mutation` but which has no manifest `entry` row (for example a helper) is `unclassified`, and `run` refuses the whole plan until the row exists.
- A record ties its verdict to a commit (`code.head`) and a clean tree; it does not prove the units were strong or that the change is correct. The dirty test is `git status --porcelain --untracked-files=normal`: it sees staged, modified and untracked files but **cannot see gitignored files or files marked `assume-unchanged` / `skip-worktree`**, so a unit that reads such a file can give a result the commit does not determine. A second blind spot is **changed and restored**: a unit that modifies a tracked file or moves `HEAD` and puts it back before it ends (same tree, clean status) leaves nothing the identity re-check can see, so the run is not BLIND; the check compares states, not history.
- The group kill does not reach a descendant that leaves the group (see Run), and after the unit is reaped the group id is signalled by number: a process-id reuse between reaping and the kill is theoretically possible and is not closed (it would need a `waitid` step that is not implemented).
- A `SMOKE-PASS` says the smoke units passed. It says nothing about the long units, the unmapped paths, or whether the mutation units themselves are strong.
- The smoke/long split uses "has a raised timer row" as the only evidence of slowness. Whether that matches what an operator would call fast is UNCONFIRMED; no timing was measured for this tool and no speed-up is claimed.
- The plan text says "sharded by mutant"; this tool runs a unit whole. Mutant-level sharding is not implemented (UNCONFIRMED how the plan wants it split, since units are opaque scripts).
