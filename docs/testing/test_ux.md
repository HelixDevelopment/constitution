# test_ux.sh — the hermetic `ux` test-type entry point

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T23:35:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why `--skip-live` (the reason the type was unregistrable before)](#why---skip-live-the-reason-the-type-was-unregistrable-before)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it asserts (and why each assertion is load-bearing)](#what-it-asserts-and-why-each-assertion-is-load-bearing)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview

`tests/ux/test_ux.sh` is the `§11.4.27` **ux** test-type entry point and the manifest row that makes the
type actually run in the full suite (`config/full_suite_manifest.tsv`, `sh entry default bash`).

It does not implement UX assertions of its own. The repository's real UX harness is
`tests/jev_live/run_matrix.sh`, which owns three ux-tagged legs:

| leg | evidence class | what it asserts |
| --- | --- | --- |
| `ux.status_snapshot` | GATE-LOGIC | the user-visible status surface (`scripts/jev/jev-status.sh`) prints its title, `Mode:` and `Endpoints:` sections |
| `ux.credits_line` | LIVE | the status surface reports REAL OpenRouter remaining credits, numeric and NOT negative |
| `ux.session_banner` | GATE-LOGIC | `scripts/jev/jev-banner.sh` names the active endpoint + rank and they equal the validated ranking's best listed endpoint |

`test_ux.sh` drives that harness with `--only ux --skip-live` and asserts the outcome.

## Why `--skip-live` (the reason the type was unregistrable before)

Measured on the pre-change driver (2026-12-05): `run_matrix.sh --only ux` exits **1** with 1 PASS /
1 FAIL / 1 SKIP. The FAIL is `ux.credits_line` reporting a genuinely overspent provider account
(`remaining=-0.2`, `EXHAUSTED`). The harness is reporting reality correctly — that is an ENVIRONMENT
condition, not a product defect — but a `default`-tier manifest row would have been permanently red for a
reason the codebase cannot fix, and §11.4.289 forbids presenting an environment condition as a product
FAIL.

The driver therefore gained `--skip-live`: every key-dependent leg becomes an honest SKIP-with-reason
(§11.4.3), the key-free UX assertion still runs, and the type-level verdict becomes reproducible on any
host — with or without a provider key, with or without a positive balance.

## Prerequisites

- `bash` ≥ 4, `jq`, `curl`, `mktemp` — the driver exits 2 without `jq`/`curl`, which this entry point
  reports as **SKIP 77**, never as a FAIL and never as a PASS.
- No provider key, no network egress, no device.

## Usage

```bash
bash tests/ux/test_ux.sh          # 0 PASS | 1 FAIL | 77 SKIP (declared dependency absent)
bash tests/ux/test_ux.sh --help   # the in-source documentation block
UX_TEST_ROOT=/path/to/repo bash tests/ux/test_ux.sh   # verify a different checkout
```

Typical output (measured 2026-12-05, exit 0, 7 s):

```text
PASS ux.driver_exit the ux driver exited 0 on both runs (--only ux --skip-live)
PASS ux.verdicts_present the driver really reported ux verdict rows (control needle: 3 row(s): ux.credits_line=SKIP ux.session_banner=SKIP ux.status_snapshot=PASS )
PASS ux.status_snapshot the user-visible status surface was asserted and holds (title/Mode/Endpoints sections present)
PASS ux.no_fails run1 reported no FAIL leg
PASS ux.no_fails run2 reported no FAIL leg
PASS ux.determinism two runs produced identical verdict signatures (3 leg(s))
ux: PASS=1 FAIL=0 SKIP=2 determinism=IDENTICAL
```

## What it asserts (and why each assertion is load-bearing)

1. `ux.driver_exit` — the driver exits 0 on BOTH runs. A crash is a FAIL, never a silent SKIP.
2. `ux.verdicts_present` — **control needle** (§11.4.201(7)(b)): at least one ux verdict row was reported.
   Without it a run that printed nothing would pass vacuously.
3. `ux.status_snapshot` — the hermetic UX assertion really ran and PASSed. A missing or SKIPped status leg
   means the type is not covered.
4. `ux.no_fails` — no leg FAILed on either run.
5. `ux.determinism` — the two runs' verdict signatures (leg id + verdict, in id order) are byte-identical
   (§11.4.50). Timestamps, run ids and evidence paths are excluded from the signature.

Paired mutation (verified 2026-12-05): with `scripts/jev/jev-status.sh` replaced by a stub that prints
nothing, the entry point exits **1** and four assertions FAIL — the assertions are load-bearing, not
decorative.

## Edge cases

- **No `jq`/`curl`** → SKIP 77 with the reason, one line per missing tool. Never a PASS (§11.4.289).
- **Provider key present and account overspent** → the LIVE leg SKIPs (by design); to actually re-check the
  balance run the driver directly: `bash tests/jev_live/run_matrix.sh --only ux`.
- **No ranked endpoint cache in the selection** → `ux.session_banner` SKIPs with the reason recorded by the
  driver (it needs the `integ`/`auto` legs to have produced a cache). A SKIP is never a PASS.
- **The driver writes its own evidence** to `tests/jev_live/evidence/<run-id>/` (gitignored); this entry
  point adds one `mktemp -d` scratch for its own logs, removed through `scripts/lib/safe_rm.sh`.

## Internal behaviour

`run_once` invokes the driver twice under `timeout -k 10 300`, capturing stdout+stderr; `signature`
extracts `^PASS|^FAIL|^SKIP` rows that name type `ux`, keeps `$4` (leg id) and `$1` (verdict), and sorts
them with `LC_ALL=C`. Every assertion is computed from those two signatures plus the two exit codes, so the
verdict is a pure function of captured run output — no clock, no network, no ordering assumption.

## Related

- `tests/jev_live/run_matrix.sh` (the harness; `--skip-live` was added for this entry point)
- `tests/jev_live/MATRIX.md` (the driver's own evidence-class matrix and honest limits)
- `tests/test_type_coverage.sh` + `docs/notes/test-type-coverage.md` (the machine-checked §11.4.27 matrix)
- `docs/mission/v74/P4_test_gaps.md` (the measurement that found the type unregistered)

## Last verified

2026-12-05 — exit 0, 7 s wall, 1 PASS / 2 SKIP, determinism IDENTICAL over two runs; paired mutation
(empty `jev-status.sh`) exit 1 with four FAIL assertions.
