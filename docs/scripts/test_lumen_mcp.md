# test_lumen_mcp.sh — Lumen MCP entry-point tests

| Field | Value |
| --- | --- |
| Revision | 2 |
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
| T05b | a live same-project `lumen index` writer: bounded wait (`LUMEN_MCP_WRITER_WAIT=1`), then serve with a WARNING and `"writer": "alive"` — never exit 5 |
| T06 | the `--dry-run` plan names the exec + the resolved project |

## Prerequisites

bash, python3, a `lumen` binary (`LUMEN_BIN` or `PATH`), and a working embedding backend. When the
embedder cannot build the fixture index the suite prints a SKIP and exits 0 — never a PASS.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp.sh
```

## Edge cases

* The writer fixture is a **copy of bash named `lumen`** that runs the file `index` in its cwd, so
  `/proc/<pid>/exe` is a lumen-named binary, as for the real indexer. A bash *script* named `lumen`
  (the earlier fixture) has exe = bash and is, since 2026-12-08, correctly not a writer.
* The refusal keys on the shared index **collection**, not a path prefix: one Lumen database can hold
  several project roots, so a prefix match produced a false refusal in the first draft.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test.
* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — hermetic writer/wait cases (W01–W10).
* `docs/scripts/lumen_mcp.md` — its guide.
* `scripts/lumen/tests/test_lumen_verify.sh` — recall verification (a different concern).

## Last verified

2026-12-05 — `cases=8 failed=0`.

2026-12-08 — T05b rewritten for the bounded-wait behaviour; NOT re-run in this change (the suite
builds a real index and needs the embedder). The same T05b steps were run by hand against a fixture
index: `"writer": "alive"`, one WARNING line, rc 0.
