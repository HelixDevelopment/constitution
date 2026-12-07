# test_custody_sweep_r21_regression.sh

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

T140 Round 21 regression guard for `orchestration/custody_sweep.py` — the round-20 independent review finding
**MINOR-1**, which is the direct sequel to round 19's own fix.

Round 19 refused "ANY non-regular leaf entry" under the per-worktree admin `refs/`/`logs/` trees. But the
**top-level per-worktree pseudo-ref files** — `HEAD`, `ORIG_HEAD`, `FETCH_HEAD`, `AUTO_MERGE` — are read through a
**separate** code path (`candidates.extend(_oids_in_file(fp, reflog=False))`) with **no such check at all**. The
round-19 commit message's claim was therefore true only inside `refs/logs/`, not here.

Reproduced live by the reviewer: `mkfifo main/.git/worktrees/wt/ORIG_HEAD` and then `verify-proposal … retire`
**hung indefinitely** (killed at 15 s, `rc=124`); a `faulthandler` dump confirmed the block was in
`_oids_in_file`'s `open()` call, with git's own subprocess timeout set **low** to rule git itself out as the cause.

The severity classification in the header is careful and correct: this is **not a data-safety hole** —
"availability-only — it hangs rather than falsely ALLOWing" — but it is a real defect matching round 19's own stated
intent. Fixed with the same `os.lstat` + `S_ISLNK`/`S_ISREG` refusal already used for the `refs/logs` walk.

The round-20 reviewer's overall verdict after seven review rounds is quoted in the header: "I found no remaining path
where the tool returns ALLOWED and uncommitted work is then actually lost … I am highly confident in the
data-safety behaviour of this code", with a predicted GO once MINOR-1 landed with a paired fixture + mutation.

## Prerequisites

- `bash`, real `git`, `python3`, `mkfifo`, **`timeout`** (its absence is itself a control-needle failure).
- `fc_common.py` and `fc_entry.py` from the same tree; canon root resolved from the test's own location
  (three levels up) per CON-097.
- A hermetic git environment: the suite unsets the 14 repository-locating `GIT_*` variables **and**
  `GIT_COMMON_DIR` and `CUSTODY_SWEEP_GIT_TIMEOUT_S`, then exports `GIT_CONFIG_NOSYSTEM=1`,
  `GIT_CONFIG_GLOBAL=/dev/null` and fixed author/committer identities.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r21_regression.sh
```

No flags, no documented environment variables — and note that exporting `CUSTODY_SWEEP_GIT_TIMEOUT_S` is explicitly
**unset** by the suite, so a caller cannot tune it through this file.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks green, including the mutation-revert proof. |
| `1` | Any `notok` — implementation/libs unresolved, `timeout`/`mkfifo` absent, a case wrong, or the mutation failed to reproduce the hang. |

The interesting code is the one it *causes*, not the one it emits:

- **`124` is the expected pre-fix symptom.** The reviewer's reproduction was "killed at 15 s, `rc=124`", and the
  suite deliberately gates every case with a **hard wall-clock `timeout`** — explicitly *not* the tool's own internal
  `CUSTODY_SWEEP_GIT_TIMEOUT_S`, which "only bounds git subprocess calls — never this local file `open()`". That
  distinction is the whole finding: an internal timeout that does not cover the hung call reads as protection while
  providing none.
- A `1` on a control needle (`timeout not on PATH`, `mkfifo` absent, libs unresolvable) means the suite could not
  measure at all — not that the product is wrong. The header folds these into `fail`, so a status-only reader cannot
  distinguish "blind" from "broken".

## Internal behaviour

- `run_case_walltimeout` wraps the Python invocation in an external hard timeout, so a genuine regression cannot
  wedge the suite itself — a harness that inherited the tool's own unbounded `open()` would hang with it.
- The case builds a throwaway repository, `mkfifo`s `main/.git/worktrees/wt/ORIG_HEAD`, and runs `verify-proposal …
  retire` on a real worktree. Pre-fix that hangs; post-fix it refuses.
- The fix is proven load-bearing by a **paired mutation that reverts it**, "same pattern round 19 already used
  successfully for its own F1 (FIFO-under-refs/) fixture" — and the revert must reproduce the hang, which the
  external timeout then bounds.
- Every repository is under `mktemp`; this project's own repo, worktrees and stashes are never touched.

## Edge cases

- **A hang-shaped defect is awkward to test.** The suite's answer is an external wall-clock bound plus a mutation
  that reintroduces the hang; the cost is that a slow host can produce a `124`-like timeout for benign reasons,
  which the case must not read as a product failure. How that is disambiguated is `UNCONFIRMED:` from the header
  alone.
- **`mkfifo` and `/proc` assumptions** make this Linux-flavoured; a host without `mkfifo` fails the control needle
  rather than skipping.
- **Not covered:** `MINOR-2`, the round-20 finding about the round-19 suite's own test-evidence accuracy (a
  methodological correction elsewhere), and any pseudo-ref name beyond the one fixtured.
- This round's own file is only 220 lines — the smallest of the r-series — because it closes exactly one path.

## Related scripts

- `test_custody_sweep_r19_regression.sh` — the round whose `refs/logs` refusal this file extends to the separate
  pseudo-ref code path.
- `test_custody_sweep_r15_regression.sh` — the subprocess-timeout (MINOR-4) finding whose scope this round's
  `rc=124` shows was narrower than the tool's own documentation implied.
- `orchestration/custody_sweep.py` — `_oids_in_file(fp, reflog=False)` and the `os.lstat` / `S_ISLNK`/`S_ISREG`
  refusal applied here.
