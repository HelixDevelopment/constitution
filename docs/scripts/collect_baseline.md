# collect_baseline.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The reduced-scope decision, stated rather than hidden](#the-reduced-scope-decision-stated-rather-than-hidden)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Flags](#flags)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`collect_baseline.py` is the **T045 baseline orchestrator**. It assembles one frozen `baseline/v1`
document from four separate measurements:

1. the DEC-03 stratified **sample selection**;
2. each sample item's **commit and tree freeze** (all items — cheap, read-only `git log`);
3. the DEC-36 **gate-window replay** via `baseline_replay.sh`, on a reduced, documented subset;
4. the **reopen baseline** with matched denominators (same window, same universe, for both the
   numerator `Reopened` and the denominator `Fixed/Implemented/Completed`), plus the token baseline
   reported from *recorded* usage.

It is the tool you run once, before a speed initiative, to have something honest to compare against
afterwards. It is expensive: read the reduced-scope note before running it.

### The reduced-scope decision, stated rather than hidden

DEC-36 asks for `>=10` cold and `>=10` warm replays per sample change. That figure was measured against
this repository and found infeasible in one dispatch: a live `pre_build_verification.sh` run on
2026-09-28 spans **1133.78 s = 18.9 minutes** wall-clock across 183 sections, and the DEC-03 sample as of
2026-09-29 has **9 duration-eligible** items. A literal `>=10`+`>=10` protocol is therefore
`9 × 20 × ~19 min ≈ 57 hours` of sequential wall-clock — also a host-safety concern under §12.6 /
§11.4.225 for a shared host.

The **default is `--cold-runs 1 --warm-runs 1`** across all 9 eligible items: `9 × 2 × ~19 min ≈ 342 min
≈ 5.7 h`, completable in one backgrounded dispatch (§11.4.89). This is a **real, documented reduction**,
never a silent truncation (§11.4.6):

