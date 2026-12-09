# Local-user path masking — forms, exclusions and what is kept

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

Scope: item CON-584 (identity strings in tracked text), §11.4.10 and §11.4.303. This document
explains the masking of the local operator account name in path-shaped strings, the regression
gate that keeps it masked, and every file the masking deliberately left untouched. It is linked from
the README "Assurance and records" row.

## Contents

- [1. One definition of the forms](#1-one-definition-of-the-forms)
- [2. The regression gate](#2-the-regression-gate)
- [3. Declared exclusions](#3-declared-exclusions)
- [4. Kept on purpose: mentions that are not local paths](#4-kept-on-purpose-mentions-that-are-not-local-paths)
- [5. How the tracker database was masked](#5-how-the-tracker-database-was-masked)

## 1. One definition of the forms

`scripts/security/local_user_path_scan.py` is the only place the forms are defined. The masking
pass (`mask-files`, `mask-db`) and the gate both use it, so they cannot disagree. The account name
is read at run time (the OS password database for the running uid, or `HELIX_LOCAL_USER`, which the
gate sets from `--local-user` or `id -un`) and is never printed: every reported context shows
`<USER>`. Masking replaces the account part with `USER` (for example `/home/USER/Projects/...`).

The list below is closed: the scanner covers these forms and layers and nothing else. A form not on
the list is out of scope until it is added to the scanner with its own control needle.

| Form | Shape |
| --- | --- |
| exact | `home/<user>` (also `/home/<user>`, `/var/home/<user>`) |
| prefix | `home/<first k characters>`, k ≥ 5 (a truncated account) |
| encoded | `-home-<user>-` (per-project directory encoding) |
| systemd_unit | `home-<user>-...` (systemd unit escaping, no leading dash) |
| underscore | `home_<user>_...` (file names built from a path) |
| run_media | `media/<user>` (`/run/media/<user>`, `/media/<user>`) |
| enc_run_media | `-run-media-<user>-` |
| macos | `Users/<user>` |
| windows | `Users\<user>` (`C:\Users\<user>`, one or two backslashes) |
| tmp_dir | `tmp/<user>`, `tmp/<segment>/<user>`, also a truncated prefix (`/tmp/<user>`, `/var/tmp/<user>`, `/tmp/.private/<prefix>/`) |
| mnt_volume | `mnt/<user>`, `mnt/<volume>/<user>` |
| shell_var | `$VAR/<user>`, `${VAR}/<user>` |
| json_escaped | `\/home\/<user>` |
| url_encoded | `%2Fhome%2F<user>`, also `%252F` (any depth of `%25`) |
| html_entity | `&#47;home&#47;<user>`, `&#x2F;`, `&sol;` |
| split_list | `'home', '<user>'` (a path split into a list; also `Users`, `media`) |
| tilde | `~<user>` |
| user_at | `<user>@` (an ssh login, `user@host`) |

Layers, each with its own control needle: raw text; line-wrapped paths; UTF-16 and UTF-32 in both
byte orders; base64 and hex of `home/<user>` (reported, never masked in place); zip members (docx,
xlsx and other zip containers, including member names); gzip, xz, bzip2 (every level) and zstd
streams; SQLite text cells; the PDF text layer (pdftotext; a PDF with no pdftotext is BLIND, never a
pass) and PDF Flate streams; the symlink layer: a symlink's target text, which git publishes as the
link's blob (the file behind the link is never read, and `mask-files` never writes through a link);
and the path layer: the tracked file path itself, because `git ls-files` publishes it. A 7z, lz4 or rar container cannot be opened and makes the scan BLIND.

## 2. The regression gate

`scripts/gates/cm_no_local_user_paths.sh` (CM-NO-LOCAL-USER-PATHS) scans every tracked file and
exits 0 PASS, 1 FAIL, 2 BLIND. It runs in the §11.4.32 post-constitution-pull sweep
(`config/constitution_rules_sweep.tsv`). Before the real scan it runs three control needles:

1. the scanner self-test: a positive needle per form and per byte layer, a two-occurrence masking
   check, a fabricated-name negative needle, and golden-FALSE text (`/home/USER/...`, a forge handle,
   a package segment, `user:<name>`, an sshd log line, the owner columns of `ls -l`, look-alikes such
   as `build<name>@ci`);
2. a real-path positive: one control file per form, per byte layer and per container written to a
   temporary directory and scanned through the same `scan` path; each container must be reached
   through its own layer, a file whose name alone carries the path must hit the path layer, and a
   dangling symlink whose target text alone carries it must hit the symlink layer. The check fails
   closed: anything but the word `CHECKED` is BLIND;
3. a real-path negative: the same files under a fabricated name, and the golden-FALSE file, must
   report nothing.

Any scanner crash is BLIND (exit 2), never FAIL, and the real scan's exit code must agree with the
JSON summary it wrote. `scripts/gates/cm_no_local_user_paths_mutation_test.sh` is the paired §1.1
test: it drives the gate case by case with a synthetic account name and checks that mutated copies of
the scanner and the gate are killed. Guides: `docs/scripts/local_user_path_scan.md`,
`docs/scripts/cm_no_local_user_paths.md`, `docs/scripts/cm_no_local_user_paths_mutation_test.md`.

## 3. Declared exclusions

`docs/security/local_path_mask_exclusions.tsv` lists every excluded file with its reason and a
tracked item. The gate still scans them and reports their count, and fails on a row that matches
no tracked file. An exclusion covers the file's content only, never its tracked path. The classes:

| Class | Files | Why untouched | Item |
| --- | --- | --- | --- |
| Hash-recorded evidence | 220 files under `docs/qa/` | Their sha256 is recorded in another tracked file (a `SHA256SUMS`, a review record, a custody verdict). Editing them would break the recorded integrity. | CON-2021 |
| Hash-recorded files outside `docs/qa/` | `docs/research/quality/complaints.tsv`, `scripts/fastcycle/tests/test_io_trace_build_map_r5_regression.sh` | Their sha256 is recorded in `progressive/evidence/PREFLIGHT_MANIFEST.json`. Round 2 masked them by mistake; round 3 restored them byte-identical to the base. | CON-2021 |
| Custody verdicts | `docs/custody.db` | Machine-written verdicts (§11.4.115(F)); `target_identity` is the recorded identity. | CON-2021 |
| Frozen fixture | `scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt` | A frozen capture of another project's lines, compared by multiset sha256. | CON-2021 |
| Compiled binary | `scripts/workable-items/bin/workable-items` | Go embeds build-host source paths; the fix is a `-trimpath` rebuild. | CON-2020 |

The rule is that a file whose sha256 is recorded anywhere in the repository stays byte-identical.
Every other changed file was checked against that rule: its base sha256 (the full hex string) was
searched across every tracked file, with a known hash-recorded file as the positive control. Files
whose hash is recorded nowhere were masked like any other file; only the account substring changed.

## 4. Kept on purpose: mentions that are not local paths

These carry the account name but are not path-shaped, so they are out of the gate's scope:

- the public forge handle in remote URLs and repository names (`<handle>/<repo>`);
- the OS-user field of item reproduction environments (`user:<name>`), kept as recorded;
- the waiver authoriser name in the operator-decision records and the tracker;
- a Java package segment and design-token file names that use the name;
- the user name in sshd auth-log lines (`Accepted publickey for <name> from ...`), for example in
  `docs/qa/con227_234_2026_11_11/round11/sshd_probe_green_round11.txt`;
- the owner and group columns of `ls -l` listings (`-rw-r--r-- 1 <name> <name> ...`), for example in
  `docs/qa/live_power_v74.0/raw/01_hooks_inventory.log` and `06a_codegraph_lumen_inventory.log`;
- a path assembled at run time from separate pieces (`H=/ho; P="${H}me/<name>"`), which a static
  scan cannot decide; the common `$VAR/<name>` composition is covered by the `shell_var` form.

The golden-FALSE text of the self-test includes the sshd and `ls -l` shapes, so the gate is proven not
to report them. Item CON-584 stays open for any of these the owner later wants removed.

## 5. How the tracker database was masked

Round 2 masked `docs/workable_items.db` and `docs/workable_items.db.bak-con678` with the scanner's
`mask-db` command, after a copy of each was saved outside the repository (§9.2), and then ran
`VACUUM`. That rewrote cells of the append-only `item_history` table with plain SQL, which only the
engine may write, and it broke the evidence paths of three closures (CON-078, CON-104, CON-128):
`workable-items validate` reported them as missing evidence.

Round 3 corrected this:

- the six evidence files of those three closures were copied into the tracked tree under
  `docs/qa/multitrack/lane_2026-12-06/` (see its README), and the three closure rows were pointed at
  them with the engine's own `workable-items correct-history-evidence`, which appends audit rows;
  `workable-items validate` reports OK again;
- `mask-db` now refuses a workable-items database (exit 2); only the engine writes those;
- the remaining raw-SQL rewrites from round 2 (other `body_md` rows, two history rows, two
  operator-block rows, one reproduction-environment row, and the `.bak-con678` copy) are recorded in a
  tracked item for an operator decision: keep them as masked, or restore them through the engine.

Afterwards `workable-items diff` reports the database and `docs/Issues.md` / `docs/Fixed.md` in sync,
so a later `sync db-to-md` does not bring the paths back.
