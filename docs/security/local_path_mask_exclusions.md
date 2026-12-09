# Local-user path masking — forms, exclusions and what is kept

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T11:10:00Z |
| Status | active |

Scope: item CON-584 (identity strings in tracked text), §11.4.10 and §11.4.303. This document
explains the masking of the local operator account name in path-shaped strings, the regression
gate that keeps it masked, and every file the masking deliberately left untouched.

## Contents

- [1. One definition of the forms](#1-one-definition-of-the-forms)
- [2. The regression gate](#2-the-regression-gate)
- [3. Declared exclusions](#3-declared-exclusions)
- [4. Kept on purpose: mentions that are not local paths](#4-kept-on-purpose-mentions-that-are-not-local-paths)
- [5. How the tracker database was masked](#5-how-the-tracker-database-was-masked)

## 1. One definition of the forms

`scripts/security/local_user_path_scan.py` is the only place the forms are defined. The masking
pass (`mask-files`, `mask-db`) and the gate both use it, so they cannot disagree. The account name
is read at run time (the OS user, or `HELIX_LOCAL_USER` in tests) and is never printed or stored:
every reported context shows `<USER>`. Masking replaces the account part with `USER`
(for example `/home/USER/Projects/...`).

| Form | Shape |
| --- | --- |
| exact | `home/<user>` (with or without a leading `/`) |
| prefix | `home/<first k characters>`, k ≥ 5 (a shorter login of the same person on another host) |
| encoded | `-home-<user>-` (per-project directory encoding) |
| run_media | `media/<user>` (`/run/media/<user>`, `/media/<user>`) |
| enc_run_media | `-run-media-<user>-` |
| macos | `Users/<user>` |
| json_escaped | `\/home\/<user>` |
| url_encoded | `%2Fhome%2F<user>` |
| tilde | `~<user>` |
| user_at | `<user>@` |
| utf16 | any form above stored as UTF-16LE text |

The scanner also opens Office/zip members, gzip/xz/bz2 streams, SQLite text cells and the PDF
text layer (pdftotext; a missing pdftotext with a PDF present is BLIND, never a pass).

## 2. The regression gate

`scripts/gates/cm_no_local_user_paths.sh` (CM-NO-LOCAL-USER-PATHS) scans every tracked file and
exits 0 PASS, 1 FAIL, 2 BLIND. Before the real scan it runs three control needles:

1. the scanner self-test: a positive needle per form, a fabricated-name negative needle, and
   golden-FALSE text (`/home/USER/...`, a forge handle, a package segment, `user:<name>`);
2. a real-path positive: one control file per form and per container (docx, gz, SQLite, PDF,
   UTF-16) written to a temporary directory and scanned through the same `scan` path; each
   container must be reached through its own layer;
3. a real-path negative: the same files under a fabricated name, and the golden-FALSE file,
   must report nothing.

`scripts/gates/cm_no_local_user_paths_mutation_test.sh` is the paired §1.1 test: it drives the
gate case by case with a synthetic account name and checks that mutated copies of the scanner and
the gate are killed.

## 3. Declared exclusions

`docs/security/local_path_mask_exclusions.tsv` lists every excluded file with its reason and a
tracked item. The gate still scans them and reports their count, and fails on a row that matches
no tracked file. The classes:

| Class | Files | Why untouched | Item |
| --- | --- | --- | --- |
| Hash-recorded evidence | 220 files under `docs/qa/` | Their sha256 is recorded in another tracked file (a `SHA256SUMS`, a review record, a custody verdict). Editing them would break the recorded integrity. | CON-2021 |
| Custody verdicts | `docs/custody.db` | Machine-written verdicts (§11.4.115(F)); `target_identity` is the recorded identity. | CON-2021 |
| Frozen fixture | `scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt` | A frozen capture of another project's lines, compared by multiset sha256. | CON-2021 |
| Compiled binary | `scripts/workable-items/bin/workable-items` | Go embeds build-host source paths; the fix is a `-trimpath` rebuild. | CON-2020 |

Evidence files under `docs/qa/` whose hash is NOT recorded anywhere in the repository (checked
for the full sha256, its first 12 characters, the git blob id and the md5 prefix, across tracked
text and the tracker and custody databases) were masked like any other file. Only the account
substring changed; nothing else in them was edited.

## 4. Kept on purpose: mentions that are not local paths

These carry the account name but are not local paths, so they are out of the gate's scope:

- the public forge handle in remote URLs and repository names (`<handle>/<repo>`);
- the OS-user field of item reproduction environments (`user:<name>`), kept as recorded;
- the waiver authoriser name in the operator-decision records and the tracker;
- a Java package segment and design-token file names that use the name.

Item CON-584 stays open for any of these the owner later wants removed.

## 5. How the tracker database was masked

`docs/workable_items.db` and `docs/workable_items.db.bak-con678` were masked with
`local_user_path_scan.py mask-db` (one transaction per database) after a copy of each was saved
outside the repository (§9.2). Afterwards `workable-items diff` reports the database and
`docs/Issues.md` / `docs/Fixed.md` in sync, and regenerating the trackers from the database
produces the same item text, so a later `sync db-to-md` or export no longer brings the paths back.
