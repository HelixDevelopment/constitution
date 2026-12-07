# test_batch_bisect_r2_regression.sh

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

`test_batch_bisect_r2_regression.sh` is the T085 US2 Round 2 remediation regression for three fixes
(B-R2-5, B-R2-5(a), and the gate-timeout Minor, 2026-09-30), all in
`constitution/scripts/fastcycle/gates/batch_bisect.py`. It proves them against scratch corpora this file
constructs itself — never the real batch-bisect fixture tree's on-disk config.

| Finding | Defect | Fix |
| --- | --- | --- |
| **B-R2-5** | `wip-caps --apply`'s `.bak` hardlink backup was silently overwritten by the new content — the pre-fix `os.link()` + `open(path, "w")` pair shared **one inode** | backup and write are separated |
| **B-R2-5(a)** | `target_file` in a `batch.json` change could **escape the disposable tree** via an absolute path or a `..`-escaping relative one | containment check |
| **MINOR** | a hung `--gate` invocation blocked `run` forever | bounded gate invocation |

## Prerequisites

- POSIX `sh`, `python3`, `mktemp -d`.
- `gates/batch_bisect.py`.
- A filesystem with hardlink support — the B-R2-5 bug is inode sharing, so a copy-based filesystem would hide
  it.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_batch_bisect_r2_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `== Summary: ok $PASS / NOT ok $FAIL ==` with `FAIL == 0` |
| `1` | `FAIL > 0` |

Only `0`/`1`. §11.4.199 discipline applies to every scenario: each is a **real invocation of the real tool**,
never a synthetic stand-in.

## Internal behaviour

- **B-R2-5's oracle is byte-equality of the backup against the pre-op content**, not the existence of a `.bak`
  file. The broken code did create a backup file; it wrote the wrong bytes into it, so an existence check would
  have passed on the defect.
- **B-R2-5(a) is a path-escape test in both directions** — an absolute `target_file` and a `..`-escaping relative
  one. This is the §11.4.287-adjacent hazard: a batch descriptor is untrusted input that can name any path, and
  the disposable tree is the only thing that should be writable.
- **The timeout Minor is verified by driving a genuinely hung `--gate`**, so the fix is measured against the
  behaviour it removes rather than against a declared timeout value.
- **Sections D5–D9 are the other half of the R3-B3 fix**: the identical hardlink-then-truncate bug existed in
  `backstop_compare.py`'s `apply_force_full()` and was only found in round 3 after round 2 fixed this copy of it.
  `test_backstop_compare_r3_regression.sh` guards that sibling; neither file alone proves both sites.
- **`set -u`** is on, so an unset variable in a fixture path aborts rather than silently comparing two empty
  strings.

## Edge cases

- **A `target_file` naming a path inside the tree but via a symlink** is not described by the header;
  `UNCONFIRMED:` whether symlink resolution is part of the containment check.
- **A gate that exits non-zero quickly** is a normal result, not a timeout — the timeout case needs a genuine
  hang.
- **A filesystem without hardlinks** makes B-R2-5 unobservable.
- **Not covered:** the process-group/setsid reaping of detached grandchildren (rounds 3 and 5), and the
  bisection semantics themselves (the `_red` file).

## Related scripts

- `test_backstop_compare_r3_regression.sh` — the R3-B3 guard for the same bug pattern's other call site.
- `test_batch_bisect_r3_regression.sh`, `test_batch_bisect_r5_regression.sh` — the detached-grandchild
  regressions (process group, then cgroup scope).
- `test_batch_bisect_red.sh` — the T056 baseline.
