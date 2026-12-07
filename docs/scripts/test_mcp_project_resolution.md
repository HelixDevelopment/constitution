# test_mcp_project_resolution.sh — CodeGraph MCP project resolution tests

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

Behaviour tests for the client-agnostic project resolution in `scripts/codegraph/codegraph_mcp.sh`.
An MCP client may launch a stdio server from **any** directory; before the fix the wrapper used
`$PWD`, so a launch from anywhere else opened no index (exit 3) and the CodeGraph tier disappeared
without a diagnostic.

## Cases

| Case | Asserts |
| --- | --- |
| T01 | launched from `/tmp` with no hints → resolves via the **wrapper's own location** |
| T02 | `$CODEGRAPH_MCP_PROJECT` wins |
| T03 | `$CLAUDE_PROJECT_DIR` wins over the wrapper's own location |
| T04 | no candidate owns an index → exit 3 and the refusal **names every candidate tried** |
| T05 | inside a **real git submodule** the **superproject** root is chosen (SKIP if git refuses the fixture) |
| T06 | explicit `--project` wins over `$CLAUDE_PROJECT_DIR` |

## Prerequisites

bash, and `git` for T05. Fixtures are FAKE projects (an empty `.codegraph/codegraph.db` file) built
under `mktemp -d`; no real index is read or written.

## Usage

```bash
bash scripts/codegraph/tests/test_mcp_project_resolution.sh
```

Output: `Tnn PASS|FAIL <detail>` per case plus `cases=N failed=M`; exit 0 iff every case passes.

## Edge cases

* The fixture copies `runner_patches/` alongside the wrapper: `fk_index_patch.py` imports it, and
  without it every case dies in the runner step *before* the resolution under test (this was a real
  first-draft failure, not a hypothetical).
* T05 needs `git -c protocol.file.allow=always submodule add` to work against a local path; when git
  refuses, the case is reported SKIP with the reason rather than a false PASS.

## Related scripts

* `scripts/codegraph/codegraph_mcp.sh` — the wrapper under test.
* `docs/scripts/codegraph_mcp.md` — its guide, including the change log.

## Last verified

2026-12-05 — `cases=6 failed=0`.
