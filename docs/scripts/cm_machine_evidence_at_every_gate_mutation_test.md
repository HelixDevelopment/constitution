# cm_machine_evidence_at_every_gate_mutation_test.sh — the §1.1 proof that all four §11.4.108 layers are accepted and a tampered evidence file is caught

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:43:00Z |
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

The paired mutation for `cm_machine_evidence_at_every_gate.sh`
(`CM-MACHINE-EVIDENCE-AT-EVERY-GATE`, §11.4.262(A)(B)(E)). The gate asserts every declared gate carries
machine-created, content-addressed evidence whose declared `sha256` matches the file, at the layer the
claim requires.

Twelve sub-cases in a disposable `mktemp -d` scratch tree (§11.4.84):

| Case | Fixture | Required |
| --- | --- | --- |
| `T1` | golden-GOOD: all **four** legal §11.4.108 layers declared (`SOURCE`, `ARTIFACT`, `RUNTIME_ON_CLEAN_TARGET`, `USER_VISIBLE`), each with an existing non-empty evidence file whose declared `sha256` matches | PASS |
| `T2` | one row's layer corrupted to an illegal token | FAIL, `INVALID_LAYER` |
| `T4` | one row's evidence file deleted | FAIL, `EVIDENCE_MISSING` |
| `T6` | one row's evidence file truncated to zero bytes | FAIL, `EVIDENCE_EMPTY` |
| `T8` | one row's evidence file **tampered after its `sha256` was recorded** | FAIL, `EVIDENCE_HASH_MISMATCH` |
| `T10` | manifest exists but declares ZERO rows | PASS (vacuous) |
| `T11` | manifest file absent entirely | PASS (vacuous) |
| `T3`,`T5`,`T7`,`T9`,`T12` | restores | PASS each time |

`T1` is a false-positive-guard proof in disguise: it declares **all four** legal layer values at once, so
a layer validator that only accepts one of them cannot pass it. That is a materially stronger check than
one golden-good row at a single layer.

`T8` is the content-addressed tamper detector (§11.4.207): an evidence file whose bytes changed after the
hash was recorded is stale evidence being cited as current.

## Prerequisites

`bash`, `sha256sum`, `mktemp -d`, and the gate. Everything runs in the scratch tree; the real repository
is never touched.

## Usage examples

```bash
bash scripts/gates/cm_machine_evidence_at_every_gate_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every sub-case behaved as required |
| `1` | at least one sub-case behaved incorrectly |
| `-` | **no environment/BLIND code** |

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=12 fail=0`.

## What a FAIL means, and the top three causes

1. **`T8` passed** — a tampered evidence file is accepted. Every "machine evidence exists" claim then
   rests on whatever bytes are on disk now, not on what was measured.
2. **`T6` passed** — a zero-byte evidence file counts. The cheapest possible bluff becomes sufficient.
3. **`T10`/`T11` failed** — a manifest declaring nothing is a violation, refusing the honest
   zero-claim state (§11.4.201(1)).

## Related scripts

- `scripts/gates/cm_machine_evidence_at_every_gate.sh` — the gate.
- `scripts/gates/cm_evidence_analyzer_self_validated_mutation_test.sh`, `cm_no_narrative_only_pass_mutation_test.sh` — the rest of the §11.4.262 family.
- `Constitution.md` §1.1, §11.4.262, §11.4.108, §11.4.207, §11.4.201(1).

## Last verified

2026-12-05T04:43:00Z — read directly from
`scripts/gates/cm_machine_evidence_at_every_gate_mutation_test.sh` (lines 1–50 and the tail). Not executed here.
