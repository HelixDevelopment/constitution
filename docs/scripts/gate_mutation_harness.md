# gate_mutation_harness.sh — the shared §1.1 driver: named-assertion flip, surgical guard, restore, untouched-file proof

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:39:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The five steps a valid pair must demonstrate](#the-five-steps-a-valid-pair-must-demonstrate)
- [Behavioural, not textual (§11.4.115(F))](#behavioural-not-textual-114115f)
- [Public surface](#public-surface)
- [Consumers](#consumers)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) that drives paired §1.1 mutation tests (support for T228/T229/T231/T232/
T233). Five mutation tests that each re-implemented copy-out / mutate / run / read-the-named-verdict /
restore / checksum would be five copies of one algorithm — the near-identical fork §11.4.251 refuses, and
the copies would drift, so a later fix to the checksum check would land in only one of them.

## The five steps a valid pair must demonstrate

| Step | Requirement | Why |
| --- | --- | --- |
| `0. BASELINE` | the **named** assertion is PASSing before the mutation | otherwise there is nothing for the mutation to flip |
| `1. MUTATED` | that **same named** assertion flips to FAIL, **read by id** | never "some assertion changed" |
| `1b. SURGICAL` | the named **stable** assertions do **not** move | so the flip is attributable to the mutation, not to general breakage |
| `2. RESTORED` | the named assertion returns to PASS | a one-way flip does not demonstrate a pair |
| `3. UNTOUCHED` | the **tracked** file is byte-identical before and after | §11.4.84 single-resource-owner: mutations run on an out-of-repo copy |

Step `1b` is the one most hand-rolled pairs omit, and its absence is the `FINDINGS.md F-002-02` failure
mode: a mutation that renamed only a **reason token** while the refusal **mechanism** survived, so the
mutation's declared target still passed and the pair proved nothing.

Step `3` is what makes the run safe: every mutation happens in an out-of-repo copy and the working tree is
never edited, so a mutation harness can never commit its own residue (§11.4.84).

## Behavioural, not textual (§11.4.115(F))

The caller supplies a mutator that changes **behaviour**. A mutation whose diff only deletes the literal
strings the gate greps for is a refused tautology — it proves the gate can read its own source, not that it
can catch the defect. The harness also enforces the **parse check** on the mutated copy, so a "flip" can
never be a syntax error in disguise.

## Public surface

| Function | Purpose |
| --- | --- |
| `gm_pair <mutator> <named-assertion> <stable-assertions...>` | run the five steps for one named flip |
| `gm_report` | verify the tracked file's `sha256` is unchanged, then return `0` (`=== MUTATION PAIR VALID ===`) or `1` (`=== PAIR NOT DEMONSTRATED (<n> failed) ===`) |

`gm_report` returning non-zero on a **changed tracked file** is deliberate: a working-tree violation and a
non-demonstrated pair are both failures, and a harness that scored them differently would let residue
through.

**Finding — the harness has no environment/BLIND code.** Consumers such as
`cm_mechanism_observed_refusing_mutation_test.sh` and `cm_dependency_adoption_admitted_mutation_test.sh`
therefore define `0`/`1` only; a missing tool and a proven bluff are indistinguishable from the exit status
alone. Reported to the conductor as part of the `0`/`1`-only family.

## Consumers

- `cm_control_needle_required_mutation_test.sh` (`CNR-A3`),
- `cm_mechanism_observed_refusing_mutation_test.sh` (`MOR-A3`),
- `cm_dependency_adoption_admitted_mutation_test.sh` (`DAA-A5`),
- `cm_dependency_register_verdicts_mutation_test.sh` (`DRV-A4`),
- and the `cm_instrument_trap_scan`-adjacent pairs.

## Related scripts

- `scripts/gates/lib/shell_mutation_engine.sh` — the mass-mutation engine (a different job: scoring, not pairing).
- `scripts/gates/lib/covenant_propagation_mutation_engine.sh` — the same discipline specialised for the propagation family.
- `Constitution.md` §1.1, §11.4.115(F), §11.4.194(6)(d), §11.4.84, §11.4.251.

## Last verified

2026-12-05T05:39:00Z — read directly from `scripts/gates/lib/gate_mutation_harness.sh` (lines 1–30, plus the
`gm_report` body at 146–160). Not executed here.
