# security / local_user_path_scan.py

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-16T16:00:00Z |
| Status | active |

## Overview

`scripts/security/local_user_path_scan.py` reports where the local operator account name occurs in
tracked content (§11.4.10, §11.4.303, CON-584). It is read-only: it masks nothing.

**The rule is about the name, not about path shapes.** The name, in any letter case, must not occur
in any tracked blob or tracked path. One extra rule covers a truncated name (the first five or more
characters) right after `home`, `Users`, `media`, `mnt` or `tmp`. An earlier design listed path
forms one by one; every review found another separator encoding, so that list was replaced.

## Views

raw bytes; UTF-16 and UTF-32; decoded percent, HTML-entity, `\uXXXX` and `\xNN` escapes with
backslashes dropped (repeated); joined lines; base64 (three alignments, also wrapped); hex; zip
members, gzip, xz, bzip2 and zstd streams (nested up to four levels); the PDF text layer and PDF
Flate streams; PNG compressed chunks; SQLite cells; the tracked path itself; a symlink's target
text. A 7z, lz4 or rar file, a corrupt container, a missing `pdftotext` or any unexpected error is
BLIND, never a pass.

## What is scanned

The git index (`git ls-files -s`), or the tree of `--rev`. Never the worktree.

## Exclusions

TSV, five columns: `kind`, `path`, `pin`, `reason`, `item`. Exact paths, no globs.

| kind | pin | meaning |
| --- | --- | --- |
| `file` | sha256 of the blob | the whole file is excluded while its bytes are unchanged |
| `lines` | `<sha256 of one line>:<occurrences>` | one row per occurrence line |
| `cells` | `<sha256 of one SQLite cell value>:<occurrences>` | that cell value, any number of cells |
| `owed` | `-` | reported as `OWED`, never as clean; not pinned, so it must stay rare |

A row that no longer matches is `STALE` and fails. A new or changed occurrence is a `HIT`.

## Usage

```sh
python3 -I scripts/security/local_user_path_scan.py selftest
python3 -I scripts/security/local_user_path_scan.py scan --root . \
  --exclusions docs/security/local_path_mask_exclusions.tsv [--rev REV] [--json OUT]
python3 -I scripts/security/local_user_path_scan.py pins --root . PATH...   # exclusion pins
```

`HELIX_LOCAL_USER` overrides the account name (test seam). Output carries paths, view names and
counts only, never file content; the name and each piece of it of five or more characters is
printed as `<U>`.

## Exit codes

0 pass, 1 hit or stale row, 2 BLIND, 64 usage.

## Prerequisites

python3 >= 3.14 (`compression.zstd`), git, `pdftotext` when a PDF is tracked.

## Honest boundary (§11.4.6)

Not covered: text drawn inside images (no OCR); the name split by characters other than line
breaks; encodings not listed above; untracked files; submodule content; history before the scanned
tree; another operator's account name (the running account is the one searched for).

## Related scripts

[cm_no_local_user_paths](cm_no_local_user_paths.md) (the gate),
[cm_no_local_user_paths_mutation_test](cm_no_local_user_paths_mutation_test.md) (its paired test),
[declared exclusions](../security/local_path_mask_exclusions.md).

## Last verified

2026-12-16: selftest and the paired test (58 cases, 38 mutants) on this host.
