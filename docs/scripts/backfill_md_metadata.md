# `backfill_md_metadata.py` — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T18:33:35Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What it writes](#what-it-writes)
- [YAML frontmatter](#yaml-frontmatter)
- [Exit codes and output](#exit-codes-and-output)
- [What it does not do](#what-it-does-not-do)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/testing/backfill_md_metadata.py` is the mechanical backfill for §11.4.61: it puts the
four-row metadata table (Revision / Created / Last modified / Status) directly below the H1 of each
in-scope tracked `*.md` file, and adds a `## Table of contents` after that table when the document
has two or more H2 sections. It is a format migration and ToC backfill, not a second revision-bump
tool (§11.4.227): `doc_revision_bump.sh` stays the one bump tool and `doc_header_scaffold.py` the
one tool that creates the §11.4.44 bold-line header.

The in-source comment block of the script is the full reference (§11.4.18); this guide is the
companion for a person running it.

## Prerequisites

- `python3` (standard library only) and `git`; the root must be a git repository, because the
  in-scope set is `git ls-files` and the dates come from `git log`.
- `scripts/testing/pi_frontmatter.py` beside the script's real path. If it is missing, does not
  load, or lacks part of its interface, the script stops with exit 2 and writes nothing.

## Usage examples

```bash
# report every action, write nothing (the default)
python3 scripts/testing/backfill_md_metadata.py --dry-run

# a bounded trial: change at most 5 files
python3 scripts/testing/backfill_md_metadata.py --apply --limit 5

# the whole tree, summary only
python3 scripts/testing/backfill_md_metadata.py --apply --quiet

# also regenerate existing tables of contents that are stale
python3 scripts/testing/backfill_md_metadata.py --apply --refresh-toc
```

`--root DIR` points at another project root (default: two directories above the script).

## What it writes

- A bold-line header (`**Revision:** N` / `**Last modified:** ...`) in the head of the document is
  absorbed: its values go into the table and the bold lines are removed, so the file keeps exactly
  one Revision header (the bump tool refuses a file with two).
- Created and Last modified come from `git log` (first and most recent commit touching the file),
  never from the clock, so a second run is a byte-identical no-op.
- With no prior revision, Revision is `1`. Status is `active` unless the head already carries a
  `**Status:**` value.
- A file without an H1 gets no table; it is listed as `skip-no-h1`.
- An existing ToC is not rewritten unless `--refresh-toc` is given.
- Files are read with `pi_frontmatter.read_doc`; a file that is not valid UTF-8 is skipped
  (`skip-unreadable`, "not valid UTF-8") and never written.
- Every write goes through `pi_frontmatter.write_guarded`, the byte-exact writer of `pi_frontmatter` (see [What the writer guarantees](pi_frontmatter.md#what-the-writer-guarantees)): it refuses a change of the
  frontmatter bytes or boundary, a read-only file, and a file that changed on disk after it was
  read; it keeps every byte outside the edit (CR LF line ends included) and the file's mode,
  group, extended attributes and hard links. A single-link file is replaced atomically; a
  hard-linked file is written in place, which is not atomic against a crash.

## YAML frontmatter

The frontmatter boundary is pi 1.8.0's rule, implemented once in `pi_frontmatter.py`. Lines inside
the frontmatter are never taken as an H1, a table, a ToC or a heading, and the header window is
counted from the first line after the frontmatter. A file whose frontmatter already holds header
content (a `| Field | Value |` row, a ToC heading, a bold header line or a header row) is left alone:
its path is printed as `SKIP-CORRUPT-FRONTMATTER` with the reason, even with `--quiet`, and needs a
person to repair it. That damage is what commit 318e1ec5 did to 7 skills.

## Exit codes and output

| Exit | Meaning |
| --- | --- |
| 0 | the run completed; no corrupt-frontmatter file, no failed write |
| 1 | a write failed (`ERROR-WRITE <path> (<reason>)`, for example a read-only file); nothing of that file was written, the other files were still processed |
| 2 | configuration or environment error (not a git repository, unreadable root, `pi_frontmatter.py` not loadable) |
| 3 | at least one `SKIP-CORRUPT-FRONTMATTER` file (exit 3 takes precedence over 1) |

With `--limit N`, the files after the N-th change are not changed, but they are still read for the
corrupt-frontmatter check, so exit 3 is not hidden by the limit. The summary then says
`limit N reached: K later file(s) not processed; corrupt-frontmatter check still run on them`.

## What it does not do

- It does not commit, stage or touch git state.
- It does not bump a revision of an edited document; run `doc_revision_bump.sh` for that.
- It does not repair a corrupt frontmatter; it reports it.
- It does not regenerate the `.html` / `.pdf` / `.docx` exports (§11.4.65).

## Tests

- `tests/testing/test_backfill_md_metadata.sh`: the backfill's own behaviour.
- `tests/testing/test_backfill_frontmatter.sh`: frontmatter handling across the three tools (F25,
  F25k to F25n for this script), the real-input corpus run (F32), the loader cases (F34 to F34d),
  the guarded writer (F35), the static write-path check (F31c) and paired mutations (F9).

## Related scripts

- [pi_frontmatter](pi_frontmatter.md)
- [doc_header_scaffold](doc_header_scaffold.md)
- [doc_revision_bump](doc_revision_bump.md)
