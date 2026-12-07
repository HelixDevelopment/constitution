# covenant_propagation_mutation_engine.sh — the §1.1 harness shared by all 111 propagation mutation tests

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:35:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The fixture set](#the-fixture-set)
- [Exit-code contract](#exit-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The shared §1.1 paired-mutation engine for the `CM-COVENANT-114-<N>-PROPAGATION` family. As with the gate
engine, every per-anchor mutation test performs the **identical** experiment and differs only in the gate
name and anchor number, so per §11.4.251 the harness lives **once here** and each
`cm_covenant_114_<N>_propagation_mutation_test.sh` is a thin wrapper carrying one `GATE=` line.

It proves a propagation gate is not a bluff under the §11.4.227(B) contract — block-starts not bare
literals, exactly-once, lockstep-identical **by full block content** rather than heading line — **and**
under the §11.4.35 pointer-inheritance carve-out, **including that the pointer predicate is fence-aware**.

## The fixture set

Every fixture is built in a throwaway `mktemp` corpus; the real repository is never mutated.

| # | Fixture | Expected | What it isolates |
| --- | --- | --- | --- |
| 1 | `MISSING` — a carrier holding only a mid-body **citation**, no line-anchored block-start | FAIL | §11.4.201(7)(a) structure-not-substring |
| 2 | `DUPLICATED` — one carrier carries the same block-start **twice** | FAIL | the F7-class duplication a legacy bare-literal-presence gate could not see |
| 3 | `DIVERGENT-HEAD` — one block per carrier, but one **heading** differs byte-for-byte | FAIL | §11.4.157 lockstep |
| 4 | `DIVERGENT-BODY` — headings identical, one **body** line differs | FAIL | a heading-only hash would miss this entirely; the engine hashes the **full block** |
| 5 | `FENCE-MISSING` — a real-mirror-shaped carrier that **lost** its block | FAIL | presence-in-a-fence |
| 6 | `POINTER-OK` — a genuine §11.4.35 pointer carrier | PASS | the fence-aware carve-out |
| 7 | `CLEAN` — the untouched corpus | PASS | the §11.4.201(1) false-positive guard |
| 8 | `ANCHOR-BOUNDARY` — a prefix-sharing decoy such as `§11.4.2360` | PASS (must NOT match) | the boundary check |

Fixtures 6–8 are the half that stops the pair being "satisfied" by a gate that refuses everything. Without
`ANCHOR-BOUNDARY`, a substring matcher would count every `§11.4.<N>0` mention as a block-start and every
zero-MISSING result would measure nothing.

The header also numbers further fixtures (10–14, 17) added by the remedy batch; the authoritative count is
in the file, not in this guide.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the gate FAILs on every planted violation and PASSes every clean/exempt fixture |
| `1` | a fixture was misclassified — the gate is decoration for that class |
| `2` | environment error — the engine, the sibling gate, or a carrier is unavailable |

There is **no SKIP exit code**; a pointer-inheritance skip is a line inside an overall `0`/`1`.

## What a wrong result means

1. **`DIVERGENT-BODY` not refused** — the full-block `sha256` comparison is gone, so every mirror can drift
   while the gate reports the anchor "present". This is the class that motivated the whole family.
2. **`ANCHOR-BOUNDARY` refused** — the boundary check is substring-based, and prefix-sharing mentions are
   being counted as blocks. Every anchor with a shorter sibling would then produce false findings.
3. **`CLEAN` or `POINTER-OK` refused** — a §11.4.35 pointer consumer is a legitimate carrier with zero
   per-anchor blocks; refusing it blocks a compliant consumer.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the gate engine under test.
- `scripts/gates/lib/pointer_carrier.sh` — the fence-aware pointer predicate both engines share.
- `scripts/gates/covenant_propagation_engine_compact_mutation_test.sh` — the self-test for the engine's own
  compact-index PASS path (a *relaxation*, which needs its own proof).
- `Constitution.md` §1.1, §11.4.227(B), §11.4.157, §11.4.35, §11.4.201(1)(7)(a).

## Last verified

2026-12-05T05:35:00Z — read directly from `scripts/gates/lib/covenant_propagation_mutation_engine.sh`
(lines 1–32). Not executed here.
