# test_custody_sweep_r6_regression.sh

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

T140 Round 6 regression guard for `orchestration/custody_sweep.py` — the batched Opus-xhigh independent review of
SpecKit-004 User Story 5. It covers finding **R6-I3** (two sub-cases) plus the two sibling Round 6 fixes landed in
the same uncommitted diff, and it exists because none of them had any dedicated regression coverage.

The finding it was written for is a documentation falsehood with a live consequence. An earlier round's docstring
elsewhere in the tree (`limit_class.py`'s `_validate_placement_fixture_shape`, discussing R5-I3) claimed
`custody_sweep.py`'s `cmd_verify_proposal` "ALREADY handles equivalent malformed inputs cleanly". It did not:

- **R6-I3(1)** — a `--proposal` top-level JSON value that is a non-iterable scalar (a bare int or `null`)
  crashed **uncaught** at `k not in d` (`argument of type 'int'/'NoneType' is not iterable`; Python 3.14 words it
  "is not a container or iterable"). Fixed by an up-front `isinstance(d, dict)` check **before** the
  `missing`-keys membership check, returning `EXIT_USAGE(2)`.
- **R6-I3(2)** — a wrong-typed `backup_artifact_path` (e.g. a JSON list) separately crashed `derive_verdict`
  uncaught at `os.path.isabs()` (`expected str, bytes or os.PathLike object, not list`). Fixed by explicit
  string-type checks on `backup_hash` / `backup_artifact_path` when present, also `EXIT_USAGE(2)`, before
  `derive_verdict` is ever called.

Two sibling fixes are verified here rather than in a fourth narrower file (§11.4.227 reuse-not-reinvention):

- **R6-I1(b)** — a non-finite JSON constant (`NaN`) anywhere in `--inventory`/`--proposal` was silently
  **accepted** by plain `json.load` (stdlib default `allow_nan=True`); now refused at parse time via the shared
  `fc_common.strict_loads`. The `except` clauses were **widened** from `json.JSONDecodeError` to `ValueError`,
  never narrowed — `JSONDecodeError` is a `ValueError` subclass, so every case the old clause caught is still
  caught.
- **R6-I2** — an unwritable `--out` path (missing/non-writable parent, permissions error) crashed all three
  subcommands uncaught at `write_doc`'s `os.makedirs(out_dir, exist_ok=True)`; each is now wrapped in its own
  `try/except OSError`, failing closed with its own diagnosable exit code `2`.

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- The tool at `orchestration/custody_sweep.py`, and four new fixtures under the existing flat
  `fixtures/custody_sweep/*.json` layout with a `cs_r6_*` prefix.
- No network and no device; all state is built under a temp root.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r6_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R6 REGRESSION GUARD (custody_sweep.py): ALL CHECKS PASS ===` |
| `1` | `=== R6 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

The file's own two statuses are minimal; the interesting codes are the **tool's**, which the suite asserts:

- **`2`** (`EXIT_USAGE`) for a malformed `--proposal` top-level value, a wrong-typed `backup_hash` or
  `backup_artifact_path`, a non-finite JSON constant, and an unwritable `--out` path. That is C-001's
  usage/config row used correctly — and note the design intent recorded in the header: the wrong-type checks land
  **before** `derive_verdict`, so the crash is prevented rather than caught.
- Nothing here asserts `1` or `4`; the point of the round was that no honest verdict existed at all, only an
  uncaught traceback.

## Internal behaviour

- Cases invoke the real `verify-proposal` / `inventory` / `propose` subcommands against the `cs_r6_*` fixtures and
  assert the exit code plus the emitted `--out` document's shape — the fix's contract is
  "a diagnosable code, not a traceback".
- The `NaN` case is interesting methodologically: it cannot be produced with a normal JSON writer, so the fixture
  is written with the literal token and the assertion is that `strict_loads` refuses it while plain `json.load`
  would have accepted it.
- The unwritable-`--out` case is exercised for **all three** subcommands, which is what distinguishes it from a
  point fix in one handler.
- A **control needle** is written into the header itself rather than into the run: the pre-existing
  `test_custody_sweep_red.sh` is a T129 absence-check baseline that never exercises
  `verify-proposal`/`inventory`/`propose` against the real tool, which is the reason this file had to exist at
  all.

## Edge cases

- **The docstring that lied is not fixed by this file.** A reader who finds `limit_class.py`'s claim that
  `cmd_verify_proposal` "ALREADY handles equivalent malformed inputs cleanly" is reading a stale statement; the
  header documents it as the finding rather than editing it here.
- The four fixtures follow the flat `fixtures/custody_sweep/` convention with a `cs_r6_*` prefix so they cannot
  collide with later rounds' additions — a naming rule, not an enforced one.
- **Not covered:** `propose`'s `--inventory` malformed-shape classes (that is R7's `R7-I3`) and every pre-R7
  crash path in `derive_verdict`.
- Nothing here proves restorability of a backup; only that malformed input cannot crash the tool.

## Related scripts

- `test_custody_sweep_red.sh` — the absence-check baseline whose coverage gap this file fills.
- `test_custody_sweep_r7_regression.sh` — closes the `propose`/`--inventory` shape classes this round did not.
- `scripts/fastcycle/lib/fc_common.py` — `strict_loads`, the shared parse-time entry the `NaN` fix routes
  through, and the `SAFE_EXCEPTIONS` tuple the widened clauses draw on.
