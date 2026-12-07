# cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh — the §1.1 proof that a NOTES-column mention cannot rescue or condemn a row

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:41:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Control-needle aspect](#control-needle-aspect)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_ledger_row_typed_from_closed_vocabulary.sh`. The gate asserts a ledger row's
**TYPE column** is drawn from the closed §11.4.16 vocabulary, and — because the same words appear all
over a ledger — this pair is built around the §11.4.201(7)(a) **carrier** problem.

Two carrier cases, exercised in **both** directions, and they are the reason the file matters:

| Carrier case | Required |
| --- | --- |
| an invented type in the TYPE column while a NOTES column merely **mentions** a valid closed-set word | MUST still **FAIL** — a whole-row substring scan would wrongly PASS |
| a valid type in the TYPE column while a NOTES column merely **mentions** an invented word | MUST still **PASS** — a whole-row substring scan would wrongly FAIL |

The header states plainly that this is *the single most common false finding in this codebase*, so both
polarities are pinned rather than only the dangerous one. Thirteen sub-cases in total, in a disposable
`mktemp -d` scratch tree (§11.4.84 — never the real working tree): golden-GOOD passes, each mutation
class fails with the right reason, and each restore passes again (the gate re-evaluates live, never
stuck).

## Prerequisites

`bash`, `mktemp -d`, and the gate. Everything happens in the scratch tree.

## Usage examples

```bash
bash scripts/gates/cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case did not — the gate is decoration |
| `-` | **no environment/BLIND code** |

The machine-parsed summary is `MUTATION-TEST-SUMMARY: pass=13 fail=0`; the full-suite runner reads the
last twelve lines and the case lines carry fail words such as `correctly FAILED`.

## What a FAIL means, and the top three causes

1. **The "carrier must not rescue" case passed** — the gate scans the whole row for a closed-set word, so
   any note mentioning "Bug" satisfies the TYPE check. Every mistyped row then passes.
2. **The "carrier must not condemn" case failed** — conversation notes are being read as the type, so a
   correct row is refused because its prose mentioned something else. That is a §11.4.201(1) FAIL-bluff.
3. **A restore case failed** — the gate caches its verdict across files, making everything after it
   untrustworthy.

## Control-needle aspect

Both carrier cases are needles on the **column boundary**: the first proves the instrument can still see
a bad TYPE despite a good word elsewhere, the second proves it does not fire on a good TYPE despite a
bad word elsewhere. Without the second, "no false findings" would be an untested claim.

## Related scripts

- `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh` — the gate.
- `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh` — the sweep whose ledger rows this typing applies to.
- `Constitution.md` §1.1, §11.4.16, §11.4.201(1)(7)(a), §11.4.261.

## Last verified

2026-12-05T04:41:00Z — read directly from
`scripts/gates/cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh` (lines 1–34 and the tail).
Not executed here.
