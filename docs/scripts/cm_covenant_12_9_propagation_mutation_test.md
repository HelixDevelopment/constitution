# cm_covenant_12_9_propagation_mutation_test.sh — the §1.1 proof for `CM-COVENANT-12-9-PROPAGATION`, written from a real adversarial review

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:33:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Anchors are matched verbatim](#anchors-are-matched-verbatim)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_covenant_12_9_propagation.sh` (§12.9 / `CM-COVENANT-12-9-PROPAGATION`).
Unlike the `§11.4.N` propagation family — whose mutation harness is shared and mechanical — this
one carries its own case list, and that list is a record of what an earlier version of the gate
got **wrong**.

The `P`/`G`/`F`/`E` cases are the mutations an independent adversarial review wrote against the
previous gate (review 2026-12-04). Two false PASSes and one false refusal all survived the
previous version:

| Case | Fixture | Required | Why |
| --- | --- | --- | --- |
| `P1` | carrier lists the axes but mentions only `§12.90` | FAIL | **was: false PASS** — a prefix-sharing anchor must not satisfy `§12.9` |
| `P1b` | carrier mentions only `§12.9zzz` | FAIL | **was: false PASS** |
| `G` | a non-carrier mentions only `§12.61` / `§12.111` / `§12.121` | PASS | **was: false REFUSAL** — sub-anchor citations must not be read as the anchor |
| `F` | canon heading `### §12.9` with no title | PASS | **was: false REFUSAL** |
| `E6` | `Constitution.md` unreadable | exit `2` | **was: `1` + "duplicated"** — an unread document was reported as a content defect |

Plus the regressions the fixes could silently reintroduce: `M-B5` reverts the whole-token boundary
to a bare substring match (`P1` must flip to PASS), and `M-B6` removes the canon readability guard
and swallows grep's exit 2 again (`E6` must flip to `1`).

## Anchors are matched verbatim

Anchors are matched with **no escape interpretation**, so a UTF-8 anchor such as `§` or an em dash
cannot be silently mangled; use `$'...'` where the anchor needs a real newline. A **missing anchor
fails the case, never passes it** — the conservative-safe default for a fixture whose own anchor
string has rotted.

## Prerequisites

`bash`, `mktemp`, `python3` (used for exact-text mutation of a copied gate), and the gate under
test. Fixtures live in a `mktemp -d` removed by a trap; the repository is never touched
(§11.4.84). `chmod 644 "$D/Constitution.md"` is restored before the summary, so a case that made
it unreadable cannot leak into the next.

## Usage examples

```bash
bash scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh
bash scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaved as required |
| `1` | `FAIL` count non-zero |
| `-` | **no environment/BLIND code** |

**Finding — no `2`, and `E6` makes that visible.** The suite *expects* the gate to exit `2` for an
unreadable canon, but this test's own contract has no `2`, so a harness-level environment failure
is reported as a case failure. Reported to the conductor. The printed summary is
`total: PASS=<n> FAIL=<n>`.

## What a FAIL means, and the top three causes

1. **`P1`/`P1b` passed** — the whole-token boundary regressed (`M-B5` is the deliberate version).
   A `§12.90` citation then satisfies `§12.9`, and the propagation gate stops meaning anything.
2. **`G` or `F` failed** — the gate is now over-refusing: sub-anchor citations or a title-less
   canon heading are legitimate shapes, and refusing them blocks healthy work (§11.4.201(1)).
3. **`E6` returned `1`** — an unreadable `Constitution.md` is being reported as a content defect
   instead of BLIND. Every subsequent verdict in that run is meaningless.

## Related scripts

- `scripts/gates/cm_covenant_12_9_propagation.sh` — the gate.
- `docs/scripts/cm_covenant_12_9_propagation.md` — the gate's own guide.
- `scripts/gates/lib/covenant_propagation_mutation_engine.sh` — the shared harness the §11.4.N family uses (this anchor has its own).
- `Constitution.md` §12.9, §1.1, §11.4.227(B), §11.4.201(1).

## Last verified

2026-12-05T03:33:00Z — read directly from
`scripts/gates/cm_covenant_12_9_propagation_mutation_test.sh` (lines 1–30 and the tail). Not executed here.
