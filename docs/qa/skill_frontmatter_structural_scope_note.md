# Scope note — SKILL.md frontmatter fix, structural item (round-5 re-scope)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T18:34:49Z |
| Status | active |

## Table of contents

- [Why this item exists](#why-this-item-exists)
- [In scope (this vehicle)](#in-scope-this-vehicle)
- [Re-scoped out of this item (minor, still open)](#re-scoped-out-of-this-item-minor-still-open)
- [Pre-existing, to be filed (§11.4.302)](#pre-existing-to-be-filed-114302)

## Why this item exists

Round 5 of the independent review of `vehicle/skill-frontmatter-fix` (tip `7949d188`) returned
NO-GO with three findings of one class: the write path of the three header tools
(`backfill_md_metadata.py`, `doc_header_scaffold.py`, `doc_revision_bump.sh`) was not
byte-exact or metadata-preserving, and its tests covered only first-time claims. By operator
decision (option (a), relayed) that vehicle keeps what it proved, and the class is a NEW
structural item with a fresh budget (R_max 5, §11.4.276), on `vehicle/skill-frontmatter-structural`
from `7949d188`. The old vehicle's history is not edited.

## In scope (this vehicle)

The class: "a tool write changes bytes or file properties it was not asked to change, or loses
someone else's edit". Members, all handled by ONE writer (`pi_frontmatter.read_doc` /
`write_guarded` / `commit_bytes`, the bump through `--commit`), which replaces the earlier write
code rather than adding a layer over it:

| Finding | Member | Now |
| --- | --- | --- |
| F1 | CR LF turned into LF on write | kept: the edit is spliced into the original bytes |
| F1 | invalid UTF-8 written back as U+FFFD | kept (surrogate escapes); backfill skips such a file |
| F1 | a concurrent edit reverted by the write | refused (disk compared with the snapshot just before each write) |
| F1 | a hard link split by the replace | written in place, link kept |
| F6 | owner/group, ACL and extended attributes lost | group and every extended attribute copied, or in-place write |
| F6 | no fsync | temp file, directory and in-place write fsynced |
| F2 | 9 reviewer mutants survived | all 9 (plus N20) adopted as killing rows |
| F3 | the bump's mode preservation untested | covered (T3, R5-N20) |
| P2, P3, P4 | the same three members, as pre-existing notes | closed with F1 |

Stated limits (also in `docs/scripts/pi_frontmatter.md`): the concurrency window is narrowed,
not closed; the in-place path is not crash-atomic; the other-owner and "no xattr support"
branches are not exercised by tests.

## Re-scoped out of this item (minor, still open)

Each needs its own tracked item (§11.4.302); none is closed here.

- **F4** (source-defect, minor): backfill prints `DONE` and counts a changed file for a write the
  writer refused. Exit status and the "write errors" line are honest.
- **F5** (source-defect, minor): the tools' loaders catch `Exception` only; a module raising
  `SystemExit(0)` at import makes them exit 0 with no output.
- **F7** (process-doc, minor): no `Roadmap-Item:` trailer resolves (§11.4.293(A)); the commits
  say "UNFILED - owed".
- **F8** (process-doc, nit): round-5 RED reported as 140/32, reviewer measured 141/31; cause
  UNEXPLAINED.

## Pre-existing, to be filed (§11.4.302)

- **P1**: 52 of 2975 tracked docs have the `| Field | Value |` table glued to the next body
  line (a GFM table row). Whether backfill caused them is UNCONFIRMED.
- **X7 / M14**: 8 gates print an empty `--help` (the gate's git-env scrub breaks its own help
  awk); `cm_doc_revision_header_present_mutation_test.sh` M14 fails on this vehicle, its
  parent and its base alike.
- **P5** (new, measured on `7949d188`): `cm_full_suite_manifest_complete.sh` fails on the
  committed tree with 4 census files lacking a manifest row and a stale guide census block;
  none of them is touched by this item.
- **P6** (new, measured on this vehicle): `cm_script_docs_ratchet.sh` fails (live 157 against
  a checked-in ceiling of 19, 10 classes). The one `scripts/testing/` member it lists is
  `live_model_matrix.py` (no guide), from the base commit, not from this item.
