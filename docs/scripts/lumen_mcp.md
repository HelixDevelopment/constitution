# lumen_mcp.sh — the sanctioned Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-05 |
| Last modified | 2026-12-09T16:00:00Z |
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
  root answers every query with nothing, which reads as "absent" (§11.4.273). When the wrapper
  cannot tell (the registry enumeration itself failed, or a registry could not be read after its
  retries), it still exits 3 but says so: `cannot tell whether <dir> is indexed by Lumen: the
  registry enumeration failed (exit N: <error>)` or `... the Lumen registry <path> could not be read
  (after retries), so it may be registered there` — never the false "not indexed" (round 6, test
  W46). The same applies when no `--project` was given and a candidate must be picked;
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
| `LUMEN_MCP_ALLOW_CONCURRENT_INDEX` | exactly `1` = serve at once, without waiting (still prints the notice); any other value (`true`, `yes`, `2`) waits normally | unset |
No other variable changes the writer check: it always reads the kernel's `/proc/locks`.

`--dry-run` prints `ok`, `project`, `lumen`, `data_home`, `writer`, `writer_wait_s` and
`writer_poll_s` in its JSON line, built with `json.dumps`, so a path holding a double quote or a
backslash still gives valid JSON (test W38).
It runs the real wait (bounded by `LUMEN_MCP_WRITER_WAIT`) so that `writer` reports the real
outcome; with a writer present it therefore takes up to that many seconds.

Both former test switches are gone from the production code: `LUMEN_MCP_PROC_LOCKS` (removed in
round 3: it was honoured silently, so `/dev/null` hid a real writer and a FIFO hung the wrapper,
reviewer probes P1, P2) and `LUMEN_MCP_TEST_LOCK_TABLE` (removed in round 4: an environment switch
that makes production code read canned data is a test double under §11.4.289(F)). The test suite now
puts its fixture tables over `/proc/locks` inside a `bwrap` mount namespace, so the code under test
is the unchanged wrapper reading the path it always reads; test W29 proves that neither switch, nor a
look-alike name, changes which table is read.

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
* **Root hash input**: Lumen hashes the root string it was given. For a git project that is its
  repository root, which Lumen resolves with symlinks evaluated (round-2 reviewer's reading of the
  lumen v0.0.42 source; not re-read by the author); otherwise `filepath.Abs`, which keeps symlinks.
  The scan hashes the realpath and every registered spelling that resolves to it. Measured on this
  host: the served project's lock file name is the sha256 of its `pwd -P` path. Collection
  registration is compared by realpath too (test W27).
* **Matching a lock-table line**: `/proc/locks` names the file as `<major>:<minor>:<inode>` (hex).
  An exact match is the normal case (test W04 asserts no "inode only" note there). When only the
  inode matches, the line still counts as a writer and the stderr line says
  `matched by inode only` when ANY holder line matched that way (tests W30, W42): on overlayfs and on btrfs subvolumes the device number from
  `stat()` is not the one `/proc/locks` prints (reviewer probe P9), so an exact-only match read a real
  writer as "none". The cost is a possible false match with a same-numbered inode on another device,
  at most the bounded wait.
* **Conservative counting**: a held project lock in a collection of another model/profile is
  counted too (it costs at most the bounded wait; a false positive is possible; test W12 pins it).
