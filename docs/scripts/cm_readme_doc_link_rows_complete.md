# cm_readme_doc_link_rows_complete.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Declared NOT-CHECKED](#declared-not-checked)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-README-DOC-LINK-ROWS-COMPLETE` gate for **§11.4.57**, which mandates a README section whose heading contains
the literal `Tracked-Items`, rendering a row per document between the markers `<!-- doc-link-section:begin -->` and
`<!-- doc-link-section:end -->`: *"Links to: Issues.md + Issues_Summary.md, Fixed.md + Fixed_Summary.md,
CONTINUATION.md, every `docs/**/Status.md` + its Status_Summary.md pair. Status docs auto-discovered by the generator
via `find docs -name 'Status.md'`."*

This gate decides the **row SET**. Its deferred sibling `CM-README-DOC-LINK-FRESHNESS` decides the row VALUES against
each document's §11.4.44 header. An absent row is the stronger failure: the document is unreachable from the mandated
entry point (§11.4.212), while a stale row is at least present.

| Id | Asserts |
| --- | --- |
| `C0` | control needle: an omitted required row is named, present rows are accepted |
| `C1` | both markers exist and are ordered (missing ⇒ FAIL, never SKIP — the section is mandated) |
| `C2` | a table (header, separator, ≥1 document row) exists inside the section |
| `C3` | every required label has a row: the 5 base documents plus every `docs/**/Status.md` and `Status_Summary.md` in the tree |

## Prerequisites
- `bash`, `awk`, `find`, `mktemp`.

## Usage examples
```bash
scripts/gates/cm_readme_doc_link_rows_complete.sh
scripts/gates/cm_readme_doc_link_rows_complete.sh --root /path/to/project --readme README.md --quiet
```

## Edge cases
- **No README** — SKIP (exit 3): §11.4.57 binds a project README, and a tree without one has nothing to check.
- **Extra unrelated rows** — never a defect; the gate joins required → present, never the reverse.
- **Nested status documents** — the label is the path under `docs/` without `.md` (for example `codegraph/Status`),
  which is exactly what the generator emits.
- **Markers inverted or unterminated** — FAIL with the line numbers.

## Internal behaviour
`awk` extracts the first cell of every table row inside the marker window; `find` supplies the status-document set;
a set-difference names every missing label. Read-only; the needle README is a `mktemp -d`.

## Declared NOT-CHECKED
Row VALUES (revision / last-modified) are the sibling `CM-README-DOC-LINK-FRESHNESS` gate's subject, and link
DESTINATIONS that 404 are the export-parity family's (§11.4.59 / §11.4.60). This gate claims the row set only.

## Related scripts
- `cm_readme_doc_link_rows_complete_mutation_test.sh` — the paired §1.1 mutation test (10 cases, one of which plants
  a NEW `docs/dom2/Status.md` in the tree).
- `cm_readme_doc_link_section_present.sh` — the presence-only sibling.
- `scripts/testing/update_readme_doc_links.sh` — the generator (`--check` reports freshness).

## Last verified
2026-12-07 — gate PASS (7 required documents, all rowed); mutation test 10/10 GREEN.
