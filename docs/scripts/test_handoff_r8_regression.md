# test_handoff_r8_regression.sh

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

T140 Round 8 review regression guard for `constitution/scripts/fastcycle/orchestration/handoff.py`. Its method
differs from the round-7 file in a way the header is explicit about: the guard-viability check is constructed
**LIVE**, on a mutated copy that reverts **just** the boundary's catch set back to the Round 7 shape
(`except fc_common.SAFE_EXCEPTIONS`) — **never** a checked-in pinned pre-R8-fix file, because **no such commit exists
yet** to extract one from at authoring time. This is the same live-mutation pattern the R7 files' own "LIVE PROOF"
sections already use, promoted here to **the** genuine guard-viability check rather than a supplementary
confirmation.

Findings covered:

- **`R8-I1`** — `main()`'s top-level dispatch boundary previously caught only `fc_common.SAFE_EXCEPTIONS`
  (`TypeError` / `ValueError` / `OSError` / `OverflowError`). Round 8's own **live fuzzer** (**5 000 random
  field-mutation variants**) proved `KeyError` / `IndexError` / `AttributeError` / `RecursionError` **still escaped
  uncaught** through that boundary. Fixed by widening it to bare `Exception` — **never** `BaseException`, because
  `SystemExit` / `KeyboardInterrupt` must stay uncaught.
- **`R8-I1(b)`** — `write` with a **non-UTF-8 `--handoff` path** used to write the handoff **record** file
  successfully, then choke writing the **report** (`--out`) document (which embeds the raw path as a JSON string
  field) and report the whole command as **FAILED** — a **real success reported as a failure**. Fixed by refusing
  **up front**, before the record is written.

Both findings are the same underlying shape from opposite directions: `R8-I1` is an error escaping a boundary,
`R8-I1(b)` is a success reported as an error. A caller cannot distinguish them by exit status alone.

## Prerequisites

- `bash`, `python3`, `git`.
- The real `handoff.py` and `fc_common`.
- No pinned historical commit is needed — the mutation is built at run time from the current source.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_r8_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `=== R8 REGRESSION GUARD (handoff.py): ALL CHECKS PASS ===`. |
| `1` | At least one check failed; `FAILURES ABOVE -- see 'NOT ok' lines`. |

C-001-compatible `0`/`1`. The tool's own codes (`2` usage, `120` in the r9 sibling) are asserted as data inside the
cases, never as the suite's status.

## Internal behaviour

- The five-exception widening is proven **by the mutation**: with the catch set reverted to `SAFE_EXCEPTIONS`, a
  fixture that raises `KeyError` must escape and the case must flip. That is what makes the widening load-bearing
  rather than a blanket `except Exception` added for comfort.
- `BaseException` is **deliberately** not caught, and that boundary is asserted: `SystemExit` and `KeyboardInterrupt`
  must propagate. An implementation that catches `BaseException` would pass every "does not crash" assertion while
  making the tool un-interruptible — the single most dangerous way to "fix" this finding.
- `R8-I1(b)` asserts **ordering**, not just outcome: the refusal must happen **before** the record file is written.
  A late refusal that leaves a written record behind would satisfy "the command failed" while leaving the filesystem
  inconsistent — the same half-applied state the sibling `saga forward-reconcile` discipline exists to prevent.
- The live mutation is built from the **currently fixed** source, so the mutation target is guaranteed present.

## Edge cases

- The **5 000-variant fuzzer** is a recorded measurement from the round-8 review, not re-run by this file. The file
  asserts the four named exception classes; a fifth class that a later fuzzer finds is not covered until a case is
  added — exactly how `R8-I1` itself was found after `R7`'s narrower boundary.
- Widening to bare `Exception` catches more, but it also means a genuine programming error is reported as
  `EXIT_USAGE(2)` with a minimal `--out` document. That is a deliberate trade (evidence over crash), and it makes the
  minimal document the only signal that distinguishes "expected" from "unanticipated".
- The non-UTF-8 path case is about **JSON string embedding**, not about filesystem encoding: the record file is
  written fine, and it is the *report* that fails. A future report format that escapes the path differently could
  change the failure point without changing the finding.
- No pinned commit means no proof that `R8-I1(b)` shipped in a released build — only that reverting today's fix
  reintroduces it. The r7 file's pinned-commit approach is the stronger evidence and is unavailable here by
  construction.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_r7_regression.sh` — the narrower `SAFE_EXCEPTIONS` boundary this widens, and
  the pinned-commit method this file could not use.
- `scripts/fastcycle/tests/test_handoff_r9_regression.sh` — `_invalidate_stale_out` and the `-OO` docstring crash.
- `scripts/fastcycle/tests/test_handoff_r11_regression.sh` — the record-validation rules.
- `scripts/fastcycle/orchestration/handoff.py` — `main()`'s dispatch boundary, `write`'s record/report ordering.
- `scripts/fastcycle/lib/fc_common.py` — `SAFE_EXCEPTIONS`.
