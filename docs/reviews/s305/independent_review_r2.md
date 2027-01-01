# Independent review — §11.4.305 fix R1-01, round 2 (protocol v2, delta only)

**Revision:** 1
**Last modified:** 2026-12-22T08:56:06Z

| Field | Value |
| --- | --- |
| Reviewed commit | `19a3d48fc2750ddb76ff6fc2549c38a38bd8a162` (task/v74-s305-r1-01), base `0b7abe258e0cb21d10bafc78b0d5da87a994a9b0` |
| Clones | `git clone --no-local` of the fix worktree into `/mnt/DATA7TB/helix-work/reviews/s305_r2` (tip) and `/mnt/DATA7TB/helix-work/reviews/s305_r2_base` (checked out at base); origin removed; `env -i`, mktemp HOME, `nice -n 15`; no stash; mutants restored with `git checkout --` |
| Reviewer | Claude Opus 5.5 (`claude-opus-5-5`), separate subagent instance, not the producer |
| Effort | not readable from inside the subagent; no `xhigh` claim (§11.4.231(F.2)) |
| Independence tier | `instance` (single-uid host, §11.4.240(F)) |
| Verdict (change) | **NO-GO** — one blocking regression (R2-01), mechanical, in derived artifacts only |
| Verdict (bodies) | GO for all four locked bodies (text is correct; R2-01 does not touch any locked body) |

## (1) R1-01 closed — yes

New text (identical in `Constitution.md`, `groups/git-and-data-safety.md`, `progressive/rules/11.4.305.md`; changed-line sets hash-equal across the three):

- (D)(5): "a fork that another pin of the project still uses, or that holds a fix whose row is in an open lifecycle state or in state `operator-retained-fork`, or that holds a contribution branch not yet retired under the §11.4.288 amendment note of 2026-12-07, is kept".
- (E): "A fork that a decision retires before any pin (a row still `forked`) is kept while it holds a contribution branch not yet retired under the §11.4.288 amendment note of 2026-12-07, and has its fix commits preserved the same way before it is archived or deleted."

Checks: the undefined "open fix" in (D)(5) is replaced by "a fix whose row is in an open lifecycle state" (the remaining "existing open fix" in (A)(3) is a different, contextually clear use, the R1-06 subject, not the R1-01 phrase). A fork now cannot be archived/deleted while a contribution branch is live; that branch retires only under the §11.4.288 note, whose step (a) bundles every `+` commit (covering reshaped-branch commits that are not recorded fix commits); fix commits on the fork's `main` are bundled by (D)(5)/(E). The keep is bounded: every contribution end in the note (including `abandoned-unreadable` by an (E) decision) retires the branch, so no indefinite keep. No new contradiction with (D)(3), (E), (F), the §11.4.288 note or the §11.4.302 note; no rule now deletes a fork or branch holding unique commits without a bundle.

## (2) Delta scope — only those sentences

`git diff 0b7abe25 HEAD`: 4 files, 7/7 lines. Word diff shows only the two sentences above in the three text copies, plus the TSV canonical-block digest and an appended producer note. Compact blocks (CLAUDE/AGENTS/GEMINI/QWEN) and both notes unchanged.

## (3) Digests — recomputed independently (Python, same extraction as `covenant_propagation_engine.sh:625-664`)

- canonical-block `2a5d8b4a0b6f9e2b4e0290cdd426c66b642b2f810e6c57ba7529945f5cf23390` = TSV col 4.
- compact-block `945f60e929ed0663a3a908bb1aed1b5e9b8ca99d23411c52d8a1e82e7c0c0340` in all 4 carriers = TSV, unchanged from base.
- note §11.4.288 `6d21d715174b7128b1247cebae0b3fd94f5b488f6b4207ce5c0ee16cf3fadaca` in all 5 files = TSV, unchanged.
- note §11.4.302 `119ebed572885e179e1e8334ff0e30d5198b80d7a6d4db4358c3487bc7abb4cc` in all 5 files = TSV, unchanged.

Gates on tip: `cm_covenant_114_305_propagation.sh --root .` PASS (REVIEWED-DIGESTS-MATCH, COMPACT-EXCERPTS-MATCH-SELECTION, 4 byte-identical blocks); `cm_canonical_mirror_body_lockstep.sh` PASS (it takes no `--root`; with `--root` it reports BLIND usage); `cm_gemini_md_lockstep.sh` PASS.

## (4) Digest mutation test — identical to base

`covenant_reviewed_digests_mutation_test.sh`: tip 66 pass / 3 fail; base 66 pass / 3 fail; the same three (VM1, VM2, VM4 "plant did not apply"). Pre-existing, not caused by this fix.

