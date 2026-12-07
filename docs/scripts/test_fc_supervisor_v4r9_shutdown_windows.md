# test_fc_supervisor_v4r9_shutdown_windows.sh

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

T048 V4 round 9 — round-2 review of the round-8 pack, `V4R9-1`, the `V4R8-2` **CLASS**: *"was the report written
is decided from durable state, and nothing after the rename may change the replay's code."* The
§11.4.276(E) STRUCTURAL round.

The reviewer showed one more member of the class by **widening one window by hand** — a `sleep` after the
keeper's `rmtree`, then `SIGKILL` of the keeper: **exit 137 with the report already on disk**. This file does not
guess windows; it **enumerates** them.

Runtime is **~10–15 minutes**; run it in the background (§11.4.89).

## Prerequisites

- `bash`, `python3`, `git`.
- `FC_SUP_UNDER_TEST` / `FC_BR_UNDER_TEST` — the replica is **built from** them, so pointing them at a mutant
  produces a mutant replica.
- `R9_ONLY` (`R9WIN R9STALL R9GC2 R9CENSUS R10LEASE R10DROP R10INJ`), `R9_ROLES` (`keeper main worker`, default
  all), `R9_ACTIONS`, `R9_TAGS` (substring match) to restrict the run.
- No `pkill` / `pgrep -f`; signals only through pidfds to validated pids `> 1` this test started (§11.4.263).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh &

# one role, one group
R9_ONLY="R9WIN" R9_ROLES="keeper" bash scripts/fastcycle/tests/test_fc_supervisor_v4r9_shutdown_windows.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every selected row held; `SUMMARY pass=N fail=0`. |
| `1` | A row failed, or a file under test is missing. |

Only `0`/`1` — a harness, not a C-001 result tool. **No `skip` counter is printed** (`pass` and `fail` only).
The asserted codes below are the tool-under-test's, and are the PASS polarity of their rows:

| Observed code | Row | Meaning as asserted |
| --- | --- | --- |
| `0` | `[R9WIN]` keeper tags, main tags, worker tags from the rename on | report on disk, durable state decided the code |
| `137` | `[R9WIN]` `SIGKILL` keeper / worker **before** the writer ran | no report, and the code came from the state, not the signal |
| `143` | `[R9WIN]` `TERM` worker / main before the writer; `[R9STALL]` | table's code within a bounded time |
| `4` | `[R10DROP]` main raises after reaping its keeper | BLIND |

## Internal behaviour

The mechanism is the interesting part: the suite **builds a replica of `cycle/` + `lib/`** in which an **AST
pass inserts a pause hook before EVERY statement** of the shutdown functions — the keeper's code after its wait
loop (teardown, `process_ledger`, `remove_statedir`, the decision, the final flush), main's code after its wait
loop (the same plus the stray scan and `_exit_main`), and the worker's report sequence (`report-prepare`, the
writer, `report-check`, the worker's exit) — recursing into `try`/`finally`, `if`, `for` and `with`.

It then **lists the hooks it inserted**: the tags are **generated from the code, never typed by hand**. That list
is the census, and it is what makes the coverage claim falsifiable — a new statement in the shutdown path appears
as a new tag, so a missing row is visible instead of silent.

The pause hook itself exists **only in the replica, never in the real module**: when `RP_TAG` matches and
`/proc/self/comm` is `RP_ROLE`, it creates `RP_FILE` exclusively (once per run), writes its pid, and waits for
`RP_FILE.go` — bounded at 120 s. One constant is patched in the replica: `KEEPER_SLACK_S` `30 → 2`, so main's
deadline after a stop is `grace 1 + KILL_WAIT_S 5 + 2`.

One real replay is driven per `(tag, action)` pair and the result is checked against the **one exit table**
(`fc_supervisor.decide_code`).

Row groups:

