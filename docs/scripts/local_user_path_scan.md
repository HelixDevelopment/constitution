# security / local_user_path_scan.py

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-09 |
| Last modified | 2026-12-17T04:30:00Z |
| Status | active |

## Overview

`scripts/security/local_user_path_scan.py` reports where the local operator account name occurs in
tracked content (§11.4.10, §11.4.303, CON-584). It is read-only: it masks nothing.

**The rule is about the name, not about path shapes.** The name, in any letter case, must not occur
in any tracked blob or tracked path. One extra rule covers a truncated name (the first five or more
characters) right after `home`, `Users`, `media`, `mnt` or `tmp`. An earlier design listed path
forms one by one; every review found another separator encoding, so that list was replaced.

## Views

raw bytes; UTF-16 and UTF-32; decoded percent, HTML-entity, `\uXXXX`, `\xNN` and octal escapes with
backslashes dropped (repeated); invisible characters removed (soft hyphen, zero width, BOM); markup
tags removed; joined lines, also across a trailing dash; base64 (three alignments, also wrapped);
hex, also of the UTF-16 spellings; zip members, gzip, xz, lzma, bzip2, zstd and zlib streams (nested
up to four levels); the PDF text layer and PDF Flate streams; PNG compressed chunks; SQLite cells
and schema objects; the tracked path itself; a symlink's target text. A 7z, lz4 or rar file, a
corrupt container, a declared compressed stream that cannot be inflated, a missing `pdftotext` or
any unexpected error is BLIND, never a pass.

## What is scanned

The git index (`git ls-files -s`), or the tree of `--rev`. Never the worktree. Every git call runs
with `--no-replace-objects`, so a replace ref cannot stand in for a tracked blob or tree. The
exclusions file is read from that same tree; `--exclusions FILE` overrides it for tests.

## Exclusions

TSV, five columns: `kind`, `path`, `pin`, `reason`, `item`. Exact paths, no globs.

| kind | pin | meaning |
| --- | --- | --- |
| `file` | sha256 of the blob | the whole file is excluded while its bytes are unchanged |
| `lines` | `<sha256 of one line>:<occurrences>` | one row per occurrence of the line |
| `cells` | `<sha256 of one SQLite cell or schema text>:<occurrences>` | one row per such unit |
| `owed` | sha256 of the blob | the blob still holds the name and is listed `OWED` on every run; it does **not** fail the run (exit 0, `VERDICT: PASS`), so a PASS with `owed_files` above 0 is not "clean" |

For `lines` and `cells` every view of the file is counted: an occurrence that the pinned lines or
cells do not explain is a `HIT`. A row that no longer matches is `STALE` and fails. A pin of the
wrong form is BLIND.

## Usage

```sh
python3 -I scripts/security/local_user_path_scan.py selftest
python3 -I scripts/security/local_user_path_scan.py scan --root . \
  [--rev REV] [--json OUT]
python3 -I scripts/security/local_user_path_scan.py pins --root . PATH...   # exclusion pins
```

`HELIX_LOCAL_USER` overrides the account name (test seam). Output carries paths, view names and
counts only, never file content; the name and each piece of it of five or more characters is
printed as `<U>`.

Ambient repository-locating `GIT_*` variables (`GIT_DIR`, `GIT_INDEX_FILE` and the rest of the
`CL_GIT_SCRUB_VARS` list) are removed first, so `--root` alone decides what is read. Inside a commit
hook the scan therefore reads the repository's own index, not the temporary index of a partial
commit (`git commit <paths>`).

## Exit codes

0 pass, 1 hit or stale row, 2 BLIND, 64 usage.

## Prerequisites

python3 >= 3.14 (`compression.zstd`), git, `pdftotext` when a PDF is tracked.

## Honest boundary (§11.4.6)

Declared limits, each measured as not detected: text drawn inside images (no OCR); the name split by
a space, punctuation, a NUL byte or `&period;`; reversed or rot13 text; fullwidth or other
look-alike letters inside the first five characters; mixed-case base64; base64 of compressed data;
base64 of base64; base32; raw deflate without a container; a truncated name shorter than five
characters or not right after `home`, `Users`, `media`, `mnt` or `tmp`. Also outside the scan:
encodings not listed above; untracked files; submodule content; history before the scanned tree;
another operator's account name (the running account is the one searched for).

## Related scripts

[cm_no_local_user_paths](cm_no_local_user_paths.md) (the gate),
[cm_no_local_user_paths_mutation_test](cm_no_local_user_paths_mutation_test.md) (its paired test),
[declared exclusions](../security/local_path_mask_exclusions.md).

## Last verified

2026-12-17: selftest and the paired test (287 cases, 88 mutants, none surviving) on this host.

Five `raise Blind` lines have no case of their own because removing them does not change the verdict:
the code after each fails and the run still ends `BLIND unexpected` with exit 2 (unsupported zip
method, `pdftotext` missing, a 7z, lz4 or rar file when the raise becomes a fall-through, a listed
blob that cannot be read, an unreadable exclusions file).
