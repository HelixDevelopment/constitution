# independence_tier.sh — measures what independence tier was ACHIEVED on this host, with a control needle before any absence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The measurement](#the-measurement)
- [The detector's own control needle (§11.4.201(7)(b)) — load-bearing](#the-detectors-own-control-needle-1142017b-load-bearing)
- [Return-code contract](#return-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) — the host-boundary detector plus honest tier degradation (T117, spec 002;
FR-033/FR-034).

**What this answers:** *what independence tier was ACHIEVED on THIS host?* — a **measurement**.
`seam_tier_table.sh` answers a different question: *what tier does this seam REQUIRE?* — a **policy
statement**. Conflating the two is the exact theatre §11.4.240 exists to prevent: a seam that requires
capability separation on a host where none exists must record `instance` **and say so**. An unfulfilled
`capability` claim is worse than an honest `instance` one, because a reader who trusts the record then
believes a boundary is protecting them that is not there.

## The measurement

A capability boundary exists for a store when the store is **owned by a uid other than the producer's** AND
**the producer cannot write it**. On a single-uid host neither half can be arranged by an agent: ownership
defeats ACLs, the append-only attribute needs privilege the agent lacks, and any key the producer can use it
can also read.

So on such a host the detector reports `ABSENT`, every time, **correctly**. That is the honest outcome, not
a failure of the tool.

## The detector's own control needle (§11.4.201(7)(b)) — load-bearing

A detector that is simply **broken** also reports "no boundary". Those two states are indistinguishable from
the outside, and reporting the second as the first is a false null. So before **any** absence is reported,
the same code path is run against a **known-present** boundary — a root-owned, non-producer-writable path,
`/etc/passwd` by default, overridable via `ITIER_NEEDLE_PATH`.

| Needle result | Meaning |
| --- | --- |
| found | an absence is a real absence |
| not found | the detector reports itself **BLIND (`rc 3`)** and **never** reports `instance` |

The distinction between `rc 3` and "instance achieved" is the whole point: a blind detector must not be
allowed to produce the same answer as a working one on a single-uid host.

## Return-code contract

| Code | Meaning |
| --- | --- |
| `0` | a tier was measured (the caller reads the printed tier) |
| `1` | no tier / the seam's requirement is unmet — the caller must record `instance` and say so |
| `3` | **BLIND** — the detector's control needle failed; no claim may be recorded |

## What a wrong result means

1. **`capability` recorded without a needle-proven boundary** — a false claim of protection. This is a
   §11.4.240 bluff at the separation layer, and it is more dangerous than an honest `instance`.
2. **`instance` recorded while the needle was never run** — the detector may be broken and nobody knows.
   `rc 3` is the required answer.
3. **The detector deducing a boundary from configuration** rather than from ownership plus writability —
   §11.4.196(F) `configured ≠ in use`, at the security boundary layer.

## Related scripts

- `scripts/gates/lib/seam_tier_table.sh` — the **policy** half (what tier the seam requires).
- `scripts/gates/cm_independence_tier_honestly_recorded*` — the gate family this library feeds.
- `scripts/gates/lib/chain_control_needle.sh` — the same needle discipline applied to evidence absences.
- `Constitution.md` §11.4.240(F), §11.4.201(7)(b), §11.4.249, §11.4.196(F).

## Last verified

2026-12-05T05:40:00Z — read directly from `scripts/gates/lib/independence_tier.sh` (lines 1–32). Not executed here.
