# check_mutation_anchors.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:31:00Z |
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

`check_mutation_anchors.py` is a **static anchor-drift census** of the fastcycle paired-mutation suites: it
applies every anchor pair of every mutant, in order, to the files under test **in memory**, and fails on the
first drift instead of at the end of a long run.

It exists because two mutation anchors had drifted from the code they mutate (R5-F2c in
`test_fastcycle_r6_mutations.sh`; mutation B of `test_baseline_replay_worktree_cleanup.sh`). The runners *do*
refuse a drifted anchor — but only when they **reach** that mutant, which for the r6 runner is up to ~1.5 hours
into the run. This census does the same check in about a second.

## Prerequisites

- `python3`, and the two suite files present.
- The r6 suite's embedded Python must define `MUTS` / `EQUIVS` / `CONTROLS` before `def replica():` — the census
  reads up to that marker and executes only the definitions, running nothing.

## Usage examples

```bash
python3 scripts/fastcycle/tests/check_mutation_anchors.py
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every anchor pair still applies cleanly to the file it mutates. |
| `1` | At least one anchor drifted — the `old` text is no longer present, so the mutation would silently be a no-op. |
| `2` | `BLIND` — a required `MUTS` pair could not be found, so the census could not inspect the instrument. |

**Exit `2` is the row that keeps this honest:** a census that cannot find its own input must never report a clean
zero. An anchor-drift checker that passes because it parsed nothing is the exact false-null §11.4.201(6) warns
about, and the `2` row is what makes "0 drifts" a measurement rather than silence.

## Internal behaviour

- **It applies anchors in the runners' own order**, so it reproduces precisely what the runners would do — not a
  reimplementation with its own traversal.
- **It decodes bash `$'...'` escapes** for the baseline-replay suite's `mk_mutant NAME (rel $'old' $'new')` calls,
  because those payloads use escape sequences a naive reader would mismatch.
- **Nothing is executed** beyond the `MUTS`/`EQUIVS`/`CONTROLS` definitions themselves, so the census is safe to
  run anywhere and cannot have side effects on a tree.
- Drift is detected by the *absence of the old text*, which is exactly the condition that makes a mutation a
  silent no-op — the dangerous case, since the mutant then "passes" by not mutating anything.

## Edge cases

- **A whitespace-only change in the code under test** counts as drift: the anchor is byte-exact, and a reindent
  genuinely breaks the mutant.
- **A mutant whose old text legitimately appears twice** is ambiguous; the census reports it rather than guessing
  which occurrence to mutate.
- **The r6 suite refactored before `def replica():`** so the definitions live elsewhere breaks the parse → `2`,
  not a false clean.
- **New suites added later** are not covered until this file learns to read them; coverage is a closed list, not a
  directory scan.

## Related scripts

- `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh` — one of the two suites censused.
- `scripts/fastcycle/tests/test_baseline_replay_worktree_cleanup.sh` — the other.
- `scripts/fastcycle/gates/gate_audit.py` — proves that a mutation actually makes a gate FAIL, the companion
  question to "does the anchor still apply".
