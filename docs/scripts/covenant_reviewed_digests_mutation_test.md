# covenant_reviewed_digests_mutation_test.sh — §1.1 paired test of the reviewed-digest lock

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T18:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why the lock exists](#why-the-lock-exists)
- [The data pack](#the-data-pack)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Changing a locked text](#changing-a-locked-text)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/covenant_reviewed_digests_mutation_test.sh` is the paired §1.1 test of the reviewed-digest
step (`_cpe_reviewed_digests`) in `scripts/gates/lib/covenant_propagation_engine.sh`. That step reads the data
pack `scripts/gates/covenant_reviewed_digests.tsv` and, for the anchor a `CM-COVENANT-114-<N>-PROPAGATION` gate
checks, compares the sha256 of every locked body with the digest recorded for it. Any difference makes the gate
FAIL (exit 1).

The test copies the governance files, the engine, the data packs and two gate wrappers into a `mktemp`
sandbox, removes the anchor's rows from the clause-assertion pack in that copy (so that only the digest step
can catch a change), plants known texts, runs the real gate and checks its exit code and output. It never edits
the tracked tree, and it proves that with a sha256 check of the texts, the engine and both packs at the end.

## Why the lock exists

Rounds 2, 3 and 4 of the independent review of §11.4.305 (2026-12-07) each found the compact carrier text, the
canonical text or the §11.4.288 amendment note changed in meaning while every gate stayed green. Lockstep
compares the carriers with each other, and the pinned literals of `covenant_clause_assertions.tsv` guard only
the sentences that carry a pinned phrase; in round 4 ten reviewer mutations (NM1 to NM10) survived. Adding more
pins had been the fix of two rounds and missed the class each time (§11.4.250), so round 5 locks the whole text:
a change to a locked body fails until a new digest is recorded after a new independent review (§11.4.142,
§11.4.209). The pinned literals stay as a second layer that names which clause changed.

## The data pack

`scripts/gates/covenant_reviewed_digests.tsv`, five tab-separated fields per row (the full format is in the
file's header):

| Field | Values |
| --- | --- |
| anchor | e.g. `11.4.305` |
| body | `canonical-block` (the block in `Constitution.md`), `compact-block` (the block in every carrier), `note` (one line, in `Constitution.md` and in every carrier, that starts with the locator) |
| locator | `-` for the two block kinds; the note line's leading literal for `note` |
| sha256 | 64 lower-case hex digits |
| review | the recorder role, then who recorded the digest, when, and which review it reflects. It MUST start with `producer: ` (recorded by the author of the change, not yet independently reviewed) or `independent-review: ` (recorded or confirmed by an independent review); any other start is BLIND (exit 2) |

The lock applies only in the canon repository (the `--root` is the repository the engine lives in). There, an
absent pack is BLIND, never "no lock". A consumer that vendors the canon gets a `REVIEWED-DIGESTS-NOT-APPLICABLE`
line. A malformed or duplicated row of any anchor makes every propagation gate BLIND (exit 2).

Row floor (added 2026-12-08, structural re-scope): when an anchor has any row in the pack, it MUST have a
`canonical-block` row and a `compact-block` row; deleting either FAILs (`REVIEWED-DIGESTS-ROWS-MISSING`, exit 1),
so deleting a row cannot switch the lock off. A `producer: ` row prints `REVIEWED-DIGESTS-MATCH-PRODUCER-RECORDED`
so a reader sees the text is not yet independently reviewed; with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` such a row
FAILs (`REVIEWED-DIGEST-NOT-INDEPENDENT`), which is how a release seam can demand an independent record.

## The cases

| Case | What it does | Expected |
| --- | --- | --- |
| D0 BASELINE | nothing | exit 0, `REVIEWED-DIGESTS-MATCH` |
| NM1 to NM10 | the round-4 reviewer's mutations, adopted verbatim (§11.4.276(D)): compact, canonical and §11.4.288-note edits | exit 1, `REVIEWED-DIGEST-MISMATCH` |
| M302 | the §11.4.302 amendment note edited identically in all five files | exit 1 |
| G1 OUTSIDE-LOCK | an edit of another anchor's canonical text (§11.4.304) | exit 0: no false refusal outside the lock (§11.4.201(1)) |
| G2 FOREIGN-ROOT | `--root` a tree that is not the canon repository | exit 0, `REVIEWED-DIGESTS-NOT-APPLICABLE` |
| G3 OTHER-ANCHOR | the §11.4.304 gate on the baseline | exit 0 and no digest line (an anchor with no row is unaffected) |
| P1 PACK-ABSENT | the pack deleted | exit 2 BLIND |
| P2 to P5 | a four-field row, a malformed digest, a body outside the closed set, a duplicated row | exit 2 BLIND |
| P6 ENGINE-MUTANT | the digest step's call disabled in the engine copy, then NM1 | exit 0: proves the NM1 FAIL comes from the step |
| ROW-&lt;body&gt; | a mutation of each locked body | exit 1 |
| ROW-&lt;body&gt;-DELETED | the same mutation with that one row deleted from the pack | note row: exit 0 (each row is load-bearing on its own); block row: exit 1 from the row floor alone, with no MISMATCH line |
| EM1 to EM4 | the §11.4.288 note edited in the carriers only; the note duplicated; the canonical block duplicated; the root reached through a symlinked parent | exit 1, 1, 2, 1 |
| TM1 | every row of the anchor deleted | exit 1 (row floor: the canonical block names the pack) |
| ROLE-* | a review field outside the role set (exit 2); a `producer: ` row with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` (exit 1); a `producer: ` row without it (exit 0, PRODUCER-RECORDED); an `independent-review: ` row with it (exit 0) | as listed |
| UNTOUCHED | sha256 of the tracked texts, engine and packs before and after | unchanged |

RED first, measured on 2026-12-08 against the text and engine of commit `4403d5b2`, with no digest step and no
pack: 27 of the 30 cases failed; only G1, G3 and UNTOUCHED passed, which hold with or without the step
(`docs/qa/anchor_305_round5_2026-12-07/red_digest_test_head.txt`). The first GREEN run then showed that case P5
was itself broken: it appended a row with a `grep` that read and wrote the same file, which GNU grep and ugrep
refuse, so the pack never got its duplicate row. The case now reads the row first, checks that one was found,
and then appends it.

Structural re-scope, 2026-12-08 (vehicle anchor2): the sandbox engine copy now also has the compact-excerpt
step removed (that layer has its own test, `covenant_compact_excerpts_mutation_test.sh`), and the NM1-NM3 and NM8
plants were moved to the same clause in the excerpt text. RED: this test against the engine and pack of commit
`4a941797` failed 12 of 39 cases (`docs/qa/anchor_305_structural_2026-12-08/red_digest_test_on_4a941797_engine.txt`);
EM1-EM3 pass on that engine too, so they close a test gap, not an engine defect. Engine mutants OM1-OM3 (row floor
off, role check off, strict switch ignored) are each killed (`own_engine_mutants.txt` in the same folder).

## Prerequisites

`bash`, `python3` (used only to plant texts and drop rows), coreutils, and in the repository: `Constitution.md`,
the four carriers, `scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`,
`scripts/lib/gate_env_override.sh`, the anchors and clause-assertion packs, and the §11.4.305 and §11.4.304
wrappers. Without the digest pack the test still runs and reports RED.

## Usage examples

```bash
bash scripts/gates/covenant_reviewed_digests_mutation_test.sh
TMPDIR=/path/to/scratch bash scripts/gates/covenant_reviewed_digests_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected |
| `1` | at least one case not as expected (the case and the gate's last output lines are printed) |
| `2` | environment error: a prerequisite file or `python3` missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. D0 fails with `REVIEWED-DIGEST-MISMATCH`: a locked text changed without a new digest. Do not record a new
   digest to make the test pass; the change needs a new independent review first (see below).
2. A plant reports "found N times": the planted wording no longer occurs exactly once, usually because the
   locked text changed after a review. Re-anchor the case to the current text in the same change that records
   the new digest.
3. P6 fails: the step's call in the engine was renamed or moved; update the plant to the new call.

## Changing a locked text

1. Make the change and run the propagation gate: it prints the computed digest of every changed body.
2. Have the change independently reviewed (§11.4.142, §11.4.209).
3. Record the new digest in `covenant_reviewed_digests.tsv`, with a review field that names the review. A digest
   recorded by the author before any review must say so in its review field.
4. Re-anchor any plant of this test and of `covenant_clause_assertions_mutation_test.sh` that the change broke.

## Honest boundary

The lock proves that a locked body is byte-for-byte the text that was recorded. It does not prove that the text
is right; that stays the review's job, and the review field says what kind of record it is. Whoever can edit the
pack can re-record a digest: the lock makes a change visible and forces the pack edit into the same commit, it is
not an access control (§11.4.240). The lock covers the bodies listed in the pack and nothing else.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_reviewed_digests`).
- `scripts/gates/covenant_reviewed_digests.tsv` — the recorded digests.
- `scripts/gates/covenant_clause_assertions_mutation_test.sh` — the paired test of the pinned-literal layer.
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the gate with rows today.

## Last verified

2026-12-08 (structural re-scope): 39 of 39 cases passed (exit 0)
(`docs/qa/anchor_305_structural_2026-12-08/green_digest_test.txt`). Earlier: round 5, 30 of 30.
