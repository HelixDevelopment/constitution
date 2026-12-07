# test_cycle_report_s12_fix_red.sh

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

TDD regression guard for the **T048 / US1 slice S12** independent-review remediation of
`cycle/cycle_report.py` (SpecKit-004 User Story 1) — three defects found against the **already-landed** T041
implementation. Read together with `test_cycle_report_red.sh`, this file is what happened after the contract was
met.

The three defects are unusually instructive, because each is a different class:

1. **Wrong vocabulary comparison.** `flag_status_desync()` compared `item_history.event_type`'s SHORT form
   (`"Fixed"`) directly against `items.status`'s long §11.4.33 closure-vocabulary form
   (`"Fixed (→ Fixed.md)"`) — two strings that are, **by design**, never byte-identical on a correctly-closed item.
   So `STATUS_DESYNC` fired on essentially every genuinely-closed item. Tracked as **ATM-1055**. Fixed by mapping
   `event_type` through the **SAME canonical closure-vocabulary mapping the Go tracker tool already establishes**
   (`parse.go` `normalizeStatus` / `crud.go`'s `closeStatusMap`) — explicitly *never* a third, invented definition.
2. **Hardcoded `UNMEASURED` with stale comments.** 10 of 11 `StageMeasurement` stages were unconditionally
   hardcoded to `UNMEASURED` with "not yet implemented" comments, even though T034 (`review_record.py`), T038
   (`transcript_ingest.py`) and T040 (`build_deploy_qa_events.py`) had since landed. Fixed by genuinely wiring
   `review_rounds` to T034's `review-record/v1` JSON output behind an explicit `--review-records-dir` **opt-in**, and
   by correcting the other 9 stages' comments to name the **real remaining gap**, verified directly against the live
   repository on 2026-10-03 — never the stale text.
3. **Computed then discarded.** `build_found` (`reconstruct_from_evidence`) was computed and then unconditionally
   discarded — `stages["build"]` was hardcoded to `unmeasured_stage(...)` regardless of its value. Fixed by wiring
   the detection result into the stage's own `missing_instrument` text.

Defect 2's "10 of 11 hardcoded with stale comments" is the shape worth remembering: the tool reported the *correct
string* (`UNMEASURED: <instrument>`) for entirely the *wrong reason* (nothing was wired), which is why the contract
test could not catch it.

## Prerequisites

- `bash`, `python3`, real `git`, `sqlite3`, `mktemp`.
- **The consumer tracker DB** at `<consumer>/docs/workable_items.db` containing items **ATM-1025** and **ATM-343**.
  In canon alone, or in a consumer whose register lacks them, the suite is an honest SKIP (`exit 77`) via
  `fc_require_consumer` + `fc_require_items` — per §11.4.3, "never a FAIL that hides the real result and never a
  PASS".
- `RED_MODE` defaults to `0`; check 8 (a nested run of `test_cycle_report_red.sh`) runs only when
  `FC_S12_NESTED_RED=1`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_cycle_report_s12_fix_red.sh
```

```bash
# include the nested RED run as check 8
FC_S12_NESTED_RED=1 bash scripts/fastcycle/tests/test_cycle_report_s12_fix_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Inner run passed and `NOT ok` count is zero. |
| `1` | Inner run failed, **or** the inner run exited `0` while `NOT ok` lines exist (the wrapper re-derives `1`). |
| `77` | `SKIP` with `reason=topology_unsupported` — no consumer tracker DB, or a DB without ATM-1025 and ATM-343. |

This file has the most unusual exit contract in the group:

- **It re-runs itself.** With `FC_S12_INNER != 1` it pipes its own inner run through `tee`, captures
  `PIPESTATUS[0]`, counts `^ok ` / `^NOT ok ` lines, prints one counted
  `SUMMARY pass=<p> fail=<f> skip=<0|1>[ (skipped: check8)]` line, and exits with the **inner** code.
- **A `77` or any other code passes through with NO `SUMMARY` line appended** — so the absence of a `SUMMARY` line
  is itself a signal that the run was a skip or an unexpected code, not a pass.
- **`skip=1` is a PASS with `s=1`, never a bare PASS.** The wrapper exists precisely so the full-suite runner's
  parser records that check 8 did not run (review C2-2).
- The `0`-with-`NOT ok` guard (`if [ "$_s12_rc" = 0 ] && [ "$_s12_f" -gt 0 ]; then _s12_rc=1; fi`) means a suite whose
  own arithmetic says "no failures" cannot be green while its output contains failures. That is the single most
  valuable line in the file.
- The outer failure `NOT ok mktemp for the summary copy failed ... exit 1` is an infrastructure fault reported as a
  test failure.

## Internal behaviour

- **Self-wrapping** is the mechanism: outer pass = run inner + count + summarise; inner pass = the actual checks.
  Everything below the `FC_S12_INNER` guard is the real suite.
- Consumer gating happens **before** any check: `fc_require_consumer docs/workable_items.db` then
  `fc_require_items "$DB" ATM-1025 ATM-343`. `fc_require_items` SKIPs only on **PROVEN absence** (items present, none
  with the `ATM-` prefix, under either `atm_id` or `ticket_id`); a query error, a register that **lost** a named item,
  or an empty table falls through to the checks, which report it (review CR-1/CR-3).
- **Mutant copies live under `$TMP`, never inside the source tree.** The header records why (§V2-6, T048 restart
  round 2): "a SIGKILL used to leave `.s12_fix_red_mutation*.py` files in `cycle/`, visible to any concurrent tree
  sweep." That is a real, self-inflicted artefact-leak class.
- Scope discipline is explicit: the file exercises **only** `cycle/cycle_report.py`, touches no other fastcycle
  tool and no tracker write path, and reads `docs/workable_items.db` strictly **read-only**
  (`sqlite3 -readonly` / `open_db_readonly`).
- The `git-env-hermetic` prelude unsets the 14 repository-locating `GIT_*` variables.

## Edge cases

- **`exit $fail`** at the tail works only because `failx()` assigns the literal `1`; a later counter change would leak
  codes above `1`.
- **The nested run is opt-in**, so a default run does not prove `test_cycle_report_red.sh` still holds — the
  `skip=1` marker is the honest disclosure, and `skip=1` must not be read as a failure.
- Reading the real tracker DB means a consumer register that legitimately drops ATM-1025 or ATM-343 turns the whole
  suite into a `77`; that is the intended behaviour, but it makes this file un-greenable on an unrelated project.
- **Not covered:** the other 9 stages' remaining gaps (their comments are corrected, their wiring is not claimed),
  and any behaviour of `--review-records-dir` beyond the `review-record/v1` shape T034 emits.
- `RED_MODE=0` default: the RED-mode branch's assertions are only exercised when set, so a default green run says
  nothing about them.

## Related scripts

- `test_cycle_report_red.sh` — the T023 RED baseline this file can nest as check 8.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — `fc_require_consumer` / `fc_require_items`, the gating this
  file's SKIP contract depends on.
- `cycle/cycle_report.py` — the tool under guard; `flag_status_desync`, `StageMeasurement` and
  `reconstruct_from_evidence` are the three touched sites.
- The Go tracker tool's `parse.go` / `crud.go` — the canonical closure-vocabulary mapping the fix reuses instead of
  inventing a third definition.
