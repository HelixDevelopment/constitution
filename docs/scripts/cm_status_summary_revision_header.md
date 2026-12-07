# cm_status_summary_revision_header

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:02:07Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why](#why)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

**Script:** `scripts/gates/cm_status_summary_revision_header.sh`  
**Gate:** `CM-STATUS-SUMMARY-REVISION-HEADER` (§11.4.56 gate contract + §11.4.44)  

## Overview
Every `docs/**/Status_Summary.md` must carry the §11.4.44 revision header — a
`**Revision:** <int>` line and a `**Last modified:** <ISO-8601 UTC>` line — inside its
first 15 non-blank lines. A header mentioned only deeper in the body does not count.

## Why
§11.4.56 makes Status_Summary the non-developer entry point for a domain's state, and
§11.4.44 forbids inferring freshness from mtime or the commit log: an agent must read
the literal out of the document head. A Status_Summary without that literal is
unreadable by the rule that governs it.

## Prerequisites
`python3`; a `docs/` directory. No network, no build.

## Usage
```bash
bash scripts/gates/cm_status_summary_revision_header.sh
# PASS on the constitution tree (1 file examined)
```

## Edge cases
- No `Status_Summary.md` in the tree → prints `no subject (0 files)` and exits 0; an
  honest "nothing to check", never a claimed PASS of anything checked.
- Every run prints `files_examined=N`, so a detector that saw nothing cannot read clean.
- `PROJECT_ROOT` / `DOCS_DIR` are honoured only under `HELIX_TEST_MODE=1`; an ambient
  value is ignored with a warning so the gate cannot be pointed at a friendly tree.

## Internal behaviour
Walks `docs/` for `Status_Summary.md`, reads the first 15 non-blank lines, matches the
two header patterns strictly (`\d+` revision, `YYYY-MM-DDTHH:MM:SSZ`), prints one `ok`
or `FAIL` line per file. Exit 0 PASS / 1 FAIL / 2 BLIND (python3 or docs dir absent).

## Related
`cm_status_summary_two_audience.sh` (same document, the other §11.4.56 clause);
`cm_doc_revision_header_present.sh` (§11.4.44 for the wider doc set);
`cm_status_summary_revision_header_mutation_test.sh`.

## Last verified
2026-12-06 — PASS on this tree, mutation test 5/5.
