# test_foundational_mutations_descendants_filter.sh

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

Proves that `descendants()`'s **closure-membership filter** — the trailing
`&& q ~ /^[0-9]+$/ && q + 0 > 1` clause — is load-bearing **directly**, i.e. **without going through `kill_tree()`
at all**.

Why that separation exists: `kill_tree()` has its **own** independent `-gt 1` guard. With the closure-membership
filter removed, `descendants()` puts `pid 1` back into its output, but `kill_tree()`'s own check still correctly
refuses to signal it — so a **combined** test cannot tell the two guards apart, and a regression in **either** one
alone goes uncaught. Measured directly: the pre-split combined test **still passed with this exact filter
stripped**.

The hazard the filter fixes is concrete: a poisoned fake `ps` line for `pid 1` — a universal host ancestor —
ballooned the transitive closure to **~905 of the host's ~907 real processes**, causing real, host-wide
`SIGTERM`/`SIGKILL` traffic on every run of the r8b `D6` case before the fix. This is the §11.4.263 signal-safety
class reached through a *wrong closure* rather than a wrong pid check.

## Prerequisites

- `bash`, `sed`, `awk`, `mktemp`.
- A readable `/proc/sys/kernel/pid_max` (see the SKIP below).
- `test_foundational_mutations.sh` present in the same directory — it is the **unit under test** this file
  extracts from.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_foundational_mutations_descendants_filter.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions hold — **or** the run was SKIPPED because `pid_max` was unreadable (see below). |
| `1` | An assertion failed (`failx`), or the extraction needle failed / pulled in the wrong function, or the unit file is missing. |
| `2` | `mktemp -d` failed. |

**Two defects to be aware of.** First, `SKIP pid_max_unreadable; exit 0` reports a **SKIP as a PASS** — the run
asserted nothing, yet the status is the success code. This contradicts both the repo's own `exit 77`
(`reason=topology_unsupported`) convention used elsewhere in `scripts/fastcycle/tests/`, and C-001's spirit that a
non-verdict must never look like a verdict. Second, `1` is overloaded between "assertion failed" and "extraction
infrastructure failed" — a broken `sed` range and a genuine guard regression are indistinguishable by status.

`FC_TEST_FAILFAST` changes the failure path: when set, `failx()` exits `1` immediately instead of recording and
continuing.

## Internal behaviour

- **Extraction is surgical**: `sed` takes `descendants()` from its own opening line up to but **excluding** the next
  function's opening line. `descendants()` has no standalone closing brace — its body ends inline on the same
  source line as the closing quote of the `awk` program — which is why the range is function-to-function rather
  than brace-anchored.
- Three guards on the extraction itself, because a silent mis-extraction is the failure mode: the output must be
  non-empty (`needle failed, 11.4.273`), must contain `^descendants() {`, and must **not** contain
  `^kill_tree() {` (`range mismatch`). The third check is the one that keeps this file independent of the sibling.
- A **shim `ps`** fabricates a fixture where pid `"1"` is a child of a real fake root `RP` — the same fixture shape
  the original combined test used — and fully shadows the real `ps` regardless of the arguments `descendants()`
  passes it.
- `descendants()` is then called directly and two assertions are made: `"1"` is **absent** from its output, and
  `RP` is **present**. The second is the **control needle** — `RP` is included by design (the closure always
  contains its own seed), so if `RP` is missing the fixture did not exercise the closure at all and the first
  assertion would be vacuous.
- **Safety (§11.4.263, §11.4.273):** the fake root `RP` is `kernel.pid_max + 303`, so it can never name a real
  process, and the real `ps -eo pid=,ppid=` output is never consulted.

## Edge cases

- The `pid_max` SKIP exits **`0`** — a run that asserts nothing is indistinguishable from a green run. See the exit
  table; this is the file's most consequential weakness.
- The extraction is anchored on the **exact text** `^descendants() {` and on the *next* function's opening line
  coming immediately after. Reordering the functions in `test_foundational_mutations.sh`, or adding a helper
  between them, changes the extracted range and this file fails with `range mismatch` rather than testing the wrong
  thing — the safe direction, but it means this suite constrains the unit's layout.
- The fixture proves `descendants()` filters `pid 1` **given this `ps` output**. It does not prove the real `ps`
  parsing handles other pathological shapes (a cycle, a self-parented line, a non-numeric field); the closure's
  termination properties are a different question this file does not ask.
- The ~905-of-907 measurement is a **recorded host observation**, not a threshold asserted here.

## Related scripts

- `scripts/fastcycle/tests/test_foundational_mutations.sh` — the unit under test; supplies `descendants()`.
- `scripts/fastcycle/tests/test_foundational_mutations_kill_tree.sh` — the sibling that pins `kill_tree()`'s own
  guard with `descendants()` stubbed out.
- `scripts/fastcycle/tests/test_foundational_mutations_killtree_root_guard.sh` — the sibling that pins
  `kill_tree()`'s ROOT-argument guard chain.
- `scripts/fastcycle/tests/test_run_all.sh` — `D6`, the case whose `jobs -rp` roots never reach the `0/1` boundary.
