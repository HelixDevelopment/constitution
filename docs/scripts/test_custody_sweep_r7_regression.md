# test_custody_sweep_r7_regression.sh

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

T140 Round 7 regression guard for `orchestration/custody_sweep.py`. The header states its scope plainly: this IS
"the propose-covering test file" the Round 7 resume brief asked to be found or created, because none existed —
`test_custody_sweep_red.sh` is an absence-check-only RED baseline, and `test_custody_sweep_r6_regression.sh`
covers `verify-proposal`/`inventory` but never `propose`'s own `--inventory` malformed-shape handling.

Two findings, both "an uncaught crash where a verdict belongs":

- **R7-I3** — `propose` crashed on **every** class of malformed `--inventory`: missing file (the `open()` call sat
  **outside** any `try`), a non-dict top-level value, a non-list `entries`, a non-dict entry, a non-dict
  `existing_backup`, and a `backup_artifact_path` that is a JSON list — the R6-I3(2) crash class, which had never
  been closed for `--inventory`.
- **R7-I4** — `derive_verdict` crashed on an **unreadable-but-existing** `backup_artifact_path`, and on an
  `entry_id` that is a JSON **int** or contains an embedded **NUL byte**. Both of those are fed straight into a
  real `git` subprocess **argv** element, which is why they are not merely a type error: a NUL in argv is a
  security-adjacent fault, not a cosmetic one.

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- The tool under guard, plus a **checked-in pinned pre-R7-fix copy** — the guard-viability method depends on it
  (see below).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r7_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed — the tool gives the honest verdict and the pre-fix copy still crashes. |
| `1` | Any check failed, or the pinned pre-fix copy no longer reproduces the defect (in which case the guard has stopped proving anything). |

What a caller should know:

- The suite itself only emits `0`/`1`; the **asserted** behaviour of the tool is "no crash, an honest code" rather
  than a specific numeric verdict per case.
- **A failing reproduction is a failure, not a skip.** If the pinned pre-R7-fix copy stops crashing (because the
  extraction drifted, or the copy was regenerated from a fixed source), the file reports failure — the guard's
  whole claim is that the pre-fix shape genuinely reproduced the defect.
- One check asserts an `internal_error` document whose `detail` contains the literal
  `MUTATION_LIVE_BOUNDARY_PROOF` — a marker written by an injected mutation, so the widened boundary is proven to
  fire on a real injected fault rather than inferred from reading source.

## Internal behaviour

- Guard viability comes from a **checked-in pinned pre-R7-fix copy**, extracted from this submodule's own HEAD
  commit `898051ce1347221de06b3d0b2c27b005c8f61e42`. The header records how the commit was *verified* as the exact
  pre-fix commit at authoring time: `git status --short` showed only the three `orchestration/*.py` files as
  uncommitted changes at the moment of extraction. That verification is the difference between "a pinned copy" and
  "a copy someone believes is old".
- Two assertion shapes per finding: a **real-tool** check on the fixed tool (honest verdict, no traceback) and a
  **guard-viability** check that the pinned pre-fix copy reproduces the original crash. Without the second, a case
  that passed because the input was never malformed would look identical to a passing fix.
- The `--inventory` malformation matrix is enumerated one class per case, so a fix that special-cases only
  "missing file" fails the remaining five immediately.
- The `entry_id` cases deliberately include a NUL byte and a JSON int, both reaching `git` argv — the concrete
  reason the type checks must happen before any subprocess is built.

## Edge cases

- **The pinned copy is a time bomb.** It is correct only while the fix stays in place; if a later round re-fixes
  the same code differently, the pinned file still reproduces the old crash (fine) but no longer matches the
  current shape (a maintenance hazard the header does not claim to solve). Round 8 changed method for exactly
  this reason — see `test_custody_sweep_r8_regression.sh`, which constructs its mutation **live** instead.
- **`UNCONFIRMED:`** whether the pinned copy is excluded from any repo-wide gate that scans `orchestration/*.py`
  for crash-prone patterns; the header does not say, and a pinned intentionally-broken file is exactly the kind of
  artifact such a gate would flag.
- **Not covered:** `verify-proposal`'s top-level scalar cases (R6) and the stash-patch derivation (CON-146/r22).
- No git state outside the temp root is touched.

## Related scripts

- `orchestration/custody_sweep.py` — the tool under guard; its three sibling files changed in the same diff.
- `test_custody_sweep_r6_regression.sh` — the `verify-proposal`/`inventory` counterpart, same "fixed tool +
  guard-viability" structure but with a checked-in pinned copy that R8 later argues against.
- `test_custody_sweep_r8_regression.sh` — the next round; widens the dispatch boundary to bare `Exception` and
  switches guard viability to live-constructed mutations.
- `scripts/anchors/…` and `fc_common.strict_loads` — the shared parse path the honest-verdict contract routes
  through.
