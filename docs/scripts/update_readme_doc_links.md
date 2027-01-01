# `update_readme_doc_links.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 12 |
| Created | 2026-12-03 |
| Last modified | 2027-01-01T19:48:39Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is enumerated](#what-is-enumerated)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`scripts/testing/update_readme_doc_links.sh` keeps the `Tracked-Items + Status Documents` table in
`README.md` truthful. Constitution §11.4.57 requires that table; §11.4.212 requires that every document be
reachable from the README; §11.4.44 requires each document's revision to be read from its own header rather
than inferred from an mtime or a commit log.

These three rules collide if a human maintains the table by hand: the revision numbers drift, and nobody
notices until a reader trusts a stale row. The generator removes the human from that loop. It parses each
document's header, renders the table, and replaces only the text between two explicit markers.

## Prerequisites

- `bash`, `awk`, `sed`, `cmp`, `mktemp` (all standard).
- A `README.md` at the repository root.
- Documents carrying a §11.4.44 header. Three forms are recognised because this repository really contains
  all three:

  1. **bold** — revision `**Revision:** 2`, last modified `**Last modified:** 2026-12-03T19:17:41Z`
  2. **table** — a `Revision` row and a `Last modified` row of the document's field table
  3. **table + alias** — a `Revision` row and a `Written` row (`2026-12-03 17:15 UTC`), as
     `docs/CONTINUATION.md` uses

## Usage examples

```bash
# rewrite the section in place
bash scripts/testing/update_readme_doc_links.sh

# CI / gate: write nothing, exit 1 if the README is stale
bash scripts/testing/update_readme_doc_links.sh --check

# another README (used by the test fixtures)
bash scripts/testing/update_readme_doc_links.sh --readme path/to/README.md
```

Exit codes:

| code | meaning |
| --- | --- |
| 0 | README up to date (or rewritten) and every document has a header |
| 1 | `--check` found drift: the README would change |
| 2 | configuration problem: no README, no documents, unknown argument, or a render that produced nothing |
| 3 | the README was (or would be) written, but one or more documents have **no** §11.4.44 header |

## What is enumerated

The five fixed documents — `docs/Issues.md`, `docs/Issues_Summary.md`, `docs/Fixed.md`,
`docs/Fixed_Summary.md`, `docs/CONTINUATION.md` — plus every `docs/**/Status.md` discovered by `find`, and
each one's `Status_Summary.md` sibling when it exists (§11.4.56). Discovery rather than a hard-coded list
means a new integration cannot silently stay unlinked from the entry point.

## Edge cases

- **A document with no header** is rendered with `—` in both the revision and last-modified columns. It is
  never filled with a guess, an mtime or a "looks recent" value, and the run exits `3`. This is deliberate:
  `docs/Issues.md` and `docs/Fixed.md` are generated trackers with no H1 and therefore no place for the
  header today, so the table says so instead of inventing a number.
- **An absent `.html`/`.pdf` sibling** is rendered as `—`, not as a link that 404s.
- **Two `Status.md` files in different domains** get path-derived labels (`codegraph/Status`), never two
  identical `Status` rows.
- **No markers in the README** — the section is appended at the end, existing content untouched.
- **Markers present** — only the block between them is replaced; text before and after survives (the test
  asserts both).
- **Idempotency** — a second run is byte-identical. A gate can therefore fail on `--check` without any risk
  of a rewrite loop.

## Internal behaviour

1. Enumerate documents (above).
2. For each, extract revision and last-modified with `sed`, first match wins, in the three forms.
3. Render `| Document | Last modified | Revision | Markdown | HTML | PDF |` rows in enumeration order.
4. Build the block with the two markers and a short provenance note.
5. Splice: `awk` replaces between markers, or appends when they are absent.
6. `cmp` decides whether anything changed; `--check` never writes.

**Concurrency and write failures.** The whole read-render-write runs under an exclusive `flock` on the README's directory (no lock file is left in the tree); a run that cannot get it within `README_LOCK_WAIT` seconds (default 60) exits 2. The new README is written to a `.README.new.*` temp file in the same directory and renamed over the old one with its mode preserved, so a reader never sees a truncated file. Every write, the awk splice and the append are status-checked (the section is written by one `&&` chain, so the status of every command in it counts, not only the last: a `cat` of the rows that dies makes the run exit 1), and the rendered file must be complete (line count = old README minus the old block plus the new section, or, when README has no real block, README plus the section plus one separator line only if README ends in a newline, exactly one begin and one end marker, byte-equal to its copy) before the rename; otherwise the run exits 1, prints no success line and leaves README byte-identical (tested with a failing awk, a truncating awk, a failing `mv`, a read-only directory and `ulimit -f` with SIGXFSZ ignored). A README that is not writable exits 1 the same way. A block is recognised by whole-line markers only (markers merely mentioned inside prose are not a block; the section is then appended). A symlinked README is resolved and its target is rewritten (the link is kept). A missing `flock`, a non-numeric `README_LOCK_WAIT` or an `flock` error exits 2 with its own message; only a real timeout says 'timed out'. Test: `tests/testing/test_update_readme_doc_links_concurrency.sh`. After a README change re-render the twins with `DOCS=README bash scripts/render/render-governance-twins.sh`.

## Related

- `tests/testing/test_update_readme_doc_links.sh` — 24 checks over a synthetic repository fixture, including
  a paired mutation that blanks the bold-form revision parse and requires the suite to notice.
- `scripts/testing/sync_issues_docs.sh` — regenerates the trackers and their summaries; run it before this
  script so the revision numbers the table reads are the ones the trackers now carry.
- §11.4.57 (this table), §11.4.44 (revision headers), §11.4.212 (README as entry point), §11.4.60 (format
  sync).

## Last verified

2026-12-03 — `bash tests/testing/test_update_readme_doc_links.sh` → `total: PASS=24 FAIL=0`,
`RESULT: PASS`, on `main`.
