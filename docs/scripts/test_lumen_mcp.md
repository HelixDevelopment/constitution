# test_lumen_mcp.sh — Lumen MCP entry-point tests

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Behaviour tests for `scripts/lumen/lumen_mcp.sh`: project resolution, refusal of unindexed roots, and
the live-writer guard. The suite builds its own tiny Lumen index (one file) inside an isolated
`XDG_DATA_HOME`, so it never touches the operator's real index.

## Cases

| Case | Asserts |
| --- | --- |
| T01 / T01b | `--project` without a value, and any non-serve argument, exit 2 |
| T02 | `$CLAUDE_PROJECT_DIR` resolves the project (launched from an unrelated cwd) |
| T03 | the wrapper's **own location** resolves the project |
| T04 | an **unindexed** project is refused with exit 3, never served |
| T05a | no false-positive refusal when no writer exists |
| T05b | Lumen's own project lock (the file the real `lumen index` created) held exclusively by a fixture: bounded wait (`LUMEN_MCP_WRITER_WAIT=1`), then serve with a WARNING and `"writer": "alive"` — never exit 5 |
| T06 | the `--dry-run` plan names the exec + the resolved project |

## Prerequisites

bash, python3, a `lumen` binary (`LUMEN_BIN` or `PATH`), and a working embedding backend. When the
embedder cannot build the fixture index the suite prints a SKIP and exits 0 — never a PASS.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp.sh
```

## Edge cases

* T05b has a control needle: the real `lumen index` that built the fixture index must have created
  `<collection>/index.db.project-<sha256(root)[:16]>.lock` for the project; if it did not, the lock
  naming the wrapper relies on differs from this lumen build and T05b FAILS.
* The writer signal is the lock, not a process argv: one Lumen database can hold several project
  roots, and every indexer holds the collection lock shared, so only an exclusive holder of this
  project's lock (or of the collection lock) counts.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test.
* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — hermetic writer/wait cases (W01–W20).
* `docs/scripts/lumen_mcp.md` — its guide.
* `scripts/lumen/tests/test_lumen_verify.sh` — recall verification (a different concern).

## Last verified

2026-12-05 — `cases=8 failed=0`.

2026-12-08 — T05b rewritten for the bounded-wait behaviour; NOT re-run in this change (the suite
builds a real index and needs the embedder). The same T05b steps were run by hand against a fixture
index: `"writer": "alive"`, one WARNING line, rc 0.

2026-12-08 (round 2) — T05b rewritten to hold Lumen's own project lock; NOT run (needs the embedder).
