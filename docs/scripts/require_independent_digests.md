# require_independent_digests.sh — release seam of the reviewed-digest lock

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it exists](#why-it-exists)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a refusal means, and the top three causes](#what-a-refusal-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/release/lib/require_independent_digests.sh` runs the `CM-COVENANT-114-<N>-PROPAGATION` gate of every anchor
that has rows in `scripts/gates/covenant_reviewed_digests.tsv`, or is in the engine's static digest floor
`_CPE_DIGEST_FLOOR`, with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1`. Under that switch the gate refuses a digest recorded by
the producer and accepts only a digest bound to a tracked review file that holds its GO line. Any non-zero gate
refuses the release. `scripts/release/release_all.sh` runs it in step 4/8 VALIDATE.

## Why it exists

The round-1 review of the §11.4.305 structural re-scope (2026-12-08, finding F5) found that the gate refused a
producer-recorded digest only under the switch, and that no hook, release step or pre-build run set it, so the
refusal existed only on paper; it also found that the `independent-review:` label was a self-declared string. The
label is now bound to a tracked review file, and this script is the seam that sets the switch.

## Prerequisites

`bash`, coreutils, `git`, and in the repository the digest pack, the engine and each gate wrapper it runs.

## Usage examples

```bash
bash scripts/release/lib/require_independent_digests.sh
bash scripts/release/lib/require_independent_digests.sh --root /path/to/canon-repository
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every such gate passed with digests bound to tracked review files |
| `1` | a gate failed (a producer-recorded digest, a changed locked body, a missing row) or was BLIND |
| `2` | the script could not run (no digest pack, a gate wrapper missing, the floor unreadable) |

## What a refusal means, and the top three causes

1. `REVIEWED-DIGESTS-NOT-INDEPENDENT`: the digests are still recorded by the producer. This is the expected state
   until an independent review (§11.4.209) writes its review file and re-records the rows; the author never writes
   an `independent-review:` row to get past the seam.
2. BLIND on a review file: the file named in a row is absent, untracked, changed after it was named, lacks the
   `REVIEWED-DIGEST <anchor> <body> <digest> GO` line, or names another digest. Re-record after the review.
3. `REVIEWED-DIGEST-MISMATCH`: a locked text changed after its digests were recorded; it needs a new review.

## Honest boundary

The seam proves each locked body matches a digest whose row names a tracked review file holding a GO line. It does
not prove who wrote that file: on a single-uid host the separation is the instance tier at best (§11.4.240(F)). At the
time of writing every §11.4.305 digest is producer-recorded, so this seam refuses a release until the independent
review records its own; that is the intended state, not a defect.

## Related scripts

- `scripts/release/release_all.sh` — calls the seam in step 4/8 VALIDATE.
- `scripts/gates/lib/covenant_propagation_engine.sh` — `_cpe_reviewed_digests`.
- `scripts/gates/covenant_reviewed_digests_mutation_test.sh` — cases H1 to H5 test this seam
  ([guide](covenant_reviewed_digests_mutation_test.md)).

## Last verified

2026-12-08: H1 (refuses producer digests, exit 1), H2 (accepts bound reviews, exit 0), H3 and H4 (BLIND, exit 2) and
H5 (wired) passed (`docs/qa/anchor_305_round2_2026-12-08/`).
