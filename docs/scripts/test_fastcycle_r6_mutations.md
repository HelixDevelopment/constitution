# test_fastcycle_r6_mutations.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-22T00:00:00Z |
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

The paired §1.1 mutation harness for the **T048 restart** round-1 **R6** fixes (`baseline_replay.sh`,
`collect_baseline.py`, `build_deploy_qa_events.py`) — and, over nine more rounds, for the whole `cycle/` + `lib/`
tree. Its rule is one sentence:

> Every mutation re-introduces ONE defect into a **throwaway replica** of `cycle/` + `lib/` (the real tree is never
> written), runs the ONE regression case that guards it against the replica, and requires that case to **FAIL by
> name**. A mutation the suite does not catch is a bluff guard.

That last clause is the whole point: this file exists to detect **guard bluffing**, not product defects.

Provenance is tracked per row, and that is its most unusual property. `R6-M1..M7` are the **independent reviewer's
own** mutations, re-expressed against the fixed code; `R6-M8..` are the fixer's own. Later rounds are labelled the
same way (`V4-N*` round-2 reviewer, `R2-M*` round-2 fixer, `V4R3-N*` round-3 reviewer, `R4-RA*`, `RVM-*`, `RV3-01..14`
adopted **verbatim**, `V4R9-M*`, `V4R10-*`…). Adopting a reviewer's mutant verbatim, rather than paraphrasing it, is
what keeps the mutation independent of the fixer's mental model.

Two constraints are stated as absolutes:

- **Round 3 (STRUCTURAL)** replaced the stop subsystem with `cycle/fc_supervisor.py`. Every mutation whose anchor
  named a **removed** mechanism (traps, TERM forwarding, sessions, tokens, the `/proc` scan) was **re-expressed**
  against the supervisor with the **same defect class and the same id** — never silently dropped.
- **"NEVER add a mutation that removes the supervisor's nesting limit (`MAX_NEST`): without it a recursion mutant
  forks without end on the host (§12.12)."** That is a host-safety fence written into a test harness, and it is the
  kind of thing that only gets written after someone has been burned.

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- **Ample process headroom.** Several rounds run stop-matrix rows that signal process groups; the `MAX_NEST` fence
  exists precisely because a careless mutation can fork without bound.
- The replica needs byte copies of the real `cycle/` and `lib/` trees plus the regression suites named per row
  (`test_baseline_replay_r2_findings.sh`, `test_fc_supervisor_unit.sh`,
  `test_fc_supervisor_v4r5_findings.sh`, `test_fc_supervisor_v4r8_stream_matrix.sh`,
  `test_fc_supervisor_v4r9_shutdown_windows.sh`, the `collect_baseline` and `build_deploy_qa_events` suites).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh
```

```bash
# run one group of mutation ids
MUT_ONLY="R6-M5 V4-N4 R2-M1" bash scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh
```

`MUT_ONLY` is the only documented environment variable: a space-separated list of mutation ids, default **all**.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `SUMMARY pass=N fail=0` — every mutation was caught by the case that guards it. |
| `1` | `SUMMARY pass=N fail=M` with `M>0` — at least one mutation survived, or an expected-failure string did not appear. |
| `77` | `SUMMARY pass=0 fail=0 skip=K` with `K>0`, followed by `ALL-SKIPPED` — every selected mutant's oracle cell was skipped by this host (honest skip, never a pass). |

Caller notes:

- **Exit codes are produced by the embedded Python runner**, ending
  `sys.exit(...)` (0, 1 or 77 as in the table). The shell script's own tail is a heredoc, so there is no shell `exit` after
  it — the Python process's status is the file's status. A `SUMMARY pass=… fail=…` line precedes `----`.
- **The whole file is one mutation matrix**, not a verdict tool: it emits no C-001 document and never uses `2`, `3` or
  `4`. A survivor (or an unexplained oracle failure) is the only failure mode it can report. A mutant whose oracle cell was
  skipped by the host is printed `SKIPPED(host-topology: <code>)`, counted in `skip=N`, and is neither a kill nor a survivor
  — see [r6_host_skip](r6_host_skip.md).
- Each row's expectation is a **literal string** such as `NOT ok [R6-F4]` — so a case that fails for the *wrong*
  reason (a different `NOT ok` id) is a **fail**, not a pass. That is the mechanism behind "requires that case to
  FAIL **by name**".

## Internal behaviour

- Builds a **throwaway replica** of `cycle/` + `lib/`, applies one mutation to the replica's copy of one file, then
  runs only the guarding suite against it with a scoped selector (`R2_ONLY=SM`, `R6_ONLY=F4`, `MUT_ONLY`, …) so a
  single row costs one narrow run rather than a full suite.
- **Controls**: "the controls run the same rows against an UNMUTATED replica" — an unmutated replica must pass the
  same case, so a case that is red for an environmental reason cannot be mistaken for a catch.
- The R4-S*/RA* group touches **only** `cycle/fc_supervisor.py` in the replica, and the unit test's signal spy
  **never signals pid 1 or the test process** — a deliberate self-protection in a suite full of signals.
- Round 7's `MAX_NEST` fence, round 9's "every state an exit decision reads must outlive every process that still has
  to decide" and round 10's **lease** are all encoded as mutation rows, so a regression in any of them shows up as a
  surviving mutant rather than as a flaky stop.
- `[CLEANUP]` guards this suite's own `EXIT`-trap cleanup, which the replica does not copy — a harness that leaks
  its own replica directories would otherwise go unnoticed. That RED was shown against the round-5 cleanup function.

## Edge cases

- **Run time and process load are the practical limits.** Roughly ten rounds of accumulated rows, many involving
  real signals and stop-matrix rows; `MUT_ONLY` is the intended way to iterate.
- **Anchor drift produces "mutation could not be applied"** rows. The header's re-expression discipline (rounds 3, 9,
  10) exists to keep ids alive across structural changes; a drift that is not re-expressed stops being covered
  silently.
- **`MUT_ONLY` narrowing weakens the claim**: a green run over three ids says nothing about the other hundreds, and
  the output does not record which ids were excluded unless you read `MUT_ONLY` back.
- **A retired row is documented as retired**, not deleted (e.g. `V4R7-N3d` — "the worker's stop deferral was
  removed"). That is the right handling, but it means the row count is not a monotone measure of coverage.
- The replica copies `cycle/` and `lib/` only; a mutation whose effect depends on `scripts/` or `scripts/lib/` will
  not reproduce here — `UNCONFIRMED:` whether any row currently needs that.

## Related scripts

- `test_fc_supervisor_unit.sh`, `test_fc_supervisor_v4r5_findings.sh`,
  `test_fc_supervisor_v4r8_stream_matrix.sh`, `test_fc_supervisor_v4r9_shutdown_windows.sh` — the oracles most rows
  run against.
- `test_baseline_replay_r2_findings.sh`, `test_collect_baseline_red.sh` — the round-2 baseline/replay oracles.
- `cycle/fc_supervisor.py` — the subsystem three structural rounds were re-expressed against.
- `test_consumer_required_mutations.sh` — the smaller sibling mutation harness in this group; same
  no-vacuous-kill philosophy, a much smaller catalogue.
