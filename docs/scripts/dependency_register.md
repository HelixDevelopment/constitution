# dependency_register.sh — the three-axis dependency register: verdict, capability status, gap mapping

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why `capability_status` is a separate axis (A-012)](#why-capability_status-is-a-separate-axis-a-012)
- [Why a name match alone never resolves VERIFIED (FR-015, A-001)](#why-a-name-match-alone-never-resolves-verified-fr-015-a-001)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) implementing the E6 dependency register: read, verdict resolution, and the
adoption preconditions (§11.4.270; FR-013, FR-014, FR-015, FR-020, FR-021).

The governing rule: an externally named dependency is admitted **only** on a VERIFIED existence verdict that
is **also** mapped to one of the recorded uncovered gaps. Three separate facts, **none of which implies
another**:

| Axis | Question | Values |
| --- | --- | --- |
| `verdict` | does a real artifact exist? | `VERIFIED` / `AMBIGUOUS` / `UNVERIFIED` |
| `capability_status` | does it **do** the thing? | `SHIPPED` / `CLAIMED` / `CONTRADICTED` / `UNREACHABLE` |
| `gap_mapping` | do we actually **lack** that thing? | a row in the gap table |

## Why `capability_status` is a separate axis (A-012)

**Existing is not the same as working.** Measured in Phase 0: several verified entries sit at initial
release versions, one declares a repository that returns 404, and one's "tamper-evident" claim is on
inspection only "append-only" — which detects nothing if the appender is the party being checked.

So FR-013 existence verification is **necessary but not sufficient**, and a capability claim must be
*demonstrated* rather than read off a project description. That is why `adopt` refuses a row whose artifact
cannot be cited **even when its verdict is VERIFIED**.

## Why a name match alone never resolves VERIFIED (FR-015, A-001)

2 of the 21 externally named tools in the Phase-0 census were **name collisions**: a real project carries
the name, doing an unrelated job. Name and description are therefore read as **separate axes**, and a
name-only match resolves `AMBIGUOUS`. Resolving on the name would admit exactly the entries most likely to
*look* adoptable — a false-positive at the adoption layer, which is the class §11.4.270(C) forbids.

`cm_dependency_register_verdicts_mutation_test.sh` pins this: its `M` mutation collapses the description
axis and requires `DRV-A4-NAME-COLLISION-AMBIGUOUS` to flip, while `DRV-A5-EXACT-MATCH-VERIFIED` stays green
(an exact match is still legitimately VERIFIED).

## Consumed by

- `cm_dependency_register_verdicts.sh` (`CM-DEPENDENCY-REGISTER-VERDICTS`) — closed verdict set, evidence field, collision handling;
- `cm_dependency_adoption_admitted.sh` (`CM-DEPENDENCY-ADOPTION-ADMITTED`) — the FR-021 sweep precondition and gap mapping;
- `scripts/gates/lib/wiring_sweep_precondition.sh` — the ordering predicate `adopt` composes with.

## What a wrong result means

1. **A name match resolving `VERIFIED`** — a same-named but unrelated project is admitted. Every downstream
   integration test then measures something nobody intended to adopt.
2. **`adopt` accepting a `VERIFIED` row with no citable artifact** — existence was asserted, not evidenced.
3. **`gap_mapping` skipped** — a dependency is adopted for a capability the project already covers, which is
   the §11.4.227 duplicate-coverage discipline violated at the dependency layer.

## Related scripts

- `scripts/gates/cm_dependency_register_verdicts.sh`, `cm_dependency_register_verdicts_mutation_test.sh`.
- `scripts/gates/cm_dependency_adoption_admitted.sh`, `cm_dependency_adoption_admitted_mutation_test.sh`.
- `scripts/gates/lib/wiring_sweep_precondition.sh` — the FR-021 ordering predicate.
- `Constitution.md` §11.4.270, §11.4.6, §11.4.227.

## Last verified

2026-12-05T05:36:00Z — read directly from `scripts/gates/lib/dependency_register.sh` (lines 1–30). Not
executed here.
