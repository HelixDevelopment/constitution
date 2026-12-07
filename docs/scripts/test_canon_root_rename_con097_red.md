# test_canon_root_rename_con097_red.sh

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

`test_canon_root_rename_con097_red.sh` is the CON-097 RED test. Canon files must be reached **from a test's own
location** (three levels up), **never** as `<consumer root>/constitution/...` — because the canon checkout may
be named anything: a scratch clone, `submodules/constitution`, a review clone.

The file has two halves:

1. **census** — no `test_*.sh` in this directory spells `$ROOT/constitution` or `$REPO_ROOT/constitution`,
   except the reasoned `ALLOW` rows; the instrument itself is control-needled (§11.4.273);
2. **live rename** — this canon is reached through a **symlink with a random name** inside a scratch consumer
   root that has **no `"constitution"` entry**, and five converted tests must still pass.

## Prerequisites

- POSIX `sh`, `git`, `mktemp -d`, `timeout`.
- Five live tests, overridable as `FC_CON097_LIVE_TESTS` (default: `test_tower_detector_red.sh`,
  `test_reopen_rate_state_red.sh`, `test_governance_subset_conservative.sh`, `test_custody_sweep_r9_regression.sh`,
  `test_fc_entry_r10_regression.sh`).
- `FC_CON097_SCAN_DIR` to redirect the census at a different tree (used by the mutation runner's data mutants).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_canon_root_rename_con097_red.sh
```

```bash
# census against a different tree (the mutation runner uses this for its data mutants)
FC_CON097_SCAN_DIR=/tmp/some-tree sh scripts/fastcycle/tests/test_canon_root_rename_con097_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Both halves hold — `all ok`. |
| `1` | A failure (`FAILED`), or a `failx()` under `FC_TEST_FAILFAST`. |
| `2` | `mktemp -d` failed. |

`failx()` sets `fail=1` and, when `FC_TEST_FAILFAST` is set, **exits 1 immediately** so a mutation run can stop
at its first kill instead of waiting out the whole census.

## Internal behaviour

- **The census pattern is precise by design**, matching a `$ROOT`/`$REPO_ROOT` expansion **immediately followed
  by `/constitution` as a whole path** — not a bare mention of the word. That is why the mutation runner's R2
  mutant ("pattern too broad") is a *legitimate* mutation: widening the pattern to match any `/constitution`
  produces false refusals, so the pattern's narrowness is load-bearing and is itself guarded.
- **The instrument is control-needled** (§11.4.273): before trusting a zero-hit census, a known-present needle is
  run through the same `grep`, so "no offenders" cannot be a broken instrument's silence.
- **The live half defeats the "canon is always called constitution" assumption** by symlinking the canon under a
  random name in a scratch consumer root with no `constitution` entry. A test that resolves canon by name fails
  there and passes in a normal checkout — the exact class of defect that only appears in another deployment
  shape.
- **Two of the five live tests additionally prove a consumer root that is not a git checkout falls back to the
  canon checkout** (`custody_sweep_r9`, `fc_entry_r10`).
- **One of them (`governance_subset_conservative`) reaches canon through a tool default the census cannot see** —
  its body root defaulted to *the parent of canon*. That is the honest limit of a text census: a resolution
  hidden inside a tool's default is invisible to it, and only the live half can catch it.
- **The minimum of five live tests is asserted** (`live_n >= 5`), so a `FC_CON097_LIVE_TESTS` typo that ran one
  test would fail rather than pass thinly.

## Edge cases

- **A `test_*.sh` added later that spells `$ROOT/constitution`** is caught by the census at the next run.
- **An `ALLOW` row** must carry its reason; an unreasoned allow would be indistinguishable from an exemption
  granted to silence a real offender.
- **A census against an empty directory** returns zero hits and would look clean — which is why the control
  needle is mandatory and why the mutation runner's `D2 empty-scan-dir-is-blind` mutant must FAIL.
- **`FC_CON097_SCAN_DIR` pointed at the wrong tree** makes the census meaningless but still green; the live half
  is the compensating check, not a substitute.

## Related scripts

- `test_canon_root_rename_con097_mutations.sh` — the paired §1.1 mutants for this test (five code mutants plus
  two data mutants).
- `scripts/lib/constitution_layout.sh` — the layout logic the census enforces tests use instead of a name.
- `test_custody_sweep_r9_regression.sh`, `test_fc_entry_r10_regression.sh`,
  `test_governance_subset_conservative.sh` — three of the five live tests, each covering a different resolution
  shape.
