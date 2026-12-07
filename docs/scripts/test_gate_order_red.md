# test_gate_order_red.sh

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

T054 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C04; SC-002) for **fail-fast
ordering** in `constitution/scripts/fastcycle/gates/gate_runner.sh`.

It proves, **before** the T070 implementation exists, that:

- **(A)** the tool is genuinely absent today — control needle: **measured, not assumed** (§11.4.6). Note that
  `gate_runner.sh` is **also** the target of the sibling task T-C05 / T055 (bounded sharding); this file tests
  **only** the T-C04 ordering half (AS-013), **never** the sharding half.
- **(B)** once T070 lands, invoking the real tool with `--order history-cost` against a toy **4-gate corpus** whose
  historical `fail_rate` / `mean_cost` (from `fixtures/gate_order/_shared/history/prebuild_sections.tsv`, the **real
  T-A01 TSV schema**, not an invented one) ranks a **planted failing gate declared LAST in section order** as the
  **highest-ranked** gate produces the outcome the task text literally states: *"a planted failing gate placed last
  in section order is reported first"* and *"the final verdict set is identical with and without ordering"*
  (`tasks.md` T054; contract AS-013).

The two clauses are deliberately paired. Ordering alone is easy to satisfy by reordering gates and changing nothing
else; the second clause makes reordering a **verdict-neutral** transformation, which is the property that matters —
a fail-fast order that also changes the verdict set is a behaviour change disguised as a scheduling change.

## Prerequisites

- A POSIX `sh` (the file is `#!/bin/sh`).
- `python3`.
- `fixtures/gate_order/` — the 4-gate toy corpus and `_shared/history/prebuild_sections.tsv`.
- Contract `specs/004-fast-dev-cycles/contracts/affected-set-and-verdict-cache.md` **AS-013** for the ordering
  clause. **AS-014** (parallel sharding) is explicitly **out of scope** here and is covered by
  `test_gate_shard_red.sh` (T055).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_gate_order_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every section held. |
| `1` | At least one section failed. |

Only two codes. There is **no `2`** — the file does not guard its scratch directory with a `mktemp` failure branch,
so an unusable `TMPDIR` surfaces through the failing section rather than as a distinct config code. There is **no `3`
and no `4`**, so this file cannot self-report an unsound measurement or BLIND; an absent corpus is simply a failing
assertion.

## Internal behaviour

- **Section A measures absence** rather than assuming it, which is what keeps the RED test from silently becoming a
  no-op the moment the tool lands: the assertion is "the tool is not there", and it must be **observed** to be true
  each run.
- **The corpus is a real schema**: `prebuild_sections.tsv` is the T-A01 TSV shape the live pre-build writes, so
  `--order history-cost` is exercised against the columns it will really see, not a bespoke fixture format.
- The planted failing gate is declared **last in section order** but has the **highest** historical cost/`fail_rate`
  ranking — so "reported first" can only be explained by the ordering rule, never by the declaration order.
- The second clause compares the **verdict set** with and without ordering. That comparison is the anti-regression
  half: it pins ordering as a **permutation** of execution, not a change to what is executed.

## Edge cases

- The two target tasks share one file (`gate_runner.sh`), which is the file's biggest structural hazard: a change
  intended for sharding can be read as a T-C04 regression and vice versa. The header's explicit scope boundary
  (AS-013 here, AS-014 elsewhere) is the only thing keeping the two suites' failures attributable.
- Because the file emits no config code, a missing fixture directory or an unreadable TSV is reported as a normal
  section failure — the message shows the defaulted/empty ranking, which looks like a *product* defect rather than a
  missing input. `UNCONFIRMED:` whether a future revision adds a distinct code for that.
- The `--order history-cost` flag name and the TSV column names (`fail_rate`, `mean_cost`) are contract-derived; a
  T070 implementation that renames either fails here for a naming reason, not a behavioural one.
- Ordering can only be *proven* to be history-driven when the historical ranking actually differs from declaration
  order. The 4-gate corpus is small enough that a different cost profile could make the two orders coincide — the
  planted gate's declared-last, ranked-first position is what prevents that.

## Related scripts

- `scripts/fastcycle/tests/test_gate_shard_red.sh` — the T055 sibling; covers AS-014 sharding, the other half of
  `gate_runner.sh`.
- `scripts/fastcycle/gates/gate_runner.sh` — the tool under test (absent at the time of writing).
- `scripts/fastcycle/tests/fixtures/gate_order/` — the 4-gate corpus and the history TSV.
- `specs/004-fast-dev-cycles/contracts/affected-set-and-verdict-cache.md` — AS-013, this file's entire scope.
