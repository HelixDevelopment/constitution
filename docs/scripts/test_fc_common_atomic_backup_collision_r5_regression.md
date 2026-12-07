# test_fc_common_atomic_backup_collision_r5_regression.sh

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

T085 US2 Round 5 remediation regression, **Minor finding 1** (2026-10-02), for
`fc_common.atomic_backup_and_replace()`. The reviewer's finding, quoted in the header, is a compact catalogue of five
distinct data-safety defects in one function:

> "`atomic_backup_and_replace` treats 'file already exists' as 'hardlinks unsupported' and falls back to a copy. That
> copy **follows a symlink already sitting at the backup name and overwrites the symlink's target** (demonstrated with
> a frozen clock). It also **leaves an orphan backup** if a later step fails, **drops owner and xattrs**, and **does
> not fsync before the replace**."

The frozen clock matters: without pinning the counter/clock, the symlink at the predicted backup name is essentially
unreachable in a test, which is why this bug survived until a reviewer thought to freeze time.

The fix, as recorded: the backup path is created via **`O_CREAT|O_EXCL`** — never overwritten, never followed if a
symlink — and **retried with a freshly bumped counter** on a genuine collision; the new content is **fsync'd before
`os.replace()`** and the containing directory is **fsync'd after**; a failure after the backup was taken **removes the
now-unneeded backup**; and the original file's owner is **best-effort preserved**.

## Prerequisites

- `/bin/sh`, `python3`, `mktemp`.
- `lib/fc_common.py` importable — the suite does `sys.path.insert(0, "$FC/lib")` and `import fc_common`, then drives
  the **private** `_ATOMIC_BACKUP_COUNTER` to reach the collision deterministically. That is a white-box dependency: a
  rename of that module-level counter breaks the suite.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_fc_common_atomic_backup_collision_r5_regression.sh
```

No flags, no documented environment variables. Everything happens under a Python `tempfile.mkdtemp()`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held (`FAIL` count zero). |
| `1` | Any `FAIL` (`if [ "$FAIL" -gt 0 ]; then exit 1; fi`). |

Notes:

- This is a **unit-level** suite: it imports the library rather than invoking a CLI, so there is no tool verdict
  vocabulary to assert and no C-001 document. Only `0`/`1` exist, and `2`/`3`/`4` are unused.
- The equality that carries the finding is asserted on **file contents**, not on an exception type: the planted
  symlink's target (`victim.txt`, "must survive untouched") must still contain "victim content" after the call. A fix
  that raises instead of following would fail if it also refused to make the backup at all.
- The `backup` return value is checked, so a "refused" implementation that silently returns `None` is not accepted as
  a pass.

## Internal behaviour

- **Check 1 (the symlink clobber)** is engineered exactly: it sets `_ATOMIC_BACKUP_COUNTER = 500`, computes the
  **predicted** backup name from `int(time.time() * 1000)`, pid and counter+1, plants a **symlink** at that name
  pointing at a victim file, then resets the counter to `500` so the first real attempt collides with the plant. With
  a frozen clock the prediction is exact; the fix must detect the existing name (`O_EXCL`) and bump rather than open
  and follow.
- The remaining legs cover the other four defects: an **orphan backup** left behind when a later step fails must be
  removed; **owner** preservation is best-effort; and the **fsync** ordering (content before replace, directory after)
  is the durability half. The fsync legs are asserted structurally rather than by crash injection, so they cannot
  prove the ordering survives a power loss — an honest limit of any in-process test.
- A `PASS:`/`FAIL:` line is printed per check, with `PASS`/`FAIL` counters distinct from `fail`.
- Everything is written under `tempfile.mkdtemp()`; no repository file is touched.

## Edge cases

- **Depends on a private symbol.** `_ATOMIC_BACKUP_COUNTER` is underscore-prefixed; renaming it makes the fixture
  unable to reach the collision, and the suite would then be testing a no-collision path while still printing `PASS`.
  This is the file's main fragility.
- **Frozen clock by arithmetic, not by monkeypatching**: `int(time.time() * 1000)` is computed in the test and again
  inside the tool. If the two calls straddle a millisecond boundary, the prediction misses and the planted symlink is
  never hit — a rare, timing-dependent false pass.
- **`xattrs` are mentioned in the finding but the header does not claim they are preserved**, only the owner. Reading
  this as "xattrs fixed" would be wrong.
- **Not covered:** a power-loss or crash-during-replace scenario, and any concurrent writer to the same target.
- Shell `sh`, not `bash` — no `BASH_SOURCE`, so paths come from `dirname "$0"`.

## Related scripts

- `test_fc_common_red.sh` — the T007 RED test that declared `emit`/`body-hash`/`needle`/`determinism-check`; this file
  guards a helper that RED test named only in passing.
- `test_fc_common_run_gate_reaped_r5_regression.sh` — the sibling Round 5 regression for the process-group primitive.
- `scripts/fastcycle/lib/fc_common.py` — `atomic_backup_and_replace()` and `_ATOMIC_BACKUP_COUNTER`.
