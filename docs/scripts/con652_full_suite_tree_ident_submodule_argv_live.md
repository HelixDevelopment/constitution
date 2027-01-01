# con652_full_suite_tree_ident_submodule_argv_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The LIVE regression guard for CON-652: `tree_ident` in `scripts/full_suite/run_full_suite.py` passed the `git submodule foreach` command as two argv entries, so every checkout with an initialised submodule read `dirty=unknown` (PARTIAL-DIRTY-TREE, never a §11.4.40 retest). The guard builds a throwaway repository with one initialised submodule, loads the artifact as a real python3 module and calls `tree_ident`; the fix (`1ea5e59c`) makes it read `dirty=clean`.

Layer (§11.4.226(1)): a `Bug` whose defect is a real engine's reading of a real git checkout, recorded at `runtime` class (§11.4.289(D)).

## Prerequisites

- `bash`, `git`, `python3` (3.9+), `mktemp`, `sha256sum`, `scripts/lib/safe_rm.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con652_full_suite_tree_ident_submodule_argv_live.sh

# grade the pre-fix blob (the RED direction)
git show 1ea5e59c^:scripts/full_suite/run_full_suite.py > /tmp/pre_artifact
bash scripts/custody/guards/con652_full_suite_tree_ident_submodule_argv_live.sh --artifact /tmp/pre_artifact

# observe the pair without writing anything (the recorded run omits --check)
bash scripts/custody/record_custody_pairs.sh --check --item CON-652 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-652 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact defines no `tree_ident` → `E0` fails.
- The fixture has no initialised submodule → `N0` fails (the foreach body would not run).
- The engine never reports an untracked file as dirty → `N1` fails; `clean` would mean nothing.
- Two observations disagree → `N2` fails.

## Internal behaviour

1. Build `lib` and `root` repositories under a mktemp station and add `lib` as a submodule.
2. Control `N0`: exactly one initialised submodule.
3. Call `tree_ident` of the artifact and require `clean` with no dirty path (`A0`).
4. Repeat (`N2`), then add an untracked file and require a dirty reading (`N1`).
5. Remove the station through `safe_rm_rf`.

## Related scripts

- `scripts/full_suite/run_full_suite.py` — the subject.
- `tests/test_full_suite_tree_ident_submodules.sh` — the item's own regression test.
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.
- `scripts/custody/guards/lib/guard_paths.sh` — the shared repository resolver.

## Last verified

2027-01-01 — the current engine `VERDICT: PASS (5 assertions)`; the pre-fix blob `1ea5e59c^` reads `unknown` and fails `A0` and `N1`; observed through the live target at class `runtime`.
