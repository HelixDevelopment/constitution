# cm_evidence_analyzer_self_validated_mutation_test.sh — the §1.1 proof that an evidence analyzer must be able to fail

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:45:00Z |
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

The paired mutation for `cm_evidence_analyzer_self_validated.sh`
(`CM-EVIDENCE-ANALYZER-SELF-VALIDATED`, §11.4.262(D) / §11.4.107(10)). The gate asserts that every
declared evidence analyzer is executable, names **all three** fixture classes, and passes its own
`--selftest`.

This is the "an oracle that passes its golden-bad fixture is itself the bluff" rule made mechanical:
an analyzer that only ever proves the happy path cannot be distinguished from one that always says
PASS.

Fourteen sub-cases in a disposable `mktemp -d` scratch tree (§11.4.84), each mutation followed by a
restore:

| Case | Mutation | Expected reason |
| --- | --- | --- |
| `T1` | golden-GOOD: executable, all three fixture classes named, `--selftest` exits `0` | PASS |
| `T2` | executable bit stripped | FAIL, `NOT_EXECUTABLE` |
| `T4` | the `golden-bad` fixture-class marker removed | FAIL, `GOLDEN_BAD_FIXTURE_MISSING` |
| `T6` | the `negative-control` marker removed | FAIL, `NEGATIVE_CONTROL_FIXTURE_MISSING` |
| `T8` | `--selftest` now exits non-zero | FAIL, `SELFTEST_FAILED` |
| `T10` | the manifest declares an analyzer whose script does not exist | FAIL, `ANALYZER_SCRIPT_MISSING` |
| `T12` | **false-positive guard (a)**: manifest exists but declares zero analyzers | PASS (vacuous) |
| `T13` | **false-positive guard (b)**: manifest file absent entirely | PASS (vacuous) |
| `T3`,`T5`,`T7`,`T9`,`T11`,`T14` | restores | PASS each time |

`T4` and `T6` are the two that matter most: each removes one *fixture class* while leaving the
analyzer running and its happy path green. Only a gate that demands the class notices, which is why
the class list is part of the assertion rather than left to the analyzer's own test.

## Prerequisites

`bash`, `mktemp`, the gate, and the analyzer manifest. Everything runs in the scratch tree; the real
repository is never touched.

## Usage examples

```bash
bash scripts/gates/cm_evidence_analyzer_self_validated_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case behaved incorrectly |
| `-` | **no environment/BLIND code** |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=14 fail=0` (the runner reads the last twelve
lines).

## What a FAIL means, and the top three causes

1. **`T8` passed** — an analyzer whose own self-test fails is accepted. Every verdict it produces
   from then on is uncited evidence (§11.4.262).
2. **`T4` or `T6` passed** — the fixture-class requirement is not enforced, so an analyzer can
   satisfy the gate with a golden-good fixture only and still be structurally unable to produce a
   negative result.
3. **`T12`/`T13` failed** — declaring nothing, or having no manifest, is treated as a violation. The
   honest-boundary case must be vacuous (§11.4.201(1)).

## Related scripts

- `scripts/gates/cm_evidence_analyzer_self_validated.sh` — the gate.
- `scripts/gates/cm_badge_self_validated_mutation_test.sh` — the same three-fixture-class discipline applied to the badge computer.
- `Constitution.md` §1.1, §11.4.262, §11.4.107(10), §11.4.201(1).

## Last verified

2026-12-05T03:45:00Z — read directly from
`scripts/gates/cm_evidence_analyzer_self_validated_mutation_test.sh` (lines 1–60 and the tail). Not executed here.
