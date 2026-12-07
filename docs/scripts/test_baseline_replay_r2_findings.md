# test_baseline_replay_r2_findings.sh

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

`test_baseline_replay_r2_findings.sh` is the permanent regression guard for the T048 restart **round-2 and
round-3** reviews of `cycle/baseline_replay.sh` (`docs/qa/t048_restart_round2_20261008/V4_baseline.md`,
`docs/qa/t048_restart_round3_20261008/V4_baseline.md`). Every case drives the **real** script through its real
CLI against small, hermetic, throwaway git repos.

**Round 3 was structural (§11.4.276(E))**, and it replaced the per-finding signal cases of rounds 1–2 (V4-1,
V4-12/N4, V4-12/N12, V4-9 here; R6-F11a/b/c in the r6 file; B1 in the r4 file) with **one stop matrix, case
SM**. That substitution is the single most important fact about this file: the hand-picked cases are gone
because each round tested only the signals it had been handed.

## Prerequisites

- `bash`, `git`, `python3`, `mktemp -d`.
- `cycle/baseline_replay.sh` (and the supervisor, for the keeper target).
- Linux `/proc` for the signal-disposition readings.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_baseline_replay_r2_findings.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases passed (`[ "$FAIL" -eq 0 ]`). |
| `1` | At least one `bad()` fired. |

Only `0`/`1`; no `77` skip path and no `2`.

## Internal behaviour

Case SM is a cross-product, not a list:

- **signal** `{TERM, INT, HUP, QUIT, KILL}`
- **target** `{main pid, supervisor (keeper), worker (the bash replay loop), main's process group, worker's
  process group}`
- **gate** `{quick (finishes in 0.2 s, many runs scheduled), never (sleep 600), ignterm (gate + child ignore
  TERM/INT/HUP/QUIT and watch their own cwd), ownsess (a TERM-ignoring child in its own session with a cleared
  environment), nested (a nested timeout, its own process group), daemon (a double-forked setsid daemon)}`

Every repo also carries a **post-checkout hook that backgrounds a long sleep**, so a worktree leak is not the
only observable survivor.

Two mechanisms make the matrix trustworthy rather than flaky:

- **The tool is started through a launcher that RESTORES the default disposition** of `HUP/INT/QUIT/TERM/PIPE`,
  because the suite's own caller may have any of them ignored (e.g. `nohup`, or an interactive shell that
  ignores `QUIT`). Without that, a signal test would silently measure the caller's dispositions instead of the
  tool's.
- **The target's `/proc` `SigIgn` is read BEFORE the signal is sent**, so a case where the signal was ignored
  by construction is identified rather than being scored as a survival.

The file also carries a whitespace-id group `[WS]`: `freeze '   '`, `freeze 'ATM-1 ATM-2'` and
`replay-sample [' ', 'ATM-1<TAB>x', '<TAB>']` must all be refused, because *"a blank id was searched as if it
named an item"* is the defect that group guards.

## Edge cases

- **KILL cannot be trapped**; the case exists to prove the supervisor layer still cleans up when the worker gets
  no chance to run its handler.
- **`ignterm` and `ownsess` gates violate the signal contract on purpose** — the tool must still terminate and
  clean up, which is what distinguishes `TERM` to a process group from `TERM` to a pid.
- **A gate finishing in 0.2 s with many runs scheduled** is a race window the matrix deliberately widens.
- **Not covered:** the worktree-leak case on the mismatched-tree early return, which
  `test_baseline_replay_worktree_cleanup.sh` owns (that file asserts the supervisor's recovery message is
  *absent*, the opposite attribution this matrix is checking).

## Related scripts

- `test_baseline_replay_worktree_cleanup.sh` — the layer-(1) attribution guard; complementary, not overlapping.
- `test_baseline_replay_r4_findings.sh`, `test_baseline_replay_r6_findings.sh` — the round-4 and round-1
  finding guards; B1 (r4) and R6-F11a/b/c (r6) were migrated into case SM.
- `cycle/baseline_replay.sh`, `cycle/fc_supervisor.py` — the tool and its keeper.
