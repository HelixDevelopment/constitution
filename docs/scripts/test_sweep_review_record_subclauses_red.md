# test_sweep_review_record_subclauses_red.sh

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

CON-033 round 2, review I5: the sweep generator (`sweep_review_record_subclauses.sh`) must **never report
success when it did not sweep**, and must **never write a tracked file unless told to**.

Before round 2 the failures were concrete: an interrupted sweep (whose trap deleted the work dir but did not
exit) printed "every mutant KILLED" with exit `0`; an empty sub-clause list did the same; and the default run
rewrote the tracked ledger in place through a `.tmp` sibling in `fixtures/`. Rounds 3 and 4 added signal
coverage, short-ledger refusal, and the distinction between a real isolating case and one that differs only by
a `$HOME` path.

## Prerequisites

- `bash`, `python3`, the real `sweep_review_record_subclauses.sh`, and `lib/review_record_guard_analyzer.py`.
- The header declares `fastcycle-timeout-s: 1500` — it runs the real sweep, which builds one mutant per
  sub-clause, so it is the slowest member of the group.
- The suite builds a **scratch copy** of the tests tree whose nine suites are replaced by a small stand-in.
  That is legitimate here because it tests the sweep's OWN control logic (§11.4.289(C)(2)); the real suites
  are exercised by the real sweep run.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_sweep_review_record_subclauses_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held. |
| `1` | Any case failed (ends with `[ "$FAIL" -eq 0 ]`). |
| `2` | Setup error. |

Every other code in this file is an **assertion about the sweep**, not the suite's own status — and there are a
lot of them, because refusal codes are the whole subject:

| Sweep status | Meaning asserted here |
| --- | --- |
| `143` | interrupted by TERM: never printed the success line, wrote no ledger, left no `.tmp` next to `--out` |
| `129` | interrupted by HUP: same refusals |
| `130` | interrupted by INT: same refusals |
| `77` | the control suite skipped proof legs; mutants still killed by others; ledger header names the skipping suite |
| `1` | empty/no-match ID list, a missing result row, or a "kill" that was only a `$HOME` path difference |

## Internal behaviour

| Case | Drives | Expectation |
| --- | --- | --- |
| **S1** | TERM to the sweep's process group after the first mutant result | exit `143`, no success line, no ledger, no `.tmp` sibling |
| **S2** | an ID list matching no sub-clause | failure, not a clean sweep |
| **S3** | a full default run (no `--out`) | exit `0`, ledger written to a temp file — the tracked fixture's sha256 is UNCHANGED |
| **C** | control | the stand-in suite really distinguishes control from mutant (otherwise S3 proves nothing) |
| **S4** | HUP and INT | `129` / `130`, no success line, no ledger |
| **S5** | a result row that never appears | "no result", row count differs from swept count, exit `1`, **no** ledger even with `--out` |
| **S6** | a control suite exiting `77` | accepted and named; sweep exits `77`, not `0` |
| **S7** | a mutant where every suite gives the control's status | SURVIVED — "a 77 is not a kill" (exit `1`) |
| **S8** | a PASS line differing only by a path under `$HOME` | NOT an isolating case: `n_isolating_cases` is 1, not 2 |

The stand-in suite identifies the unmutated `review_record.py` by sha256 and exits `0` only for it, so every
real mutant the analyzer builds is killed and the control is green by construction.

## Edge cases

- S3 is the tracked-file safety case: a run that rewrites `fixtures/review_record_subclause_kills.tsv` breaks
  `test_review_record_guard_table.sh`'s freshness check, so this suite is what keeps the ledger honest between
  sweeps.
- The signal cases depend on delivering a signal to the sweep's **process group**; in a container without job
  control the group may not exist and the case cannot fire.
- Because it re-runs the whole sweep, a change to any participating suite lengthens this run; the 1500s header
  budget is not generous on a slow host.

## Related scripts

- `sweep_review_record_subclauses.sh` — the generator under test.
- `test_review_record_guard_table.sh` — consumes the ledger this suite guarantees is only written on a real
  sweep.
- `test_review_record_skip_status_red.sh` — the sibling that pins the 77 semantics in the mutation runner
  rather than in the sweep.
