# lumen_mcp.sh — the sanctioned Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/lumen/lumen_mcp.sh` starts the Lumen semantic-search MCP server for **one resolved
project root**, so every agent platform (Claude Code, Pi, OpenCode) reaches the *same* index
regardless of the directory its client happened to launch the server in.

`lumen stdio` itself takes **no project argument** — it resolves the project from the process cwd.
That is silently wrong for any client that does not use the project root as cwd, and the failure
mode is indistinguishable from "the codebase has no such code": queries simply return nothing.
This wrapper removes the ambiguity.

## Prerequisites

* a `lumen` binary, resolved in this order: `LUMEN_BIN`; else the plugin-cache copy
  (`~/.claude*/plugins/cache/claude-plugins-official/lumen/<version>/bin/lumen-linux-amd64`) with the
  highest version, compared on the version directory name only (sorting whole paths ranks
  `.claude-b/…/0.0.42` above `.claude-a/…/0.0.50`); else the first `lumen` on `PATH` that carries
  ory/lumen's Go build-info line, because a different program named `lumen` exists on real hosts.
  The result must be an executable regular file (a directory is refused with exit 4). The
  plugin-cache copy is not identity-checked (see Edge cases);
* the project must already be **indexed** (`lumen index <dir>`), with the embedding backend
  reachable (Ollama or LM Studio). An unindexed root is refused with exit 3 — serving an index-less
  root answers every query with nothing, which reads as "absent" (§11.4.273);
* `python3` (stdlib only).

## Usage

```bash
# serve the project the wrapper lives in (client-agnostic)
scripts/lumen/lumen_mcp.sh

# serve an explicit root, or just show the plan
scripts/lumen/lumen_mcp.sh --project /path/to/project --dry-run
```

Resolution order (first candidate that is an INDEXED root wins; never a guess from cwd):
`--project` → `$LUMEN_MCP_PROJECT` → `$CLAUDE_PROJECT_DIR` → the superproject root of this script's
location → this script's git toplevel → its two-levels-up parent → `$PWD`.

Exit codes: `0` ok · `2` usage · `3` project/index not found · `4` no usable lumen binary (unset,
missing, a directory, not executable) or the sibling wrapper missing / not executable · `5` a live
`lumen index` writer targets the same collection. After the serve `exec` the status is the
wrapper's (`docs/scripts/lumen_stdio_eof_wrapper.md`).

## Edge cases

* **A live `lumen index` writer on the same collection** → the wrapper refuses (exit 5). Queries
  during a bulk index see a partial corpus, i.e. they answer "not found" for code that exists.
  Override with `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1` only for a deliberate diagnostic.
* **A writer on a *different* collection must NOT block** — measured: one Lumen index database can
  hold several project roots (a parent, a subdirectory and a scratch clone all landed in one
  collection), so the check keys on the shared **collection** resolved from Lumen's own registry,
  never on a string prefix of the path (a prefix match caused a false refusal in the first draft,
  §11.4.201(1)).
* **A script-wrapped launcher** (`#!/usr/bin/env bash` → cmdline begins `env bash <path>/lumen`) is
  detected: the scan locates the `lumen` word anywhere in argv, not only at argv[0].
* **`--dry-run`** prints one JSON verdict line plus the exec plan; it starts nothing.
* **The plugin-cache binary is not identity-checked**: only the `PATH` fallback is. A file at the
  plugin-cache path that is not ory/lumen would be served (tracked residual).

## Internal behaviour

1. resolve the lumen binary; 2. enumerate indexed project roots from Lumen's own index registry
   (read-only `sqlite3` over `$XDG_DATA_HOME/lumen/*/index.db`); 3. resolve the project (order
   above); 4. refuse an unindexed root; 5. refuse while a live same-collection `lumen index` writer
   exists; 6. `cd` into the root and `exec` the sibling `lumen_stdio_eof_wrapper.sh` (which runs `lumen stdio`; `LUMEN_BIN` is exported so it uses the binary resolved here; `--dry-run` and serving both refuse with exit 4 when that sibling is missing or not executable; after the exec the exit status is the wrapper's, see `docs/scripts/lumen_stdio_eof_wrapper.md`; exit 5 here is a live-writer refusal only) (stdout is the MCP channel — nothing else is
   ever written to stdout).

The wrapper never runs `lumen index`. The operator owns the write path.

## Related scripts

* `scripts/lumen/lumen_verify.sh` — golden-query recall verification against a real index.
* `scripts/lumen/gen_lumenignore.py` — generates `.lumenignore` from an allow-list scope.
* `scripts/codegraph/codegraph_mcp.sh` — the CodeGraph counterpart (Tier 1).
* `scripts/gates/cm_code_retrieval_policy.sh` — asserts both servers answer a live round trip.

## Last verified

2026-12-08 — `scripts/lumen/tests/test_lumen_mcp.sh`: the gate cases (serve path, version choice,
directory refusal, PATH identity check) and the live cases (resolution, refusals, writer guard,
dry-run plan, a live stdin close through this entry point returning 0) pass; see the commit
message for the exact output.
