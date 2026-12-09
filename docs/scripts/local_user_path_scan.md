# security / local_user_path_scan.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T16:28:04Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Forms and layers](#forms-and-layers)
- [Inputs and outputs](#inputs-and-outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/security/local_user_path_scan.py` is the one definition of the local-user path forms
(item CON-584, §11.4.10, §11.4.303). It finds, and on request masks, the local operator account name
where it appears inside a path-shaped string. One FORMS table drives the regression gate
(`scripts/gates/cm_no_local_user_paths.sh`), the file masking pass and the database masking pass, so
the gate and the masking can never disagree about what a leak is.

Every invocation first runs an in-memory self-test: a positive needle for each form and each byte
layer, a two-occurrence masking check, a fabricated-name negative needle and a golden-FALSE list of
look-alikes that must not match. If any needle misbehaves the command stops with BLIND (exit 2).

## Prerequisites

- python3 >= 3.14 (standard library; `compression.zstd` for zstd streams).
- `pdftotext` (poppler) when a PDF is scanned; a PDF with no `pdftotext` is BLIND, never a pass.
- `git` only for the caller that builds the file list (`git ls-files`).

## Usage examples

```sh
# the self-test only
python3 -I scripts/security/local_user_path_scan.py selftest
# scan a list of tracked files, with the declared exclusions, writing a JSON summary
git ls-files > /tmp/files.list
python3 -I scripts/security/local_user_path_scan.py scan --root . \
    --exclusions docs/security/local_path_mask_exclusions.tsv --json /tmp/scan.json \
    --files-from /tmp/files.list
# write the control files the gate uses (one per form, layer and container)
python3 -I scripts/security/local_user_path_scan.py fixtures /tmp/fx
# mask named text files in place, and a plain SQLite database
python3 -I scripts/security/local_user_path_scan.py mask-files --root . docs/a.md docs/b.txt
python3 -I scripts/security/local_user_path_scan.py mask-db some.db --skip notes.raw
```

The account name comes from `HELIX_LOCAL_USER` when it is set (the gate sets it; it is a test seam),
otherwise from the OS password database for the running uid. `LOGNAME` and `USER` are never read.

## Forms and layers

The closed list is in the script header. Forms: `exact`, `prefix` (5 or more leading characters),
`encoded`, `systemd_unit`, `underscore`, `run_media`, `enc_run_media`, `macos`, `windows`, `tmp_dir`,
`mnt_volume`, `shell_var`, `json_escaped`, `url_encoded` (any depth of `%25`), `html_entity`,
`split_list`, `tilde`, `user_at`. Layers: raw text, line-wrapped paths, UTF-16 and UTF-32 (both byte
orders), base64 and hex of `home/<user>`, zip members, gzip, xz, bzip2 (every level), zstd, SQLite text
cells, the PDF text layer, PDF Flate streams, the symlink layer (a symlink's target text, which git
publishes as the link's blob; the file behind the link is never read; hits are labelled
`<path>!symlink-target`), and the path layer (the tracked file path itself, which an exclusion row
never covers). A 7z, lz4 or rar container cannot be opened and makes the scan BLIND.

## Inputs and outputs

- `scan`: reads the named files (or the list in `--files-from`) under `--root`. Prints one `HIT` line
  per hit with the account name masked as `<USER>`, a `SUMMARY` line, and with `--json` writes
  `{"summary": {...}, "hits": [...], "excluded": [...], "stale": [...]}`; the summary carries
  `files_scanned`, `hits`, `excluded_hits` and `stale_exclusions`.
- `fixtures DIR`: writes `DIR/pos` (one file per form, layer and container, plus one file whose
  name alone carries the path, plus a dangling symlink whose target text alone carries it) and `DIR/neg` (the golden-FALSE file). The gate lists and scans them.
- `mask-files`: rewrites the named text files in place, replacing the account part with `USER`. It
  never writes through a link: a symlink is reported `SKIP-SYMLINK <path>` (change its target by
  hand), and a file whose real path leaves `--root` (a parent directory that is a link) is reported
  `SKIP-OUTSIDE-ROOT <path>`. The write opens the file with `O_NOFOLLOW`, so a link swapped in after
  the check is refused rather than followed.
- `mask-db DB`: rewrites text cells of a plain SQLite database in one transaction. It refuses
  (exit 2) a workable-items database: its history rows are append-only and only the engine writes
  them. It does not itself clear freed pages: the SQLite build on the host where this was written
  has `SECURE_DELETE` compiled on (freed bytes are zeroed), which is not true of every build, so run
  `VACUUM` afterwards on a host whose SQLite lacks it.
- The exclusions file is `<glob>\t<reason>\t<item-id>`; a row without a reason or a real item id is
  BLIND, and a row that matches no scanned file is STALE (exit 1).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | PASS: no hit outside the exclusions, no stale exclusion row |
| 1 | FAIL: a hit outside the exclusions, or a stale exclusion row |
| 2 | BLIND: account name unresolvable, a control needle misbehaved, a missing extractor, an unreadable file or container, a refused engine database, or any unexpected error |
| 64 | usage error (unknown option, an option without its value, no command) |

## Edge cases

- An excluded file is still scanned: its hits are counted in the summary (`excluded_hits`) but do not
  fail the scan. The path layer is never excluded; an exclusion row covers a symlink's target text the
  same way it covers a file's content.
- A symlink counts as one scanned file (its target text); a submodule entry (a directory) is not read.
- A name shorter than 3 characters, or equal to the placeholder `USER`, cannot be scanned honestly and
  gives BLIND.
- Base64 and hex are found by needle search; they are reported, never masked in place.
- An unexpected Python exception is reported as `BLIND unexpected <ExceptionName>` with exit 2, so a crash
  can never be read as a leak (exit 1) or as a pass (exit 0).

## Honest boundary (§11.4.6)

The scanner finds the declared forms only. A path assembled at run time from separate pieces is
undecidable statically and is out of scope; so are mentions that are not path-shaped (a forge handle,
a package segment, `user:<name>`, `ls -l` owner columns, an sshd log user name). Those classes are
listed in `docs/security/local_path_mask_exclusions.md`. A clean scan proves the declared forms are
absent from the files it was given, not that the name is absent from the repository.

## Related scripts

- [`cm_no_local_user_paths`](cm_no_local_user_paths.md): the gate that runs this scanner.
- [`cm_no_local_user_paths_mutation_test`](cm_no_local_user_paths_mutation_test.md): its paired §1.1 test.
- [`../security/local_path_mask_exclusions.md`](../security/local_path_mask_exclusions.md): forms,
  exclusions and the classes kept on purpose.

## Last verified

2026-12-09, CON-584 round 3: run through the gate and the paired mutation test from a git-archive copy
with no network (see the CON-584 round-3 convergence assessment in `docs/findings/`).
