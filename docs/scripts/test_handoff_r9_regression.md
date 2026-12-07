# test_handoff_r9_regression.sh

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

T140 Round 9/9b review regression guard for `constitution/scripts/fastcycle/orchestration/handoff.py`. Like the
round-8 file, its guard-viability check is constructed **LIVE** — a mutated copy that reverts **just** the one fix
under test, on a checked-out copy of the currently fixed source. No pinned pre-R9-fix commit is referenced, following
the same live-mutation pattern `test_handoff_r8_regression.sh`'s "LIVE PROOF" sections use.

Findings covered:

- **`R9b-I1`** — `build_arg_parser()`'s `description=__doc__.split(...)` crashed with an uncaught `AttributeError`
  under **`python -OO`** / `PYTHONOPTIMIZE=2`. Docstrings are **stripped from compiled bytecode** at that
  optimisation level, so `__doc__` is `None` — and the crash happened **BEFORE any of `main()`'s own dispatch
  boundary could run**, so every boundary fix from rounds 7 and 8 was bypassed. Fixed via
  `(__doc__ or "").split(...)`.
- **`R9b-I1` (stale `--out`)** — a crash reaching `main()` **before** a fresh document is written for *this*
  invocation (the `-OO` crash above, or any other pre-parse failure) used to leave a **STALE, unrelated earlier
  `--out` document** in place, **silently indistinguishable from a genuine fresh result**. Fixed via
  `_invalidate_stale_out`.

The second half is the more dangerous of the two, and it is the file's real subject: a crash is loud, but a stale
document that *looks* fresh is a §11.4.201(6) false-null — the caller reads a result that belongs to a previous run.

## Prerequisites

- `bash`, `python3`, `git`.
- The real `handoff.py` and `fc_common`.
- Ability to run the tool under `python -OO` (or with `PYTHONOPTIMIZE=2`) — the assertion depends on docstring
  stripping actually happening at that optimisation level.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_r9_regression.sh

# the crash path is also reachable via the environment variable
PYTHONOPTIMIZE=2 python3 scripts/fastcycle/orchestration/handoff.py write --help
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `=== R9 REGRESSION GUARD (handoff.py): FAILURES ABOVE` is **not** printed. |
| `1` | At least one check failed; `FAILURES ABOVE -- see 'NOT ok' lines`. |

C-001-compatible `0`/`1`. Note the tool's own exit code **`120`** appears in a case message: the file asserts that
`120` is **outside this tool's documented `{0,1,2}` contract**, and the message says so explicitly. `120` is used as
a *deliberately out-of-contract* value to prove the stale-`--out` invalidation is not keyed on a known exit code.

## Internal behaviour

- The `-OO` case proves the crash occurs **before** the dispatch boundary: the fix is not "catch more", it is "do not
  dereference `__doc__` unconditionally". That is why the round-7/8 boundary widenings do not cover it — an important
  structural point the header makes explicit.
- The stale-`--out` case plants an **earlier** document at the `--out` path, triggers a pre-parse crash, and asserts
  the earlier document is **gone** (invalidated) rather than left in place. The alternative — leaving it and hoping
  the caller checks `mtime` — is exactly the false-null the finding names.
- The out-of-contract `120` value proves the invalidation is **unconditional** for a pre-parse crash, not a lookup
  table of "known bad" exit codes. A table would leave any *new* crash code silently stale.
- The live mutation reverts only the one fix under test, so a case's verdict flip is attributable to that fix and not
  to the mutation's collateral.

## Edge cases

- The `-OO` assertion depends on the interpreter actually stripping docstrings at `-OO`. That is CPython behaviour and
  is stable, but on a non-CPython interpreter the fixture may not reproduce the crash at all — the row would then
  pass for the wrong reason.
- `_invalidate_stale_out` **deletes or truncates** a caller-supplied `--out` path. A caller that reuses one `--out`
  path across runs and expects the previous content to survive a failed invocation is now out of luck — that is the
  intended trade, and it is worth knowing when debugging a "my old report disappeared" report.
- The `120` case is documentation of the tool's contract (`{0,1,2}`) as much as a test: a future code added to the
  contract must also be considered by this invalidation rule, since the rule is unconditional rather than
  enumerated.
- `UNCONFIRMED:` whether a crash occurring **after** a fresh document is written also invalidates it — the finding
  describes the pre-write window, and the fixture only exercises that window.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_r8_regression.sh` — the `Exception`-widened dispatch boundary this file
  proves is bypassed by a pre-parse crash.
- `scripts/fastcycle/tests/test_handoff_r7_regression.sh` — the `SAFE_EXCEPTIONS` boundary and the
  write-guard call sites.
- `scripts/fastcycle/tests/test_handoff_r11_regression.sh` — the record-validation rules, including the stale-`--out`
  case for a **handled** refusal.
- `scripts/fastcycle/orchestration/handoff.py` — `build_arg_parser`, `_invalidate_stale_out`, `main`.
