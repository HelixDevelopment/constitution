# test_backstop_compare_exit_codes_r2_regression.sh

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

`test_backstop_compare_exit_codes_r2_regression.sh` is the T085 US2 Round 2 remediation regression for finding
**I-R2-6** (IMPORTANT, 2026-09-30). It proves `backstop_compare.py`'s exit codes now match **C-001**
(`contracts/common-conventions.md`).

The four behaviours it pins are the ones the pre-fix tool got wrong:

1. `UNVERIFIED` → `4` (BLIND), not a plain failure.
2. A `change_id` mismatch / unconfirmed identity → `2` (usage error) and `--out` is **NOT written**.
3. A full lane missing its **own** `change_id` — not merely differing from `--fast` — is caught too.
4. A completely **empty** full lane is `UNVERIFIED` (`4`), never the clean `NO_DRIFT`/`0` state.

That fourth row is the dangerous one: before the fix an empty lane produced the *clean* verdict, which is
exactly the false-null shape §11.4.201 forbids — an instrument that saw nothing reporting "no drift".

## Prerequisites

- POSIX `sh`, `python3`. No network, no device.
- `gates/lib/backstop_compare.py` (resolved as `$FC/gates/lib/backstop_compare.py`), plus `backstop.sh` /
  `batch_bisect.py` siblings for the later negative-control rows.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_backstop_compare_exit_codes_r2_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every contract row held, including the R6 negative control. |
| `1` | At least one `bad()` assertion fired. |

Only `0`/`1` are emitted by the harness itself; the **codes under test** (`4`, `2`, `0`) appear in assertions
about the tool, so a reader skimming the file sees many `exit`-adjacent integers that are not this script's own
status. There is no `77` skip path and no `3`.

## Internal behaviour

- **Every check is a real invocation of the real tool against scratch `verdicts/v1` documents this file
  constructs** (§11.4.199) — no synthesis of the tool's behaviour from source reading.
- **The `--out NOT written` assertion is the subtle half.** For a usage error the absence of the output file is
  part of the contract (C-001 row 2), so the suite asserts non-existence rather than an empty file.
- **The R6 negative control exists to prove the fix did not over-correct**: a genuinely clean, non-empty,
  fully-verified lane pair must **still** report `NO_DRIFT`/`exit 0` (line 148), so the new BLIND paths cannot
  be satisfied by declaring everything unverified.
- **§11.4.201(1) false-positive guard by construction**: rows 1–4 could all be satisfied by a tool that always
  exits `4`; the negative control is what makes that impossible.

## Edge cases

- **An empty full lane** is `4`, not `0` — a case a naive reader would expect to be a clean pass.
- **A full lane whose own `change_id` is absent** is distinguished from one whose `change_id` merely differs
  from `--fast`; the suite asserts both, because the pre-fix tool only handled the second.
- **`--out` left behind from a previous run** would make the "NOT written" assertion vacuous, so the fixture
  directories are fresh per run.
- **Not covered:** the `--apply --map` write path — that is `test_backstop_compare_r3_regression.sh`'s R3-B3.

## Related scripts

- `test_backstop_compare_r3_regression.sh` — the round-3 regression for `apply_force_full()`'s
  hardlink-then-truncate backup destruction; the same tool, a different defect.
- `test_backstop_red.sh` — the T060 RED baseline for `gates/backstop.sh` (T077).
- `dec17_drift_ref.py` — the DEC-17 drift reference the RED fixtures are validated against.
