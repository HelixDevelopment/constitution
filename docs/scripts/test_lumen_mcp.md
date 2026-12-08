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
| T05b | a live same-collection `lumen index` writer causes a refusal (exit 5) |
| T06 | the `--dry-run` plan names the exec + the resolved project |
| T07a / T07b | a not-executable / missing `lumen_stdio_eof_wrapper.sh` makes `--dry-run` exit 4 |
| T11 | live: a request whose stdin closes before the answer, sent through `lumen_mcp.sh` itself, exits 0 with 0 bytes on stdout (the EOF race, retried up to 40 times) |
| T08a-e | gate-logic serve path (recording stub, fake `HOME`): the resolved binary runs, as `stdio`, under `lumen_stdio_eof_wrapper.sh`, the closing-EOF exit 1 maps to 0, served from the project directory |
| T09 | gate-logic: the plugin-cache copy is chosen by version (0.0.50 over 0.0.42) |
| T10 | gate-logic: `LUMEN_BIN` naming a directory -> exit 4 |
| T12 | gate-logic: the `PATH` fallback skips a `lumen` that is not ory/lumen and takes the ory one |

The gate-logic cases run first and need no embedder. They use stubs and a fake `HOME`, so they
prove the entry point's decisions only (§11.4.289(C)(2)), never lumen itself.

## Prerequisites

bash, python3, an ory/lumen binary (`LUMEN_BIN`, identity-checked, or the first ory/lumen on
`PATH`), and a working embedding backend for the live cases. Without a binary, or when the embedder
cannot build the fixture index, the suite prints `SKIP reason=…` as its last line and exits 77 —
never a PASS (exit 1 instead if a gate case failed).

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp.sh
MCP_GATE_ONLY=1 bash scripts/lumen/tests/test_lumen_mcp.sh                       # gate cases only
MCP_UNDER_TEST=/path/to/copy/lumen_mcp.sh bash scripts/lumen/tests/test_lumen_mcp.sh  # test a copy
```

`MCP_UNDER_TEST` points at another `lumen_mcp.sh` (its directory must also hold
`lumen_stdio_eof_wrapper.sh`); the wrapper's mutation check uses it for the `lumen_mcp.sh` mutants.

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

2026-12-08 — `cases=19 failed=0` (8 gate-logic, 11 live).
