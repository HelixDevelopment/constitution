# Scope note — SKILL.md frontmatter fix, structural item (round-5 re-scope)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T13:36:17Z |
| Status | active |

## Table of contents

- [Why this item exists](#why-this-item-exists)
- [In scope (this vehicle)](#in-scope-this-vehicle)
- [Round 2 of the structural item](#round-2-of-the-structural-item)
- [Round 4 of the structural item](#round-4-of-the-structural-item)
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
| F6 | owner/group, ACL and extended attributes lost | metadata made equal and checked equal (round 2), or in-place write |
| F6 | no fsync | temp file, directory and in-place write fsynced |
| F2 | 9 reviewer mutants survived | all 9 (plus N20) adopted as killing rows |
| F3 | the bump's mode preservation untested | covered (T3, R5-N20) |
| P2, P3, P4 | the same three members, as pre-existing notes | closed with F1 |

Stated limits (also in `docs/scripts/pi_frontmatter.md`): the concurrency window is narrowed,
not closed; the in-place path is not crash-atomic; the other-owner and "no xattr support"
branches are not exercised by tests; extended attributes the process cannot list (`trusted.*`)
are not seen; a read-only directory gives an in-place (not atomic) write; the bump's `$TMPDIR`
copies survive a SIGKILL.

## Round 2 of the structural item

Round 1 of the independent review (commit `99aeeb05`) returned NO-GO. Its class-enumeration
finding (F-C1) is answered by changing what "kept" means for the replace path: the scope of
round 1 listed what the temporary file must be GIVEN (mode, group, extended attributes) but not
what it must NOT carry from its creation, the order of the calls, or the inode flags. Round 2
names the whole set as one comparable value (`_metadata`: mode with special bits, owner, group,
every listable extended attribute by name and value in both directions, user inode flags),
makes the temporary file's value equal to the target's, CHECKS that it is equal, and otherwise
writes in place. Members found by the review and now closed:

| Finding | Member | Now |
| --- | --- | --- |
| F-S1 | a directory's default ACL added a named-user ACL entry to the document (a permission widening) | inherited attributes the target lacks are removed; equality checked (W31, T10a, T10b) |
| F-S2 | set-group-ID cleared (chmod before an unprivileged chown) | group first, then mode; checked (W32) |
| F-S3 | inode flags (`chattr +d`) lost | user flags copied; checked (W33) |
| F-I1 | no multibyte UTF-8 test | W34, W34b (RV1) |
| F-I2 | same-length concurrent edit, shorter in-place write, read-only directory, bump through a symlink untested | W35, W36, W37, W38, T11 (RV2, RV3, RV6, RV7, RV12) |
| F-I3 | mutant harness without an identity control, kills counted on any FAIL | identity control; each mutant names the checks that must catch it |
| F-D1, F-D3 | guide overstated the guarantee; `read_doc` missing from the interface list; `$TMPDIR` copies | guide updated |

Members of the class this item does NOT close, stated: `trusted.*` and other unlistable
attributes; files a user cannot create here (another owner, immutable, append-only); the
concurrency window and the in-place crash window above.

## Round 4 of the structural item

Review round 3 (commit `fc76c8a9`) returned NO-GO. Its findings fall in two classes, each closed
as a class in this round (the structural round of §11.4.276(E)); the members, the instrument that
enumerated them and the check that now pins each are in
[the convergence assessment](../findings/skill_frontmatter_convergence_round4.md):

- **a write path changes a property it promises to keep**: the in-place path cleared set-user-ID
  and set-group-ID. It now sets the mode back after the write (also after a failed one), or
  refuses before writing when that cannot be done (another user's file, a set-group-ID group the
  writer is not in, file capabilities). Enumerated as a property-by-path matrix (W44);
- **a stated guarantee no check observes**: the fsync, chmod, truncate and rename ORDER, the temp
  file's mode while it holds the new bytes, the byte re-check after the metadata copy, the restore
  on a `KeyboardInterrupt`, and two mutants of round 2 wrongly recorded as equivalent (RM7, RM8).

Members still not closed, stated: files this user cannot make here (covered unit-class only for
the refusals), the `CAP_FSETID` branch, fs-verity, project ids and labels (UNCONFIRMED).

## Re-scoped out of this item (minor, still open)

Each needs its own tracked item (§11.4.302); none is closed here. As of round 2 none of them
has a tracked id yet (review finding F-D2); they are listed for filing in the round-2 hand-back.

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
