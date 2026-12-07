# cm_rule_binds_to_seam_mutation_test.sh — the §1.1 proof that each named assertion flips, including a real F-002-02 regression

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:02:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_rule_binds_to_seam.sh` (`CM-RULE-BINDS-TO-SEAM`). The gate asserts three
things: every rule row names a **seam** (FR-011), a duplicate `(seam-id, gate-token)` row is a
**restatement** (FR-018), and the no-seam **count** stays under its recorded ceiling (FR-010).

This test's discipline statement is the best one in the directory, so it is worth quoting:
*a §1.1 pair that flips a NEIGHBOURING assertion instead of its named one proves nothing about the
assertion it claims to cover.* The header records that this failure mode is **not hypothetical** — it was
found on this feature as `FINDINGS.md F-002-02`: a declared mutation renamed only a **reason token** while
the refusal **mechanism** survived, so the mutation's declared target still passed.

Every case therefore asserts **both** the flipped exit code **and** the specific closed-set refusal
reason, so a flip caused by a different check cannot be mistaken for the named one.

| Case | Fixture | Clean | Mutated |
| --- | --- | --- | --- |
| `M1` | FR-011: a rule row with an **empty** seam field | ALLOW | REFUSE + a `rule_NAMES_NO_SEAM`-class refusal naming the empty seam |
| `M2` | FR-018: a duplicate `(seam-id, gate-token)` row on a newly declared anchor | ALLOW | REFUSE + `rule_IS_RESTATEMENT` **naming the covering rule** |
| `M3` | FR-010: the no-seam count past the recorded ceiling — `M3a` raises the **count** above a fixed ceiling, `M3b` lowers the **ceiling** below a fixed count | ALLOW | FAIL + `FR-010 ratchet violated` |
| `M4` | SOURCE: the FR-018 pair-collision check deleted from an **out-of-repo copy** of the gate | — | `M2`'s fixture must STOP failing |
| `NEG` | NEGATIVE CONTROL: a correctly bound new rule | — | MUST pass |

`M3a` and `M3b` are a matched pair: if only one direction flipped, the comparison would be hardcoded on
one side. `M4` is the source-level proof that the mechanism, not the reason token, is what refuses.

## Prerequisites

POSIX `sh` (shebang `#!/bin/sh`), the gate, and its `rule_seam_bindings.tsv` plus the no-seam baseline.
The `M4` case copies the gate out of the repo before editing it.

## Usage examples

```bash
sh scripts/gates/cm_rule_binds_to_seam_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `pass=<n> fail=0` — every case held |
| `1` | a case failed |
| `-` | **no environment/BLIND code** |

The last lines are `cm_rule_binds_to_seam_mutation_test.sh: pass=<n> fail=<n>` then
`[ "$fail" -eq 0 ] || exit 1`.

## What a FAIL means, and the top three causes

1. **A case flipped without its named reason** — the exact `F-002-02` shape. The mutation is not proving
   what it claims; look for a neighbouring check that also refuses.
2. **`M3a` or `M3b` alone did not flip** — the ratchet comparison is hardcoded on one side, so the count
   can grow in one direction undetected.
3. **`NEG` failed** — a correctly bound rule is refused. That over-refusal blocks every new rule and is a
   §11.4.201(1) FAIL-bluff.

## Related scripts

- `scripts/gates/cm_rule_binds_to_seam.sh` — the gate; `scripts/gates/rule_seam_bindings.tsv` — its data.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh` — the sibling seam sweep.
- `Constitution.md` §1.1, §11.4.120, §11.4.227(A), §11.4.201(1).

## Last verified

2026-12-05T05:02:00Z — read directly from `scripts/gates/cm_rule_binds_to_seam_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
