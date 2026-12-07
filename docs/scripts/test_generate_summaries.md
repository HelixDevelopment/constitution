# test_generate_summaries.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:36:44Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Behavioural test for `scripts/testing/generate_summaries.sh` — the generator behind `docs/Issues_Summary.md` and
`docs/Fixed_Summary.md` (§11.4.12 / §11.4.53).

Summaries are the documents a reader actually scans, so a summary that silently disagrees with its tracker is worse
than no summary. This suite proves the generator does its work against a **real SQLite database** built from the
canonical schema and the **real engine binary** — no mocks (§11.4.27: fakes are for unit tests; this is not one).

## Prerequisites

- `bash`, `python3`, `sqlite3`.
- The workable-items engine binary (`scripts/workable-items/bin/workable-items`) must be built and runnable.
- A writable temp directory.

## Usage examples

```bash
bash scripts/testing/tests/test_generate_summaries.sh
```

## Exit codes

| code | meaning |
| --- | --- |
| 0 | every case behaved as required |
| 1 | at least one case failed |
| 2 | harness precondition missing (missing binary, `sqlite3`, etc.) |

## Edge cases

- **`--check` exits 0 on a fresh tree and writes nothing** — the gate mode must not mutate the tree it is checking.
- **`--check` exits 1 after the DATABASE changed** — staleness detection, not merely "the file exists".
- **Paired mutation**: deleting one row from the database makes `--check` FAIL. If it still passed, the check would be
  reading the wrong source and reporting freshness it never verified.
- **`--write` after the change restores freshness and bumps the Revision**, so a regeneration is visible in the
  document's own header rather than only in its mtime.

## Internal behaviour

1. Builds a temp SQLite database from the canonical schema and seeds it via the engine.
2. Runs the generator in write mode; asserts both summary files exist.
3. Asserts the committed column contract (exact header lines) and the §11.4.44 revision header.
4. Runs `--check` before and after a database mutation to prove it detects staleness.
5. Applies the paired mutation.

## Related scripts

- `scripts/testing/generate_summaries.sh` — the generator under test.
- `scripts/testing/sync_issues_docs.sh` — the wrapper that regenerates summaries plus the .html/.pdf siblings.
- `scripts/testing/test_sync_issues_docs_flags.sh` — its sibling suite for the wrapper's flag contract.

## Last verified

2026-12-04 — `bash scripts/testing/tests/test_generate_summaries.sh` → PASS on this repository (see the suite's own
`SUMMARY` line).
