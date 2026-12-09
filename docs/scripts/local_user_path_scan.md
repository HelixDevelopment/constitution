# security / local_user_path_scan.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T22:00:00Z |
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
git ls-files -z > /tmp/files.list0
python3 -I scripts/security/local_user_path_scan.py scan --root . \
    --exclusions docs/security/local_path_mask_exclusions.tsv --json /tmp/scan.json \
    --files-from0 /tmp/files.list0
# write the control files the gate uses (one per form, layer and container)
python3 -I scripts/security/local_user_path_scan.py fixtures /tmp/fx
# mask named text files (atomic replace), and a plain SQLite database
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

One separator normaliser, `SL` (one or more slashes, with any `./` segments between them), joins the
segments of every slash form (`exact`, `prefix`, `run_media`, `macos`, `tmp_dir`, `mnt_volume`), so
`home//<user>` and `home/./<user>` are found as the `exact` form. `tmp_dir` allows one middle segment
and a truncated prefix of the name, so `/tmp/.private/<prefix>/` is found. The PDF text layer is read
twice: as `pdftotext` prints it (layer `pdftotext`) and with all white space removed (layer
`pdftotext-joined`), which finds a path split across two text lines.

## Inputs and outputs

- `scan`: reads the named files (or the list in `--files-from`, or the NUL-separated list in
  `--files-from0`, which is what `git ls-files -z` writes) under `--root`. A listed path that is neither
  a regular file nor a symlink, or that lies outside the root, is BLIND; it is never skipped.
  The context printed after `ctx=` is cut from a region that was masked first, so no part of the name
  is printed; a label masks every piece of the name of 5 or more characters. Prints one `HIT` line
  per hit with the account name masked as `<USER>`, a `SUMMARY` line, and with `--json` writes
  `{"summary": {...}, "hits": [...], "excluded": [...], "stale": [...]}`; the summary carries
  `files_scanned`, `hits`, `excluded_hits` and `stale_exclusions`.
- `fixtures DIR`: writes `DIR/pos` (one file per form, layer and container, plus one file whose
  name alone carries the path, plus a dangling symlink whose target text alone carries it) and `DIR/neg` (the golden-FALSE file). The gate lists and scans them.
- `mask-files`: replaces each changed text file atomically, with the account part written as `USER`:
  a temporary file in the same directory, `fsync`, the original mode, `os.replace`, then an `fsync` of
  the directory. The old inode is never written, so a hard link to the file (a section 9.2 `cp -al`
  backup) keeps the old bytes (`NOTE-HARDLINK` names such a file), and a crash leaves the old or the
  new file, never a truncated one. It skips a symlink (`SKIP-SYMLINK`; change its target by hand), a
  path whose parent directory leads out of `--root` (`SKIP-OUTSIDE-ROOT`), a file owned by another
  user (`SKIP-NOT-OWNER`), and a binary file, one that starts with a known container magic (PDF,
  SQLite, zip, gzip, xz, bzip2, zstd, 7z, lz4, rar) or holds a NUL byte (`SKIP-BINARY`). Exclusion
  rows are matched on the root-relative path after one normaliser, so `./x` and an absolute path
  inside the root match the same row as `x`.
- `mask-db DB`: rewrites text cells of a plain SQLite database in one transaction. It refuses
  (exit 2) a workable-items database: its history rows are append-only and only the engine writes
  them. It sets `pragma secure_delete=ON` on its connection and reads it back (BLIND if it is not 1),
  so a freed page holds no old text on any SQLite build (the upstream default is 0). It refuses
  (exit 2) a database path that is a symlink or a file with more than one hard link: SQLite writes the
  file in place, so a hardlinked backup would change too. The same refusal covers the -wal, -shm and
  -journal sidecars (a symlink, or more than one hard link): SQLite writes them in place as well. Break the
  links by copying the database and every sidecar to new files and moving them over the originals. A FIFO
  given to mask-files is skipped (SKIP-NOT-REGULAR) without blocking; the context window of a HIT line, a
  STALE-EXCLUSION glob, a masked column name and every usage or BLIND message are masked for every piece of
  the name of 5 or more characters; the doubled-separator forms of the JSON, URL, HTML-entity, Windows and
  shell-variable encodings are hits.
- The exclusions file is `<glob>\t<reason>\t<item-id>`; a row without a reason or a real item id is
  BLIND, and a row that matches no scanned file, or whose files hold no hit, is STALE (exit 1).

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
- A symlink counts as one scanned file (its target text). A listed directory (a submodule) is BLIND;
  the gate leaves submodule gitlinks (mode 160000) out of the list.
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

2026-12-09, CON-584 round 4: run through the gate and the paired mutation test in the vehicle worktree
with no network: 105 of 105 cases in two runs, 76 of 76 mutants killed, gate `VERDICT: PASS` over
14679 files (see `docs/findings/con584_round4_convergence.md`). Not an independent-review verdict.
