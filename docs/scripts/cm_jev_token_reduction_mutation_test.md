# cm_jev_token_reduction_mutation_test.sh — the §1.1 proof that an inflated AFTER cannot pass the token-reduction gate

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:31:00Z |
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

The paired mutation for `cm_jev_token_reduction.sh` (`CM-JEV-TOKEN-REDUCTION`, §11.4.283). The gate
asserts the decision layer's measured BEFORE/AFTER token claim: AFTER must be ≤ BEFORE (or the project's
declared floor), accounted on provider `usage` fields, with at least one decision served per gated
tool-call class.

The mutations target the three ways a token-reduction claim can be faked:

| Id | Mutation | Clause attacked |
| --- | --- | --- |
| primary | `after.jsonl` replaced with a copy of `before.jsonl` whose usage fields are inflated ×1.2 | clause 3, AFTER > BEFORE — `MUTATION SURVIVED: inflated AFTER passed — gate is a bluff` |
| `B` | a differing `MODEL` key | the comparison must be between like workloads |
| `C` | empty BEFORE/AFTER | `MUTATION C SURVIVED: empty BEFORE/AFTER passed vacuously` |
| `D` | the gate produces a verdict without a real pair | `MUTATION D SURVIVED: gate produced a verdict (rc <n>) without a real pair` |

`C` and `D` are the false-null pair, and they are the reason this file matters: two empty files and a
genuine zero-reduction both look like "no increase" to a naive comparison. `D` goes further — it asserts
that the gate must not produce *any* verdict when it has no real pair, so a BLIND result cannot be
expressed as a number.

The inflated-AFTER case is deliberately a **×1.2 copy of the real file** rather than a fabricated one:
it keeps every field shape valid, so only the arithmetic can catch it.

## Prerequisites

`bash`, `jq`, `python3`, `mktemp`, the gate, and the recorded BEFORE/AFTER `usage` captures. The three
tools are preflighted (`rc 2` = cannot determine). A GREEN run on the genuine fixture harness is
required first; otherwise `SETUP FAILURE: gate not GREEN on genuine fixture harness`, exit `2`.

## Usage examples

```bash
bash scripts/gates/cm_jev_token_reduction_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `PASS: cm_jev_token_reduction.sh genuinely discriminates (GREEN genuine / RED mutated)` |
| `1` | `FAIL: mutation test detected a bluff gate` |
| `2` | cannot determine: a required tool is missing, or the baseline was not GREEN |

## What a FAIL means, and the top three causes

1. **The primary mutant survived** — a token increase is reported as a reduction. The §11.4.283 claim is
   then unsupported and every downstream "we save tokens" statement inherits it.
2. **`C`/`D` survived** — empty or absent pairs are being read as agreement. This is the same
   false-null class the rest of the repository has been bitten by; an unmeasured pair must be BLIND.
3. **`B` survived** — a comparison across different models is accepted, so the numbers are not
   comparable and the reduction is meaningless even if it is real.

## Related scripts

- `scripts/gates/cm_jev_token_reduction.sh` — the gate.
- `scripts/jev/jev-token-proof.sh` — the harness that produces the BEFORE/AFTER captures.
- `scripts/gates/cm_jev_detection_mutation_test.sh`, `cm_jev_wiring_mutation_test.sh`, `cm_jev_bootstrap_idempotent_mutation_test.sh` — the rest of the Jev family.
- `Constitution.md` §1.1, §11.4.283, §11.4.141, §11.4.201(6).

## Last verified

2026-12-05T04:31:00Z — read directly from `scripts/gates/cm_jev_token_reduction_mutation_test.sh`
(lines 1–22 and the tail). Not executed here.
