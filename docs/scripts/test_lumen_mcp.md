# test_lumen_mcp.sh — Lumen MCP entry-point tests

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:20:00Z |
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
| T05b | a live same-collection `lumen index` writer causes a refusal (exit 5) |
| T06 | the `--dry-run` plan names the exec + the resolved project |
| T07a / T07b | a not-executable / missing `lumen_stdio_eof_wrapper.sh` makes `--dry-run` exit 4 |

## Prerequisites

bash, python3, a `lumen` binary (`LUMEN_BIN` or `PATH`), and a working embedding backend. When the
embedder cannot build the fixture index the suite prints a SKIP and exits 0 — never a PASS.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp.sh
```

## Edge cases

* The writer fixture is a **script** named `lumen`; its `#!/usr/bin/env bash` shebang means the real
  `/proc/<pid>/cmdline` begins `env bash …/lumen index <dir>`. The wrapper therefore locates the
  `lumen` word anywhere in argv — a detector reading only `argv[0]` misses script-wrapped writers
  (found by this test, fixed in the wrapper).
* The refusal keys on the shared index **collection**, not a path prefix: one Lumen database can hold
  several project roots, so a prefix match produced a false refusal in the first draft.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test.
* `docs/scripts/lumen_mcp.md` — its guide.
* `scripts/lumen/tests/test_lumen_verify.sh` — recall verification (a different concern).

## Last verified

2026-12-05 — `cases=8 failed=0`.
