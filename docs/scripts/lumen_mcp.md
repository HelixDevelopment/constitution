# lumen_mcp.sh — the sanctioned Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 4 |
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
| `LUMEN_MCP_WRITER_WAIT` | seconds to wait while Lumen's writer lock for the project is held, before serving anyway; `0..3600`, plain base-10, no leading zero (`0` = do not wait); empty means the default | `2` |
| `LUMEN_MCP_WRITER_POLL` | seconds between lock checks while waiting; `1..60`, no leading zero | `1` |
| `LUMEN_MCP_ALLOW_CONCURRENT_INDEX` | `1` = serve at once, without waiting (still prints the notice) | unset |
| `LUMEN_MCP_PROC_LOCKS` | TEST SEAM only: the path read instead of `/proc/locks`; the hermetic suite uses it to exercise the unreadable-lock-table branches (W21, W22). Do not set it in a client registration | `/proc/locks` |

`--dry-run` prints `writer`, `writer_wait_s` and `writer_poll_s` in its JSON line, so the effective
values can be checked without waiting.

**Keep the wait below every registered client's start-up timeout.** OpenCode's MCP request timeout
defaults to 5000 ms (its config schema text: "Timeout in ms for MCP server requests. Defaults to 5000
(5 seconds) if not specified"; read from the installed binary by the round-1 reviewer). The Claude
Code and Pi start-up timeouts are UNKNOWN (not measured). The default of 2 s was chosen for that
reason; measured in the hermetic suite (W18), a never-ending writer plus the default wait was
served in 2–3 s under a 5 s client timeout. A larger value is set per registration env only after
that client's timeout is known. No registration file was changed by this change.

## Edge cases

* **Lumen's writer lock is held for the project** → the wrapper WAITS, polling every
  `LUMEN_MCP_WRITER_POLL` seconds, for at most `LUMEN_MCP_WRITER_WAIT` seconds, then serves. It
  always prints exactly one stderr line: `waited Ns; the writer (pid P) finished and released ...`
  when the lock was released in time, or `WARNING: pid P still holds Lumen's writer lock ...` when it
  was not. `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1` skips the wait and prints a notice. Why not refuse:
  the former exit 5 happened before `exec`, so an MCP client saw `CONNECTION_CLOSED` for as long as
  any indexer ran (reproduced 3/3 with a hermetic fixture, 2026-12-08).
* **The stderr line is for operators, not agents.** MCP clients put server stderr in their logs.
  What an agent sees while an index is being rewritten is Lumen's own `stale_warning` in the tool
  output ("Index is being updated in the background. Results may be incomplete…"), which
  `lumen stdio` returns whenever the same locks are held (lumen v0.0.42 `cmd/stdio.go:825-828`).
* **Who counts as a writer** — the real signal, Lumen's own advisory flock, read from `/proc/locks`
  by the lock file's device and inode (reading takes no lock, so it can never make a starting
  indexer's `TryAcquire` fail). A writer is a WRITE (exclusive) holder of:
  (a) `<collection>/index.db.project-<sha256(root)[:16]>.lock` in ANY collection directory — taken
  for the whole index of `<root>` by `lumen index` (hook-spawned or manual, any flags, a sub-path that
  git moves up to the root) and by the `stdio`/`search` background reindex; or
  (b) `<collection>/index.db.lock` of a collection whose registry lists this root (`lumen clean`).
  Source: lumen v0.0.42 `internal/indexlock/lock.go`, `cmd/index.go` `runIndexer`, `cmd/stdio.go`,
  `cmd/clean.go`. Not writers: shared holders (every indexer holds the collection lock shared),
  blocked waiters (`->` lines), other projects' locks, unrelated collections, and any process that
  merely names `lumen index` in its argv (round 1 used argv + exe; that missed `lumen index -f <root>`
  and `lumen index <root>/sub`, both measured by the reviewer).
* **Root hash input**: Lumen hashes the root string it was given (the git toplevel, else
  `filepath.Abs`, which keeps symlinks). The scan hashes the realpath and every registered spelling
  that resolves to it. Measured on this host: the served project's lock file name is the sha256 of
  its `pwd -P` path.
* **Conservative counting**: a held project lock in a collection of another model/profile is
  counted too (it costs at most the bounded wait; a false positive is possible; test W12 pins it).
* **Known misses** (source-derived, not measured): seeding a new collection from a donor takes
  `<db>.seed.lock` while the served database does not exist yet; another user's Lumen writes its
  own `XDG_DATA_HOME` and is correctly ignored. If `/proc/locks` cannot be read, the writer state is
  `unknown`: one stderr line, then serve (tests W21 at the first scan and W22 during the wait, via the
  test seam `LUMEN_MCP_PROC_LOCKS`).
* **The plugin's SessionStart hook** starts its indexer as `exec.Command(os.Executable(), "index",
  projectPath)` with `Setsid` (lumen v0.0.42 `cmd/hook_spawn_unix.go`); that indexer takes the same
  project lock, so it is detected.
* **SIGTERM / SIGINT during the wait** kill the wrapper's `sleep` child before exiting (143 / 130).
* **`--dry-run`** prints one JSON verdict line plus the exec plan; it starts nothing.

## Internal behaviour

1. resolve the lumen binary; 2. enumerate indexed project roots from Lumen's own index registry
   (read-only `sqlite3` over `$XDG_DATA_HOME/lumen/*/index.db`); 3. resolve the project (order
   above); 4. refuse an unindexed root; 5. while Lumen's writer lock for the project is held,
   wait (bounded), then continue with one stderr line; 6. `cd` into the root and `exec lumen stdio` (stdout is the MCP channel — nothing else is
   ever written to stdout).

The wrapper never runs `lumen index`. The operator owns the write path.

## Related scripts

* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — hermetic writer/wait tests (no real index).
* `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` — paired mutation run for those tests.
* `scripts/lumen/lumen_verify.sh` — golden-query recall verification against a real index.
* `scripts/lumen/gen_lumenignore.py` — generates `.lumenignore` from an allow-list scope.
* `scripts/codegraph/codegraph_mcp.sh` — the CodeGraph counterpart (Tier 1).
* `scripts/gates/cm_code_retrieval_policy.sh` — asserts both servers answer a live round trip.

## Last verified

2026-12-05 — `scripts/lumen/tests/test_lumen_mcp.sh`: 8/8 PASS (resolution from
`$CLAUDE_PROJECT_DIR` and from the wrapper's own location, unindexed-root refusal, no false
positive without a writer, refusal with a same-collection writer, dry-run plan).

2026-12-08 (round 2) — `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh`: `cases=20 failed=0`,
three runs with identical normalised output (hermetic fixtures, no real lumen). Mutation run:
see `docs/scripts/mutate_lumen_mcp_writer_wait.md`. `test_lumen_mcp.sh` T05b now holds the lock file
a real `lumen index` created; it was NOT run (it builds a real index, which needs the embedder).
