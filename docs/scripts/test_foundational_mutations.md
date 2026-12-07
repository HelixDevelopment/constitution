# test_foundational_mutations.sh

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

T013 paired §1.1 mutations for the fastcycle foundation: proves that T007 / T009 / T011 are **load-bearing**. Each
mutation neuters **one decision** in a scratch **copy** of the tree, and the paired test must flip to FAIL.

Three properties make this stronger than the usual mutation sweep:

1. **A control per distinct test file.** The unmutated copy must PASS each owning test first — one control run per
   *distinct* test file, not one per mutation (a control per mutation would triple the cost for the same evidence).
2. **The mutation must actually change the file** (`cmp`). A `sed` that matched nothing cannot later read as
   "caught" (§11.4.273 — an instrument that silently matched nothing returns the same quiet as a clean tree).
3. **An EXPECTED-MARKER per `mut()` call.** A mutated run's non-zero exit alone is **not** sufficient (round-11
   remediation, MINOR-6). Every mutation names a **literal fixed string** that must appear in **that check's own**
   `FAIL`/`NOT ok` output line, so a mutation counts as caught only when the run failed **for the specific reason it
   targets** — never merely "something, somewhere, exited non-zero", which is indistinguishable from an unrelated
   flake or a transient host-load failure.

A `FAIL[N]:` / `PASS[N]:` numbered-check prefix is first normalised to a bare `FAIL:` / `PASS:` one, so **no marker
ever has to encode a check's own shiftable numeric index** — otherwise every inserted check would invalidate every
earlier marker.

## Prerequisites

- `bash`, `git`, `cmp`, `mktemp`.
- `lib/host_guard.sh` for the parallel bound (**falls back to serial** if the guard cannot answer).
- Runtime: 6 controls + 15 mutated runs, run in **parallel on separate tree copies** bounded by
  `lib/host_guard.sh` (§12.6 / §12.12).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_foundational_mutations.sh &

# stop at the first failure in the harness test itself
FC_TEST_FAILFAST=1 bash scripts/fastcycle/tests/test_foundational_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Control green **and** every mutation caught; `PASS foundational mutations (N/N)`. |
| `1` | A control or a mutation check failed; `FAILED: $fails`. |
| `2` | `HUP` / `INT` / `TERM` received — `trap 'cleanup; exit 2' HUP INT TERM`. |

**`2` is a signal-received code here, not C-001's usage/config code.** An interrupted run is therefore
indistinguishable by status from a config error; a caller must read stderr/`cleanup` output. This is a real
divergence from C-001 and is worth fixing at the caller level at least (a distinct code, or `128+N`, would be
unambiguous).

## Internal behaviour

- **Safety (§11.4.84):** mutates only `mktemp` copies; the real tree is never touched.
- Mutated runs of the harness test use `FC_TEST_FAILFAST=1` — stop at the first failure — because a **caught**
  mutation needs only one, and running the whole suite after the first failure only costs wall-clock.
- The parallelisation is bounded by `lib/host_guard.sh` (§12.6 memory ceiling, §12.12 thread headroom), with a
  **serial fallback** when the guard cannot answer. The fallback is deliberate: an *unanswerable* guard should cost
  time, not correctness (§11.4.201(4) conservative-safe default).
- Each mutation job's outcome is recorded; a job that dies leaves `FAIL $name: no result recorded (mutation job
  died: [...])` rather than an absent check. An absent check is the failure mode where a sweep reports `N/N` while
  having run `N-1` mutations.
- This file is also the **unit under test** for three sibling extract-and-source suites (`kill_tree`,
  `descendants`, and the `kill_tree` root guard), which `sed`-extract its own `kill_tree()` / `descendants()`
  functions and prove each guard in isolation. That is why the function bodies must keep their exact shape: the
  extraction is anchored on `^kill_tree() {` / `^descendants() {` and on a **standalone closing brace**.

## Edge cases

- **The EXPECTED-MARKER discipline is what makes `MINOR-6` closed**, and it is also the file's main coupling: a
  reworded failure message breaks its marker and reports the mutation as "not caught for the right reason". That is
  intentional (a silent marker change would hollow out the whole sweep), but it means message edits ripple here.
- Class `2` is overloaded between "signal received" and "usage/config" in C-001 terms — see the table.
- The 15 mutated runs are independent jobs, so a host under memory pressure slows the sweep rather than corrupting
  it; a `host_guard` refusal falls back to serial and the sweep still completes.
- `FC_TEST_FAILFAST=1` is scoped to the **harness** test's mutated runs. Setting it globally changes the sweep's
  cost profile without changing its verdicts — but it also changes *which* failure is recorded first, so marker
  attribution follows the first failure only.

## Related scripts

- `scripts/fastcycle/tests/test_foundational_mutations_kill_tree.sh` — M7/M11: `kill_tree()`'s own `pid <= 1` guard
  at the TERM and KILL stages, with `descendants()` stubbed out.
- `scripts/fastcycle/tests/test_foundational_mutations_descendants_filter.sh` — M8: `descendants()`'s
  closure-membership filter, with `kill_tree()` never involved.
- `scripts/fastcycle/tests/test_foundational_mutations_killtree_root_guard.sh` — the ROOT-argument guard chain,
  driven with root `1`, `0` and `-1`.
- `scripts/fastcycle/lib/host_guard.sh` — the parallel bound and its serial fallback.
- `scripts/fastcycle/tests/test_run_all.sh` — D6, whose roots come from `jobs -rp` and therefore never exercise the
  `0/1` boundary the root guard is for.
