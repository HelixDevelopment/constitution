# cm_zero_findings_audit_sweep_mutation_test.sh — the §1.1 proof that a comment naming a class counts as covering it, and that rule T10 says so

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:23:00Z |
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

The paired mutation for `cm_zero_findings_audit_sweep.sh`
(`CM-ZERO-FINDINGS-AUDIT-SWEEP`, §11.4.261(B)). The gate asserts the sweep exists, is executable, names all
ten finding-vocabulary classes plus three fixture classes, and passes its own `--selftest`.

Eleven sub-cases in a disposable `mktemp -d` scratch tree (§11.4.84):

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: executable, all 10 vocabulary + 3 fixture classes named, `--selftest` exits `0` | PASS |
| `T2` | executable bit stripped | `NOT_EXECUTABLE` |
| `T4` | the "bluff" vocabulary-class line removed | `BLUFFS_CLASS_MISSING` |
| `T6` | the "negative-control" fixture-class marker removed | `NEGATIVE_CONTROL_FIXTURE_MISSING` |
| `T8` | `--selftest` now exits non-zero | `SELFTEST_FAILED` |
| `T10` | script deleted entirely | `SWEEP_SCRIPT_MISSING` |
| `T11` | **false-positive guard**: vocabulary classes named ONLY inside a `#`-comment block, never in executable code | MUST STILL PASS |
| `T3`,`T5`,`T7`,`T9`,`T12` | restores | PASS each time |

`T11` is the honest boundary, stated by the script itself: **presence in source is this gate's contract.**
It does not — and statically cannot — prove the sweep's classes are behaviourally enforced. A gate that
demanded a comment-free mention would refuse a legitimate implementation, so the comment case is a
deliberate PASS rather than an oversight.

## Prerequisites

`bash`, `mktemp -d`, the sweep `scripts/audit/zero_findings_sweep.sh`, and the gate.

## Usage examples

```bash
bash scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required (`MUTATION-TEST-SUMMARY: pass=11 fail=0`) |
| `1` | at least one sub-case did not |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **`T2`/`T10` passed** — the sweep script is missing or non-executable and the gate reports the vocabulary
   as present. Every "zero findings" claim downstream rests on a sweep that cannot run.
2. **`T8` passed** — a sweep whose own self-test fails is accepted. That is the §11.4.107(10) case: an
   instrument that cannot demonstrate its own correctness is not an instrument.
3. **`T11` failed** — a comment-only mention is refused. That is the over-refusal this case exists to
   prevent.

## Related scripts

- `scripts/gates/cm_zero_findings_audit_sweep.sh` — the gate.
- `scripts/audit/zero_findings_sweep.sh` — the sweep under test.
- `scripts/gates/cm_every_finding_closed_or_tracked_mutation_test.sh`, `cm_zero_findings_monotone_ratchet_mutation_test.sh` — the rest of the §11.4.261 family.
- `Constitution.md` §1.1, §11.4.261, §11.4.107(10), §11.4.201(1).

## Last verified

2026-12-05T05:23:00Z — read directly from `scripts/gates/cm_zero_findings_audit_sweep_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
