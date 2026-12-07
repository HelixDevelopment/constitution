# test_custody_sweep_red.sh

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

The T129 RED baseline for `orchestration/custody_sweep.py` (implemented later as T137) — SpecKit-004 User Story
5, plan T-B08. The tool's job, in the dispatch text's words: "inventory stashes and worktrees with owner item,
last commit, dirty-file hashes, existing custody backups; propose land/keep/retire each with a verified backup;
executes nothing without operator confirmation".

Its most valuable content is not the fixture table but an **honest correction to the task text**, re-verified
live by the test itself rather than restated from an earlier session's memory (§11.4.6). `tasks.md`'s T129 line
and `plan.md`'s T-B08 memory note both claimed that `stash@{3}` is "already landed (do not pop)" and that
`stash@{5}` plus worktrees `a17eb`/`a67d` hold the stranded work. The suite re-verified three counts wrong:

1. **`stash@{3}` is NOT already landed** — `git stash show -p stash@{3} --stat` shows a real, still-present diff
   against `device/rockchip/rk3588/bin/atmosphere-ui-recovery.sh` and `init.rk3588.rc`, neither merged nor
   superseded by the crash-loop fix on `main`. It needs operator sign-off before any drop.
2. **"a17eb/a67d" undercounts the real set** — three worktrees are registered, not two (the third being
   `a17eb3df7db2f148a`, `a67d4795f1c7c710a` and a third id the file names).

So a reader who trusts the task text and pops `stash@{3}` destroys real unmerged work. That is the data-safety
stake this baseline exists to record before the tool exists to enforce it.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- **A live repository with the stashes and worktrees the REAL-STATE section inspects** — the suite measures the
  current state rather than pinning a snapshot, so a cleaned-up repository changes what section prints.
- A scratch root created by the suite; the checked tree is never modified (`trap 'rm -rf "$SCRATCH"' EXIT`).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_red.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The RED baseline held: the tool is still absent, and every real-state / control-needle / fixture-row check passed. |
| `1` | Any check recorded a failure (`failx` sets `fail=1`). |

Points worth stating plainly:

- The file ends with **`exit $fail`**, not `exit 1`. It happens to be safe because `failx()` assigns the literal
  `1` (`fail=1`), so the only reachable statuses are `0` and `1`. It is still a fragile idiom: a future
  `fail=$((fail+1))` would leak codes `2`, `3`, `4`… into a caller that reasonably reads them as C-001 rows.
  Logged as fragility rather than a defect.
- The two terminal echoes carry the verdict text: `=== T129 RED BASELINE CONFIRMED: … does not exist yet (T137 is
  a separate, later task). The REAL-STATE re-verification …, the isolated-scratch control needle, and the
  five-row proposal-refusal fixture table … are the interim contract T137 must satisfy to turn this GREEN. ===`
- There is no `77`, no `2`, and no emitted result document. Once T137 lands the GREEN branch prints that "every
  fixture check passed against the real tool".
- This is an **absence check**, and its own sibling suites say so: `test_custody_sweep_r6_regression.sh` opens by
  noting that this file "is a T129 absence-check baseline, never exercises `verify-proposal`/`inventory`/
  `propose` against the real tool at all".

## Internal behaviour

- A **REAL-STATE** section re-runs the `git stash show -p … --stat`, worktree registration and backup-directory
  checks live, so the three corrections are evidenced in the output of the run rather than asserted.
- An **isolated-scratch control needle** confirms the tool is genuinely absent from a clean scratch layout — the
  RED polarity is measured, not assumed.
- A **five-row proposal-refusal fixture table** exercises the proposal-refusal contract through an
  **independently derived oracle**: the expected verdicts are derived from the fixtures' own content rather
  than copied from the not-yet-written tool.
- `failx()` records a failure and never aborts; the run always reaches its terminal message so a reader gets the
  full picture in one pass.

## Edge cases

- **Live-state dependence is the main limitation.** The corrections it records are true of the repository at
  authoring time; a later cleanup makes some REAL-STATE output change without invalidating the RED conclusion.
- **`stash@{N}` indices shift** whenever a stash is pushed or dropped, so the specific numbers in the header are
  anchors to a moment, not stable identifiers.
- **Not covered:** actually proposing `land`/`keep`/`retire` actions — every act-level assertion belongs to the
  r6+ suites, which is exactly why those were written.
- The backup directory referenced in the task text (`qa-results/agent_custody_20260926/`) is checked for
  presence; whether those backups are *restorable* is not this file's claim.

## Related scripts

- `orchestration/custody_sweep.py` — the T137 implementation this baseline constrains.
- `test_custody_sweep_r6_regression.sh` … `test_custody_sweep_r21_regression.sh` — the round-by-round guards
  that actually exercise the tool, each naming the review finding it closes.
- `test_custody_sweep_stash_patch_r22_regression.sh`,
  `test_custody_sweep_stash_index_unpatched_r23_regression.sh` — the two newest guards (CON-146, CON-160), which
  supersede this file's stash assertions with real three-valued checks.
