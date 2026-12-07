# test_baseline_replay_worktree_cleanup.sh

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

`test_baseline_replay_worktree_cleanup.sh` is the permanent regression guard for T043 round-2 review finding
**N2** (§11.4.135/§11.4.43/§1.1): the orphan-`git worktree`-leak defect found and fixed in
`cycle/baseline_replay.sh`'s `do_one_replay()` (commit `bd9ff47`).

**Root cause, rounds 1–2.** `cleanup()` was invoked via `trap cleanup EXIT`, and every early `return 4` in
`do_one_replay()` popped that function's `local` variables **before** the EXIT trap fired — so the trap crashed
with "unbound variable" and leaked the worktree. Round 2's fix baked the paths into the trap string with
`printf %q` (N1: also for a quote-carrying path).

**T048 restart round 3 (STRUCTURAL): the trap is gone.** Cleanup is now two layers, and this distinction is
the whole point of the file:

1. the **WORKER** removes its own worktree on every return path of `do_one_replay()` (`_fc_wt_cleanup`; the
   paths live in globals that outlive the body, so the round-2 class cannot recur);
2. the **SUPERVISOR** (`cycle/fc_supervisor.py`) removes any worktree still listed in its ledger after the
   worker is gone — the path every stop of the tool takes.

## Prerequisites

- `bash`, `git`, a real filesystem with `git worktree` support.
- `cycle/baseline_replay.sh` and `cycle/fc_supervisor.py`.
- Real scratch repos; `UNCONFIRMED:` whether a `mktemp` root is required, but the assertion counts worktrees via
  `git worktree list --porcelain`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_baseline_replay_worktree_cleanup.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed — `exit $fail` with `fail = 0`. |
| `1` | At least one `failx` fired — `failx()` sets `fail=1`, so the code never exceeds `1`. |

Worth stating explicitly because the tail reads `exit $fail`: `fail` is a **capped flag**, not a failure count
(`failx() { fail=1; }`), so this cannot leak a count into the `2`/`3`/`4` C-001 rows. There is no `77` and no
`2`.

## Internal behaviour

- **The scenario is the mismatched-tree early-return path**, i.e. exactly the `return 4` shape that broke the
  trap in round 1. Guarding the happy path would never have caught N2.
- **A control-needled `git worktree list --porcelain` count** is the oracle: the count must return to its
  pre-run value. A raw "no matching directory" check would miss a registered-but-missing worktree, which is
  precisely what a leak looks like to `git`.
- **Two path shapes are run**: a plain `--worktree-root` and a **quote-carrying** one (`wt'quote'1`), the N1
  case. A fix that only handles plain paths passes the first and fails the second.
- **Layer attribution is asserted, not just the absence of a leak.** The supervisor's recovery message must be
  **ABSENT**, proving layer (1) did the work. Without that assertion, a completely broken worker would still
  pass because the supervisor would clean up after it.
- **Two §1.1 paired mutations** prove both layers are load-bearing: (A) without layer (1) the supervisor's
  recovery message appears; (B) a genuinely leaked worktree is reported. Both mutations are located by literal
  anchor text and report `anchor drifted` if the source moved — a mutation that cannot be applied is a
  `failx`, never a silent pass.

## Edge cases

- **A drifting anchor** (`mutation A/B could not be built (anchor drifted)`) fails the run rather than skipping
  the mutation — the ratchet against a guard silently ceasing to guard.
- **The quote-carrying root** is the case a `%q`-unaware or unquoted expansion breaks; it is a required row,
  not an extra.
- **Not covered:** the stop-matrix signal paths (TERM/INT/HUP/QUIT/KILL across worker/supervisor/process groups)
  — those are guarded by `test_baseline_replay_r2_findings.sh` case SM, with a quote+space worktree root on
  every row.
- **Layer (2) alone is not proof of correctness**: if the supervisor recovers every time, this test fails by
  design, even though no worktree leaked.

## Related scripts

- `test_baseline_replay_r2_findings.sh` — case SM guards the supervisor layer across the full stop matrix.
- `test_baseline_replay_red.sh` — the T024 baseline for determinism and sampling.
- `cycle/baseline_replay.sh` (`do_one_replay`, `_fc_wt_cleanup`), `cycle/fc_supervisor.py` — the two layers.
