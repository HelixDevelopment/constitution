# test_render_keys_concurrent_edit_r5_regression.sh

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

T085 US2 Round 5 remediation regression (**Minor finding 6**, 2026-10-02) for
`test_render_keys_red.sh`'s own `cleanup()` — a defect **in a test harness**, not in a product tool, which is
why it is worth its own file.

The finding, verbatim: *"render_keys window: R3-I3's snapshot-restore still overwrites any other track's edit
made between the snapshot and the restore."*

A test that snapshots fixture files and restores them on exit will silently **discard a concurrent edit** made
by another track during its own run window. The test passes, and someone else's work disappears.

## Prerequisites

- `sh`, `python3`.
- `test_render_keys_red.sh` (the parent whose `_rk_restore_or_warn()` is extracted) and
  `render_keys.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_render_keys_concurrent_edit_r5_regression.sh
```

Exit status is documented in the script's own `Usage:` line: **`Exit: 0 all checks held; 1 any FAIL.`**

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — explicit `if [ "$FAIL" -gt 0 ]; then exit 1; fi` then `exit 0`. |
| `1` | Any FAIL (six `exit 1` sites: setup failures and the verdict). |

Clean `0`/`1`; no `2`/`3`/`4`.

## Internal behaviour

- The fix is scoped to **two fixture directories only**: `rk_stale_key_caught/` and
  `rk_touched_identical/` — the ones the parent file's own Sections C3/C4 **never render a twin into** (they
  only run a read-only `render_keys.py check`). In those directories, any content change during the run window
  **can only be** a concurrent, external edit, so `cleanup()` now **refuses to restore** and loudly warns
  instead of overwriting.
- **Extraction rather than sourcing.** The file extracts and exercises `_rk_restore_or_warn()`'s logic
  directly, because sourcing it would require a full run of the parent RED test's heavy setup. The header
  states this trade-off and names what it relies on: the parent file's full run is its own already-passing
  regression coverage, so proving the function in isolation has a narrow, stated scope.
- Both branches are exercised: changed-during-window (refuse + warn) and unchanged (restore normally). A
  function that always refused would satisfy the first branch and break every normal run.

## Edge cases

- **Directories outside the two named ones.** There the parent *does* render twins, so a changed file may be
  the parent's own doing; refusing to restore there would be wrong. The narrow scope is deliberate, not an
  oversight — and it means the protection does not extend to C1/C2/C5-era directories.
- **A concurrent edit that happens to be byte-identical.** Undetectable by content; restored silently.
- **Warning visibility.** The refusal is a *loud warning*, not a failure — a run can therefore exit `0` while
  having skipped a restore. Read the output, not just the status.
- **Native `sh` only.** The parent is a `/bin/sh` script; the extraction inherits its portability constraints.

## Related scripts

- `docs/scripts/test_render_keys_red.md` — the parent suite whose `cleanup()`/`_rk_restore_or_warn()` this
  file guards; its Sections C3/C4 define the two protected directories.
- `docs/scripts/render_keys.md` — the tool under test.
- `docs/scripts/render_keys_ref.md` — the reference key implementation.
