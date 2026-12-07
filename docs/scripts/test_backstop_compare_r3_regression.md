# test_backstop_compare_r3_regression.sh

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

`test_backstop_compare_r3_regression.sh` is the T085 US2 Round 3 remediation regression for finding **R3-B3**
(BLOCKING, device-independent, host-filesystem-only, 2026-10-02). It proves that
`backstop_compare.py`'s `--apply --map` path (`apply_force_full()`) no longer **silently destroys its own
pre-op backup**, against scratch corpora it constructs itself — never any real project file.

The root cause is a genuine cross-codebase miss, and the header is blunt about it. Round 2 fixed the *identical*
hardlink-then-truncate-in-place bug in `batch_bisect.py`'s `wip-caps --apply` (B-R2-5) but never searched the
rest of the codebase for the same pattern. `backstop_compare.py`'s `apply_force_full()` — edited in that very
remediation, so in-pack scope — had the **un-fixed sibling**: `os.link(map_path, backup_path)` followed by
`open(map_path, "w")` on the **same inode**, silently overwriting the "backup" with the post-write content.
Reproduced live before the fix (§11.4.199): the map and its `.bak-*` shared one inode, and the "backup" already
held `force_full:true` — the pre-op bytes were gone.

## Prerequisites

- POSIX `sh`, `python3`. Filesystem-specific behaviour: a filesystem supporting **hardlinks** (the bug is
  inode-sharing, so a filesystem that copies instead would hide it).
- `gates/lib/backstop_compare.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_backstop_compare_r3_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The backup survived with its pre-op bytes on every asserted path. |
| `1` | A regression assertion failed, or setup failed (lines 49 and 237). |

Only `0`/`1`. Note the many integers in the file that are *assertions about the tool* (e.g. `A1: expected exit 1
(drift found), got $A1_RC` at line 105) — those are the tool's codes, not this harness's.

## Internal behaviour

- **The oracle is byte-equality of the backup against the pre-op content**, not "a `.bak-*` file exists". The
  pre-fix code *did* create a backup file; it just wrote the wrong bytes into it, so existence was never the
  failing assertion.
- **The fix routes both call sites through one mechanism** — `apply_force_full()` here and
  `batch_bisect.py`'s `cmd_wip_caps()` (guarded by `test_batch_bisect_r2_regression.sh` Sections D5–D9). This
  file therefore guards one half of a two-site fix; neither file alone proves both sites.
- **Scratch corpora only**, so a real project's affected-set map is never touched by the suite.
- **§11.4.199 discipline**: the defect was reproduced live (same inode, backup holding post-write content)
  before the fix, so the regression assertion is anchored to observed behaviour, not to a hypothesis about it.

## Edge cases

- **The defect only affects the `--apply --map` write path.** A read-only `compare` run cannot manifest it, so a
  suite that only ever compares would report green on the broken tool.
- **A filesystem without hardlink support** (or a copy-based implementation) would make the bug vanish; the
  test is not designed to be portable evidence of the bug class, only of this fix.
- **An unreadable/partial backup** counts as a failure — `UNCONFIRMED:` whether the assertions distinguish
  "backup missing" from "backup present with wrong bytes" in the output text.
- **Not covered:** the classification-side exit codes (`4`/`2`/`0`), which
  `test_backstop_compare_exit_codes_r2_regression.sh` owns.

## Related scripts

- `test_backstop_compare_exit_codes_r2_regression.sh` — the round-2 exit-code contract rows for the same tool.
- `test_batch_bisect_r2_regression.sh` — Sections D5–D9 guard the *other* call site of the same fix (B-R2-5).
- `gates/lib/backstop_compare.py` — the tool under test, specifically `apply_force_full()`.
