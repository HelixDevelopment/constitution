# cm_unchallenged_capability_blocks_release.sh — an unchallenged claim blocks the release

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Walks every row of the §11.4.266 claim-vs-reality ledger and requires, for the
row's CHALLENGE cell, a verdict record at the **candidate artifact fingerprint**
whose value is `PASS`.

It ASSERTS §11.4.266(D): *a capability with no passing challenge is a release
blocker.* Absence blocks exactly as a failing challenge does — this is the
§11.4.135 / §11.4.236 absence-blocks-as-FAIL semantics applied to the claim side,
and it is the reason the ledger is a gate rather than a document.

The ledger is keyed on what the project **advertises** (README, docs, CLI/API
surface, badges), not on the features it knows it has. That direction is the whole
point: a claim with no feature row is invisible to a feature-keyed ledger.

## Prerequisites

- A ledger TSV with a challenge column (`--ledger`, default `$CLAIM_LEDGER` or
  `docs/claim_reality_ledger.tsv`).
- A verdicts TSV with `challenge` / `fingerprint` / `verdict` columns
  (`--verdicts`, default `docs/claim_reality_verdicts.tsv`).
- The candidate fingerprint (`--candidate-fingerprint` or `$CANDIDATE_FINGERPRINT`).
  Every path and the fingerprint are consumer DATA per §11.4.35.

## Usage examples

```bash
bash scripts/gates/cm_unchallenged_capability_blocks_release.sh \
    --root . --candidate-fingerprint "$(cat build/fingerprint.txt)"

# quiet: only the blocking rows are printed
bash scripts/gates/cm_unchallenged_capability_blocks_release.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every ledger row resolved to a `PASS` verdict at the candidate fingerprint |
| `1` | at least one row is unchallenged, unexecuted, or stale — release blocked |
| `2` | BLIND / config: ledger or verdicts unreadable, or no candidate fingerprint |

Verify per release which of `1` and `2` your pipeline treats as "stop"; both must
stop, and a caller that treats `2` as a soft failure is reading a blind run as a
near-pass.

## What a FAIL means, and the top three causes

1. **A row has no challenge at all.** The capability is advertised and nothing
   tests it. Fix: either challenge it, or stop advertising it — a claim nobody can
   check is the §11.4.266 violation.
2. **The challenge exists but was never executed.** A verdict record for a
   *different* fingerprint does not count; the record must be at the candidate's.
   Fix: run the challenge against the candidate build.
3. **The verdict is stale or non-PASS.** A `FAIL`/`SKIP`/`INCONCLUSIVE`/absent
   value blocks. Note a `SKIP` here is *not* an escape — it is an absent
   verification.

The CHALLENGE cell is resolved *structurally*, by resolved header name, never by
substring (§11.4.201(7)(a)) — so renaming a ledger column does not silently
unmatch every row; it FAILs loudly instead. Keep column names stable.

## How §1.1 proves it is not decoration

The paired mutation test removes one row's verdict, retargets another row's verdict
at a stale fingerprint, and sets a third to `SKIP` — each must FAIL. It also
supplies a golden-FALSE ledger where every row has a fresh candidate-fingerprint
`PASS`, which must PASS. A mutation that only deletes the word `PASS` from a
comment is a refused tautology.

## Control-needle aspect (§11.4.201(7)(b))

If the ledger parses to zero rows the gate would be vacuously green. Before
believing a clean run on a new project, confirm the ledger actually yielded rows
(run without `--quiet`), and confirm `--candidate-fingerprint` came from the real
build rather than a placeholder — a fingerprint that matches no verdict store is
the blind zero wearing compliance.

## Internal behaviour

Resolves paths, parses both TSVs with the shared parser, iterates ledger rows,
resolves each challenge by header name, joins to the verdicts table on
`(challenge, candidate fingerprint)`, and counts blocking rows. Prints per-row OK
lines unless `--quiet`.

## Related scripts

- `lib_claim_ledger.sh` — the shared parser (one structural contract, no drift).
- `cm_claim_reality_ledger_complete.sh` — the ledger-completeness sibling.
- `cm_ledger_row_typed_from_closed_vocabulary.sh` — the bluff-type vocabulary gate.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_unchallenged_capability_blocks_release.sh`, 290 lines).
