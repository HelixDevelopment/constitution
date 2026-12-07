# test_custody_sweep_r17_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T140 Round 17 regression guard for `orchestration/custody_sweep.py`. This is the round where the review returned
**NO-GO on the process but found no live bypass** — after explicit hunting for a sixth-generation defect, every one
of the **24 then-existing regression suites** was re-verified REFUSED on the reviewer's own fixtures, **3/3 runs,
zero regressions from round 15**. The finding is therefore a *coverage* finding, and this file is a coverage guard.

**IMPORTANT-1**: the reflog **"old oid"** branch of `_oids_in_file` had **ZERO test coverage**. A mutant that
collects only the "new" oid of each reflog line passes every r6–r15 custody regression suite **untouched**, even
though the real code (`oids.extend(parts[:2])`) is **already correct**. The round closes exactly that gap with the
reviewer's own named repro, **scenario R1**:

1. a linked worktree,
2. `checkout --detach`,
3. commit `L`,
4. `checkout feat` (abandoning `L`),
5. `git reflog delete HEAD@{1}` — after which `L` survives **only** as the OLD id of the surviving reflog entry.

The header adds a practically important note: "git's own default 30-day reflog expiry produces this shape
naturally — no manual reflog surgery required in practice." So the scenario is not exotic; it is what an ageing
reflog does by itself.

## Prerequisites

- `bash`, real `git` (linked worktrees, detach, `reflog delete`), `python3`, `mktemp`.
- The tool at `orchestration/custody_sweep.py`, whose `_oids_in_file` is the function under test indirectly.
- Nothing from this project's own repository state.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r17_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R17 REGRESSION GUARD (custody_sweep.py): … ===` all checks green |
| `1` | `=== R17 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Notes that matter for this particular round:

- **A green here says nothing about correctness that was already correct.** The code was right before the round;
  what was missing was a test that would notice if it stopped being right. The suite's value is entirely in its
  mutant: a "new-oid-only" mutant must now fail. A caller reading only the exit code cannot see that distinction,
  which is why the header states it explicitly.
- Only `0`/`1` are emitted; the tool's `ALLOWED`/`REFUSED` verdict and its detail string carry the actual claim —
  and in this round the *correct* verdict was already being produced, so the assertion is on the mutant.
- Because the underlying behaviour was already correct, a `1` here most likely means **the suite or its mutant
  drifted**, not that the product regressed. That is the inverse of the usual reading and worth flagging.

## Internal behaviour

- Scenario **R1** is built literally, step by step, in a throwaway repository: worktree, detach, commit `L`,
  checkout `feat`, `reflog delete`. That ordering is what leaves `L` reachable only through the surviving entry's
  old oid.
- The guard-viability mutant collects only the **new** oid (`parts[2:]`-shaped) instead of `parts[:2]`, and the
  same scenario is re-run: the mutant must give the wrong answer (typically `ALLOWED`/`retire` where a refusal is
  required) and the real tool the right one.
- The case is deliberately run against the *real* tool as well, so a mutant that fails for an unrelated reason
  cannot be mistaken for a kill.
- Every repository is throwaway under `mktemp`; the checked tree is never modified.

## Edge cases

- **The repro depends on `git reflog delete` semantics**, which have been stable but are still a floor on the
  supported `git` version. On a `git` that refuses the delete the case reports a failure rather than skipping.
- **The mutant is the whole point, so anchor drift silently weakens the file**: if `oids.extend(parts[:2])` is
  refactored, the mutant cannot be built and the case fails — correct, but it will look like a product regression.
- **Not covered:** BLOCKING-1/2's `worktree remove --force` deletion surface (r15), and the `os.walk`
  `followlinks` default (r19), which is the next generation of the same "reachable from nowhere else" class.
- The header's "24 suites, 3/3 runs" figure is a measurement from the review, not something this file re-runs;
  reproducing that sweep is outside its scope.

## Related scripts

- `test_custody_sweep_r15_regression.sh` — the round whose zero regressions this review confirmed, and the file
  whose reflog coverage gap this one closes.
- `test_custody_sweep_r19_regression.sh` — the next "invisible reachability" finding: a symlinked subdirectory that
  `os.walk` lists but does not descend.
- `orchestration/custody_sweep.py` — `_oids_in_file`, whose `oids.extend(parts[:2])` line the mutant targets.
