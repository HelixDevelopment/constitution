# test_limit_class_r8_regression.sh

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

T140 Round 8 review regression guard for `scripts/fastcycle/orchestration/limit_class.py`.

| Finding | Defect |
| --- | --- |
| `R8-I1` | `main()`'s **two** top-level dispatch boundaries (`place` and `classify`) caught only `fc_common.SAFE_EXCEPTIONS`. Round 8's own **live fuzzer** proved `KeyError`, `IndexError`, `AttributeError` and `RecursionError` still escaped **uncaught** through both. |
| `R8-I1(d)` | `_write_dispatch_internal_error_doc`'s own best-effort write was `except fc_common.SAFE_EXCEPTIONS` alone — so the error-reporting path could itself crash. |

The fix widens both boundaries to bare `Exception` — **never `BaseException`**, which the header states
explicitly. That distinction matters: widening to `BaseException` would swallow `KeyboardInterrupt` and
`SystemExit`, turning a deliberate abort into a "handled" error document.

This file is the point in the chain where the *method* changes. Rounds 6 and 7 proved guard viability
against a **checked-in pinned pre-fix copy**; Round 8 constructs the proof **live**.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py` and `fc_common.py`.
- No pinned pre-R8 file is needed — see Internal behaviour.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_r8_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R8 …: ALL CHECKS PASS ===`. |
| `1` | Failures above — `see 'NOT ok' lines`. |

Clean `0`/`1` from an explicit `if [ "$fail" -eq 0 ]` branch. No `2`/`3`/`4`.

## Internal behaviour

- **Guard viability is constructed live, not pinned.** The suite makes a mutated copy that reverts *just*
  the `place` dispatch boundary's own catch set back to the Round 7 shape
  (`except fc_common.SAFE_EXCEPTIONS`) and proves the injected `KeyError`/`IndexError`/`AttributeError`/
  `RecursionError` escape through it again. The header records the reason — it mirrors
  `test_handoff_r8_regression.sh`'s own documented rationale for the same choice — and names which boundary
  it covers (the `place` dispatch path, the one the R8 task brief names for this tool).
- A live mutation cannot rot the way a pinned file does: a pinned copy can stop reproducing its defect after
  an unrelated library change, silently turning the guard into decoration. The cost is that the mutation's
  exactness depends on a textual anchor in the tool, which is why it is a *revert of one clause* rather than
  a broad rewrite.
- Both fix halves are asserted separately: the dispatch boundaries (crash containment) and
  `_write_dispatch_internal_error_doc` (the error path's own write).

## Edge cases

- **`BaseException` is out of scope by design.** A `KeyboardInterrupt` during a dispatch is *not* converted
  into an internal-error document; that behaviour is intentional and not asserted here.
- **One boundary is mutated, not both.** The live mutation targets the `place` path; `classify`'s boundary
  fix is asserted by behaviour, not by its own revert mutation. A future regression confined to `classify`
  would not be caught by the mutation half.
- **Round 9 supersedes this.** Later rounds widen further (guarded diagnostic prints, `python -OO`), so a
  green run here is not the end of the story.
- **No pinned artefact to inspect.** A reader looking for the "before" code will not find it on disk; it is
  generated at run time.

## Related scripts

- `docs/scripts/limit_class.md` — the tool under test.
- `docs/scripts/test_limit_class_r7_regression.md` — the pinned-copy method this round replaces.
- `docs/scripts/test_limit_class_r9_regression.md` — the next round, `python -OO` and closed-stderr.
- `docs/scripts/test_limit_class_r11_regression.md` — the latest round in this chain.
