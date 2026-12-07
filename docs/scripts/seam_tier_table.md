# seam_tier_table.sh — exact-match lookup, and the deliberate fail-open/fail-closed asymmetry

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:44:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The deliberate asymmetry — commented here, at the lookup](#the-deliberate-asymmetry-commented-here-at-the-lookup)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) providing the canonical **seam → independence-tier** lookup (T116, spec
002; contract `specs/002-anti-slop-enforcement/contracts/seam-tier-table.md`, data model E5).

**What it is (FR-036):** the tier a seam **requires** is resolved by **exact-match table lookup, never by a
predicate**. That is the whole point. A predicate ("does the seam id look release-ish?") can, with one
careless edit, start demanding capability separation for a seam nobody listed — a **false-positive refusal**,
which §11.4.201(1) rates exactly as seriously as a false pass. A table cannot: a seam that is not **in** it
resolves to `instance` **by absence**.

This is the **policy** half of the pair; `independence_tier.sh` is the **measurement** half (what tier was
actually achieved on this host). Conflating them is the theatre both files exist to prevent.

## The deliberate asymmetry — commented here, at the lookup

A future reviewer who sees only one half will "correct" it into a defect, so the file states it at the point
of use:

| Axis | Unknown value resolves to | Why |
| --- | --- | --- |
| **evidence-class FLOOR** (`critical_blocker_gate.sh` `_cbg_floor_rank`) | **HIGHEST** rank (fail **CLOSED**) | an unknown floor must not **VOID** a floor |
| **seam TIER** (this file) | `instance` (fail **OPEN**) | an unknown seam must not **INVENT** a requirement |

These look inconsistent and are not. Closing the floor protects **evidence strength**; opening the tier
protects against **inventing a requirement no one declared**. Flipping either produces a defect: a fail-open
floor is a voided floor, a fail-closed tier is a false-refusal engine.

## Consumed by

- the §11.4.240 independence-tier gate family, which records the **achieved** tier from
  `independence_tier.sh` against the **required** tier from here;
- `scripts/gates/lib/critical_blocker_gate.sh` — the other half of the asymmetry.

## What a wrong result means

1. **A seam resolved by predicate instead of lookup** — a seam nobody listed now demands capability
   separation, blocking healthy work. This is a §11.4.201(1) FAIL-bluff.
2. **An unknown tier failing CLOSED** — every unlisted seam is refused. The table becomes a whitelist that
   must be updated before any new seam can land.
3. **The floor's fail-CLOSED behaviour changed to fail-open** — an unknown evidence floor becomes the lowest
   rank, voiding the floor entirely. That is the dangerous direction, because it silently weakens evidence
   requirements rather than blocking work.

## Related scripts

- `scripts/gates/lib/independence_tier.sh` — the achievement measurement this is compared against.
- `scripts/gates/lib/critical_blocker_gate.sh` — the floor-rank half of the asymmetry.
- `Constitution.md` §11.4.240(F), §11.4.201(1), §11.4.135.

## Last verified

2026-12-05T05:44:00Z — read directly from `scripts/gates/lib/seam_tier_table.sh` (lines 1–32). Not executed here.
