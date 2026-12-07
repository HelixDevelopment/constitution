# cm_no_narrative_only_pass_mutation_test.sh — the §1.1 proof that "PASSWORD" is not a PASS claim

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:46:00Z |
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

The paired mutation for `cm_no_narrative_only_pass.sh` (`CM-NO-NARRATIVE-ONLY-PASS`, §11.4.262(C)).
The gate asserts that a written `PASS` claim cites nearby machine evidence; a prose PASS with no
evidence is the §11.4 narrative-only bluff.

Seven sub-cases in a disposable `mktemp -d` scratch tree (§11.4.84):

| Case | Fixture | Required |
| --- | --- | --- |
| `T1` | golden-GOOD: a free-text report whose PASS claim cites a nearby `evidence:` line, plus a JSON report auto-OK'd | PASS |
| `T2` | the `evidence:` citation removed | FAIL, `NARRATIVE_PASS_NO_EVIDENCE` |
| `T3` | restore | PASS |
| `T4` | the manifest declares a report path that does not exist | FAIL, `DECLARED_REPORT_MISSING` |
| `T5` | restore | PASS |
| `T6` | **false-positive guard**: a report containing only the substring `PASSWORD`, repeatedly, and never a standalone `PASS` token | PASS |
| `T7` | restore | PASS |

`T6` is the whole point. A substring match on `PASS` fires on `PASSWORD`, `BYPASS`, `COMPASS` — and this
repository's reports discuss credentials constantly. The case pins the **word boundary**: if the gate
loses it, every security report becomes a false narrative-PASS finding, which is a §11.4.201(1)
FAIL-bluff serious enough to get the gate switched off.

`T1` also encodes the second rule: a `PASS` is acceptable **only** with a nearby `evidence:` line, so the
gate is proximity-based rather than "does the document mention evidence anywhere".

## Prerequisites

`bash`, `mktemp -d`, and the gate. Everything runs in the scratch tree.

## Usage examples

```bash
bash scripts/gates/cm_no_narrative_only_pass_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case behaved incorrectly |
| `-` | **no environment/BLIND code** |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=7 fail=0`.

## What a FAIL means, and the top three causes

1. **`T6` failed** — the word boundary is gone; `PASSWORD` is being read as a PASS claim. Fix before
   anything else, because this failure mode makes the gate unusable on the reports that matter most.
2. **`T2` passed** — a PASS with no evidence is accepted, i.e. the gate has become a formality.
3. **`T4` passed** — a declared report that does not exist is ignored, so "no narrative PASS" is being
   asserted about a document nobody read (§11.4.201(6)).

## Related scripts

- `scripts/gates/cm_no_narrative_only_pass.sh` — the gate.
- `scripts/gates/cm_machine_evidence_at_every_gate_mutation_test.sh`, `cm_evidence_analyzer_self_validated_mutation_test.sh` — the rest of the §11.4.262 family.
- `Constitution.md` §1.1, §11.4.262, §11.4.201(1).

## Last verified

2026-12-05T04:46:00Z — read directly from `scripts/gates/cm_no_narrative_only_pass_mutation_test.sh`
(lines 1–36 and the tail). Not executed here.