* **Known misses** (stated, not fixed; each one is a silent "none" unless said otherwise):
  (1) when the **wrapper** runs in a child pid namespace with its own procfs (inside a container),
  the kernel leaves out of its `/proc/locks` every lock whose owner has no pid in that namespace:
  measured on this host, a host holder gave 0 lines inside such a namespace, and the wrapper cannot
  tell that it is blind. The other direction works: a wrapper on the host sees a containerised
  writer's lock (kernel probe Q7, `docs/qa/lumen_mcp_writer_wait_r4/probe_kernel.out`);
  (2) a lock still held on a lock file that was then **unlinked** and re-created (another inode) is
  not matched (probe Q4). Lumen does unlink: `lumen clean` removes collection directories
  (`os.RemoveAll`) of empty shared collections and stale indexes while it holds `<db>.lock`
  (round-3 reviewer, lumen v0.0.42 `cmd/clean.go`);
  (3) an **open-file-description lock** (`F_OFD_SETLK`) shows pid `-1`, so the notice names pid -1
  (probe Q3; Lumen uses `flock`, not OFD locks);
  (4) seeding a new collection from a donor takes `<db>.seed.lock` while the served database does
  not exist yet; (5) another user's Lumen writes its own `XDG_DATA_HOME` and is ignored;
  (6) a writer on **another host** sharing the data directory over a network filesystem holds its
  lock in that host's lock table, not this one (not measured: no network filesystem here).
  (7) a registry row that exists only in the SQLite **WAL** is not seen. The registry is read with
  `immutable=1`, which reads the main file only, and Lumen's `index.db` is in WAL mode with SQLite's
  default auto-checkpoint (lumen v0.0.42 `internal/store/shared.go:63-70`, read by the round-5 fixer);
  the `projects` row is inserted when an index starts (`shared.go:253`). So until the next
  checkpoint a root indexed for the first time is "not indexed" (exit 3) and its collection lock is not
  counted. Measured on a scratch WAL database (`docs/qa/lumen_mcp_writer_wait_r5/probe_wal_immutable.out`):
  a `mode=ro` reader sees the WAL-only row, an `immutable=1` reader does not. Whether a real Lumen
  registry is ever caught in that state is UNCONFIRMED (no live run). This is one member of the tracked
  class CON-132 (immutable readers blind to WAL rows).
* **A registry `index.db` exists but cannot be read** (corrupt, permission denied, or a dangling
  symlink) → it hides which roots it lists, so its `<db>.lock` is checked anyway, and when no writer is
  found the state is `unknown` with one stderr line naming the registry, never `none` (test W37, also
  with no lock file anywhere under the data directory, and for a dangling symlink). An inode-only
  writer together with an unreadable registry is still a writer, `alive` (test W41). A collection without
  an `index.db` is normal and is not `unknown`.
* **The writer check fails** → state `unknown`, one stderr line saying why, then serve:
  `the lock table /proc/locks could not be read (<error>)` (scan exit 3; tests W21, W22, W35),
  `no writer found, but a Lumen registry could not be read: <paths>` (exit 4; test W37), or
  `the lock scan itself failed (exit N): <last scan line>` for any other non-zero exit. An unexpected
  Python error is printed as one `scan crashed: <Type>: <message>` line, never a traceback, so the
  one-stderr-line contract holds (test W26). A failed scan is never read as "no writer".
  The lock table is opened non-blocking and must be a regular file, so a FIFO cannot hang the wrapper
  (test W35). All three of the wrapper's `python3` calls (the registry read in `indexed_roots`, the
  lock scan, and the `--dry-run` JSON line) run with `-I`, so a module planted in the client's launch
  directory is never imported by any of them (test W36 plants `hashlib.py`, `glob.py`, `sqlite3.py`
  and `json.py` and runs a normal start and `--dry-run`). Before round 5, `indexed_roots` ran
  `python3 -` without `-I` and did import such a module (round-4 review, measured).
* **A registry read can tear while Lumen writes it.** `immutable=1` takes no lock, but a read that
  overlaps a checkpoint can see a half-rewritten main file and fail
  (`database disk image is malformed`; the round-4 review measured about 1 to 2 per thousand reads
  under a synthetic WAL writer, and 1 failed start in 1200 with exit 3 on the round-4 wrapper). One
  shared reader, used by both `indexed_roots` and the lock scan, retries a failed read three times,
  after 0.05, 0.1 and 0.2 s, before it counts the registry as unreadable. A registry that is really
  corrupt or unreadable therefore costs 0.35 s per read, read twice per start (root enumeration and
  scan): measured 839–861 ms for a `--dry-run` start with one corrupt registry, against 123–147 ms on
  the round-4 wrapper (five runs each). Tests W44 and W47 (the root enumeration) and W45 and W48
  (the scan) make chosen reads fail with ordered opens: a test hook makes each open of the registry
  wait for a watcher that swaps the file before that open, so which read is torn is fixed, not raced
  (round 6). W49 shows that a registry held under an exclusive rollback-mode lock is still read at
  once (`immutable=1` takes no lock), with no retry.
