# test_custody_sweep_r9_regression.sh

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

T140 Round 9/9b regression guard for `orchestration/custody_sweep.py`. Its rationale is a sibling-tool
comparison: the header records that `custody_sweep.py`'s `main()` was **the ONE sibling tool with NO boundary at
all** around `build_arg_parser().parse_args(argv)` — not even a `SystemExit`-only wrapper — before this round.

Findings covered, each with the shape of the fix named:

- **R9b-I1** — `build_arg_parser()`'s `description=__doc__.split(...)` crashed under `python -OO` /
  `PYTHONOPTIMIZE=2`, where `__doc__` is `None`. Fixed via `(__doc__ or "")`. This is the classic
  stripped-docstring production-profile fault: every interactive run is green and the packaged artefact crashes
  on **any** invocation.
- **R9b-I1 (stale `--out`)** — fixed via `_invalidate_stale_out`, called **unconditionally before**
  `build_arg_parser()` is even invoked. Ordering is the substance: a stale document from a previous run must be
  removed before anything can fail, otherwise the old file looks like this run's output.
- **R9-I1** — the dispatch-boundary diagnostic print used to happen **unguarded**; fixed via `_safe_print`. A
  diagnostic print that raises while reporting a failure replaces the failure with a new one.
- **R9-M2** — `inventory` on a real repo with a **non-UTF-8 `--out` PATH** wrote a correct inventory report and
  then had its **own success print** raise `UnicodeEncodeError` (the print embeds `a.out` itself,
  `"... -> %s" % (..., a.out)`), which escaped into `main()`'s boundary and **overwrote the just-written correct
  report with an `internal_error` document**. Fixed by the same `_safe_print` guard.

That last one is the most interesting defect in the round: the tool destroyed its own correct output by
successfully reporting it. It also explains why `_safe_print` is not a cosmetic helper.

## Prerequisites

- `bash`, `python3`, `git`, `mktemp`.
- A shell/filesystem that can hold a **non-UTF-8 path** for the `R9-M2` case (UTF-8 locales are the normal case;
  the fixture writes raw bytes).
- Optionally a `python -OO` / `PYTHONOPTIMIZE=2` invocation for the `__doc__` case.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r9_regression.sh
```

```bash
# the production-profile shape R9b-I1 is about
PYTHONOPTIMIZE=2 python3 scripts/fastcycle/orchestration/custody_sweep.py inventory --repo-root . --out /tmp/i.json
```

No flags and no environment variables of the suite's own; `PYTHONOPTIMIZE` is the *subject* of a case, not a
control.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R9 REGRESSION GUARD (custody_sweep.py): ALL CHECKS PASS ===` |
| `1` | `=== R9 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Caller notes:

- Only `0`/`1` are emitted. The tool-side expectation is again "an honest document and a diagnosable code, never
  a traceback", so a case asserts document presence and content rather than a specific C-001 row.
- **`R9-M3` (symlink containment) is explicitly out of scope** — the header states it does not apply to this
  file. A reader searching for symlink coverage here will not find it, and silence is not evidence of absence.
- The stale-`--out` case is the one place where an exit code alone cannot express the property: the assertion is
  that the *previous* file is gone before the run starts, not that the run returned a particular number.

## Internal behaviour

- The `__doc__` case runs the tool under a docstring-stripped interpreter and requires a normal, honest failure
  (or success) instead of an `AttributeError` from `None.split`.
- The stale-`--out` case pre-creates a plausible document at the `--out` path, triggers a failure, and requires
  that the stale file is not left in place to be mistaken for the new result.
- The `R9-M2` case writes a valid inventory with a byte sequence that is not valid UTF-8 in the path, then checks
  two things in order: the report was written, and the report **survives** the success print. The pre-fix failure
  mode is specifically "correct file, then overwritten by the error document", so an assertion on the file alone
  would pass on the broken code if it did not also check the content.
- Both `_safe_print` cases (diagnostic and success) share one mechanism, which is why they are in one file rather
  than two (§11.4.227 reuse-not-reinvention).

## Edge cases

- **`PYTHONOPTIMIZE=2` is a real deployment profile**, not a contrived one; the case is only meaningful when the
  suite actually runs the tool under it, which makes this file dependent on the interpreter refusing to cache a
  compiled `__doc__`.
- The non-UTF-8 path case is filesystem-dependent: a filesystem that rejects arbitrary byte sequences in names
  makes the fixture unbuildable, and the header does not claim a skip path for that.
- **Not covered:** symlink containment (`R9-M3`), the `parse_args` boundary's behaviour on a malformed argv beyond
  what other rounds already fix, and any output encoding other than the C locale.
- Nothing in the suite touches this project's own repository.

## Related scripts

- `test_custody_sweep_r8_regression.sh` — widened the dispatch boundary this round then had to make *reachable*
  for `parse_args` too.
- `test_handoff_r9_regression.sh` — the sibling tool's suite that the header points at for the full findings text;
  the same fixes were applied there first.
- `scripts/fastcycle/lib/fc_common.py` — the shared emit path whose document writers this round's boundary must
  agree with.
