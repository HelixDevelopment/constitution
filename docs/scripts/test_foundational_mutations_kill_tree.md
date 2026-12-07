# test_foundational_mutations_kill_tree.sh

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

Pins `kill_tree()`'s **own** `pid <= 1` guard at **both** the TERM stage and the KILL stage, **independently** of
whatever `descendants()` itself would or would not filter. That independent coverage is the sibling
`test_foundational_mutations_descendants_filter.sh`, which exercises `descendants()` directly with no involvement of
`kill_tree()` (§11.4.115(F), §11.4.201).

This file **used to** extract `descendants()` **and** `kill_tree()` together and drive them through a `ps` fixture.
That made it a *combined* test of the two functions' cooperating behaviour, and each function's own guard silently
masked a regression in the **other** one: once `descendants()` started filtering `pid <= 1` out of its own output —
fixing a real, host-wide hazard where a poisoned fake `ps` line for `pid 1`, a universal host ancestor, ballooned
the transitive closure to **~905 of the host's ~907 real processes** — `pid 1` never reached `kill_tree()`'s guard
through the combined fixture at all. So a mutation that weakens `kill_tree()`'s **own** `-gt 1` check (`M7`) stopped
being caught here, even though the mutated line never runs correctly on its own. Measured: the mutation's own
driver fixture kept passing with the weakened guard once the closure fix landed.

## Prerequisites

- `bash`, `sed`, `awk`, `mktemp`.
- A readable `/proc/sys/kernel/pid_max`.
- `test_foundational_mutations.sh` in the same directory — the unit under test.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_foundational_mutations_kill_tree.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions hold — **or** the run was SKIPPED because `pid_max` was unreadable. |
| `1` | An assertion failed, the extraction needle failed, the wrong function was extracted, or the unit file is missing. |
| `2` | `mktemp -d` failed. |

**The SKIP path is `SKIP pid_max_unreadable; exit 0`** — a run that asserts nothing returns the **success** code.
That is a real defect worth fixing: it diverges from the repo's own `exit 77` (`reason=topology_unsupported`) SKIP
convention and makes an unverified guard look verified. `FC_TEST_FAILFAST` switches `failx()` from
record-and-continue to exit `1` immediately.

## Internal behaviour

- **Extraction**: `sed` takes **only** `kill_tree()`'s body, anchored on its own **standalone closing brace**. The
  range is deliberately robust to the `M7` sed mutation itself, which only edits an **interior comparison**, never a
  brace line — so the mutant is still extractable and the suite can judge it.
- Two extraction guards: `^kill_tree() {` must be present, and `^descendants() {` must **not** be (`range mismatch
  -- would defeat the stub`). The second is what keeps the file independent.
- A **stand-in `descendants()`** unconditionally prints four fixed candidates — `"1"`, `"0"`, `"-1"` and a real fake
  pid `RP` — bypassing **any** closure-membership filtering. This is the whole point: `kill_tree()`'s guard checks
  are exercised no matter what the real `descendants()` does or does not filter.
- A **log-only `kill` shim** is sourced ahead of the extracted `kill_tree()` in the **same** shell
  (`bash -c '. shim; . funcs; kill_tree ...'`), so `kill_tree` resolves `kill` to the shim. It never sends a real
  signal (§11.4.263, §11.4.273).
- The assertions inspect `$tmp/kill.log` for `-s TERM $RP` and `-s KILL $RP` — so the guard is proven to block
  `1`/`0`/`-1` **while still signalling the legitimate candidate**. A guard that blocked everything would fail the
  positive half.
- **Safety:** the fake root/descendant value `RP` is `kernel.pid_max + 303`, so it can never name a real process
  even if the log-only `kill` shim were bypassed by accident.

## Edge cases

- The SKIP-on-`pid_max` path exits **`0`**, so a host without a readable `pid_max` yields a green run that proved
  nothing.
- The whole technique depends on sourcing the shim **before** the extracted functions in the **same** shell. Running
  the extracted function in a separate `bash -c` without the shim would send real signals to `pid 1`, `0` and `-1` —
  the exact §11.4.263 catastrophe the file's structure exists to avoid.
- The extraction constrains the unit's text: `kill_tree()` must keep a **standalone closing brace** line and must
  not be reordered relative to `descendants()`. A refactor that changes either makes this suite fail at extraction
  rather than at the guard — a safe direction, but a coupling worth knowing.
- This file proves the **per-descendant** guard inside `kill_tree()`'s two loops. It does **not** drive
  `kill_tree()`'s **ROOT** argument through the `0/1` boundary — that is the separate
  `test_foundational_mutations_killtree_root_guard.sh`, and the header is explicit that neither this file nor the
  descendants filter nor `D6` can catch a `-gt 1` → `-gt 0` weakening.

## Related scripts

- `scripts/fastcycle/tests/test_foundational_mutations.sh` — the unit under test; supplies `kill_tree()`.
- `scripts/fastcycle/tests/test_foundational_mutations_descendants_filter.sh` — the sibling proving
  `descendants()`'s closure filter independently.
- `scripts/fastcycle/tests/test_foundational_mutations_killtree_root_guard.sh` — the ROOT-argument guard chain,
  which this file does not reach.
- `scripts/fastcycle/tests/test_run_all.sh` — `D6`, whose `jobs -rp` roots are always `> 1` in practice.
