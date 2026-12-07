# cm_firebase_review_cadence.sh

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

`scripts/gates/cm_firebase_review_cadence.sh` enforces §11.4.47 element 1 — the Firebase review
cadence — in three parts:

1. **existence** — `scripts/firebase/review_round.sh` is present at its mandated path and is
   executable. A rule in force over a script that is not there is the silent-gap class
   §11.4.227(A) names.
2. **completeness** — the script carries the seven §11.4.47 pipeline stages and the three-tier dedup
   vocabulary. This is a STRUCTURE check on the mechanism and is deliberately never reported as
   evidence of behaviour: a script can carry every literal and still be broken.
3. **behaviour** — the script's own 34-assertion fixture self-test is run (§11.4.108: source and RUN
   the invariant, do not grep it), and then the script is EXECUTED in `--mode check` for the trigger
   under test, with its verdict becoming this gate's verdict.

The result is a freshness question answerable mechanically — pre-build < 24 h, pre-flash < 24 h,
pre-tag < 6 h are BLOCKING; `daily` and `post-deployment-burn-in` are non-blocking sweeps — instead
of an operator remembering to look.

**On this repository the gate SKIPs**, and that is the honest outcome: the constitution hub has no
Firebase project, no credential and no fetch seam, and §11.4.289 forbids inventing one. The SKIP
carries the review pass's own closed reason code and names what would have to exist. It is **not a
pass**: a release seam consuming this gate MUST treat exit 4 as "no evidence" (§11.4.135 — absence of
a verdict blocks exactly as a FAIL does), which is exactly what `--require-binding` makes mechanical.

## Prerequisites

- `bash`, `awk`, and `scripts/firebase/review_round.sh`.
- For a PASS: a consumer binding plus a fresh review record. For a SKIP: nothing.
- No credential is read by the gate itself; the review pass it invokes handles that.

## Usage examples

The default call — pre-build trigger, project binding discovered as usual, SKIP on a host with no
Firebase:

```sh
scripts/gates/cm_firebase_review_cadence.sh
```

A release seam, where "no evidence" must block:

```sh
scripts/gates/cm_firebase_review_cadence.sh --trigger pre-tag --require-binding
```

Point the gate at a different trigger, binding or report directory:

```sh
scripts/gates/cm_firebase_review_cadence.sh --trigger daily --config config/firebase.conf --out qa-results/firebase_review
```

Skip the behavioural run (reported as narrowed evidence, never silently):

```sh
scripts/gates/cm_firebase_review_cadence.sh --skip-selftest
```

## Edge cases

- **Script absent** → exit 1 FAIL, with a control needle proving the existence probe can see a file
  that IS there, so the absence is an observation.
- **Script present, not executable** → exit 1 FAIL: a mandated script nothing can run is the same
  fiction in a new file.
- **One stage or tier literal missing** → exit 1 FAIL naming the exact missing element.
- **Red self-test** → exit 1 FAIL. The structure literals are NOT read as proof of behaviour.
- **Unbound host** → exit 4 SKIP carrying `firebase_review_not_bound`, unless `--require-binding`
  turns it into exit 1.
- **Corrupt review record** → exit 2 ERROR ("BLIND, not stale"), because an unreadable record and an
  old record are different facts.
- **Non-blocking trigger with no record** → exit 0 PASS: `daily` and burn-in are sweeps, and failing
  them would be a §11.4.201(1) false refusal.

## Internal behaviour

The gate never computes freshness itself: it runs the review script's `--mode check` and maps
0/1/2/4 onto its own PASS/FAIL/ERROR/SKIP. One implementation of the freshness rule, so the gate and
a human running the pass can never disagree. `--script <path>` exists so the paired mutation test can
point the gate at a deliberately broken copy and prove each arm is load-bearing — the mutation is a
real edit to a real file the gate then runs, never a flag that changes the answer.

## Related scripts

- `scripts/firebase/review_round.sh` — the review pass this gate runs and asserts.
- `scripts/gates/cm_firebase_review_cadence_mutation_test.sh` — the paired §1.1 mutations.
- `docs/scripts/review_round.md` — the review pass contract, including its credential rules.

## Last verified

2026-12-05 — `bash -n` clean, `shellcheck -S warning` clean, 13/13 mutation arms pass. The gate has
never returned PASS in this repository, because no Firebase review can run here; that is the recorded
state, not an omission.