* **Root membership is checked without a pipeline** (round 6). Before round 6 the wrapper asked
  `printf '%s\n' "$ROOTS" | grep -Fxq -- "$PROJECT"` with `set -o pipefail`. When `grep -q` exits
  before `printf` has written, `printf` gets SIGPIPE and the pipeline returns 141: measured 3 times in
  3000 on this host (0 in 3000 without pipefail). The wrapper then said "project is not indexed"
  (exit 3) for an indexed project, on about one start in a thousand; the round-6 GREEN runs hit it
  twice (W37, W07). The check is now a bash `case` on the root list (`in_roots`); test W53 forbids the
  whole class (a pipeline ending in an early-exit reader while pipefail is set).
* **The registry path is percent-encoded in the SQLite URI** (round 6). The reader opens
  `file:<path>?mode=ro&immutable=1`; before round 6 the path was put in unquoted. A data path holding
  `?` was cut there, the rest (with `#`) became query and fragment, `mode=ro&immutable=1` was lost,
  and SQLite opened the prefix in its default read-write-create mode: the round-6 RED run on the
  round-5 wrapper made an empty file at that prefix and reported the project "not indexed". A `%41`
  in the path was decoded to `A`, so another path was read (the same RED run: "not indexed"). The path is now quoted with
  `urllib.parse.quote` (test W50: data paths holding `?`, `#` and `%41` are served and no stray file is
  made). How often a real Lumen index tears a read is UNKNOWN (no real index was
  used).
* **The plugin's SessionStart hook** starts its indexer as `exec.Command(os.Executable(), "index",
  projectPath)` with `Setsid` (lumen v0.0.42 `cmd/hook_spawn_unix.go`); that indexer takes the same
  project lock, so it is detected.
* **SIGTERM / SIGINT during the wait** kill the wrapper's `sleep` child before exiting with 143 / 130
  (tests W17, W23).
* **`--dry-run`** prints one JSON verdict line plus the exec plan and does not start the server;
  it does run the bounded writer wait (see above).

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

2026-12-08 (round 2) — `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh`: `cases=22 failed=0`,
three runs with identical normalised output (hermetic fixtures, no real lumen). Mutation run:
see `docs/scripts/mutate_lumen_mcp_writer_wait.md`. `test_lumen_mcp.sh` T05b now holds the lock file
a real `lumen index` created; it was NOT run (it builds a real index, which needs the embedder).

2026-12-08 (round 3) — `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh`: `cases=30 failed=0`;
runs, mutation table and SHA256SUMS in `docs/qa/lumen_mcp_writer_wait_r3/`.

2026-12-08 (round 4) — test seam removed; `cases=40 failed=0 skipped=0` (bwrap 0.11.1, kernel
7.0.0-44); runs, RED run against the round-3 wrapper, kernel probe, mutation table and SHA256SUMS in
`docs/qa/lumen_mcp_writer_wait_r4/`.

2026-12-09 (round 5) — `indexed_roots` runs `python3 -I`; one shared registry reader retries a torn read;
`cases=45 failed=0 skipped=0`; RED run against the round-4 wrapper (W36, W44, W45 fail), mutation
table (round-4 reviewer mutants RV4-01..11 adopted) and SHA256SUMS in
`docs/qa/lumen_mcp_writer_wait_r5/`.

2026-12-09 (round 6, structural replacement) — the registry URI is percent-encoded (F4); a failing root
enumeration or an unreadable registry is reported as "cannot tell", not "not indexed" (F6); the test
suite's timing assertions were replaced (no absolute wall-clock bound); evidence in
`docs/qa/lumen_mcp_writer_wait_r6/`.
