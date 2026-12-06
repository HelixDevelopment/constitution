# wiring_sweep_precondition.sh — one predicate, and the scope boundary that keeps it honest

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:46:00Z |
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

## Consumed by

- `cm_dependency_adoption_admitted.sh` (`CM-DEPENDENCY-ADOPTION-ADMITTED`), whose `M` mutation **removes**
  this precondition and requires `DAA-A5-SWEEP-PRECONDITION` to flip PASS → FAIL while `DAA-A2`, `DAA-A4` and
  `DAA-A6` stay green;
- `scripts/gates/lib/dependency_register.sh` — whose `adopt` path calls it.

## What a wrong result means

1. **The precondition made advisory** — adoption proceeds with no sweep result, or with a sweep result from a
   different tree state. That is the false-null the FR-021 pairing exists to close: an unread instrument and
   a clean tree return the identical quiet zero.
2. **The fingerprint recomputed inside the gate** rather than accepted from the sweep — two definitions of
   "current tree state" that drift, producing both false refusals and false accepts.
3. **A guessed adoption-gate path appearing here** — a reference that resolves by absence once the real gate
   lands elsewhere, i.e. wired-on-paper only.

## Related scripts

- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — supplies the `--fingerprint` the predicate takes.
- `scripts/gates/lib/dependency_register.sh` — the register whose `adopt` composes with this.
- `scripts/gates/cm_dependency_adoption_admitted_mutation_test.sh` — the `DAA-A5` proof that this precondition is load-bearing.
- `Constitution.md` §11.4.270(D), §11.4.86, §11.4.6, §11.4.201(6).

## Last verified

2026-12-05T05:46:00Z — read directly from `scripts/gates/lib/wiring_sweep_precondition.sh` (lines 1–32). Not
executed here.
