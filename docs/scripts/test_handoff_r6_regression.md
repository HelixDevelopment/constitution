# test_handoff_r6_regression.sh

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

T140 Round 6 (batched Opus-xhigh independent review of SpecKit-004 User Story 5) regression guard for
`orchestration/handoff.py` findings **`R6-I1(a)`**, **`R6-I1(b)`** and **`N1`** — the three Round 6 sub-findings
touching this file. None of them had any dedicated regression-test coverage before this file landed, and the header
records why: **§11.4.224 test-first** was violated in a specific way — every one of `R6-I1`/`N1`'s own source-level
fixes already existed **uncommitted**, but the round's own review verdict had no falsifiable guard proving it.

- **`R6-I1(a)`** (§11.4.201(11) artifact-usability, §11.4.250 heuristic-tower/primitive-defect): `_merkle_over_dir`
  walks real filesystem entries and opens each one (`content_address` → `open(path, "rb")`). A **dangling symlink**
  under a real dependency's `tree_current/<locator>` — plausible at AOSP scale on a real checkout, never merely a
  fixture-only concern — raises `FileNotFoundError` (an `OSError`), uncaught pre-fix, **crashing `cmd_resume_check`
  with no honest verdict written and the caller's stale `--out` left un-rewritten**. Fixed by wrapping the
  `_merkle_over_dir(current_dir)` call in `try/except OSError`, folding the filesystem error into the **same**
  "unverifiable-external-dependency" class the "unrecognized dependency kind" branch already uses (§11.4.6, **never a
  new class**), with its own distinct filesystem-error detail variant.
- **`R6-I1(b)`** (§11.4.6, §11.4.227 reuse-not-reinvention): a **non-finite JSON constant** (`NaN` / `Infinity` /
  `-Infinity`) anywhere in a record was accepted or crashed rather than being refused through the shared convention —
  the file's own `fc_common` handling of non-finite numbers is the class, and the fix reuses it.
- **`N1`** completes the Round-6 finding set on this file.

## Prerequisites

- `bash`, `python3`, `git`.
- The real `orchestration/handoff.py` and its `fc_common` sibling.
- `fixtures/handoff/` records, including one with a dangling symlink under a `tree_current` locator.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_r6_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `=== R6 REGRESSION GUARD (handoff.py): ALL CHECKS PASS ===`. |
| `1` | At least one check failed; `FAILURES ABOVE -- see 'NOT ok' lines`. |

**This one is C-001-compatible**: the file ends with an explicit `exit 0` / `exit 1` branch pair rather than the
`exit "$fail"` count used by several siblings. There is no `2`/`3`/`4`.

## Internal behaviour

- **The dangling-symlink case is the load-bearing one**, and its assertion is two-part: no crash **and** an honest
  verdict **written**. The pre-fix behaviour left the caller's stale `--out` un-rewritten, which is worse than a
  crash — the stale document is indistinguishable from a fresh result. That "stale `--out`" theme recurs in
  `test_handoff_r9_regression.sh` (`_invalidate_stale_out`), which is why the two files are read together.
- The fix **reuses an existing unsafe-reason class** rather than inventing one. That is asserted indirectly: the
  reason must fold into "unverifiable-external-dependency" with a distinct **detail variant**, not appear as a new
  top-level class.
- `R6-I1(b)` exercises non-finite JSON constants at the document level, so the refusal comes from the shared
  `fc_common` parsing convention rather than a bespoke check in `handoff.py` — the §11.4.227 reuse property.
- The `try/except OSError` boundary is narrow (one call site), so a future second `_merkle_over_dir` call added
  elsewhere is **not** protected by it; the guard proves today's single call site.

## Edge cases

- A **dangling symlink** is a specific member of the `OSError` class. A permission-denied directory, an EIO on a
  network mount or a path that exceeds `PATH_MAX` are different members of the same class and are not each
  exercised — the header frames the fix as folding the whole class, but the fixture is one instance.
- The "plausible at AOSP scale" justification is the reason this was rated rather than dismissed, and it is a
  **plausibility** argument, not a measurement; the fixture creates the dangling symlink deliberately.
- `N1` is named in the header but its content is not spelled out there; a reader must consult the round-6 review
  record. That is a documentation gap in the file itself, not a test gap.
- C-001-compatible exit codes here, unlike the `exit "$fail"` siblings — a uniform sweep over the handoff guards
  cannot assume one convention.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_i4_regression.sh` — the round-1 `I4` fail-open guard this builds on.
- `scripts/fastcycle/tests/test_handoff_r7_regression.sh` — extends the same crash-surface work to
  `partial_artefacts` shape errors and unwritable `--out`.
- `scripts/fastcycle/tests/test_handoff_r9_regression.sh` — where the stale-`--out` half becomes
  `_invalidate_stale_out`.
- `scripts/fastcycle/orchestration/handoff.py` — `_merkle_over_dir`, `content_address`, `cmd_resume_check`.
- `scripts/fastcycle/lib/fc_common.py` — the shared non-finite-number refusal `R6-I1(b)` reuses.
