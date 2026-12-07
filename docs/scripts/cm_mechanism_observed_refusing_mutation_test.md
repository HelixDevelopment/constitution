# cm_mechanism_observed_refusing_mutation_test.sh — the §1.1 proof that a dangling first-refusal reference is refused

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:44:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The named flip and the surgical guard](#the-named-flip-and-the-surgical-guard)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_mechanism_observed_refusing.sh` (`CM-MECHANISM-OBSERVED-REFUSING`, T229).
The gate answers the question *after* "is the mechanism implemented": has it ever been observed
refusing, with the observation recorded at a resolvable reference?

The mutation is behavioural and one line: it **removes the RESOLUTION check on `first_refusal_ref`**, so
a reference that points at nothing is accepted merely because the field is non-empty. Every literal
string the gate matches on is left in place — the header puts it exactly: *the mutated gate still says
"a pointer to no record is not a record", it just no longer checks.*

## The named flip and the surgical guard

| Requirement | Assertion |
| --- | --- |
| MUST flip PASS → FAIL | `MOR-A3-DANGLING-REF-REFUSED` |
| MUST stay PASS | `MOR-A1-UNOBSERVED-REF-REFUSED` |
| MUST stay PASS | `MOR-A2-OBSERVED-ADMITTED` |

`MOR-A1` and `MOR-A2` are the two obvious polarities (an absent reference is refused; a genuine
observation is admitted). `MOR-A3` is the middle case they both miss: a reference that is *present but
dangling*. A gate with only A1 and A2 would pass this mutation, because "non-empty" satisfies A1's
negation and A2 never looks at resolution.

## Prerequisites

POSIX `sh`, the shared harness `scripts/gates/lib/gate_mutation_harness.sh`, and the gate. `gm_report`
verifies the tracked target's `sha256` is unchanged across the run (§11.4.84 single-resource-owner) and
returns `0` only when no assertion failed.

## Usage examples

```bash
sh scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID ===` |
| `1` | `=== PAIR NOT DEMONSTRATED (<n> failed) ===`, or the tracked file changed during the run |
| `-` | **no environment/BLIND code** |

The script is three lines of real work — `gm_pair mutate_drop_ref_resolution MOR-A3-… MOR-A1-… MOR-A2-…`
then `gm_report; exit $?` — which is the cleanest example in the tree of declaring *which specific
assertion* a mutation is aimed at.

## What a FAIL means, and the top three causes

1. **`MOR-A3` did not flip** — a dangling reference counts as an observation. Every "we have seen this
   refuse" claim can then be satisfied by a typo, which is the §11.4.115(F) bluff at the evidence layer.
2. **`MOR-A1` or `MOR-A2` flipped** — the mutation was too broad or the two assertions share a code
   path. If they share one, one of them is redundant and that is a finding about the gate.
3. **`gm_report` reported the tracked file changed** — the mutation wrote in place (§11.4.84 violation).

## Related scripts

- `scripts/gates/cm_mechanism_observed_refusing.sh` — the gate.
- `scripts/gates/cm_first_refusal_observed_mutation_test.sh` — the sibling FR-022 pair; this gate asks the next question.
- `scripts/gates/lib/gate_mutation_harness.sh` — the shared `gm_*` harness.
- `Constitution.md` §1.1, §11.4.115(F), §11.4.84.

## Last verified

2026-12-05T04:44:00Z — read directly from
`scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh` (lines 1–20 and the tail). Not executed here.
