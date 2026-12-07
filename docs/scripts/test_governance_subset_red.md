# test_governance_subset_red.sh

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

T104 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 4) for `context/governance_subset.py`, the T112
implementation task, per `plan.md` T-E01 and contract `contracts/governance-subset-selector.md`.

The contract's own invocation section quotes R2's finding verbatim, and it is the reason the tool exists:

> "every Claude Code agent today loads a ~1.18 MB chain (~296k est. tokens), which blocks cheap-tier dispatch
> outright (haiku refused at ~421k tokens)"

The contract's purpose line: *"Select, mechanically from an item's classification, the minimal set of governance
anchors the item binds, render only that set as the agent's governance context, and record the bytes and tokens
loaded."*

`tasks.md` T104's four assertions are this file's four checks, **in order**:

1. **TODAY** — a sample item loads the full chain (no per-item selection mechanism exists at all yet).
2. **GOLDEN** — the loaded subset equals the mechanically derived set for a sample item (the contract's own FR-013
   check, with GS-007's *"wrong subset fails"* logic applied **in reverse** to a **correct** subset).
3. **GOLDEN-BAD** — a subset **missing a binding anchor** FAILs (GS-007).
4. **NEGATIVE CONTROL** — an item whose classification is **unknown** gets the conservative **superset** and
   **PASSES** (GS-004: *"Never a silent smaller set"* — the fallback path is itself a PASS, not an error).

## Prerequisites

- `bash`, `python3`.
- The governance chain (the ~1.18 MB anchor corpus) present in the checkout.
- The sample items and their classifications, plus the mechanically derived subset fixtures.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_governance_subset_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — including check (1), which is only true while the selection mechanism is **absent**. |
| non-zero | At least one check failed; the file's last statement is `exit $fail`. |

The exact non-zero integer is `$fail`, the **failure count**, not C-001's `1`. So two failed checks exit `2`
(C-001's usage/config code) and three exit `3` (C-001's self-test-failed code). Thence the same family-wide
deviation: read the status as zero/non-zero, and read the per-check output for which assertion failed.

## Internal behaviour

- **Check (1) is self-invalidating on purpose.** "A sample item loads the full chain" is true only while no per-item
  selection exists. The moment T112 lands, that check must flip — and the file treats that as the expected end state
  rather than as a regression. This is the RED-baseline convention: the baseline records today's measured behaviour
  so that the change is observable.
- **Check (2) applies GS-007 in reverse.** GS-007's rule is "a wrong subset fails"; the golden case is the
  complementary assertion that a **correct** subset **passes**, which is what makes the failing case meaningful —
  without it, a selector that always fails would satisfy the golden-bad check.
- **Check (3)** removes exactly one **binding** anchor from an otherwise correct subset. The subset must then be
  refused; a selector that tolerates one missing anchor is the failure GS-007 names.
- **Check (4) is the §11.4.201(1) false-positive guard**: an **unknown classification** must widen to the
  conservative **superset**, and that widening is a **PASS**. Treating the fallback as an error would push callers to
  resolve the unknown rather than to be safe — the opposite of GS-004.

## Edge cases

- Check (1) will legitimately fail once T112 lands. A CI gate that reads a non-zero exit as "the product is broken"
  will need to distinguish "the RED baseline flipped as designed" from "an assertion regressed" — the per-check
  output carries that distinction, the exit status does not.
- The full-chain measurement is **file-size based** (~1.18 MB, ~296k estimated tokens). The `est.` qualifier is part
  of the contract's own text; the token figure is an estimate, never a counted value.
- "Mechanically derived set" means the subset is computed from the item's classification, not curated. A hand-tuned
  subset that happens to equal the derived one on the sample item passes check (2) without being mechanical — the
  sample item is a single point.
- The `haiku refused at ~421k tokens` figure is a **recorded observation** from the contract, not asserted here.

## Related scripts

- `scripts/fastcycle/tests/test_governance_subset_conservative.sh` — the T121 review regression guard for the
  **widening** rule (GS-001) and the token-measurement rule (GS-006) that check (4) only touches.
- `scripts/fastcycle/context/governance_subset.py` — the tool this RED baseline targets (T112's deliverable).
- `specs/004-fast-dev-cycles/contracts/governance-subset-selector.md` — the contract, FR-013, and GS-001/GS-004/
  GS-006/GS-007.