- **`[R9WIN]`** — keeper tag × {`SIGKILL` keeper, `TERM` main then continue, keeper wedged + `TERM` main → main's
  deadline kill} → rc `0`, report **on disk**, temp **and** state directories gone, no worktree, nothing left
  running. Main tag × {`TERM` main then continue → `0`; `SIGKILL` main → the caller sees `-9`, nothing left
  running, no worktree; a state directory may stay **only** because main died after its keeper left no live
  decider — and the next replay's `gc_statedirs` must remove it (`[R9GC2]`)}. Worker tag × {`SIGKILL` worker,
  `TERM` worker, `TERM` main} → before the writer: `137`/`143`/`143` with no report; from the rename on: `0`
  **and** the report.
- **`[R9SAME]`** — in every `[R9WIN]` row, when the keeper exited by itself its code equals main's, because both
  are `decide_code(report_verified(state_dir), cause)` over the **same durable state**. Two independent
  evaluators agreeing is the assertion; a shared cached value would pass trivially, which is why the row is
  stated as an equality between two roles.
- **`[R9STALL]`** — the `V4R9-1` trigger (b): the caller's stderr is a pipe whose reader is **alive but not
  reading**, filled to capacity through a second open file description so the tool's own description stays
  blocking, and a stop reaches the work → the table's code (`143`) within a bounded time. No supervisor role may
  block on it.
- **`[R9CENSUS]`** — every role's tag list is non-empty, and every tag the AST inserted is either reached by some
  row or listed as unreached **with the branch that guards it** (the `if`-condition / `except` clause / loop taken
  from the AST). Round 10 (`V4R10-7`) removed a blanket "unreached" label here: a tag now has to name its guard.
- **`[R10LEASE]` / `[R10LEASE-decide]`** (`V4R10-1`, `V4R11-2` / `RV4-08b`) — main `SIGKILL`ed while its keeper
  is still tearing down, a concurrent `selfcheck` and a replay of **another repository** (other lock dir) run
  `gc_statedirs` under the same `TMPDIR`: the state directory must **survive** (the keeper's lease), the keeper
  must read the report (no `INTERRUPTED`, code `0`) and remove the directory itself. The `-decide` variant pauses
  at a second point, after teardown and immediately before the decision, and asserts the lease is still held.
- **`[R10DROP]`** (`V4R10-4`) — main raises after reaping its keeper: rc `4` and its state directory removed.
- **`[R10INJ]`** (`V4R10-7`) — drives the tags the ok-replay never reaches: keeper tags through the main-gone
  path (gate held, main `SIGKILL`ed), main tags through the keeper-killed path (gate held, keeper `SIGKILL`ed, so
  main processes the ledger itself).

## Edge cases

- The pause hook is a **replica-only mutation**, so every `[R9WIN]` row proves the algorithm at that pause point,
  not that the shipped module contains a hook. `[R9CENSUS]` is the only row that ties the replica back to the
  real code, via the AST.
- `KEEPER_SLACK_S` is patched `30 → 2`. A row that passes at `2` says nothing about behaviour at `30`; the
  deadline arithmetic (`grace 1 + KILL_WAIT_S 5 + 2`) is what the row actually exercises.
- The suite prints **no `skip` count**, so a row that declined to run leaves no trace in the summary.
- The 120 s pause bound is a hang guard, not a correctness assertion: a genuinely slow host that hits it will
  look like a wedged supervisor.
- The unreached-tag list is only as good as the AST pass. A branch reached through dynamic dispatch (`getattr`,
  a string-keyed table) is invisible to it, so "every tag is reached or guarded" is a source-level claim.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_v4r8_stream_matrix.sh` — the exit table and the caller-stream class
  this file's rows are checked against.
- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — the module-level unit suite.
- `scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh` — the round-5 review guards.
- `scripts/fastcycle/cycle/fc_supervisor.py` — `decide_code`, `report_verified`, `gc_statedirs`, the keeper.
- `scripts/fastcycle/cycle/baseline_replay.sh` — the worker's report sequence.
