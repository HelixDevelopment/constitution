# cm_codegraph_single_writer.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Gate **CM-CODEGRAPH-SINGLE-WRITER** plus **CM-CODEGRAPH-MCP-REGISTRATION-READ-ONLY**.

It asserts one mechanically-checked invariant with two faces: the CodeGraph index has **exactly one
writer**, and **no MCP registration can start a second one**.

**CHECK A — writer closed set.** Census every tracked script for a CodeGraph *write* invocation
(`init`, `index`, `sync`, `reindex`, `uninit`), in every shape observed in this tree and its history:
literal (`codegraph sync .`), `npx`, **indirect** (`CG=codegraph … ${CG} sync .`) and Python argv
(`["codegraph", "sync"]`). The indirect and argv shapes are load-bearing: `scripts/codegraph_sync.sh`
ran `${CG} sync .`, which a literal-only scanner never saw — that blind spot is exactly how a second
writer survived beside `codegraph_safe.sh`. The allow-list is a **closed set of absolute paths**, not
a denylist. A line carrying the house marker `codegraph-guard: allow <reason>` (non-empty reason) is a
carrier, not a command.

**CHECK B — MCP registration read-only.** Every live agent-platform config that registers a CodeGraph
MCP server must start it through the read-only wrapper (argv `serve --mcp --no-watch`), never stock
`codegraph serve --mcp`, whose file watcher **writes** the index and daemonizes past its parent.

## Prerequisites

- `bash` >= 4, `python3` (for the JSON-shape census)
- the repo tree; host configs are read only where the check names them (it never writes)
- the wrapper `scripts/codegraph/codegraph_mcp.sh`

## Usage examples

```bash
# full gate
bash scripts/gates/cm_codegraph_single_writer.sh

# the paired §1.1 mutation test (proves the gate is not decoration)
bash scripts/gates/cm_codegraph_single_writer_mutation_test.sh
```

## Edge cases

- **A `codegraph-guard: allow <reason>` marker with an empty reason is still a command** — the marker
  requires a non-empty reason. A "bare marker" case is deliberately covered by the mutation test.
- **`codegraph_safe.sh` is the only allowed writer.** Adding a second path to the allow-list is a
  deliberate, reviewed act, not a convenience — the invariant exists because two writers corrupted an
  index mid-run and cost ~85 minutes of indexing.
- **A registration that starts a server which never writes is still a FAIL if it uses stock
  `serve --mcp`**, because the watcher is the write path and it daemonizes past its parent.
- **Host configs differ per machine.** The check verifies the registrations it can see; a config
  created later by another installer is caught on the next run, not retroactively.

## Internal behaviour

CHECK A builds the census from `git ls-files` (tracked files only — an untracked scratch script is not
a repo writer), normalises each candidate to the argv shape it would execute, and intersects that with
the closed writer allow-list. CHECK B parses each declared MCP registration, resolves the command it
would run, and asserts the resolved argv carries both the wrapper and `--no-watch`. Both checks emit a
machine-readable verdict and a control needle: a scan that finds zero candidates while the needle is
absent reports **BLIND**, never PASS (§11.4.201(7), §11.4.273) — a blind scanner and a clean tree
produce the same quiet zero.

## Related scripts

- [`codegraph_mcp_serve`](codegraph_mcp_serve.md) — the read-only MCP wrapper (thin forwarder)
- [`codegraph_mcp`](codegraph_mcp.md) — the canonical read-only MCP entry point
- [`repoint_mcp_registrations`](repoint_mcp_registrations.md) — the APPLY step this gate keeps applied
- [`codegraph_safe_index_path`](codegraph_safe_index_path.md) — the narrower init|index scanner (see the
  blind spot noted in CHECK A)

## Last verified date

2026-12-05
