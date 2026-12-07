# cm_chain_integrity_detects_alteration_mutation_test.sh — the §1.1 proof that an un-walkable chain refuses instead of passing

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the test requires — a named assertion plus a surgical sibling](#what-the-test-requires-a-named-assertion-plus-a-surgical-sibling)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_chain_integrity_detects_alteration.sh` (T326). The gate asserts that
the evidence-chain verifier reports REFUSE when it **cannot decide**, and PASS only when it
actually walked the chain.

The mutation in `pkg/verify/chain_verify.go` maps the INCOMPLETE-WALK branch — taken when the
store cannot be decoded, i.e. the walk stopped and decided nothing — from `Result{REFUSE, …}` to
`Result{PASS, …}`. This is FR-030's exact failure mode and it is a nasty one: **the `reason`
string is left untouched**, so the mutated verifier reports PASS while still explaining that
every record beyond the tear is UNVERIFIED. A gate that read the prose instead of the verdict
would sail straight past it.

## What the test requires — a named assertion plus a surgical sibling

| Required | Assertion |
| --- | --- |
| FLIPPED PASS → FAIL | `CHAIN-A4-UNWALKABLE-REFUSES` |
| UNCHANGED | `CHAIN-A5-ABSENT-STORE-REFUSES` |
| UNCHANGED | `CHAIN-A0`, `A1`, `A2`, `A3`, `A6`, `A7` |

`A5` is the surgical proof: it asserts REFUSE too, but reaches it through the **read-failure**
branch, which this mutation does not touch. If `A5` flipped as well, the mutation would have been
broad and the FAIL could not be attributed to the walk branch.

`A0` proves the verifier still **builds**, so the FAIL cannot be a compile error in disguise —
the §11.4.194(6)(d) "not a tautology" assertion, since the mutation deletes no greppable string
and leaves every message byte-identical.

## Prerequisites

The Go module containing `pkg/verify/`, the gate, `mktemp -d`. POSIX `sh` (`#!/bin/sh`).
`REAL_SRC`/`COPY_SRC` guard the mutation path; the real `chain_verify.go` is checksummed before
and after and the test refuses if it moved (§11.4.84 residue discipline).

## Usage examples

```bash
sh scripts/gates/cm_chain_integrity_detects_alteration_mutation_test.sh
sh scripts/gates/cm_chain_integrity_detects_alteration_mutation_test.sh --help
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | baseline PASSes the unmutated verifier, mutation flips `A4`, siblings unchanged |
| `1` | `BAD` count non-zero |
| `-` | **no environment/BLIND code** |

**Finding — no `2`.** As with its sibling `cm_chain_entry_union_rule_mutation_test.sh`, an
environment failure (module missing, copy failed) is indistinguishable from "the pair was not
proven". The prevailing convention reserves `2`. Reported to the conductor.

The last line is machine-parsed:
`MUT-SUMMARY<TAB>bad=<n><TAB>baseline_rc=<rc><TAB>mutated_rc=<rc>`.

## What a FAIL means, and the top three causes

1. **`A4` did not flip** — the gate is reading the verdict's *prose* (the `reason` string is
   intact in the mutant) or reading a cached result. It must read the verdict enum.
2. **`A5` flipped too** — the mutation was too broad, or the two REFUSE paths share one code
   path in the current tree. The second case is a real finding about the verifier: if both
   branches converge, one of them is unreachable.
3. **The baseline did not PASS** — the unmutated verifier is already broken. That is a genuine
   defect; the mutation proves nothing until it is fixed.

## Related scripts

- `scripts/gates/cm_chain_integrity_detects_alteration.sh` — the gate.
- `scripts/gates/cm_chain_entry_union_rule_mutation_test.sh` — the sibling pair for the union rule.
- `scripts/gates/cm_anchor_detects_tail_truncation_mutation_test.sh` — the anchor half of the same §11.4.268 surface.
- `Constitution.md` §1.1, §11.4.268, §11.4.194(6)(d), §11.4.84.

## Last verified

2026-12-05T03:25:00Z — read directly from
`scripts/gates/cm_chain_integrity_detects_alteration_mutation_test.sh` (lines 1–45 and the tail).
Not executed here.
