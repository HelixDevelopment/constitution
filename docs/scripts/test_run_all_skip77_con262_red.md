# test_run_all_skip77_con262_red.sh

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

CON-262 / CON-243 RED test: `run_all.sh` must report a member that exits **77** (the honest SKIP of
`lib/consumer_required.sh`, §11.4.3 / §11.4.69) as `SKIP` — never as PASS, never as FAIL — and must itself
exit `77` when no member failed but at least one skipped, because *a run with a skipped member is not a full
PASS*. Any other non-zero status stays FAIL.

The oracle is SPECIFIED (§11.4.245): exit 77 = SKIP is the contract of `consumer_required.sh` and of the
full-suite judge, and the expected lines and codes here are written from that contract, not from the runner's
current behaviour.

## Prerequisites

- `sh`, the real `run_all.sh`, and a writable temp dir.
- `FC_RUN_ALL_UNDER_TEST` may point at another runner (that is how the paired mutation suite drives it).
- `FC_TEST_FAILFAST`, when set, stops at the first failed assertion.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_run_all_skip77_con262_red.sh
```

```bash
FC_RUN_ALL_UNDER_TEST=/tmp/mirror/run_all.sh FC_TEST_FAILFAST=1 \
  sh scripts/fastcycle/tests/test_run_all_skip77_con262_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion held (`all ok`, ending `exit 0`). |
| `1` | Any assertion failed (`… : FAILED`), or `run_all.sh` missing. |
| `2` | `mktemp -d` failed. |

The runner's statuses this suite **asserts** are `0`, `1`, `77` — and, in S4, the neighbours `76`, `78`, `1`,
`177` and `255`, all of which must be reported as FAIL with no `SKIP` line.

## Internal behaviour

| Case | Fixture | Assertion |
| --- | --- | --- |
| **S1** | one member exits 77 | runner exits `77`, prints exactly `SKIP test_s.sh`, prints neither `PASS test_s.sh` nor `FAIL test_s.sh`, keeps the summary form `run_all: 1 run, 0 failed`, and prints `run_all: 1 skipped (exit 77, honest SKIP: not a PASS)` |
| **S2** | one pass + one skip | runner exits `77` (not `0`), both labels present, summary `2 run, 0 failed` |
| **S3** | one fail + one skip | runner exits exactly `1`, both labels present, both summary lines present |
| **S4** | exits 76, 78, 1, 177, 255 | each is FAIL, no `SKIP` line at all — the negative controls proving only exactly 77 is a skip |
| **S5** | all pass | exit `0` and **no** "skipped" line anywhere (the positive control proving the skip line is not printed unconditionally) |
| **S6** | two skips among three members | the count is `2` |
| **S7** | a hanging member | timeout stays a FAIL: `TIMEOUT test_h.sh` and `FAIL test_h.sh` |

S4 and S5 are what make the suite discriminating rather than one-sided: a runner that treats any non-zero as
SKIP fails S4; a runner that always prints the skip line fails S5.

## Edge cases

- The exact wording of the skip-count line is asserted verbatim
  (`run_all: 1 skipped (exit 77, honest SKIP: not a PASS)`); rewording it in `run_all.sh` breaks this suite
  even if the behaviour is unchanged.
- S7 reuses the timeout machinery from `test_run_all.sh`; it depends on `FASTCYCLE_TEST_TIMEOUT` being honoured
  by the runner under test, so a runner that dropped timeout support fails here for a different reason.
- Only `77` is special-cased: `sysexits.h`'s `EX_NOPERM` (77) is not a general "skip" range here, and S4
  deliberately pins that narrowness.

## Related scripts

- `test_run_all_skip77_con262_mutations.sh` — the paired §1.1 mutants, one per behaviour above.
- `run_all.sh` — the runner under test.
- `lib/consumer_required.sh` — the source of the 77 SKIP convention this suite pins.
