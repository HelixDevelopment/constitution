# test_limit_class_r9_regression.sh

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

T140 Round 9/9b review regression guard for `constitution/scripts/fastcycle/orchestration/limit_class.py`.
The findings text lives in `test_handoff_r9_regression.sh`'s header; this file applies the **same** fixes to
`limit_class.py`'s two entry points, `classify` and `place`.

| Finding | Defect |
| --- | --- |
| `R9b-I1` | `build_arg_parser()`'s `description=__doc__.split(...)` **crashed under `python -OO` / `PYTHONOPTIMIZE=2`**, where `__doc__` is `None`. Fixed via `(__doc__ or "")`. |
| `R9b-I1` (stale `--out`) | A stale `--out` document survived a crash that happened *before* the argument parser ran. Fixed via `_invalidate_stale_out`, called **unconditionally before EITHER of the two argument parsers runs**. |
| `R9-I1` | Every dispatch-boundary diagnostic print (both `place`'s and `classify`'s) happened **unguarded**, so a closed or unwritable stderr turned an intended diagnostic into a crash — the header records the observed status: **exit `120`**. Fixed via `_safe_print`. |

The `120` is the interesting number. A tool that fails while trying to report its own failure produces an
exit status belonging to neither its own contract nor C-001 — a caller cannot tell it apart from a broken
pipe.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py`.
- A way to run Python with optimisations on (`python -OO` or `PYTHONOPTIMIZE=2`) and a way to close or
  make unwritable the process's stderr.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_r9_regression.sh
```

```bash
# the R9b-I1 repro on its own
PYTHONOPTIMIZE=2 python3 scripts/fastcycle/orchestration/limit_class.py classify --help
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | `=== R9 …: ALL CHECKS PASS ===`. |
| `1` | suite | Failures above — `see 'NOT ok' lines`. |
| `120` | **the tool, historically** | The status a closed/unwritable stderr used to produce on either dispatch boundary. The suite asserts it **no longer** occurs. |

Clean `0`/`1` from the suite. `120` is asserted *absent*, so treat any occurrence — in this suite or in
production — as the defect returning.

## Internal behaviour

- The `-OO` / `PYTHONOPTIMIZE=2` case is exercised as a real invocation, not by monkeypatching `__doc__`:
  the parser must survive its own docstring being stripped.
- `build_place_arg_parser` uses a **literal** `description=` string and was never affected by this specific
  repro — the header says so and notes its dispatch boundary is *still* widened defensively, with the
  reasoning carried in `limit_class.py`'s own R9b-I1 comment on that branch. Asymmetric fixes with a stated
  reason are the honest form; an unexplained asymmetry would be suspicious.
- `_safe_print` is described as mechanically identical to `handoff.py`'s sibling fix, but this file
  **imports or duplicates no code** from that file — the stated approach is §11.4.227 *reuse the pattern*,
  following the established per-file-primitive convention, and the fix is independently verified here.
- The file also asserts **the honest absence** of an `R9-M2` analogue for this file — "confirmed rather than
  assumed". A suite that states which findings do *not* apply to it is rarer, and more useful, than one that
  silently covers only what exists.

## Edge cases

- **`PYTHONOPTIMIZE=2` and `--help`.** Under `-OO`, `argparse`'s own `__doc__` handling is what breaks first;
  the fix guards the tool's own parser construction, not `argparse` internals.
- **Unwritable stderr rather than closed.** Both are covered; a `dash`-style closed fd and a read-only
  filesystem fail differently at the syscall level.
- **Stale `--out` after a pre-parse crash.** That is why invalidation happens *before* the parser, not inside
  the dispatch handler — a crash in `build_arg_parser` would otherwise leave the old document in place for a
  caller to misread as this run's verdict.
- **`R9-M2` does not exist for this file.** Confirmed absent, and asserted as such; do not read the guard
  list as complete coverage of the round.

## Related scripts

- `docs/scripts/limit_class.md` — the tool under test.
- `docs/scripts/test_handoff_r9_regression.sh` — the sibling whose header owns the full findings text.
- `docs/scripts/test_limit_class_r8_regression.md` — the previous round (dispatch-boundary widening).
- `docs/scripts/test_limit_class_r11_regression.md` — the next round.
