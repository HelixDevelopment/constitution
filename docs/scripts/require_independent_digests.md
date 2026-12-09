# require_independent_digests.sh — release seam of the reviewed-digest lock

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T12:00:00Z |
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

- `scripts/release/release_all.sh` — calls the seam in step 4/8 VALIDATE. In the canonical repository the call is
  unconditional: a missing digest pack or a missing seam fails the step. Only a consumer root that has neither the
  digest pack nor the propagation engine reports "not applicable".
- `scripts/release/tag_and_release.sh` and `scripts/release_tag.sh` — since the fourth structural round (review
  finding R3-6) both run the same decision before they create a tag: in the repository the script lives in, or where a
  digest pack or the propagation engine exists, the seam runs and a refusal or a missing seam stops the tag; a
  consumer root with neither prints "not applicable". Tested by `tests/release/test_tag_and_release.sh` (C60 to C64)
  and `tests/release/test_release_tag_digest_seam.sh` (T1 to T5, mutants M1 and M2).
- `scripts/gates/lib/covenant_propagation_engine.sh` — `_cpe_reviewed_digests`.
- `scripts/gates/covenant_reviewed_digests_mutation_test.sh` — cases H1 to H4 and V1 to V7 (with mutants VM1 to VM4) test this seam;
  the V cases run step 4 of `release_all.sh` itself, extracted from the script
  ([guide](covenant_reviewed_digests_mutation_test.md)).

## Last verified

2026-12-09 (fourth structural round): the derivation of `IS_CONSTITUTION` is now run by IC1 to IC4 (RN11 killed);
`test_release_all.sh` installs a no-op seam in its fixtures and adds FS1 (seam missing: no tag) and FS2 (seam exits
1: no tag); the two tag scripts call the seam (C60 to C64; T1 to T5)
(`docs/qa/anchor_305_round4_2026-12-09/`).
2026-12-09 (third structural round): H1 to H4 passed; V1 (canonical root, pack deleted: refused), V2 (producer
digests: refused), V3 (bound reviews: ok), V4 (bare consumer root: not applicable), V5 (seam missing: refused), V6
(consumer root with a pack: refused) and V7 (canonical root, pack and engine deleted: refused) passed; mutants VM1 (the
round-2 reviewer's MR2-6, step never runs), VM2 (the round-2 pack-file guard), VM3 (failure not counted) and VM4
(canonical condition dropped) were killed (`docs/qa/anchor_305_round3_2026-12-09/`). The former H5 was a grep of the
release script and is replaced by the V cases.
2026-12-08: H1 (refuses producer digests, exit 1), H2 (accepts bound reviews, exit 0), H3 and H4 (BLIND, exit 2) and
H5 (wired) passed (`docs/qa/anchor_305_round2_2026-12-08/`).
