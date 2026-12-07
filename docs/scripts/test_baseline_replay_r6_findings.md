# test_baseline_replay_r6_findings.sh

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

`test_baseline_replay_r6_findings.sh` is the permanent regression guard for the T048 restart **round-1** review
of `cycle/baseline_replay.sh` (`docs/qa/t048_restart_round1_20261008/R6_baseline_replay.md`, findings F3–F12,
F14, F15, F18–F20).

Every case drives the **real** script through its real CLI against small, hermetic, throwaway git repos — never
this project's own multi-GB tree, never a real network — and **no case re-implements or text-extracts the logic
it guards**.

## Prerequisites

- `bash`, `git`, `python3`, `mktemp -d`. No network.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_baseline_replay_r6_findings.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases passed (`[ "$FAIL" -eq 0 ]`). |
| `1` | At least one `bad()` fired. |

Only `0`/`1`; no `77`, no `2`.

## Internal behaviour

The file is organised around the fixer's **defect-class inventory** (§11.4.276(C)) rather than by finding
number, because the classes are what a future regression will belong to:

| Class | Members |
| --- | --- |
| **A — absence/failure read as a valid result** | F3 (a git failure read as "no commit"), F7 (zero runs / within-run flake / UNMEASURED runs read as deterministic), F8 (a harness failure recorded as a gate FAIL), F12 (`FC_OUT` leaking into internal emits), F18 (`--timeout-s 0` disabling the bound), `--tree UNMEASURED` disabling the tree check |
| **B — wrong-commit selection** | F4 (lexical `%aI` compare across offsets) |
| **C — evidence integrity** | F5 (data interpolated into Python source), F6 (per-run log names colliding), F9 (FAIL runs inside `median_ms`) |

- **Class A is the anti-bluff core.** F7's three sub-shapes are the reason a replay tool can look deterministic
  while measuring nothing: zero runs, a flake *within* one run, and runs explicitly marked `UNMEASURED` all
  previously read as "deterministic". Each is a separate case because each has a separate code path.
- **F4 is a timestamp-format trap**: comparing `%aI` strings **lexically** across different timezone offsets
  orders commits wrongly, so the tool confidently selects the wrong commit. The guard uses repos whose commit
  timestamps differ in offset.
- **F18** (`--timeout-s 0` disabling the bound) is the "a zero means unlimited" shape — a value that should be
  refused instead silently removes a safety limit.
- **F5** (data interpolated into Python source) is why the fix passes data as an argument rather than embedding
  it; a subject containing a quote would otherwise become code.
- **F9** keeps FAIL runs out of `median_ms`, so a failing gate cannot improve the reported median by being fast.

## Edge cases

- **A gate-cmd that fails** must be recorded as a gate FAIL, never as a harness failure (F8) — the two are
  distinguished by the tool, and the class-A cases assert the distinction from both sides.
- **`FC_OUT` leaking into internal emits** (F12) is only observable when the tool emits more than one document
  per run.
- **Per-run log name collisions** (F6) need at least two runs in one second to be observable.
- **Not covered:** the stop matrix (r2 file), B2/B3 (r4 file), the worktree-leak attribution
  (`_worktree_cleanup`), and determinism/sampling (`_red`).

## Related scripts

- `test_baseline_replay_r2_findings.sh` — round-2/3 findings plus case SM, which absorbed R6-F11a/b/c.
- `test_baseline_replay_r4_findings.sh` — round-4 B1/B2/B3.
- `test_baseline_replay_worktree_cleanup.sh` — the `do_one_replay()` worktree-leak guard.
