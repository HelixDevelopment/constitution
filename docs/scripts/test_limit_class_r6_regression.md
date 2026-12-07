# test_limit_class_r6_regression.sh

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

T140 Round 6 (batched Opus-xhigh independent review of SpecKit-004 "fast-dev-cycles" User Story 5) regression
guard for `orchestration/limit_class.py`, finding **R6-I2** (four sub-cases) plus **N2** — the five Round 6
sub-findings touching this file. The header notes the sharpest framing: **none of the five had any dedicated
regression-test coverage before this file landed** (§11.4.224 test-first).

The Round 6 finding is a textbook §11.4.250 primitive defect: the earlier R5-I3 fix enumerated *four specific
malformed shapes* and closed those four, but the underlying validation primitive was still wrong, so a
slightly different input crashed again. Round 6 found four more:

| Sub-case | Input | Pre-fix behaviour |
| --- | --- | --- |
| (a) | `live_agents` large enough that `live_agents / m` cannot be represented as a float | uncaught `OverflowError` at `math.ceil(live_agents / m) + 1`, colliding with `EXIT_PLACE_REFUSED`'s own exit code `1` |
| (b) | an unwritable `--out` path (missing/read-only parent, permissions error) | crashed **both** `cmd_classify` and `cmd_place` uncaught at `write_class_doc_atomic`'s `os.makedirs`, so **no honest verdict was written at either write site** |
| (c) | `live_agents: true` | silently **PASSED** the `isinstance(live_agents, int)` check — `bool` is a subclass of `int` in Python — and `range(True)` then placed exactly **one** agent for a fixture that never declared a sane integer count |
| (d) | `live_agents: -5` | also passed, and `range(-5)` silently became **zero** placements with `rc=0`: "worked" on a nonsensical input with no trace anything was wrong |

**N2** is recorded with an honest scope note: plain `json.dumps` inside `write_class_doc_atomic` defaults to
`allow_nan=True`, so a body carrying `NaN`/`Infinity`/`-Infinity` used to emit non-standard-JSON tokens. The
header states it is **defence-in-depth, NOT reachable via any live CLI path today** — `cmd_classify`'s body is
built entirely from regex-derived strings, and `cmd_place` rejects a non-finite `live_agents` before
`derive_placement` runs. That admission is what makes the rest of the file's coverage claims credible.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py` and `fc_common.py`
  (`SAFE_EXCEPTIONS`, `is_strict_nonneg_int`).
- Checked-in pinned pre-R6 copies of the tool for the guard-viability half.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_r6_regression.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | `=== R6-… ALL CHECKS PASS ===` (the `else` branch of an explicit `if [ "$fail" -eq 0 ]`). |
| `1` | suite | Failures above — `see 'NOT ok' lines`. |
| `2` | tool, asserted | `EXIT_USAGE` — the code (b)'s write-site failures must now produce, at **both** subcommands, instead of an uncaught crash. |

Clean `0`/`1` from the suite (unlike `test_limit_class_place_r5i3_regression.sh`, which exits its own
failure *count*). The `2` rows are the tool's and are the subject of sub-case (b).

## Internal behaviour

- The three fixes: `cmd_place`'s own `except TypeError` widened to the shared
  `fc_common.SAFE_EXCEPTIONS` tuple `(TypeError, ValueError, OSError, OverflowError)`; **both**
  `write_class_doc_atomic(...)` call sites wrapped in their own `try/except (OSError, ValueError)`, each
  failing closed with its own diagnosable `EXIT_USAGE(2)`; and the bare `isinstance(live_agents, int)` check
  in `_validate_placement_fixture_shape` replaced by the shared `fc_common.is_strict_nonneg_int` predicate,
  which rejects both `bool` and negative.
- Each fix is paired with a **pinned pre-R6 copy** of the tool, run against the same fixture to prove the
  old code genuinely produces the defect. The header records the structural difference from Round 7's
  approach: R6's pinned copy **predates `fc_common` entirely** and is run directly from its checked-in path,
  whereas the R7 file's pinned copy is a post-R6 snapshot that already imports `fc_common` through the same
  `_LIB_DIR`-relative `sys.path` — so the two files cannot share one pinned artefact.
- `is_strict_nonneg_int` is a config check the header makes explicit: `bool` is a subclass of `int` in
  Python, so the pre-existing `isinstance` quietly accepted `true`. The shared predicate is the primitive
  fix; the per-input patches would not have been.

## Edge cases

- **An unknown future crash shape.** The fix widens to a shared four-exception tuple, not to bare
  `Exception` — Round 8 later showed `KeyError`/`IndexError`/`AttributeError`/`RecursionError` still escaped,
  which is why `test_limit_class_r8_regression.sh` exists.
- **N2 unreachable today.** No live CLI path reaches the `allow_nan` hole; the fix is defence-in-depth.
  Reading this as proof that `NaN` cannot reach an output document would overstate it.
- **`EXIT_PLACE_REFUSED` is still `1`.** Sub-case (a) was about a crash *colliding* with that code; the code
  itself was not renumbered.
- **Pinned copies age.** A pinned pre-fix file that predates a shared library change can stop reproducing
  its defect for reasons unrelated to the fix.

## Related scripts

- `docs/scripts/limit_class.md` — the tool under test.
- `docs/scripts/test_limit_class_place_r5i3_regression.md` — R5-I3, the four-shape fix this round shows was
  incomplete.
- `docs/scripts/test_limit_class_r7_regression.md`, `…_r8_…`, `…_r9_…`, `…_r11_…` — the later rounds in the
  same chain.
- `docs/scripts/fc_common.md` — `SAFE_EXCEPTIONS` and `is_strict_nonneg_int`.
