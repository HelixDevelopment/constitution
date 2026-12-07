# test_custody_sweep_r19_regression.sh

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

T140 Round 19 regression guard for `orchestration/custody_sweep.py` — the round-18 independent review findings,
whose reviewer gave the overall assessment: "the orchestration, oracle and timeout design is sound … I would
expect a GO" once this round's exactly three items landed with paired mutations.

The **IMPORTANT** finding is a `git`/Python behaviour interaction, reproduced live **3/3 deterministic**:

`os.walk`'s DEFAULT `followlinks=False` lists a symlinked subdirectory under the per-worktree admin
`refs/`/`logs/` trees in `dirs` but **never descends** into it, and nothing raises — that is `os.walk`'s documented,
intentional behaviour, not an error `_walk_raise` would ever see. A symlink pointing at a location holding a commit
reachable **from nowhere else** is therefore invisible to the candidate-collection loop, while `git worktree remove`
deletes **the symlink** (not its target): `verify-proposal … retire` returned **`ALLOWED`** while
`git -C wt for-each-ref refs/worktree` still listed a ref anchoring a commit that `gc --prune=now` then destroyed
once the symlink (and with it the worktree's only pointer) was gone.

Fixed by refusing **ANY** symlink found anywhere under those two trees, fail-closed, **deliberately not**
`followlinks=True` (which adds loop risk). Folded into the same pass, from the round's own "minor sibling" note: any
**non-regular leaf entry** (e.g. a FIFO) is refused too, because `open()` on a FIFO can block forever outside any
git timeout.

Two further findings:

- **MINOR-A** — `_group_has_survivor`'s signal-0 probe succeeds on a **ZOMBIE** member of the group (a zombie is
  still visible to the kernel until reaped), but a zombie holds **no file descriptors** and so cannot be what keeps
  a pipe open. A filter spawning **both** an in-group child (killed by the group kill, becoming a zombie) **and** a
  `setsid`-escaped grandchild (the real survivor holding the pipe) made the probe report `survivor=True` purely from
  the zombie, falling through to the ORIGINAL unbounded wait instead of the intended bounded drain. Fixed by
  scanning `/proc/*/stat` for a **non-zombie** member of the group before reporting a real survivor.
- **MINOR-B** — round 15's own B3 test-evidence step shared the same cause/effect confound round 17 fixed for B2.
  Fixed **directly in `test_custody_sweep_r15_regression.sh`** (the flaw is in that suite's loss-proof methodology,
  not in the tool) and deliberately not duplicated here.

## Prerequisites

- `bash`, real `git` with `worktree`/`for-each-ref`/`gc --prune=now`, `python3`, `mkfifo`, `mktemp`, and a
  readable `/proc` (the zombie scan walks `/proc/*/stat`).
- The tool at `orchestration/custody_sweep.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r19_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R19 REGRESSION GUARD (custody_sweep.py): … ===` all checks green |
| `1` | `=== R19 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Notes:

- Only `0`/`1` are emitted. The tool-side claim is `REFUSED` with a detail naming the symlink/non-regular leaf, so
  a status-only reading loses which of the three findings fired.
- **MINOR-B has no case in this file.** It is a fix to *another suite's* methodology; a reader looking for its
  evidence must open `test_custody_sweep_r15_regression.sh`. That is a deliberate scope decision (fix the flaw where
  it lives, do not fork it), and it means this file's green status does not by itself prove MINOR-B.
- The zombie case's own determinism is discussed honestly in the header and was **corrected by round 21**: an earlier
  paragraph claiming a CLI-level reproduction "cannot be made deterministic on this host" was **FALSE**, and the
  real cause of the earlier non-determinism was that the escaped "survivor" was not the zombie's own live parent (so
  the real init, `systemd`, reaped it).

## Internal behaviour

- The symlink case creates a real linked worktree, plants a symlink under the per-worktree admin `refs/`/`logs/`
  tree pointing at a location holding an otherwise-unreachable commit, and requires a refusal. It then shows the
  data really is lost — `for-each-ref` still lists the anchoring ref while `gc --prune=now` destroys the commit once
  the symlink is gone — so the refusal is correct, not over-cautious.
- The non-regular-leaf case builds a FIFO and requires a refusal, on the stated ground that `open()` on it can block
  outside any git timeout.
- MINOR-A's unit-level case scans `/proc/*/stat` state to distinguish a zombie from a live group member before the
  survivor verdict is allowed; the mutant (signal-0 probe only) must report the wrong answer.
- Every repository is throwaway under `mktemp`; this project's own repo is never touched.

## Edge cases

- **`/proc` dependency.** MINOR-A's fix is Linux-specific; on a host without `/proc/*/stat` the mechanism's premise
  does not hold, and the header claims no portable fallback.
- **The FIFO refusal is fail-closed by design**, so a legitimate non-regular file inside the admin tree is refused
  too. That is the intended trade (a hang is worse than a refusal), stated rather than hidden.
- **Not covered:** the top-level per-worktree pseudo-ref files (`HEAD`, `ORIG_HEAD`, `FETCH_HEAD`, `AUTO_MERGE`) read
  through a **separate** code path with no such lstat check — that is round 21's MINOR-1, and it is the direct
  sequel to this round's fix.
- The round-18 reviewer's "I would expect a GO" is a prediction, not a verdict; no GO is claimed here.

## Related scripts

- `test_custody_sweep_r21_regression.sh` — closes the pseudo-ref FIFO path this round's symlink check does not reach.
- `test_custody_sweep_r15_regression.sh` — where MINOR-B's methodological fix lives.
- `test_custody_sweep_r17_regression.sh` — the round-17 MINOR-3 fix whose confound MINOR-B mirrors.
- `orchestration/custody_sweep.py` — `_walk_raise`, `_group_has_survivor` and the candidate-collection walk.
