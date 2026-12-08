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

* a `lumen` binary — the newest plugin-cache copy
  (`~/.claude*/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64`), else `lumen` on
  `PATH`, else `LUMEN_BIN`;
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

Exit codes: `0` ok · `2` usage (including an invalid `LUMEN_MCP_WRITER_WAIT` / `LUMEN_MCP_WRITER_POLL`)
· `3` project/index not found · `4` no lumen binary. Exit `5` (the former refusal while a writer
ran) no longer exists.

Environment for the writer wait:

| Variable | Meaning | Default |
| --- | --- | --- |
| `LUMEN_MCP_WRITER_WAIT` | seconds to wait for a live same-project `lumen index` writer before serving anyway; whole number `>= 0` (`0` = do not wait); empty means the default | `120` |
| `LUMEN_MCP_WRITER_POLL` | seconds between writer checks while waiting; whole number `>= 1` | `2` |
| `LUMEN_MCP_ALLOW_CONCURRENT_INDEX` | `1` = serve at once, without waiting (still prints the notice) | unset |

## Edge cases

* **A live `lumen index` writer on the same project** → the wrapper WAITS, polling every
  `LUMEN_MCP_WRITER_POLL` seconds, for at most `LUMEN_MCP_WRITER_WAIT` seconds, then serves. It
  always prints exactly one stderr line: `waited Ns; the 'lumen index' writer (pid P) ... finished`
  when the writer ended in time, or `WARNING: 'lumen index' writer pid P still running after Ns ...`
  when it did not (queries may then miss code that exists, because the index is partial).
  `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1` skips the wait and prints a notice. Why not refuse: the
  former exit 5 happened before `exec`, so an MCP client saw `CONNECTION_CLOSED` for as long as any
  indexer ran (reproduced 3/3 with a hermetic fixture, 2026-12-08).
* **Who counts as a writer** — all of: (1) an argv word whose basename starts with `lumen`, followed
  by `index` and a root that, resolved against the **writer's own cwd** (`/proc/<pid>/cwd`), is this
  project; (2) `/proc/<pid>/exe` resolves to a lumen binary (basename starting with `lumen`, or the
  same file as `LUMEN_BIN`). A python, grep or editor process that merely **quotes**
  `lumen index <root>` in its argv is not a writer (it was a measured false positive before:
  `python3 … lumen index <root>` caused exit 5). An exe or cwd that cannot be read (another user's
  process, a non-dumpable process) is counted as a writer — the conservative default of §11.4.201(4);
  the cost is at most the bounded wait.
* **A writer on a *different* collection must NOT block** — measured: one Lumen index database can
  hold several project roots (a parent, a subdirectory and a scratch clone all landed in one
  collection), so the check never uses a string prefix of the path (a prefix match caused a false
  refusal in the first draft, §11.4.201(1)).
* **A script-wrapped launcher**: the scan finds the `lumen` word anywhere in argv, but a launcher
  process whose exe is an interpreter (`bash <path>/lumen index …`) is no longer counted itself; the
  real binary it starts is. UNCONFIRMED: how the real plugin's SessionStart hook starts its indexer
  (not inspected; `~/.claude*` was out of bounds for this change).
* **MCP client start-up timeouts**: a client that gives up before the wait ends still sees a closed
  connection. The client's own timeout is not measured here (UNKNOWN); lower
  `LUMEN_MCP_WRITER_WAIT` in the MCP registration env if a client times out first.
* **`--dry-run`** prints one JSON verdict line plus the exec plan; it starts nothing.

## Internal behaviour

1. resolve the lumen binary; 2. enumerate indexed project roots from Lumen's own index registry
   (read-only `sqlite3` over `$XDG_DATA_HOME/lumen/*/index.db`); 3. resolve the project (order
   above); 4. refuse an unindexed root; 5. while a live same-project `lumen index` writer exists,
   wait (bounded), then continue with one stderr line; 6. `cd` into the root and `exec lumen stdio` (stdout is the MCP channel — nothing else is
   ever written to stdout).

The wrapper never runs `lumen index`. The operator owns the write path.

## Related scripts

* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — hermetic writer/wait tests (no real index).
* `scripts/lumen/lumen_verify.sh` — golden-query recall verification against a real index.
* `scripts/lumen/gen_lumenignore.py` — generates `.lumenignore` from an allow-list scope.
* `scripts/codegraph/codegraph_mcp.sh` — the CodeGraph counterpart (Tier 1).
* `scripts/gates/cm_code_retrieval_policy.sh` — asserts both servers answer a live round trip.

## Last verified

2026-12-05 — `scripts/lumen/tests/test_lumen_mcp.sh`: 8/8 PASS (resolution from
`$CLAUDE_PROJECT_DIR` and from the wrapper's own location, unindexed-root refusal, no false
positive without a writer, refusal with a same-collection writer, dry-run plan).

2026-12-08 — `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh`: `cases=10 failed=0`, three
identical runs (hermetic fixtures, no real lumen). `test_lumen_mcp.sh` was updated for the new T05b
but NOT re-run (it builds a real index, which needs the embedder).
