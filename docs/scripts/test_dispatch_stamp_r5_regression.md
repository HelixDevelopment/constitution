# test_dispatch_stamp_r5_regression.sh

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

`test_dispatch_stamp_r5_regression.sh` (1454 lines — the largest guard in the token-attribution family) is
the regression guard for a **LIVE PRODUCTION BUG** in `constitution/scripts/release_prefix.sh`'s
`_hrp_project_root()`, found by the independent Opus-xhigh review of 2026-10-03 (T048/US1 slice S8).

The defect was genuine cwd dependence in the *calling process*, reproducible two distinct ways, both
confirmed live before fixing per §11.4.199's exact-reproduction-sequence rule:

1. `constitution/` is itself a nested submodule with its own `.git`, so `git rev-parse --show-toplevel`
   from anywhere inside it returns the **submodule** toplevel (`.../constitution`). `.env`'s
   `HELIX_RELEASE_PREFIX` (`atmosphere`) is never found there and the prefix silently degrades to
   snake_case(`constitution`) → a three-letter ticket prefix of `CON`, never `ATM`.
2. From a directory with no git repository (e.g. `/tmp`), the old fallback computed only **one** level up
   from `release_prefix.sh`'s own directory, which for the deployed location
   `constitution/scripts/release_prefix.sh` resolves to `constitution/` — one level short of the real
   project root, yielding the same wrong `CON`.

Consequence: a correctly-tagged dispatch carrying a genuine `item=ATM-NNNN` token was **wrongly refused**
by GUARD mode (exit 2 instead of 0) and its EXTRACTION mode silently lost the attribution (empty instead of
the real id), purely because of the invoking process's cwd.

## Prerequisites

- `bash`, `python3`. No network.
- `release_prefix.sh` and `dispatch_stamp.sh` resolvable in the layout under test.
- Write access only to a scratch directory; the suite builds embedded and standalone layouts.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp_r5_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case agreed — the resolution is cwd-independent across embedded and standalone layouts. |
| `1` | One or more cases diverged, or setup failed (`mktemp -d`, tool not found at lines 159/183). |

The header documents "exit 1 = one or more cases diverged"; the file contains no `2`/`3`/`4` emission, so
it is narrower than the C-001 table.

## Internal behaviour

- **Both layouts are materialised and driven.** Embedded (canon inside a parent project) and standalone are
  separate scenarios, because defect (1) only appears when a superproject exists.
- **The cwd is varied deliberately** — inside the submodule, in `/tmp`, and in the consuming project root —
  since cwd is the variable the old implementation let leak into its answer.
- **Invalid-override shapes are asserted as warn-and-fall-through**, each with a named mutant. `N2` proves
  an *invalid* override still falls through to the next tier on **stdout**, with a WARNING and never a hard
  failure, for this non-critical path-resolution tool. `M1` proves a *readable-but-not-searchable* override
  takes the same warn-and-fall-through contract, explicitly "never the pre-M1-fix empty-stdout/exit-1
  crash". This is the suite's honest boundary: a resolution *warning* is the correct contract, and a hard
  failure here would itself be the regression.
- **Mutant ids are reused across codebases** (`M1`, `N2`, …) so they map onto the round-6 catalogue.

## Edge cases

- **A cwd with no git repository** is a first-class case, not an error path.
- **The prefix must be `ATM`** in the fixtures (from `.env`'s fixture `HELIX_RELEASE_PREFIX`), so a `CON`
  result is unambiguous evidence of the bug rather than a configuration difference.
- **Not covered:** the suite does not claim the resolution is correct for every possible deployment shape —
  it enumerates the ones that produced the live defect. A third shape could still regress silently.
- **UNCONFIRMED:** whether `git rev-parse --show-superproject-working-tree` is available on every supported
  git version is not asserted by this file (the fallback chain exists, but its version floor is untested).

## Related scripts

- `test_dispatch_stamp_r4_regression.sh` — the sibling round-4 guard for `_fc_default_item_prefix()`'s WIT
  fallback; adjacent finding, distinct code path.
- `release_prefix.sh` — the tool whose `_hrp_project_root()` this file guards.
- `test_dispatch_stamp_r6_mutations.sh` — mutates `release_prefix.sh`'s superproject tier and `.env`
  parsing, and runs this suite as the guard that must notice.
