# test_handoff_r7_regression.sh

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

T140 Round 7 review regression guard for `constitution/scripts/fastcycle/orchestration/handoff.py`. Its distinctive
property is the **guard-viability method**: each finding carries a real-tool check on the **fixed** tool **and** a
check that a **checked-in pinned pre-R7-fix copy** genuinely reproduces the pre-fix defect. That copy is extracted
from this submodule's own HEAD commit `898051ce1347221de06b3d0b2c27b005c8f61e42` — the exact commit immediately
before the Round 7 fix landed.

That is a stronger claim than a live mutation: a **pinned historical commit** proves the defect existed in the shipped
code, not merely that a synthetic revert of today's code reintroduces something similar.

Findings covered:

- **`R7-I5(a)`** — `validate`/`verify` crashes on a `partial_artefacts` field whose **top-level shape is not a list**
  (silently iterated **character-by-character**), an entry whose `path` is present but **not a string** (crashes
  `os.path.join`), and a `path` that resolves to an **existing but unreadable** file (crashes `content_address`'s
  bare `open()`).
- **`R7-I5(b)`** — `write`, `validate`/`verify` **and** `resume`/`resume-check` **all** crash on an **unwritable
  `--out`** (and `write` **also** on an unwritable `--handoff`). The R6 write-guard fix — widely applied in the
  sibling `limit_class.py` / `custody_sweep.py` — **never actually reached this file's own**
  `write_json_atomic` / `write_report_atomic` call sites. That is the §11.4.194 "fix applied everywhere except the
  one place it matters" shape.
- **Top-level dispatch boundary** — `main()` now wraps its subcommand dispatch-table lookup **and** call in **one**
  `except fc_common.SAFE_EXCEPTIONS` boundary that still writes an honest (if minimal) `--out` document and returns
  `EXIT_USAGE(2)` on a genuinely unanticipated crash.
- **Malformed-input fuzz probe** — adversarial `--handoff` record bodies.

## Prerequisites

- `bash`, `python3`, `git`.
- The real `handoff.py`, the `fc_common` sibling, and a **checked-out copy at commit `898051c`** for the pinned
  pre-fix extraction. A shallow clone or a rewritten history breaks that extraction — see the edge cases.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_r7_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `=== R7 REGRESSION GUARD (handoff.py): ALL CHECKS PASS ===`. |
| `1` | At least one check failed; `FAILURES ABOVE -- see 'NOT ok' lines`. |

C-001-compatible `0`/`1` only. The `EXIT_USAGE(2)` value the tool itself returns inside the dispatch boundary is
asserted as **data**, so a `2` in a transcript can be either the suite's absence or the tool's usage exit — the
messages distinguish them.

## Internal behaviour

- The pre-fix copy is obtained by **extracting the file from the pinned commit**, not by re-editing the current
  source. The pinned commit is named in the header, so the provenance is auditable from the file alone.
- `R7-I5(a)`'s character-by-character iteration is the subtle case: a string is iterable, so a non-list
  `partial_artefacts` silently walks its characters and produces per-character "entries" rather than an error. The
  guard asserts the refusal, not the absence of a crash.
- `R7-I5(b)` asserts **every** subcommand against an unwritable `--out`, and `write` additionally against an
  unwritable `--handoff`. The multi-subcommand coverage is the point: the fix had landed elsewhere in the tree while
  three call sites here stayed unguarded, so a single-subcommand check would have reproduced the original blind spot.
- The dispatch boundary is tested by requiring a **minimal honest `--out` document** to be written even on a
  genuinely unanticipated crash. "Do not crash" is not the assertion — "still leave evidence" is, which is what
  keeps the stale-`--out` class from returning.

## Edge cases

- **The pinned-commit extraction is history-dependent.** Commit `898051c` must exist in the clone; on a shallow
  clone, a filtered clone, or after a history rewrite, the extraction fails and the guard-viability half cannot run.
  That dependency is the file's main fragility, and it is deliberate — a live mutation would be less convincing
  evidence that the defect shipped.
- The dispatch boundary catches `fc_common.SAFE_EXCEPTIONS` (`TypeError` / `ValueError` / `OSError` /
  `OverflowError`). Round 8's live fuzzer then found `KeyError` / `IndexError` / `AttributeError` /
  `RecursionError` still escaping, which is why `test_handoff_r8_regression.sh` widens it to bare `Exception`. A
  green here does **not** imply the boundary is complete.
- `EXIT_USAGE(2)` is returned for a **genuinely unanticipated** crash, which means an expected-but-unhandled error
  and an unexpected one are reported with the same code; the minimal `--out` document is what distinguishes them.
- The fuzz probe is a **probe**, not an exhaustive fuzzer; the 5,000-variant live fuzzer referenced in the round-8
  guard is that file's scope, not this one's.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_r8_regression.sh` — widens the dispatch boundary from `SAFE_EXCEPTIONS` to
  bare `Exception`, using a **live** mutation instead of a pinned commit.
- `scripts/fastcycle/tests/test_handoff_r6_regression.sh` — the round-6 ancestor, including the write-guard fix this
  round found had not reached these call sites.
- `scripts/fastcycle/tests/test_handoff_r9_regression.sh` — `_invalidate_stale_out`, the stale-`--out` fix in full.
- `scripts/fastcycle/orchestration/handoff.py` — `partial_artefacts` handling, `write_json_atomic`,
  `write_report_atomic`, `main()`'s dispatch boundary.
- `scripts/fastcycle/lib/fc_common.py` — `SAFE_EXCEPTIONS`.
