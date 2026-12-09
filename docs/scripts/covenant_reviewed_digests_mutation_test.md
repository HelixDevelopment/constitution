# covenant_reviewed_digests_mutation_test.sh — §1.1 paired test of the reviewed-digest lock

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T12:00:00Z |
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
| review | the recorder role. `producer: <text>`: recorded by the author of the change, not yet independently reviewed. `independent-review: <review-file> <sha256>[ <text>]`: the review file is a repository-relative path of a file tracked in git, whose sha256 is the one given and which holds the exact line `REVIEWED-DIGEST <anchor> <body> <digest> GO`. Any other start, a bare `independent-review:` label, or a review file that is absent, outside the repository, untracked, changed, without that GO line or naming another digest is BLIND (exit 2) |

The lock applies only in the canon repository (the `--root` is the repository the engine lives in). There, an
absent pack is BLIND, never "no lock". A consumer that vendors the canon gets a `REVIEWED-DIGESTS-NOT-APPLICABLE`
line. A malformed or duplicated row of any anchor makes every propagation gate BLIND (exit 2).

Row floor (added 2026-12-08, structural re-scope; extended in the second structural round): when an anchor is in
the engine's static list `_CPE_DIGEST_FLOOR` (today `11.4.305`) or its canonical block names the pack, it MUST have a
`canonical-block` row and a `compact-block` row; deleting either FAILs (`REVIEWED-DIGESTS-ROWS-MISSING`, exit 1).
The static list exists because the round-1 review of the re-scope switched the text-based floor off by deleting the
rows and the pack name from the canonical text in one edit (mutant M10). A `producer: ` row prints `REVIEWED-DIGESTS-MATCH-PRODUCER-RECORDED`
so a reader sees the text is not yet independently reviewed; with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` such a row
FAILs (`REVIEWED-DIGESTS-NOT-INDEPENDENT`). The release seam `scripts/release/lib/require_independent_digests.sh`
runs every gate with rows under that switch and is wired into `scripts/release/release_all.sh` step VALIDATE, so a
release refuses while any locked digest is producer-recorded (review finding F5: before the seam, nothing set the
switch).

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
| ROLE-* | a review field outside the role set (exit 2); a `producer: ` row with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` (exit 1); a `producer: ` row without it (exit 0, PRODUCER-RECORDED) | as listed |
| M9b, M9c | the re-scope reviewer's mutants: a forged bare `independent-review:` label under the strict switch, alone and after an injected fragment with re-recorded digests | exit 2 BLIND (a bare label proves nothing) |
| F1 to F7 | the review file absent, a `../` path outside the repository, untracked, changed after it was named, without a GO line, naming a stale digest, saying NO-GO | exit 2 BLIND |
| F8 | every row bound to a tracked review file holding its GO line, strict switch | exit 0, bound to a tracked review file |
| F9 | one row still producer-recorded, strict switch | exit 1 NOT-INDEPENDENT |
| F10 | rows bound, then a locked body changed (NM1) | exit 1 MISMATCH |
| F11, F12 | every row deleted and the pack name removed from the canonical text; the same with `_CPE_DIGEST_FLOOR` emptied in the engine copy | exit 1 (static floor); exit 0 (proves the floor is load-bearing) |
| H1 to H4 | the release seam: refuses producer digests; accepts the F8 sandbox; BLIND with the pack absent or a gate wrapper missing | exit 1, 0, 2, 2 |
| V1 to V7 | step 4/8 VALIDATE of `release_all.sh`, extracted from the script and run with stubbed helpers: canonical root with the pack deleted; producer digests; bound reviews; a bare consumer root; the seam missing; a consumer root with a pack; a canonical root with pack and engine deleted | refused, refused, ok, not applicable, refused, refused, refused |
| VM1 to VM4 | mutants of step 4: the step never runs (the round-2 reviewer's MR2-6, verbatim); the round-2 pack-file guard; the seam's failure not counted; the canonical-repository condition dropped | each killed |
| IC1 to IC4 | the two lines of `release_all.sh` that derive `IS_CONSTITUTION`, extracted and run: equal roots; a project root reached through a symlinked constitution root; different roots; the derived value fed into step 4 on the V7 root | 1, 1, 0, refused |
| ICM1 | the round-3 reviewer's RN11, verbatim: `&& IS_CONSTITUTION=1` planted as `=0` | killed (step 4 says "not applicable" on the V7 root) |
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

Second structural round, 2026-12-08 (review finding F5): the old ROLE-INDEPENDENT case accepted a bare
`independent-review:` label; with the review-file binding in place it went RED (exit 2), which is the reviewer's
M9b, and F8 replaces it with a real tracked review file. The F and H cases use a local `git init` in the sandbox
(index only, no commit, no remote). RED: this test against the engine of `45550003` failed 13 of 53 cases (the
binding, the static floor and the seam did not exist); GREEN: 57 of 57
(`docs/qa/anchor_305_round2_2026-12-08/`).

## Prerequisites

`bash`, `python3` (used only to plant texts and drop rows), coreutils, `git` (local index only), and in the
repository: `Constitution.md`,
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
3. The independent reviewer writes a review file, has it tracked in the repository, with one line
   `REVIEWED-DIGEST <anchor> <body> <digest> GO` per locked body, and records each row as
   `independent-review: <review-file> <its sha256> <text>`. A digest recorded by the author before any review is
   recorded as `producer: <text>`; the author never writes an `independent-review:` row.
4. Re-anchor any plant of this test and of `covenant_clause_assertions_mutation_test.sh` that the change broke.

## Honest boundary

The lock proves that a locked body is byte-for-byte the text that was recorded. It does not prove that the text
is right; that stays the review's job, and the review field says what kind of record it is. Whoever can edit the
pack, or create and track a review file, can bind a digest: the binding proves that a tracked file with a GO line
exists and has not changed, not who wrote it, so on a single-uid host it is instance-tier separation at best
(§11.4.240(F)). The static floor is engine code that a producer could also edit; tests and review cover it. The lock
covers the bodies listed in the pack and nothing else.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_reviewed_digests`).
- `scripts/gates/covenant_reviewed_digests.tsv` — the recorded digests.
- `scripts/gates/covenant_clause_assertions_mutation_test.sh` — the paired test of the pinned-literal layer.
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the gate with rows today.
- `scripts/release/lib/require_independent_digests.sh` — the release seam that runs it under the strict switch.

## Last verified

2026-12-09 (fourth structural round, review finding R3-3): 72 of 72 cases passed (exit 0), three runs
(`docs/qa/anchor_305_round4_2026-12-09/runs/`). RED: with RN11 planted in `release_all.sh`, IC1, IC2 and IC4 fail
(68 pass, 4 fail; ICM1's plant cannot apply to an already-mutated file)
(`docs/qa/anchor_305_round4_2026-12-09/red_is_constitution_rn11.txt`).
2026-12-08 (second structural round): 57 of 57 cases passed (exit 0), three runs
(`docs/qa/anchor_305_round2_2026-12-08/`). Earlier: structural re-scope, 39 of 39; round 5, 30 of 30.

Third structural round, 2026-12-09 (review finding R2-1): step 4 VALIDATE skipped the seam when the digest pack file
was missing, and the old H5 only grepped the release script for the call. In the canonical repository the step now
runs the seam unconditionally, and H5 is replaced by V1 to V7, which run the step itself. RED: the V cases against the
round-2 `release_all.sh` failed V1 and V4
(`docs/qa/anchor_305_round3_2026-12-09/red_digest_test_round2_release_all.txt`).
