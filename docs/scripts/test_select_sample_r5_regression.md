# test_select_sample_r5_regression.sh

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

T048 restart regression suite for `cycle/select_sample.py`, covering review round 1
(`docs/qa/t048_restart_round1_20261008/R5_cycle_report_sampling.md`) and round 2
(`…/round2_20261008/V2_sampling.md`) and extending into round 3. Every check drives the REAL tool through its
real CLI against a synthetic tracker DB built by `tests/fixtures/cycle_report/build_asof_scenario.py`, plus
live-DB checks on read-only `.backup` snapshots — the live DB is never written.

This is the largest suite in the group (~1300 lines) because it guards a family of `--as-of` boundary defects
at once.

## Prerequisites

- `bash`, `python3`, `sqlite3`, and `tests/fixtures/cycle_report/build_asof_scenario.py`.
- A read-only backup of the live tracker DB for the live legs; legs that need it are skipped or reported as
  measured-only when it is absent.
- Paired mutants are built in `$TMP` as a copy of `lib/` `closure/` `cycle/` — never inside the source tree
  (finding V2-6).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_select_sample_r5_regression.sh
```

```bash
# regenerate the synthetic fixture family the suite consumes
python3 scripts/fastcycle/tests/fixtures/cycle_report/build_asof_scenario.py matrix-full
python3 scripts/fastcycle/tests/fixtures/cycle_report/build_asof_scenario.py matrix-cut
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held. |
| `1` | Any check failed (`exit $fail`). |
| `2` | Setup failure (scratch dir, fixture builder, or required tool). |
| `3` | A leg reported that it could not run and the suite treats that as a setup-level stop. |
| `4` | BLIND — a required input (such as the live backup) could not be read, so no honest verdict. |
| `77` | SKIP — proof legs unavailable on this host. |

This suite is the only one in the group that uses the C-001 `3` and `4` rows alongside `77`, so a caller must
distinguish all four non-zero meanings. Treating `4` as "clean" would report a sample as validated when
nothing was read.

## Internal behaviour

Findings guarded, each with a case:

| Finding | Defect | Case |
| --- | --- | --- |
| R5 B1 | the `--as-of` cutoff leaked future events (including boundary rows) | S1, S2, S3 |
| R5 B2 / V2-1 | "selected" was not "usable": `below_required` counted excluded rows, and bulk/retroactive rows consumed the per-type quota | S2 (exact fixture), S5 (live) |
| R5 M2 | oldest-N survived instead of most-recent usable N | S2 |
| R5 M10 | `--determinism-check` never wrote `--out` | S4 |
| V2-4 | no as-of boundary rows existed in the fixture | S2 |
| V2-8 | the default CT-009 needle was a row dated 2026-07-28 — a FUTURE row for an earlier `--as-of` | S6 |
| V2-2 | the retroactive rule was duplicated | S7 |
| V3-1/V3-8 | an inclusive bound, or a first-vs-latest choice, with no row on it | S9 (generated boundary matrix) |
| V3-6 | `reopen_rate.py` drift vs `select_sample` | S7b |
| V3-3 | the recorded operator decision's other setting | S10 |

The rule that settles B2 is recorded verbatim in `select_sample.py` as
`EXCLUDED_ROWS_COUNT_TOWARD_N = False`: exclude first, then take the most-recent N **usable** rows, and LIST
every excluded row walked past (DEC-03 "excluded from duration statistics but listed").

S9 is the structural answer to a class of patched-one-instance-at-a-time defects: it runs the GENERATED
boundary matrix against an independent in-test oracle **and** carries a meta-check that fails on any cell
without an assertion — so an empty loop cannot pass.

## Edge cases

- The live legs read a `.backup` snapshot; if none exists, S5 has nothing to compare against and the honest
  outcome is a skip or a BLIND, not a pass. UNCONFIRMED: which of the two this host produces when the backup
  is missing.
- `S7` cross-checks `closure/reopen_rate.py`; `S7b` covers `collect_baseline.py`'s SQL copies as
  **measured and reported only**, so a drift there is visible but does not fail the suite.
- The generated matrix is large; this suite is one of the slowest members and benefits from
  `FASTCYCLE_TEST_TIMEOUT` being raised.

## Related scripts

- `test_unparseable_timestamp_regression.sh` — the later fix for corrupt timestamps in the same retroactive
  rule.
- `test_reopen_rate_state_red.sh` — the `reopen_rate.py` state decision that S7 cross-checks against.
- `fixtures/cycle_report/build_asof_scenario.py` — the generator for both the single-scenario fixtures and the
  boundary matrix.
