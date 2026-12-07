# test_fc_commit_stage_timer_red.sh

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

T016/T030 (SpecKit-004 US1, plan T-A02) — behavioural proof that `scripts/commit_all.sh` emits **one `fc_timer` row
per EXECUTED commit-path stage**, one **per-remote push row carrying a real read-back tip**, a row for **every stage
that ABORTS**, and that the instrumentation **never changes what gets committed**.

Its history is the reason to read it: the **previous revision of this file never ran `commit_all.sh` at all**. It
grepped the source for `fc_timer_(start|end)` — which the wrapper *definitions* alone satisfy — and counted rows in the
lexically-latest TSV of the **shared cross-track** `qa-results/fastcycle/commit/` directory, i.e. any run, any stage,
any process. Evidence bound to the wrong run. The T048 restart round-1 rewrite (2026-10-08, findings R1-B1 instance 2,
R1-I2, R1-I3, R1-I4, R1-m5..m11) records the consequence exactly: the reviewer's mutation **MA** (every stage frame
stripped) and **MB** (detached push writes no per-remote rows) **both left it GREEN**, and its golden-output check was
a static text-span heuristic that mutation **MG** (timer path rewrites `COMMIT_MESSAGE` + stages a marker file) also
survived.

So this file is the canonical example in this group of *why* "runs the real thing, bound to this run" is not
pedantry.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`, ~2 minutes of wall clock (each `commit_all.sh` preflight is ~10 s).
- Four real inputs, each checked with an explicit control needle: `scripts/commit_all.sh`,
  `scripts/lib/common.sh`, `scripts/push_all.sh` and `constitution/scripts/fastcycle/timing/fc_timer.sh` — a missing
  one prints `NOT ok control needle: required input missing: <path>` and exits `1`.
- The consumer-root scripts, gated by `fc_require_consumer` on the **effective** inputs *after* env overrides
  (review F2) — so pointing `FC_COMMIT_STAGE_COMMIT_ALL` at a mutant still requires the consumer layout.
- No network, no write to the live tree.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_commit_stage_timer_red.sh
```

```bash
# against another commit_all.sh — this is how the paired mutation runner uses it
FC_COMMIT_STAGE_COMMIT_ALL=/tmp/mut/commit_all.sh bash scripts/fastcycle/tests/test_fc_commit_stage_timer_red.sh
```

`FC_COMMIT_STAGE_COMMIT_ALL` is the single documented override; default is this checkout's real
`scripts/commit_all.sh`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== COMMIT STAGE TIMER: ALL CHECKS PASS ===` |
| `1` | `=== COMMIT STAGE TIMER: FAILURES ABOVE ===`, or an immediate `1` when a control-needle input is missing. |
| `77` | Implicit **SKIP** via `fc_require_consumer` when the consumer-root scripts are absent (canon alone) — an honest SKIP naming the effective path, not a failure. |

Notes:

- The tail is `exit "$fail"`; `fail` is assigned the literal `1` by `bad()`, so only `0`/`1` are reachable here.
- `ok()`/`bad()` are **print-only reporters that always return `0`**, so the `cond && ok … || bad …` idiom never
  misfires the `||` branch. That is a genuine trap (the same idiom without the always-0 guarantee produces false
  failures), and the file both fixes it and documents it with a line-level `shellcheck disable=SC2015` and a reason.
- The `77` skip is load-bearing: it distinguishes "the consumer checkout is not here" from "the instrumentation is
  broken".

## Internal behaviour

- Builds a **hermetic scratch project per scenario**: its own git repo, **three remote NAMES pointing at one local
  bare repo** (the shape this repository documents), and **byte copies** of the real `commit_all.sh`,
  `scripts/lib/common.sh`, `scripts/push_all.sh` and the real constitution `fc_timer.sh`.
- **Pins the run id** (`FC_TIMER_RUN_ID`) for every run and reads exactly that run's own
  `qa-results/fastcycle/commit/<run_id>.tsv` inside the scratch project — never a "latest" file, never a shared
  directory. This single change is what fixes the "evidence bound to the wrong run" defect.
- Asserts, per run: stage ids present; `run_id`/fingerprint columns populated; **push tips compared against the real
  new HEAD** (not against what the script claims); **aborted-stage rows** on refusal/failure paths; **no
  `FC_TIMER_*` leak into git hooks**; **no row written by a `COMMIT_ALL_SOURCE_ONLY` harness**.
- The final and strongest assertion: **`FC_TIMING=1` and `FC_TIMING=0` commit the identical tree and message**, and
  that message "is itself exactly the fixture's change + the `-m` text". So the instrumentation is proven inert, not
  merely present.
- The `git-env-hermetic` prelude unsets the 14 repository-locating `GIT_*` variables, which is what lets the scratch
  repos be created without interference from an enclosing hook.

## Edge cases

- **~2 minutes and no parallelism**: the suite serialises several `commit_all.sh` preflights, each ~10 s, so a
  mutation sweep multiplies that (see the mutations companion's own note: ~2 min *per mutant*).
- **The three-remote-one-bare shape is a fixture assumption.** A real repository whose remotes point at different
  hosts exercises a different code path for the per-remote read-back, and the header does not claim to cover it.
- **The hook-leak assertion needs a git hook to exist.** If the fixture's hook configuration is absent, the assertion
  is vacuous while still printing `ok` — the file does not state a control needle for that specific leg.
- **Not covered:** the timer's own accuracy (only row presence and binding), and any consumer-repo behaviour beyond
  what `commit_all.sh` itself does.
- `FC_TIMING` is the tool's switch; a value other than `0`/`1` is `UNCONFIRMED:` here.

## Related scripts

- `test_fc_commit_stage_timer_mutations.sh` — the paired §1.1 runner; it drives **this** file against mutant copies via
  `FC_COMMIT_STAGE_COMMIT_ALL` and requires a non-zero exit **and** a `NOT ok` line naming the expected scenario.
- `scripts/commit_all.sh`, `scripts/lib/common.sh`, `scripts/push_all.sh` — the real inputs copied into each scratch
  project.
- `scripts/fastcycle/timing/fc_timer.sh` — the timer whose rows are the subject.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the CON-093 consumer gate behind the `77` skip.
