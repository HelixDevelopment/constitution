# wiring_sweep_precondition.sh — one predicate, and the scope boundary that keeps it honest

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-21T02:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The scope boundary — read this before looking for the adoption gate here](#the-scope-boundary-read-this-before-looking-for-the-adoption-gate-here)
- [The contract the consuming gate must implement](#the-contract-the-consuming-gate-must-implement)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) delivering the FR-021 ordering precondition. **ONE predicate**, answering
exactly one question:

> Has the wiring sweep produced a result **for the current tree state**?

FR-021: *"the adoption step MUST NOT be accepted before the wiring step reports its sweep result."* Ordering
constraints that live only in a checklist are not ordering constraints — they are hopes. This predicate is
the mechanical form, so the adoption seam can **REFUSE** rather than proceed on an assumption.

## The scope boundary — read this before looking for the adoption gate here

This file delivers the **precondition and nothing else**. The dependency-adoption gate that **consumes** it
(FR-013 / FR-014 / FR-020) is a **different stream's** deliverable and is deliberately **not implemented
here, not stubbed here, and not referenced by a guessed path**.

Naming that boundary is the honest position (§11.4.6): inventing the adoption gate's path would create a
reference that **resolves by absence** the moment the real one lands somewhere else. A stub or a guessed
path would both read as wired while being nothing of the kind.

## The contract the consuming gate must implement

```sh
fp=$(cm_unreferenced_gate_bound_or_retired.sh --fingerprint)
wiring_sweep_precondition "<result-path>" "$fp" || exit 2
```

The fingerprint is computed **by the sweep**, not recomputed here, so there is exactly **one** definition of
"the current tree state" and the two cannot drift. That is the §11.4.86 fingerprint discipline applied to an
ordering constraint: two independent derivations of "now" would eventually disagree, and the gate would then
refuse a fresh sweep or accept a stale one.

### The predicate reads the VERDICT, not only the fingerprint (fixed 2026-12-05)
A matching fingerprint proves the sweep **ran** against this tree. It does not prove the sweep **passed**.
Until 2026-12-05 the predicate checked only the fingerprint, so a sweep that had just run here and found 108
`UNBOUND` gates satisfied the precondition — the strongest form of "the check ran" being mistaken for "the
check passed", and the exact reason nothing noticed that the sweep itself could no longer run.

The predicate now reads `sweep-verdict` from the same artefact, under the same fingerprint guarantee, and
accepts **only** `ALLOW`:

| Path | Condition | Reason token |
| --- | --- | --- |
| ABSENT | no result file | `evidence_file_MISSING` |
| UNREADABLE | unreadable, zero-byte, no `tree-fingerprint` row, or no `sweep-verdict` row | `store_UNREADABLE` / `evidence_file_EMPTY` |
| STALE | recorded fingerprint ≠ current | `evidence_class_TOO_LOW` |
| VERDICT | fresh fingerprint, verdict ≠ `ALLOW` | `sweep_verdict_REFUSE` |

Because the verdict is read from the same artefact the fingerprint authenticates, a **stale** REFUSE cannot be
laundered into a fresh ALLOW, and a fresh REFUSE cannot be laundered into a pass.

## Consumed by

- `cm_dependency_adoption_admitted.sh` (`CM-DEPENDENCY-ADOPTION-ADMITTED`), whose `M` mutation **removes**
  this precondition and requires `DAA-A5-SWEEP-PRECONDITION` to flip PASS → FAIL while `DAA-A2`, `DAA-A4` and
  `DAA-A6` stay green;
- `scripts/gates/lib/dependency_register.sh` — whose `adopt` path calls it.

## What a wrong result means

1. **The precondition made advisory** — adoption proceeds with no sweep result, or with a sweep result from a
   different tree state, **or with a fresh result whose verdict is `REFUSE`**. That is the false-null the
   FR-021 pairing exists to close: an unread instrument and a clean tree return the identical quiet zero, and
   so do a failed sweep and a passing one whose fingerprint happens to match.
2. **The fingerprint recomputed inside the gate** rather than accepted from the sweep — two definitions of
   "current tree state" that drift, producing both false refusals and false accepts.
3. **A guessed adoption-gate path appearing here** — a reference that resolves by absence once the real gate
   lands elsewhere, i.e. wired-on-paper only.

## Related scripts

- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — supplies both the `--fingerprint` the predicate
  takes **and** the `sweep-verdict` row it now requires to be `ALLOW`.
- `scripts/gates/lib/dependency_register.sh` — the register whose `adopt` composes with this.
- `scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh` — the `DAA-A5` proof that this precondition is load-bearing.
- `scripts/gates/test_wiring_sweep_precondition.sh` — observes all four refusals plus the accept, including
  `R4` (fresh fingerprint + REFUSE verdict → REFUSE) and `A2` against the real sweep artefact.
- `Constitution.md` §11.4.270(D), §11.4.86, §11.4.6, §11.4.201(6).

## Last verified

2026-12-05 — `scripts/gates/test_wiring_sweep_precondition.sh`: **pass=9 fail=0 skip=0**, including
`A2 END-TO-END fresh real result with verdict REFUSE -> REFUSE`. Since round mainfix (2026-12-21) A2 judges a result produced
by the library's own `wiring_sweep_produce` into the test's scratch directory, not a tracked file (there is none).

## The producer (`wiring_sweep_produce`, round mainfix)

`wiring_sweep_produce <sweep-script> <out-result>` runs the sweep with an explicit `--result` into a scratch path, accepts
exit 0 (ALLOW) or 2 (REFUSE), requires a non-empty result, prints the tree fingerprint, and returns 2 (REFUSE) on any doubt
(sweep absent, other exit code, empty result, no fingerprint). The ABSENT refusal of `wiring_sweep_precondition` names it, and
names that `scripts/gates/wiring_sweep_result.tsv` is untracked and ignored. Observed by `scripts/gates/test_adoption_sweep_fresh.sh`.
