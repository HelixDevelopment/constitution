# md_links.py — read the local link targets of a Markdown document

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T14:29:24Z |
| Status | active |

## Overview

A Python library, not a gate: it returns the link targets of a Markdown text after removing fenced code
blocks, HTML comments and inline code spans, and resolves a target to a repository path.

## Forms read

- inline links `[t](dest)` with an optional title, and `[t](<dest with spaces>)`;
- reference definitions `[label]: dest`;
- HTML anchors `<a href="dest">`.

Fragments and queries are dropped, the target is percent-decoded, external schemes and in-page anchors are
skipped, and a leading `/` means repository-root relative.

## Known limits

Indented (4-space) code blocks are not stripped; a destination containing a balanced `(...)` pair is not
read; a reference definition whose destination is on the next line is not read.

## Control needle

`self_test()` parses a fixed sample containing every form and every carrier and returns the problems; a
caller treats a non-empty result as BLIND.

## Consumers

- `scripts/gates/cm_dir_index_lists_every_doc.sh` ([guide](cm_dir_index_lists_every_doc.md)).
- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` still uses its own awk/grep reader (fences only);
  moving it to this library is not done here.

## Last verified date

2026-12-09
