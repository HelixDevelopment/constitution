# cm_unchallenged_capability_blocks_release_mutation_test.sh — the §1.1 proof that a fingerprint cannot rescue an unchallenged capability from a comment or a neighbour's row

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-07T08:54:49Z |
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

Twenty-five sub-cases, in a disposable `mktemp -d` scratch tree (§11.4.84):

- the anchor's own **golden-FALSE fixture** — "a fully-populated ledger whose every row has a fresh
  candidate-fingerprinted PASS verdict" — MUST NOT fire it;
- each of the three blocking classes §11.4.266(D) names MUST fire it;
- restoring PASSes again.

### The CONDITION cases (T16–T23) — the EVENT, not the claim

`§11.4.266(D)` blocks a row "whose challenge is **absent**", and a ledger cell only **NAMES** a challenge.
So the fixture PLANTS each named challenge as a real file under `$D/tests/` (`plant_challenges`), and the
CONDITION cases flip that FILE while asserting the records did not move:

| Case | Tree | Records | Required |
| --- | --- | --- | --- |
| T16 | `tests/audio.sh` deleted | ledger + verdict store byte-identical (`records_fp`) | MUST **FAIL** `CHALLENGE_NOT_FOUND` |
| T17 | same file re-planted | untouched | MUST **PASS** (live re-evaluation, not a stuck FAIL) |
| T18 | row re-pointed at `tests/missing.sh` | — | MUST **FAIL** |
| T22 | `tests/audio.sh` absent, `suite/audio.sh` present | — | MUST **FAIL** (basename is not a path, §11.4.201(7)(a)) |
| T23 | `tests/audio.sh` re-planted beside `suite/audio.sh` | — | MUST **PASS** |
| T24 | cell `tests/*.sh`, two matching files | — | MUST **PASS** (a wildcard set is present iff it matches ≥ 1 file) |
| T25 | same wildcard cell, no matching file | — | MUST **FAIL** `CHALLENGE_NOT_FOUND` |

`records_fp` is what makes those cases CONDITION rather than RECORD mutations: the ledger and the
verdict store hash identically across the flip, so no record edit can account for the FAIL→PASS
polarity — only the tree can (§11.4.201(6): a record join is not an event).

### The two false-positive guards (T19, T21)

The gate resolves a challenge path only for cells whose SHAPE is a path; it must not refuse the others:

| Guard | Required |
| --- | --- |
| T19 a COMMAND-shaped cell (`bash tests/route.sh`) naming a file that IS present | MUST **PASS** |
| T20 the same cell with the file deleted | MUST **FAIL** (proves the path extraction is load-bearing) |
| T21 an OPAQUE registered identifier (`helixqa:video-bank-v2`) | MUST **PASS** **and** be counted `unresolved=1` in the SUMMARY |

T21 is the §11.4.201(1)/(6) pair in one case: refusing an identifier this gate cannot resolve would be a
false-positive refusal that teaches a consumer to stop running the gate; reporting it as verified would be
a false null. It is counted and reported instead.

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

Machine-parsed summary: `MUTATION-TEST-SUMMARY: pass=25 fail=0`.

## What a FAIL means, and the top three causes

1. **A CONDITION case passed while the challenge was missing from the tree** — the gate is resolving a
   VERDICT ROW (a claim about a run performed elsewhere) instead of the challenge ARTIFACT, so an
   advertised capability can be entirely unchallenged and still release. This is the defect the pair was
   repaired for on 2026-12-07 (measured RED: T16/T18/T20/T21/T22 failed against the unfixed gate, which
   printed `OK challenge='tests/audio.sh'` with that file absent).
2. **One of the two carrier cases passed** — a fingerprint is being accepted from a row that does not
   belong to the capability. Every unchallenged capability can then borrow a neighbour's PASS, which is a
   §11.4.266 release-gate bluff.
3. **The golden-FALSE fixture fired, or T19/T21 was refused** — a fully-populated, freshly-fingerprinted
   ledger, a command-shaped cell naming a present file, or an opaque registered identifier is refused.
   That over-refusal blocks a compliant release (§11.4.201(1)).

## What the pair still does NOT prove (§11.4.6)

The verdict ROW remains a CLAIM: a case where the challenge exists and carries a fresh `PASS` passes even
though nothing in this pair RUNS that challenge. Proving the record was written by running it belongs to
§11.4.115(F) (harness-written verdicts), §11.4.268 (tamper evidence) and §11.4.240 (producer≠verifier) —
not to this pair. An opaque-cell row is likewise counted `unresolved`, never resolved.

## Related scripts

- `scripts/gates/cm_unchallenged_capability_blocks_release.sh` — the gate.
- `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary_mutation_test.sh` — the same carrier discipline applied to ledger typing.
- `Constitution.md` §1.1, §11.4.266, §11.4.201(1)(7)(a).

## Last verified

2026-12-07 — read directly from
`scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh` and EXECUTED: 25/25 sub-cases
pass; the five CONDITION/false-positive cases (T16, T18, T20, T21, T22) were observed failing against the
pre-repair gate before the gate fix landed (RED before GREEN), and T25 pins the wildcard branch added with
the repair.