## (5) Reviewer mutants

| id | mutant | result |
| --- | --- | --- |
| RM1 | drop the new keep-clause from `Constitution.md` only | KILLED by propagation gate (REVIEWED-DIGEST-MISMATCH canonical-block) |
| RM2 | drop it from `groups/git-and-data-safety.md` only | survives propagation + mirror-lockstep gates; KILLED by `cm_constitution_index_fresh.sh` (once the index is fresh) |
| RM3 | drop it from `progressive/rules/11.4.305.md` only | survives propagation and index-fresh; KILLED by `progressive/generate_split.py --check` (per-rule sha256) |

RM2/RM3 led to R2-01.

## Findings

| id | finding_layer | severity | evidence | finding |
| --- | --- | --- | --- | --- |
| R2-01 | source-defect | **regression — blocks** (protocol v2 (H): a regression from the fix delta blocks) | base: `cm_constitution_index_fresh.sh` PASS, `progressive/generate_split.py --check` "reproducible (319 artifact(s), byte-identical)" rc 0. tip: index-fresh FATAL "diverged field(s): generated_from … source_sha256"; split `--check` "DRIFT differs: catalog.json, rules_manifest.json" rc 1 | The fix edited `Constitution.md` and hand-edited two generated outputs but did not regenerate `constitution_index.yaml`, `progressive/catalog.json`, `progressive/rules_manifest.json`. Verified cure: in the tip clone, `python3 progressive/generate_split.py` + `python3 scripts/anchors/constitution_generate.py generate --source Constitution.md --groups-dir groups --index-out constitution_index.yaml` change only those 3 files (6 lines: `source_sha256`, commit, `generated_at`, per-rule sha256) and leave `groups/` and `progressive/rules/11.4.305.md` byte-identical (so the hand edits equal generator output); both checks then PASS. No locked body changes, so the body digests and GO lines below stay valid. Round-3 check: delta-only — run the two checks and confirm the commit touches only those 3 files. |
| R2-02 | process-doc | minor | fixer report: "*.html exports NOT regenerated" | `Constitution.html` (and any twin carrying §11.4.305) not regenerated. `cm_universal_markdown_export_sync.sh` is mtime-based and fails on both base and tip in a fresh clone (6 vs 14 violations, clone mtimes), so no reliable base/tip difference was measured; follow-up, already known to the fixer. |

R1-02..R1-10: re-read against the new text; none became worse than minor-class. They remain acceptable follow-ups.

## Per-body decisions (independent-digests check)

- canonical-block: GO — R1-01 closed; delta only the two sentences; digest verified.
- compact-block: GO — re-read in full this round (the CLAUDE.md block at digest 945f60e9…, identical in AGENTS/GEMINI/QWEN and in the main checkout). It is a selection of whole canonical sentences (gate COMPACT-EXCERPTS-MATCH-SELECTION) covering Terms, (A), (B), (C), (D)(3)/(D)(6), (E), (F), (H), (I) with `[…]` elisions and a canonical-authority pointer. It contains no sentence that permits deleting a fork or branch: the only retention reference sends decision (3) to "the retention rule of clause (D)(5)" (now the fixed rule), and the `abandoned-unreadable` path bundles `+` commits first. No contradiction with the fixed canonical text; no secrets or account names.
- note §11.4.288: GO (round 1 GO; unchanged digest).
- note §11.4.302: GO (round 1 GO; unchanged digest).

REVIEWED-DIGEST 11.4.305 canonical-block 2a5d8b4a0b6f9e2b4e0290cdd426c66b642b2f810e6c57ba7529945f5cf23390 GO
REVIEWED-DIGEST 11.4.305 compact-block 945f60e929ed0663a3a908bb1aed1b5e9b8ca99d23411c52d8a1e82e7c0c0340 GO
REVIEWED-DIGEST 11.4.305 note 6d21d715174b7128b1247cebae0b3fd94f5b488f6b4207ce5c0ee16cf3fadaca GO
REVIEWED-DIGEST 11.4.305 note 119ebed572885e179e1e8334ff0e30d5198b80d7a6d4db4358c3487bc7abb4cc GO

## Verdict

Change: **NO-GO** on R2-01 (regression: two generated-artifact checks pass on base and fail on tip). The fix is mechanical: run the two generators and commit the 3 regenerated files. The four body texts are GO and their digest lines above stay valid, because R2-01 changes no locked body. Once R2-01 is fixed, the change is GO-with-follow-ups (R2-02, R1-02..R1-10).
