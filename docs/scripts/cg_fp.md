# cg_fp — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/cg_fp.py` (97 lines).
Used by: the read-only-MCP test suites (`test_codegraph_mcp.sh`, `test_mcp_readonly.sh`).

## Overview

Fingerprint / fixture helper for the CodeGraph read-only-MCP tests. Two jobs:

1. `fp DIR` — a **deterministic fingerprint** of `DIR/.codegraph`: every file (name, size, sha256) plus
   a **logical hash of the database** (schema and content, not raw bytes).
2. fixture helpers for the tests that need a scratch project.

The logical database hash is the important half. A read-only claim tested on raw file bytes fails on
irrelevant churn (SQLite reusing free pages, WAL checkpoints), so a naive byte hash reports a false
violation. A logical hash (schema plus ordered rows) answers the question the test actually asks: **did
the content change?**

## Prerequisites

- `python3` (standard library: `hashlib`, `sqlite3`).

## Usage

```sh
python3 cg_fp.py fp DIR        # print the deterministic fingerprint
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | fingerprint printed |
| non-zero | the directory or database could not be read — never a fingerprint of an empty dir |

A fingerprint of "nothing" must not be printed for an unreadable database: a test comparing two
unreadable fingerprints would pass, and the read-only guarantee would be "proven" by two identical
failures.

## Edge cases

- The fingerprint must be **stable across runs** on an unchanged index (§11.4.50 determinism). Any map
  or set iteration must be sorted before hashing, or two runs over the same content differ.
- The database is opened **read-only** (`file:…?mode=ro`). Opening it read-write would itself change
  the file — the observer altering the measured state.
- Every file under `.codegraph` is included by name+size+sha256, so a new sidecar file is detectable;
  hashing only the main database would miss a `-wal` file written by a stray writer.
- A missing `.codegraph` directory is a distinct outcome from an empty one; a caller needs to tell
  "not indexed" from "indexed nothing".

## Related scripts

- [`test_codegraph_mcp`](test_codegraph_mcp.md), [`test_mcp_readonly`](test_mcp_readonly.md) — the
  suites that use it as the "nothing changed" oracle.
- [`codegraph_mcp`](../codegraph_mcp.md) — the read-only entry whose no-write claim this proves.

## Last verified date

2026-12-05 — the whole file (97 lines) header and purpose list read at this revision. Not executed.
