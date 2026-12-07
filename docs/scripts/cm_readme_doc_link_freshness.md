# cm_readme_doc_link_freshness.sh

| Field | Value |
| --- | --- |
| Gate | `CM-README-DOC-LINK-FRESHNESS` |
| Anchor | §11.4.57 |
| Script | `scripts/gates/cm_readme_doc_link_freshness.sh` |
| Paired mutation test | `scripts/gates/cm_readme_doc_link_freshness_mutation_test.sh` |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:43:39Z |
| Status | implemented |
| Last verified | 2026-12-07 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)


## Overview

§11.4.57 makes the README's `Tracked-Items + Status Documents` table a pointer
whose revision and last-modified columns are read out of each target document's
own §11.4.44 header — "never from filename mtime or the commit log". This gate
asserts that every row between the declared markers still agrees with the
document it points at, so a reader is never handed revision 12 while the file
says 15.

## Prerequisites

- `bash` 4+, `git`, `awk`, `sed`, `stat`.
- A README carrying `<!-- doc-link-section:begin -->` … `<!-- doc-link-section:end -->`.
- Documents carrying a §11.4.44 header in either shape: `**Revision:** N` +
  `**Last modified:** <ts>`, or the field-table form `| Revision | N |` +
  `| Last modified | <ts> |`.

## Usage examples

```bash
# default: the enclosing git work-tree and its README.md
scripts/gates/cm_readme_doc_link_freshness.sh

# an explicit consumer root
scripts/gates/cm_readme_doc_link_freshness.sh --root /path/to/project

# consumer DATA via the environment (same meaning as the flags)
CM_README_DOC_LINK_FRESHNESS_ROOT=/path/to/project \
  scripts/gates/cm_readme_doc_link_freshness.sh

# regenerate the table when it is stale (the declared generator)
scripts/testing/update_readme_doc_links.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND (unreadable README, or an unproven
instrument) · `3` SKIP (no README, no marker section, or zero rows).

## Edge cases

- **No README, no marker section, no rows** → SKIP (exit 3), never a vacuous
  PASS: a project that publishes no doc-link table is distinguishable from one
  whose table is fresh.
- **Both §11.4.44 header shapes are read.** A gate that understood only the bold
  form would report every field-table document as broken — the §11.4.201(1)
  false refusal this gate's control needles exist to prevent.
- **A row naming no `[md](path)` link** is a FAIL (`reason=NO_MD_LINK`) and
  still counts as a checked row, so a tree of link-less rows FAILs rather than
  SKIPs.
- **A document with no header at all** is a FAIL (`reason=NO_REVISION_HEADER`),
  because freshness cannot be established from a document that carries no
  revision literal.
- **Stale rows are repaired by the generator, never by hand**: this guide's own
  usage section names `scripts/testing/update_readme_doc_links.sh`.

## Internal behaviour

1. Runs three positive control needles before any verdict (§11.4.201(6),
   §11.4.273): the header reader must read both §11.4.44 shapes in fixtures it is
   known to contain, and the section extractor must find a row inside a marker
   section it is known to contain. A blind instrument exits 2 rather than
   reporting "no stale rows".
2. Extracts the marker section, iterates its table rows, resolves each row's
   Markdown link, reads that document's header, and compares both cells.
3. Emits one `OK`/`FAIL` line per row, a `SUMMARY` line and a machine-readable
   `VERDICT:` line; the exit code mirrors the verdict.

## Related scripts

- `scripts/testing/update_readme_doc_links.sh` — generates the rows this gate reads.
- `scripts/gates/cm_readme_export_sync.sh` — the sibling §11.4.59 export-parity gate.
- `scripts/gates/cm_af_integration_status_docs.sh` — asserts the status documents
  the table points at.