- every emitted per-type median is labelled with its **true `n`** (runs actually executed, pooled across
  that type's items);
- the full protocol's real extrapolated cost is recorded in the document's `full_protocol_note` field;
- the gap is tracked as a follow-up, never absorbed as if it were full DEC-36 compliance.

Pass `--cold-runs` / `--warm-runs` explicitly for a different protocol; the tool never invents a number
the caller did not ask for.

## Prerequisites

- `python3`; `bash` for the replay; `git`.
- `scripts/fastcycle/cycle/select_sample.py` and `scripts/fastcycle/cycle/baseline_replay.sh` beside it.
- The tracker DB (default `<repo_root>/docs/workable_items.db`), read-only.
- Disk headroom — the replay worktrees are real checkouts.
- No environment variables are read.

## Usage examples

```bash
# the default reduced run (n=1 per phase per eligible item)
python3 scripts/fastcycle/cycle/collect_baseline.py \
  --as-of 2026-09-29 --window-days 90 --min-per-type 5 \
  --out-dir qa-results/fastcycle/baseline/freeze-2026-09-29

# sample + freeze only, skipping the hours-long gate replay
python3 scripts/fastcycle/cycle/collect_baseline.py \
  --as-of 2026-09-29 --window-days 90 \
  --out-dir qa-results/fastcycle/baseline/freeze-a --skip-gate-replay

# a wider replay on chosen items only
python3 scripts/fastcycle/cycle/collect_baseline.py \
  --as-of 2026-09-29 --window-days 90 \
  --out-dir qa-results/fastcycle/baseline/freeze-b \
  --replay-item-ids ATM-953,ATM-627 --cold-runs 3 --warm-runs 3
```

## Flags

| Flag | Required | Default | Meaning |
| --- | --- | --- | --- |
| `--as-of` | yes | — | The baseline cut date. |
| `--out-dir` | yes | — | `qa-results/fastcycle/baseline/<freeze-id>/`. |
| `--window-days` | no | `90` | Sampling window. |
| `--min-per-type` | no | `5` | Minimum sample per type. |
| `--repo-root` | no | auto-detected | Repository root. |
| `--db-path` | no | `<repo_root>/docs/workable_items.db` | Tracker DB. |
| `--gate-cmd` | no | the default gate command | Gate invoked by each replay. |
| `--cold-runs` | no | `1` | Cold replays per item (see the reduced-scope note). |
| `--warm-runs` | no | `1` | Warm replays per item. |
| `--replay-item-ids` | no | all eligible | Restrict which items are replayed. |
| `--skip-gate-replay` | no | off | Sample + freeze only. |
| `--worktree-root` | no | `<repo-root>/.fc_worktrees` | Passed through to the replay. |
| `--timeout-s` | no | `1800` | Per-replay timeout. |
| `--min-free-kb` / `--min-free-kb-objects` | no | — | Disk floors. |
| `--plausible-floor-ms` | no | `60000` | Implausibly-short run guard. |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A `baseline/v1` document was written. |
| `2` | Usage/config error. A malformed input file is refused **before** the hours-long replay loop. |
| `4` | BLIND — the protocol assessment yields `UNMEASURED`, or a replay returned BLIND (worktree/submodule failure, or the gate could not be run honestly). The baseline document is still written as evidence, but flagged BLIND. |

The `4` path matters: a baseline built on a replay that could not execute is not a baseline, so the
document says so instead of presenting partial timings as if they were complete.

## Edge cases

- **No duration-eligible items in the window.** Nothing to replay; the document records the empty basis.
- **An item excluded from duration statistics** (bulk-import / retroactive). Listed, but excluded from
  duration medians — DEC-03's own `excluded_from_duration` flag, reused verbatim from
  `select_sample.py`.
- **A FAIL run inside the replay set.** Excluded from the median computation, because a FAIL may be a
  crash part-way through and its duration is not a gate duration (R6-F9). Medians pool only the raw
  `duration_ms` of **PASS** runs.
- **An implausibly short run** (below `--plausible-floor-ms`). Guarded, because a sub-second "run" of an
  ~19-minute suite means the gate did not really execute.
- **Token baseline.** Reported from recorded usage; `UNMEASURED` for every 2026-09-29 sample item,
  because no recording instrument existed then. Reported as `UNMEASURED`, never estimated.
- **Disk floors unmet.** Refused before starting.
- **Interrupted mid-run.** `--out-dir` is the durable artifact; rerun with `--skip-gate-replay` to
  rebuild the cheap half first.

## Internal behaviour

1. Validates arguments; a malformed input is refused with `2` before any replay begins.
2. Runs the DEC-03 stratified selection (via `cycle/select_sample.py`).
3. Freezes every sample item's landing commit and tree (all items — cheap, read-only `git log`).
4. Runs the DEC-36 gate-window replay via `baseline_replay.sh` on the reduced subset; per-item
   cold/warm runs, each bounded by `--timeout-s`.
5. Computes per-type medians by pooling every raw `duration_ms` of a PASS run, labelled with its true `n`.
6. Computes the reopen baseline with matched denominators.
7. Records the token baseline from recorded usage (`UNMEASURED` where no instrument exists) and writes
   `full_protocol_note` with the full-protocol extrapolation.
8. Writes `<out-dir>/baseline.json` (a `baseline/v1` document; untracked evidence per §11.4.11) and a
   curated `baseline.md` summary for committing.

## Related scripts

**Calls** `scripts/fastcycle/cycle/select_sample.py` and `scripts/fastcycle/cycle/baseline_replay.sh`.

**Guarded by** `scripts/fastcycle/tests/test_collect_baseline_red.sh` (added in T048 restart round 1,
R6-F14 — until then this module had no test at all, which is how several of its findings stayed open).

Contracts: `specs/004-fast-dev-cycles/contracts/common-conventions.md` (C-001..C-007); `research.md`
DEC-03, DEC-36; `plan.md` T-A10.

See also `docs/scripts/baseline_replay.sh.md`, `docs/scripts/select_sample.py.md` and
`docs/scripts/cycle_report.py.md` (the "after" view that these baselines are compared against).

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/cycle/collect_baseline.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/cycle/collect_baseline.py` with no arguments exits `2` with a
usage message (`--as-of` and `--out-dir` are required).
