# cm_live_evidence_has_real_target_fields.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:01:38Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [What it checks](#what-it-checks)
- [Control needle](#control-needle)
- [Honest boundary](#honest-boundary)
- [Exit codes](#exit-codes)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.289(D)**: a record labelled **live** must carry machine fields proving a **real
target** — the artifact fingerprint read from the target, the identity of what answered, and an
evidence artefact that exists. **§11.4.226(2)** makes the evidence class a property of machine
fields, never of a tag: a bare "live" label is not a class. The gate reads every verdict whose
`evidence_class` is `runtime` (the class that can only come from a real run).

## Usage
```bash
scripts/gates/cm_live_evidence_has_real_target_fields.sh
scripts/gates/cm_live_evidence_has_real_target_fields.sh --quiet
scripts/gates/cm_live_evidence_has_real_target_fields.sh --db path/to/store.db --root .
```

## What it checks
| Check | Obligation |
| --- | --- |
| `C1` | `target_identity` is present and **not** a placeholder (`unknown`, `none`, `n/a`, `tbd`, `todo`, `-`, `?`, `null`) |
| `C2` | `artifact_fingerprint` is present and not a placeholder |
| `C3` | the cited evidence artefact resolves in the tree |
| `C4` | a runtime GREEN pairs a runtime RED on a **different** fingerprint (two artifacts, not one) |

## Control needle
The same checks run against a synthetic record set with one planted violation per check (placeholder
identity, placeholder fingerprint, unresolvable artefact, unpaired GREEN). A missed plant makes the
instrument **BLIND (exit 2)** and no claim is made about the real store.

## Honest boundary
This proves the fields exist and are non-placeholder. It does **not** prove the recorded identity was
the **intended** target, that the answering process was not a test double, or that the fingerprint was
read at run time: identity verification against the target is **§11.4.200**'s flash/read-back seam and
double detection is the deferred `CM-NO-STUB-IN-LIVE-EVIDENCE`. Stated, not claimed.

## Exit codes
`0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no store, or no runtime-class record — latent binding
§11.4.96) · `64` usage.

## Related
- `scripts/gates/cm_live_evidence_has_real_target_fields_mutation_test.sh` — paired §1.1 mutation test
  (empties the placeholder condition; **run**, `MUTATION-TEST: PASS`).
- `docs/owed_gate_implementations.md` §`OWED-GATE-162`.
- `docs/scripts/cm_no_stub_in_live_evidence.md` (the sibling double-detector, still deferred).

## Last verified
2026-12-06 — real store `docs/custody.db`: 60 runtime-class verdicts, `VERDICT: PASS`; paired mutation
test `MUTATION-TEST: PASS`.
