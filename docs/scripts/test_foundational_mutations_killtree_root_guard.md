# test_foundational_mutations_killtree_root_guard.sh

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

Pins `kill_tree()`'s **OWN ROOT-argument guard chain** — the `case`-based numeric check
(`case $r in ''|*[!0-9]*) return 0 ;; esac`) **and** the `[ "$r" -gt 1 ] || return 0` line right after it —
**directly**, by calling `kill_tree()` with the **ROOT (`$1`) itself** set to a pathological value (`1`, `0`, `-1`),
never merely as one of the **descendant** pids it later iterates over.

The gap this closes is precise. `test_foundational_mutations_kill_tree.sh` pins the **per-descendant** `[ "$p" -gt 1
]` guard inside `kill_tree`'s two loops (`M7`/`M11`) by calling `kill_tree` with a real fake ROOT (always `> 1`) and
stubbing `descendants()` to hand back `1`/`0`/`-1`/`RP` as candidate **descendants** — but it **never** calls
`kill_tree` with `root=1`, `root=0` or `root=-1` itself, so it cannot see a regression in the guard that decides
whether `kill_tree` does **anything at all** for a pathological caller-supplied root.

**Root cause reproduced (T014 round-11, IMPORTANT-3):** weakening `[ "$r" -gt 1 ] || return 0` to
`[ "$r" -gt 0 ] || return 0` **survives** both `test_foundational_mutations_kill_tree.sh` and
`test_foundational_mutations_descendants_filter.sh` undetected, because neither ever drives `kill_tree`'s own root
argument through the `0/1` boundary this guard exists to enforce. `D6` in `test_run_all.sh` cannot catch it either:
the roots it supplies come from `jobs -rp`, which in practice is **always `> 1`** (a live PID is never below the
shell's own PGID), so it never exercises the boundary the guard is *for*.

## Prerequisites

- `bash`, `sed`, `mktemp`.
- A readable `/proc/sys/kernel/pid_max`.
- `test_foundational_mutations.sh` in the same directory — the unit under test.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_foundational_mutations_killtree_root_guard.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions hold — **or** the run was SKIPPED because `pid_max` was unreadable. |
| `1` | An assertion failed, the extraction needle failed, the wrong function was extracted, or the unit file is missing. |
| `2` | `mktemp -d` failed. |

**The SKIP path is again `SKIP pid_max_unreadable; exit 0`** — a SKIP reported as a PASS, diverging from the repo's
`exit 77` (`reason=topology_unsupported`) convention. `FC_TEST_FAILFAST` makes `failx()` exit `1` immediately
instead of recording and continuing.

## Internal behaviour

- **Extraction**: `sed` takes **only** `kill_tree()`'s body, anchored on its own **standalone closing brace** — the
  same range the sibling `kill_tree` suite uses.
- Two extraction guards: `^kill_tree() {` must be present, and `^descendants() {` must **not** be
  (`range mismatch -- would defeat the stub`).
- A **stand-in `descendants()`** unconditionally returns a **single** real fake descendant candidate `RP` regardless
  of the root it was called with. That is the observability trick: **if a broken root guard ever let `kill_tree`
  proceed past it**, the stub would hand back `RP` and a **logged, never-sent** `kill.log` entry for `RP` would
  appear. The regression becomes directly observable instead of silently doing nothing.
- `check_root` is then called with **`1`**, **`0`** and **`-1`**, and each asserts **zero kill invocations** occur.
  `1` is the exact value the weakened `-gt 0` guard admits and the correct `-gt 1` guard blocks, so the `1` case is
  the one that would have caught `IMPORTANT-3`.
- **Safety:** signals are logged, never sent (§11.4.263); the fake pid `RP` is `kernel.pid_max + 303`, so it can
  never name a real process.

## Edge cases

- `check_root -1` passes a **negative** root. That is exactly the point — the `case` guard rejects non-numeric text
  but `-1` is *numerically* parseable, so the `-gt 1` comparison is what has to reject it. A guard that only did
  `case` matching would pass `-1` through.
- The SKIP-on-`pid_max` path exits `0`; a host without `/proc/sys/kernel/pid_max` gets a green run that proved
  nothing.
- The extraction assumes `kill_tree()` keeps a **standalone closing brace**; a refactor onto a one-line body breaks
  the `sed` range and fails at extraction rather than at the guard.
- The file proves the root guard rejects `1`/`0`/`-1` **given a stub that always returns a valid descendant**. It
  does not prove the guard's behaviour for an arbitrary huge root, nor that `descendants()` itself is safe — the
  latter is the sibling filter suite.
- No positive case (a real `> 1` root that *does* signal) is asserted here, because that is `kill_tree.sh`'s job;
  this file's contract is "zero kills for pathological roots" only.

## Related scripts

- `scripts/fastcycle/tests/test_foundational_mutations.sh` — the unit under test; supplies `kill_tree()`.
- `scripts/fastcycle/tests/test_foundational_mutations_kill_tree.sh` — pins the **per-descendant** guard (`M7`/`M11`)
  and the positive signalling case this file deliberately omits.
- `scripts/fastcycle/tests/test_foundational_mutations_descendants_filter.sh` — pins `descendants()`'s closure
  filter.
- `scripts/fastcycle/tests/test_run_all.sh` — `D6`, whose `jobs -rp` roots never exercise the `0/1` boundary.
