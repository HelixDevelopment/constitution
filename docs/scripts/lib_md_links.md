# md_links.py — read the local link targets of a Markdown document

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T16:30:00Z |
| Status | active |

## Overview

A Python library, not a gate: it returns the link targets of a Markdown text after removing fenced code
blocks, HTML comments and inline code spans, and resolves a target to a repository path.

## Forms read

- inline links `[t](dest)` with an optional title, and `[t](<dest with spaces>)`;
- reference definitions `[label]: dest`, only when the label is used as `[text][label]`, `[label][]` or
  `[label]` (case-insensitive); an unused definition and a footnote definition `[^n]: dest` render no link
  and are not read;
- HTML anchors `<a href="dest">` (the attribute must be `href` itself: `data-href` is not read).

Carriers: fenced code (closed only by a fence of the same character and at least the opening length),
HTML comments, and inline code spans; a code span never crosses a blank line.

Fragments and queries are dropped, the target is percent-decoded, external schemes and in-page anchors are
skipped, and a leading `/` means repository-root relative.

## Known limits

Indented (4-space) code blocks are not stripped; a destination containing a balanced `(...)` pair is not
read; a reference definition whose destination is on the next line is not read; a shortcut reference is
matched by label text alone, so a bracketed text equal to a defined label (for example the text of an
inline link) counts as a use. A census of the real `docs/` tree on 2026-12-09 (review round 2) found 0
instances of the first three forms, each zero backed by a control needle.

## Control needle

`self_test()` parses a fixed sample containing every form and every carrier and returns the problems; a
caller treats a non-empty result as BLIND.

## Consumers

- `scripts/gates/cm_dir_index_lists_every_doc.sh` ([guide](cm_dir_index_lists_every_doc.md)).
- `scripts/gates/cm_readme_doc_entrypoint_complete.sh` still uses its own awk/grep reader (fences only);
  moving it to this library is not done here.

## Last verified date

2026-12-09
