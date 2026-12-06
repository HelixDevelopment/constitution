# cm_unchallenged_capability_blocks_release_mutation_test.sh — the §1.1 proof that a fingerprint cannot rescue an unchallenged capability from a comment or a neighbour's row

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:16:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The two carrier cases — the naive implementation trap](#the-two-carrier-cases-the-naive-implementation-trap)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_unchallenged_capability_blocks_release.sh`
(`CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`, §11.4.266(D)). The gate asserts a release is blocked when
any advertised capability's challenge is **absent**, **never executed**, or executed only at a **stale
fingerprint**.

Fifteen sub-cases, in a disposable `mktemp -d` scratch tree (§11.4.84):

- the anchor's own **golden-FALSE fixture** — "a fully-populated ledger whose every row has a fresh
  candidate-fingerprinted PASS verdict" — MUST NOT fire it;
- each of the three blocking classes §11.4.266(D) names MUST fire it;
- restoring PASSes again.

### The two carrier cases — the naive implementation trap

The obvious implementation of a fingerprint check is "does the candidate fingerprint appear in the verdict
store". Both carrier cases defeat that:

| Carrier case | Required |
| --- | --- |
| the candidate fingerprint present ONLY on a **different challenge's row** (with this row's challenge name appearing only inside that row's **free text**) | MUST still **FAIL** |
| the candidate fingerprint present ONLY inside an inert `#` comment | MUST still **FAIL** |

Both are §11.4.201(7)(a): a mention is not a match. The first is the subtler of the two — the correct
challenge name appears in the file, just not as a row key, so a substring scan sees a fully-evidenced row.

## Prerequisites

`bash`, `mktemp -d`, and the gate. Everything runs in the scratch tree; the real repository is not touched.

## Usage examples

```bash
bash scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not — the gate is decoration |
| `-` | **no environment/BLIND code** |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=15 fail=0`.

## What a FAIL means, and the top three causes

1. **The "different challenge's row" carrier case passed** — a fingerprint is being accepted from a row
   that does not belong to the capability. Every unchallenged capability can then borrow a neighbour's
   PASS, which is a §11.4.266 release-gate bluff.
2. **The golden-FALSE fixture fired** — a fully-populated, freshly-fingerprinted ledger is refused. That
   over-refusal blocks a compliant release (§11.4.201(1)).
3. **The comment carrier case passed** — a fingerprint in a `#` comment satisfies the check.

## Related scripts

- `scripts/gates/cm_unchallenged_capability_blocks_release.sh` — the gate.
- `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh` — the same carrier discipline applied to ledger typing.
- `Constitution.md` §1.1, §11.4.266, §11.4.201(1)(7)(a).

## Last verified

2026-12-05T05:16:00Z — read directly from
`scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh` (lines 1–34 and the tail). Not executed here.
