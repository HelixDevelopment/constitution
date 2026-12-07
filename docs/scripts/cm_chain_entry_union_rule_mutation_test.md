# cm_chain_entry_union_rule_mutation_test.sh — the §1.1 proof that FR-027's read exclusion is load-bearing

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:24:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What the test requires — named assertions, not an exit code](#what-the-test-requires-named-assertions-not-an-exit-code)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_chain_entry_union_rule.sh` (T325). The gate asserts the **union
rule** of the evidence chain: an entry is required for every *state-changing* call, and **not**
for an uncited read.

The mutation is one line of `pkg/chain/union_rule.go`. The read branch reads

```go
case CallRead:
        return c.Cited          // FR-027, the load-bearing exclusion
```

and the mutation strips the exclusion:

```go
case CallRead:
        return true             // an entry is now demanded for EVERY read
```

That single flip converts a correct classifier into one that demands an entry for every read —
which is the §11.4.268(A) volume-creep failure the rule exists to prevent (a census that demands
an entry for every uncited read makes the ledger unusable and trains everyone to cite noise).

## What the test requires — named assertions, not an exit code

Reading only the exit status would be worthless here: once every assertion is green, a non-zero
exit proves only that *something* broke, not that FR-027 did. The header records that this
distinction was learned the hard way — assertion `UNION-A6` was red when the test was first
written, purely because the recording path was not yet wired.

| Required | Assertion |
| --- | --- |
| FLIPPED PASS → FAIL | `UNION-A3-UNCITED-READ-EXCLUDED` |
| FLIPPED PASS → FAIL | `UNION-A4-COMPLETE-WITH-UNCITED-GAP` — the same FR-027 clause at the *verification* seam; if it did not flip, `VerifyComplete` is not consulting the classifier at all |
| UNCHANGED | `UNION-A0`, `A1`, `A2`, `A5`, `A6`, `A7` |

`UNION-A0` is the structural check that *does* read the source. It must stay PASS, which is how
the test proves the mutation is **behavioural, not textual** (§11.4.194(6)(d)): the gate reads the
classifier's runtime output, so deleting a greppable string could not produce this flip.

## Prerequisites

The Go module containing `pkg/chain/`, the gate, `mktemp -d`. Pure POSIX `sh` — the shebang is
`#!/bin/sh`, so do not assume bashisms. The mutation is applied to an **out-of-repo copy** under
`mktemp -d`, checked against `REAL_SRC`/`COPY_SRC` and restored; the real file is never written.

## Usage examples

```bash
sh scripts/gates/cm_chain_entry_union_rule_mutation_test.sh
sh scripts/gates/cm_chain_entry_union_rule_mutation_test.sh --help   # prints the header block
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | baseline green, mutation applied, `A3`/`A4` flipped, siblings unchanged |
| `1` | `BAD` count non-zero — a required flip did not happen, or a sibling moved |
| `-` | **no environment/BLIND code** |

**Finding — no `2`.** The prevailing convention in `scripts/gates/` reserves `2` for environment
error / BLIND; this script has none, so "the module would not build" and "the mutation was not
proven" are the same `1`. Reported to the conductor; `cm_chain_integrity_detects_alteration_mutation_test.sh`
shares the shape. The machine-parsed last line is
`MUT-SUMMARY<TAB>bad=<n><TAB>baseline_rc=<rc><TAB>mutated_rc=<rc>`.

## What a FAIL means, and the top three causes

1. **`A3` did not flip** — the gate is not reading the classifier's decision for reads at all. The
   most likely cause is a gate that pattern-matches the source instead of executing the classifier.
2. **`A4` did not flip while `A3` did** — `VerifyComplete` bypasses the classifier. The union rule
   is then enforced at one seam and absent at the other, which is worse than absent everywhere
   because it looks enforced.
3. **A sibling (`A5`, `A6`, `A1`) moved** — the mutation was too broad, often because the copy was
   taken from a dirty tree. The FAIL is then unattributable and the test is right to refuse it.

## Related scripts

- `scripts/gates/cm_chain_entry_union_rule.sh` — the gate.
- `scripts/gates/cm_chain_integrity_detects_alteration_mutation_test.sh` — the sibling §1.1 pair for the chain's integrity half.
- `Constitution.md` §1.1, §11.4.268, §11.4.194(6)(d), §11.4.115(F).

## Last verified

2026-12-05T03:24:00Z — read directly from `scripts/gates/cm_chain_entry_union_rule_mutation_test.sh`
(lines 1–45 and the tail). Not executed here.
