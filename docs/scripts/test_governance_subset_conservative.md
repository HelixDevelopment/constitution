# test_governance_subset_conservative.sh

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

T121 review-finding regression test (SpecKit-004, US4) for `context/governance_subset.py`. It guards two rules the
`test_governance_subset_red.sh` baseline only brushes against, and both findings were **silent narrowing**:

- **`G1`** — GS-001, *"an unresolved input may only WIDEN a selection, never narrow it"*. On the tracker-DB path,
  `defect_class` and `phase` are **not recoverable** and were set to `null`. A `null` `defect_class` made the
  `critical-invariant-defect` rule **silently not match** while another rule **did** match — so the selection came
  out `core + {bug-ui anchors}` and **silently dropped** the critical-invariant anchors a real
  `critical_invariant` item needs. That is narrowing. Required now: when a rule's decision depends on an input the
  tool could not resolve, the selection is `SUPERSET_FALLBACK` (full corpus) and the unresolved inputs are
  **recorded**; `verify` re-derives the same answer.
- **`G4`** — GS-006, *"token figures come from recorded usage"*. `measure` summed only the **non-null** usage fields
  and called that `MEASURED`, so a usage document **missing `output_tokens`** reported `within_bound=true` on a
  **partial (under-)count**. Required now: a partial usage block is `PARTIAL`; `within_bound` stays `null` unless the
  partial **lower bound** already exceeds the bound (then `false` is *provable*); and a **non-integer** token value is
  **refused (exit 4)**, never crashed on or coerced.

**Golden-FALSE controls (§11.4.201(1))**: an item-record item with **every input resolved** keeps its exact **narrow**
selection (no spurious fallback), and a **complete** usage block under the bound still reports `within_bound=true`.

## Prerequisites

- `bash`, `python3`.
- Four inputs checked at start-up: `$GS` (the tool), `$IDX`, `$RT`, `$GOOD` — a missing one is a **BLIND**, not a
  failure.
- The item-record and tracker-DB fixtures.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_governance_subset_conservative.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `RESULT: N PASS / 0 FAIL`. |
| `1` | At least one check failed; `RESULT: N PASS / M FAIL`. |
| `4` | **BLIND** — one of `$GS` / `$IDX` / `$RT` / `$GOOD` is missing: `BLIND: missing <path>`. |

This is the **only** file in its pair that uses C-001's row 4 honestly and correctly: a missing input yields
`BLIND`, never a failure and never a pass, because no honest verdict is possible. The final status is
`[ "$fail" -eq 0 ]`, so it is `1`-based on failure (also C-001-compatible) — unlike the `exit "$FAIL"` count pattern
used elsewhere in this tree.

`exit 4` inside the **comments** refers to the **tool's** refusal of a non-integer token value — the same code, a
different emitter; do not conflate them when reading a transcript.

## Internal behaviour

- `G1` is driven on the **tracker-DB path**, where `defect_class` and `phase` are genuinely unrecoverable. The
  assertion is that the selection becomes `SUPERSET_FALLBACK` **and** that the unresolved inputs are **recorded** —
  the recording half is what makes the widening auditable rather than merely safe.
- `verify` must **re-derive the same answer**: an implementation that widens on the first call and narrows on
  verification is caught by comparing the two derivations.
- `G4` distinguishes three states — `MEASURED` (complete usage block), `PARTIAL` (any null usage field) and a
  provable `false` (the partial lower bound already exceeds the bound). Collapsing `PARTIAL` into `MEASURED` is
  exactly the original defect.
- A non-integer token value is **refused with `exit 4`**, so a malformed usage document cannot be coerced into a
  plausible number.
- The two golden-FALSE controls exist because both fixes push toward *more* conservatism, and a suite with only the
  conservative rows would be satisfied by a tool that **always** falls back to the full corpus and **always** reports
  `PARTIAL`. Those two rows are what keep the fix from being implemented as "never narrow, never measure".

## Edge cases

- The `G1` scenario depends on the **tracker-DB path** genuinely being unable to recover `defect_class` / `phase`. If
  a future tracker schema starts carrying those fields, the fixture stops exercising the fallback and the row passes
  for the wrong reason — the header's "not recoverable" claim is the assumption to re-check.
- `within_bound = null` is a **third state** distinct from `true` and `false`. A consumer that treats it as falsy will
  read `PARTIAL` as "over the bound", and one that treats it as truthy will read it as "within". The null is
  deliberate and the consumer's problem, not the tool's.
- A partial lower bound that already exceeds the bound **is** provable, so `false` is emitted there rather than
  `null` — that asymmetry is the reason the rule cannot simply be "partial means null".
- `exit 4` at start-up (BLIND) and `exit 4` from the tool (non-integer token) are the same integer from different
  processes; the messages differ, the codes do not.

## Related scripts

- `scripts/fastcycle/tests/test_governance_subset_red.sh` — the T104 RED baseline; its check (4) covers the unknown
  classification fallback this file hardens.
- `scripts/fastcycle/context/governance_subset.py` — the tool under guard; `select`, `verify`, `measure`.
- `specs/004-fast-dev-cycles/contracts/governance-subset-selector.md` — GS-001 (widening) and GS-006 (recorded
  usage).
