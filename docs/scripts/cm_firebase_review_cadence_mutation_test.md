# cm_firebase_review_cadence_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:19:57Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §1.1 paired-mutation meta-test for `CM-AF-FIREBASE-REVIEW-CADENCE` (§11.4.47). It proves that
every arm of the cadence gate is load-bearing, in both directions (§11.4.201(1)) — a gate that fires
for the wrong reason is as broken as one that never fires.

Each arm plants exactly one condition and asserts the gate fails for THAT reason:

- the mandated script absent → FAIL (existence);
- the script present but not executable → FAIL (executable);
- one pipeline stage literal removed → FAIL naming the stage;
- one dedup tier literal removed → FAIL naming the tier;
- the script's own self-test red → FAIL (behaviour, never inferred from the structure literals).

And the arms that must NOT fire, which is the half that keeps the gate from being a deadlock:

- a fresh review record for a blocking trigger → PASS;
- an absent record for a non-blocking trigger → PASS (a sweep is not a gate);
- no binding with `--require-binding` off → SKIP, exit 4;
- `--require-binding` on → FAIL, exit 1;
- a corrupt record → ERROR, exit 2 ("BLIND, not stale").

The gate is pointed at each fixture copy through `--script`, so every mutation is a real edit to a
real file the gate then executes — not a flag that changes the answer.

## Prerequisites

- `bash`, `awk`, `jq`, `mktemp`.
- `scripts/gates/cm_firebase_review_cadence.sh` and `scripts/firebase/review_round.sh`.
- No credential and no Firebase project: this harness plants none and calls nothing live.

## Usage examples

Run the whole harness:

```sh
scripts/gates/cm_firebase_review_cadence_mutation_test.sh
```

Confirm a single arm, e.g. that a stale record fails a blocking trigger:

```sh
scripts/gates/cm_firebase_review_cadence_mutation_test.sh 2>&1 | grep stale-record
```

## Edge cases

- **Single-occurrence literals only.** The stage-removal mutation deletes the `dedup:` line from the
  review script's STAGES table, which is that literal's ONLY occurrence in the file. A token that
  appeared in three places would make the mutation non-load-bearing, so the harness deliberately
  picks the one that appears once and says why in a comment.
- **`jq` writes each fixture record.** A record without `completed_at` is separately exercised: the
  review pass refuses to certify freshness from a timestamp-less record.
- **Corrupt record fixture.** A hand-written `{not json at all` file proves the BLIND arm; it is never
  parsed as an empty document.
- **The real script is also exercised.** The final arm runs the gate with no fixtures at all and
  asserts this hub's honest SKIP, so the "no Firebase here" outcome is asserted rather than assumed.
- **Exactly one VERDICT line, last.** Every arm asserts it, because a caller that reads the tail for
  the verdict must be able to trust the tail.

## Internal behaviour

Fixtures live in one temp tree removed on exit. Fresh/stale records are produced with `date -u -d`, so
the age computation is real rather than mocked; only the RECORD is synthetic, and a synthetic record
is a fixture INPUT, not a stand-in for the system under test (§11.4.289). Nothing here is cited as
evidence that Firebase review works.

## Related scripts

- `scripts/gates/cm_firebase_review_cadence.sh` — the gate under test.
- `scripts/firebase/review_round.sh` — the pass whose copies are mutated.
- `docs/scripts/review_round.md` — the pass contract, including its fixture-vs-live boundary.

## Last verified

2026-12-05 — 13 arms, 0 failures (5 planted-defect FAILs, 2 must-not-fire PASSes, 2 SKIP-vs-require
arms, 1 BLIND arm, 1 executable arm, 1 absent-script arm, 1 real-script arm).
