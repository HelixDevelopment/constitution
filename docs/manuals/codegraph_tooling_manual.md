# CodeGraph Tooling Manual — `scripts/codegraph/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T00:53:36Z |
| Status | active |
| Status summary | Reference for the CodeGraph wrapper layer: the single writer entry, the read-only MCP server, the runner patch machinery, the scope guard, the watchers, and the exit-code contract that makes each refusal legible. |
| Authority | The scripts govern. §11.4.78 / §11.4.80 (indexing mechanism, consumed by reference), §11.4.201 (guards assert the real condition), §11.4.232 (long-op liveness), §11.4.263 (signal safety), §11.4.273 (instrument honesty), §11.4.289 (live vs fixture evidence), §12.6 / §12.12 (host budgets). Where this document and a script disagree, the script is right. |
| Scope | Universal (§11.4.17). The tooling carries no project literal; every project supplies its own scope data, limits file and index. |
| Measured | 2026-12-04, against `scripts/codegraph/` at the revision of this document. Every command shown below was run on that tree; every exit code shown was observed. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What this is, and the six incidents behind it](#1-what-this-is-and-the-six-incidents-behind-it)
- [2. The model a newcomer must hold](#2-the-model-a-newcomer-must-hold)
  - [2.1 The stock CLI is unsafe for writers, and the fix lives in a patched copy](#21-the-stock-cli-is-unsafe-for-writers-and-the-fix-lives-in-a-patched-copy)
  - [2.2 Two runner *kinds*, and one of them is exclusive](#22-two-runner-kinds-and-one-of-them-is-exclusive)
  - [2.3 The default patch set is the TESTED set, not the full registry](#23-the-default-patch-set-is-the-tested-set-not-the-full-registry)
  - [2.4 The wrapper is the *only* sanctioned entry, and it holds a flock](#24-the-wrapper-is-the-only-sanctioned-entry-and-it-holds-a-flock)
  - [2.5 Liveness is proven, never inferred](#25-liveness-is-proven-never-inferred)
- [3. File map](#3-file-map)
- [4. `codegraph_safe.sh` — the only writer entry](#4-codegraph_safesh-the-only-writer-entry)
  - [4.1 Options](#41-options)
  - [4.2 Environment](#42-environment)
  - [4.3 The `sync` classification](#43-the-sync-classification)
  - [4.4 Read ops and utilities](#44-read-ops-and-utilities)
- [5. `codegraph_mcp.sh` — the only read-only server entry](#5-codegraph_mcpsh-the-only-read-only-server-entry)
- [6. The runner patch machinery](#6-the-runner-patch-machinery)
- [7. Supporting tools](#7-supporting-tools)
- [8. Exit-code reference](#8-exit-code-reference)
  - [`codegraph_safe.sh`](#codegraph_safesh)
  - [`codegraph_mcp.sh`](#codegraph_mcpsh)
  - [Others](#others)
- [9. Data and state files](#9-data-and-state-files)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)
  - [11.1 Every entry point in one place](#111-every-entry-point-in-one-place)
  - [11.2 The two runner kinds at a glance](#112-the-two-runner-kinds-at-a-glance)


Related: [codegraph task guide](../guides/codegraph_tooling_guide.md) · [codegraph FAQ](../faq/codegraph_tooling_faq.md) · [CodeGraph status ledger](../codegraph/Status.md) · [script companion docs](../scripts/README.md)

## Contents

- [1. What this is, and the six incidents behind it](#1-what-this-is-and-the-six-incidents-behind-it)
- [2. The model a newcomer must hold](#2-the-model-a-newcomer-must-hold)
- [3. File map](#3-file-map)
- [4. `codegraph_safe.sh` — the only writer entry](#4-codegraph_safesh--the-only-writer-entry)
- [5. `codegraph_mcp.sh` — the only read-only server entry](#5-codegraph_mcpsh--the-only-read-only-server-entry)
- [6. The runner patch machinery](#6-the-runner-patch-machinery)
- [7. Supporting tools](#7-supporting-tools)
- [8. Exit-code reference](#8-exit-code-reference)
- [9. Data and state files](#9-data-and-state-files)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)

## 1. What this is, and the six incidents behind it

`scripts/codegraph/` is not a wrapper around a tool you could call directly. It is a **safety
layer** built in reaction to named failures, each of which the code makes structurally impossible
rather than merely discouraged. The header of `codegraph_safe.sh` enumerates them; summarised:

| # | Failure | What the layer does instead |
| --- | --- | --- |
| 1 | Stock `init`/`index` on a fresh DB drops the FK child-key indexes during the bulk window, so `INSERT OR REPLACE` cascades into full scans of very large tables | bulk ops run **only** through the patched runner derived by `fk_index_patch.py`, or through stock **after** `fk_cascade_probe.py` proves stock safe; a REFUSED runner is **never** silently replaced by stock |
| 2 | `codegraph … \|\| true` masking | every failure is a non-zero exit here |
| 3 | A stall that looks alive | `index_watch.py` proves **progress**; a stall is exit 7 |
| 4 | Unbounded DB growth filling the volume | `disk_tripwire.sh` SIGSTOPs the indexer below `--tripwire-min-gib` (exit 8), plus a host preflight |
| 5 | The fix vanishing after an upgrade | the runner is re-derived per stock version and its receipt/version checked on every bulk run |
| 6 | The v1.6.0 stale-lock bug (a lock older than 2 min is deleted regardless of PID liveness) | the wrapper reads the lock holder's **real `/proc` argv** and refuses while it lives, whatever the lock's age; a provably dead holder is reaped only with `--reap-dead-lock`, and logged |
| 7 | `sync` on ANY populated DB ran STOCK + FOREGROUND even with ~40M pending refs, and died on the caller's timeout | `sync` is **BULK** (patched, detached, watched, tripped) unless the pending backlog is provably small; the classification is printed on every run |

## 2. The model a newcomer must hold

Five ideas, and nothing else is load-bearing.

### 2.1 The stock CLI is unsafe for writers, and the fix lives in a patched copy

`codegraph` on `PATH` is the stock npm package. `fk_index_patch.py` copies it and applies named
patches to the copy, producing a **private runner** at
`${HELIX_CODEGRAPH_RUNNER_DIR:-$HOME/.cache/helix/codegraph_runner}/<runner key>`, where
`<runner key> = <version>-<applied ids joined by '-'>`. The runner carries
`RUNNER_RECEIPT.json`. Every consumer re-verifies that receipt, so an upgrade cannot silently
revert the fix.

### 2.2 Two runner *kinds*, and one of them is exclusive

| Kind | Built from | Used by |
| --- | --- | --- |
| writer runner | `fkidx1` + `resolve1` + `resolve2` by default | `codegraph_safe.sh` (init/index/sync) |
| read-only runner | `mcpro1`, **alone** | `codegraph_mcp.sh` (the MCP server) |

`mcpro1` is `EXCLUSIVE` in `runner_patches/__init__.py`: combining it with any other patch is
refused, so the runner key `<ver>-mcpro1` identifies the read-only runner **exactly**. A read-only
patch must not be able to end up in the bulk writer by omission — that is why the two kinds are
separated rather than composed.

### 2.3 The default patch set is the TESTED set, not the full registry

```
REGISTRY = fkidx1, lockfix1, datafrag1, resolve1, resolve2, mcpro1
OPT_IN   = mcpro1                 (a different runner KIND)
UNTESTED = lockfix1, datafrag1    (no behavioural test of their own)
DEFAULT  = fkidx1, resolve1, resolve2
```

`--patches default` (and its older synonym `all`) passes **no** `--patches` to the patch tool, so
the set is the registry default — one source of truth. `lockfix1` and `datafrag1` are selectable
**by name only**; moving one into the default needs its own RED/GREEN test and paired mutation
first (operator decision 2026-11-05). `fkidx1` must be in any writer set: the receipt gate requires
it, else exit 5.

### 2.4 The wrapper is the *only* sanctioned entry, and it holds a flock

`codegraph_safe.sh` takes `.codegraph/.helix_index.flock` and additionally inspects
`.codegraph/codegraph.lock`'s holder by real `/proc` command line. A live writer — whether it is
the wrapper's own flock or a stock `codegraph init|index|sync` process — means a **refusal**, not a
wait. The read ops (`status`, `verify`) take the lock in reader mode and also refuse while a writer
lives.

### 2.5 Liveness is proven, never inferred

A bulk run is detached into its own session with a supervisor, a progress watcher and a disk
tripwire. The supervisor records `run_<id>.result`; the watcher proves the indexer's counters are
**advancing** and declares a STALL after `--stall-min` minutes of no progress. "The process is
alive" is not progress (§11.4.232(C), §11.4.201(6)).

## 3. File map

| File | Role |
| --- | --- |
| `codegraph_safe.sh` | **the only writer entry**: `init` / `index` / `sync`, plus readers `status` / `verify` and utilities `preflight` / `unlock` |
| `codegraph_safe_helper.py` | the helper behind it: `identity`, `scan`, `pending`, `dbinfo`, `verify`, `scope`, `receipt` |
| `codegraph_mcp.sh` | **the only read-only MCP entry**: starts the mcpro1 runner as an MCP server, refuses while a live writer exists |
| `codegraph_mcp_preflight.sh` | answers "can an agent safely use the codegraph MCP here?" with evidence, without touching the index |
| `codegraph_mcp_probe.py` | the fixture probe used by P5 of the preflight |
| `codegraph_mcp_health.py` | runtime health checks for a running MCP server |
| `codegraph_launch_class.py` | classifies what a config entry **launches** (stock vs wrapper) — used by the preflight's P2/P3/P7 |
| `codegraph_guard.sh` | mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH`: refuses any tracked script / hook / doc command that bypasses the writer entry |
| `codegraph_scope_guard.py` | asserts the indexed scope: file count within tolerance, zero third-party files, zero secret-class files |
| `scope_render.py`, `scope_enumerate.js`, `scope.example.yaml`, `scope_baseline.txt`, `scope_exceptions.txt` | scope data + the generated `codegraph.json` + the `.gitignore` negation block; `scope_baseline.txt` and `scope_exceptions.txt` are **data**, not scope |
| `fk_index_patch.py` | builds the private runner; `--list-patches`, `--print-bin` |
| `fk_cascade_probe.py` | proves whether stock is safe for the bulk window (the `fkidx1` oracle) |
| `index_watch.py` | progress-proven monitor; STALL detection |
| `disk_tripwire.sh` | SIGSTOPs the indexer before it fills the volume |
| `owed_report.py` | derives, from the tree, which tooling still owes tests or a §11.4.18 guide |
| `runner_patches/` | `__init__.py` (registry), `common.py` (`PATCH_ID` / `SUMMARY` / `plan`), `fkidx1.py`, `lockfix1.py`, `datafrag1.py`, `resolve1.py`, `resolve2.py`, `mcpro1.py` |
| `tests/` | 53 entries: shape tests, scope tests, mutation suites, fixtures |

Two top-level wrappers live one directory up and are also part of this system:
`scripts/codegraph_update.sh` (npm version check + update, exit `0`/`1`/`2`) and
`scripts/codegraph_update_and_resync.sh` (pull → refresh index → commit → push, using `--wait` so a
detached bulk run's real result becomes the script's exit status).

`scripts/codegraph_sync.sh` **was deleted on 2026-12-05 (CON-654)**: it ran stock `codegraph sync .`
(through a variable, `${CG} sync .`) beside the sanctioned writer, so it was a second writer of the same
index. Its jobs are covered by `codegraph_safe.sh` and `codegraph_update_and_resync.sh`, and
`CM-CODEGRAPH-SINGLE-WRITER` (`scripts/gates/cm_codegraph_single_writer.sh`) now keeps the writer set
closed — see `docs/scripts/codegraph_sync.md` for the retirement note.

## 4. `codegraph_safe.sh` — the only writer entry

```
codegraph_safe.sh [options] <op>
  ops (writers): init | index | sync
  ops (readers): status | verify
  ops (other):   preflight | unlock
```

### 4.1 Options

| Option | Meaning |
| --- | --- |
| `--project DIR` | project root (default: git toplevel of `$PWD`, else `$PWD`) |
| `--bulk` | force the supervised bulk path for `sync`. Writers only — **exit 2** with a read op |
| `--pending-threshold N` | `sync` is BULK when pending unresolved refs ≥ N, N ≥ 1 (default `$CG_SAFE_PENDING_BULK_MIN`, else 150000 — the resolver-pool default) |
| `--patches IDS` | `default`, or a comma list of runner patches (default `$CG_SAFE_PATCHES`, else `default`); `all` is a synonym of `default`. `fkidx1` must be present, else exit 5 |
| `--wait` | block until the detached bulk run finishes (poll) |
| `--poll-s N` | `--wait` poll period, default 10 s |
| `--watch-interval N` | `index_watch.py` sample period, default 60 s |
| `--stall-min M` | minutes without progress that count as a STALL, default 10 |
| `--tripwire-min-gib N` | pause the indexer below N GiB free, N ∈ [5,500], default 20 |
| `--tripwire-interval N` | tripwire sample period, default 30 s |
| `--reap-dead-lock` | remove a lock whose holder is provably not a live codegraph process; never a live one; the decision is logged |
| `--expected-count N --tolerance-pct P` | `verify`: files count within P% of N (DEFAULT `P` is 0) |
| `--status-doc FILE` | ledger file (default `<project>/docs/codegraph/Status.md`; absent → SKIP-with-reason, the run is not failed) |
| `--scope-baseline FILE` | scope classes (default `scope_baseline.txt` beside the script) |
| `--scope-exceptions FILE` | narrow per-exact-path exceptions for the `secret_named` / `secrets_dir` heuristic classes only (default `scope_exceptions.txt` beside the script). An absent file means **no exceptions** — the strictest posture, never an error |
| `-h, --help` | print the header block and exit 0 |

### 4.2 Environment

| Variable | Effect |
| --- | --- |
| `CODEGRAPH_BIN` | the stock CLI (default `codegraph` on `PATH`) |
| `CG_SAFE_PENDING_BULK_MIN` | default `sync` BULK threshold |
| `CG_SAFE_PATCHES` | default `--patches` value |
| `CG_SAFE_PENDING_PROBE_BUDGET_S` | wall-clock budget of the pending probe, default 30 s |
| `CG_SAFE_PATCH_TOOL` / `CG_SAFE_PROBE_TOOL` | override the patch tool / probe tool |
| `CG_SAFE_MIN_THREAD_HEADROOM` | default 1024 free thread slots (§12.12) |
| `CG_SAFE_LIMITS_FILE` | limits file carrying `min_mem_avail_gib: N` (16 ≤ N ≤ 9999). Convention path `<project>/config/index/writer_limits.yaml`. **The only mechanism that can LOWER the 32 GiB default floor.** Set-but-empty / non-regular / empty / > 64 KiB / duplicate / nested / non-numeric ⇒ preflight REFUSED (exit 6). The resolved path is printed as `min_mem_avail_source=` on every run, bulk path included |
| `CG_SAFE_MIN_MEM_AVAIL_KB` | MemAvailable floor in kB; may only **RAISE** the floor — a value below the file/default is REFUSED (exit 6) |
| `CG_SAFE_TEST_FREE_BYTES`, `CG_SAFE_TEST_MEMAVAIL_KB`, `CG_SAFE_TEST_THREADS_USED` | **test-only** overrides; they can only make a resource look SCARCER, never richer |

### 4.3 The `sync` classification

Every `sync` prints exactly one classification line:

```
sync classification: BULK (reason=--bulk requested)
sync classification: INCREMENTAL (reason=pending<threshold; …)
sync classification: BULK (reason=pending>=threshold; …)
sync classification: BULK (reason=pending-probe UNKNOWN — the backlog cannot be proven small, taking the supervised path; …)
sync classification: BULK (reason=database missing, empty or unreadable: …)
```

The pending count is a **bounded probe** — an index range read of at most `threshold+1` entries,
never a `COUNT(*)` on a tens-of-millions-row table. `UNKNOWN` is never read as "small".

### 4.4 Read ops and utilities

| Op | Behaviour |
| --- | --- |
| `preflight` | host budget check (disk / memory / thread headroom). Prints `free_bytes=`, `db_bytes=`, `min_free_bytes=`, `mem_avail_kb=`, `min_mem_avail_kb=`, `thread_limit=`, `threads_used=`, `min_thread_headroom=`, `heap_mb=`, `heap_cap_mb=`, then `PREFLIGHT PASS` (exit 0) or `PREFLIGHT FAIL …` (exit 6) |
| `status` | takes the reader lock, refuses on a live writer, then runs stock `codegraph status <project>`; **exit 1 if stock fails**, else 0 |
| `verify` | reader lock, then the helper's `verify` (index_state complete, pending refs zero, plus optional `files_vs_expected`) **and** the scope guard. Prints `VERDICT PASS` (exit 0) or `VERDICT FAIL` (exit 1) |
| `unlock` | takes the flock, runs the lock check in `unlock` mode, prints `no stale lock remains at <lock>`; exit 0 |

Verified on this repository, 2026-12-04:

```
$ bash scripts/codegraph/codegraph_safe.sh preflight ; echo $?
free_bytes=420502618112
db_bytes=73547776
min_free_bytes=64424509440
mem_avail_kb=6427616
min_mem_avail_kb=33554432
PREFLIGHT FAIL memory: MemAvailable 6427616 kB < 32 GiB
thread_limit=123692
threads_used=2219
min_thread_headroom=1024
heap_mb=8192
heap_cap_mb=18584
6
```

```
$ bash scripts/codegraph/codegraph_safe.sh verify ; echo $?
… SCOPE_HIT secret_named docs/qa/…/tools/secret_class_census.py
SCOPE FAIL rows=709 classes=16
VERDICT FAIL
1
```

```
$ bash scripts/codegraph/codegraph_safe.sh
codegraph_safe: no op given (init|index|sync|status|verify|preflight|unlock)
2
$ bash scripts/codegraph/codegraph_safe.sh frobnicate
codegraph_safe: unknown op: frobnicate
2
```

Note what the preflight refusal means: this host currently has ~6.1 GiB MemAvailable against a
32 GiB floor, so **every** bulk writer op is refused at exit 6 on this machine right now. That is
the design working, not a bug — and it is why `--expected-count`-style verification of a *fresh*
index is not runnable here.

## 5. `codegraph_mcp.sh` — the only read-only server entry

```
codegraph_mcp.sh [--project DIR] [--dry-run] [serve] [--mcp]
```

`serve --mcp` are accepted so an MCP client may declare `command=codegraph_mcp.sh, args=[serve,
--mcp]`. **Any other argument is refused** (exit 2): `index`/`sync`/`init`/`uninit` belong to the
writer runner.

What it does, in order: resolve the project, require an existing `.codegraph/codegraph.db`, resolve
the `mcpro1` runner **from its receipt** (`patch_set == ["mcpro1"]`, runner key ending `-mcpro1`,
the `helix-mcpro1` marker present in five dist files), refuse while a **live writer** exists
(decided by a process holding the DB open for writing, or the lock's PID alive with a codegraph
command line read from `/proc` — never by lock age), then pin the environment and exec.

`--dry-run` does every check and prints the verdict plus the plan without exec'ing. Verified:

```
$ bash scripts/codegraph/codegraph_mcp.sh --project "$PWD" --dry-run ; echo $?
{"ok": true, "project": "…", "runner": "…/1.6.4-mcpro1/bin/codegraph", "runner_key": "1.6.4-mcpro1", "writers": []}
ENV CODEGRAPH_NO_DAEMON=1
ENV CODEGRAPH_NO_WATCH=1
…
0
```

Environment: `HELIX_CODEGRAPH_RUNNER_DIR` (runner cache), `HELIX_CODEGRAPH_SRC` (pristine package
to build from), `HELIX_CODEGRAPH_MCP_RUNNER` (pin an explicit runner — **its receipt is still
verified**). `CODEGRAPH_MCP_PROJECT` supplies a default project.

Side effects: builds the `mcpro1` runner into the cache the first time; **never writes inside the
project's `.codegraph/`**. stdout is the MCP JSON-RPC channel — refusals go to stderr.

## 6. The runner patch machinery

```
fk_index_patch.py [--src SRC] [--dst DST] [--patches PATCHES] [--force] [--print-bin] [--list-patches]
```

| Flag | Meaning |
| --- | --- |
| `--src` | pristine package (default: the globally installed one, via `npm root -g`) |
| `--patches IDS` | comma-separated subset; the help text lists `fkidx1,lockfix1,datafrag1,resolve1,resolve2,mcpro1` |
| `--dst` | where to write the runner (default `$HELIX_CODEGRAPH_RUNNER_DIR`/`<runner key>`, else `$HOME/.cache/helix/codegraph_runner/<runner key>`) |
| `--force` | rebuild even when a valid receipt exists |
| `--print-bin` | print only `bin/codegraph`'s path on success |
| `--list-patches` | list patches |

Measured behaviour you must know before trusting `--list-patches`:

```
$ python3 scripts/codegraph/fk_index_patch.py --list-patches
fkidx1	keep FK child-key indexes during bulk windows (no cascade full scans)
resolve1	memoize resolution-context getAllFiles per cache generation (no O(#files) query per ref)
resolve2	swift-objc bridge: stream method nodes (no 3.5M-row getNodesByKind materialization -> heap OOM)
$ echo $?
0
```

**It lists only the DEFAULT set** — `runner_patches.load()` is called with no ids, so `lockfix1`,
`datafrag1` and `mcpro1` are absent from the listing even though `--patches` accepts them. Use the
registry source as the authority:

```bash
sed -n '1,45p' scripts/codegraph/runner_patches/__init__.py
```

```
$ python3 scripts/codegraph/fk_index_patch.py --print-bin
/home/milosvasic/.cache/helix/codegraph_runner/1.6.4-fkidx1-resolve1-resolve2/bin/codegraph
```

Exit `3` means `NOT_NEEDED` (no patch applied to this source), and the receipt is not created.

The receipt, `RUNNER_RECEIPT.json`, carries `receipt_schema=2`, `runner_key`, `patch_set`,
`codegraph_version`, `source`, `source_dbjs_sha256`, `patched_dbjs_sha256`, `created_utc`, and the
legacy `fkidx1` fields (`patch_id`, `kept_indexes`, `lists_before`, `lists_after`).

## 7. Supporting tools

| Tool | Interface | Exit |
| --- | --- | --- |
| `codegraph_mcp_preflight.sh` | `[--project DIR] [--mcp-json FILE] [--settings FILE]…` | `0` no FAIL · `1` any FAIL · `2` usage |
| `codegraph_guard.sh` | `[--root DIR]… [--self-test]` | `0` clean · `1` offenders · `2` usage / BLIND (0 files scanned) |
| `codegraph_scope_guard.py` | `[--scope SCOPE] [--root ROOT] [--dist DIST] [--work WORK] [--print-count] [--contract-only] [--resolve-dist] [--dry-run-dir DIR] [--explain] [--report-out FILE]` | `3` FAIL-CLOSED on missing `--scope`/`--root`; emits one `SCOPE_GUARD_REPORT {…}` JSON line |
| `fk_cascade_probe.py` | `[--dist DIST] [--threshold-s S] [--scale-nodes N] [--scale-refs N] [--scale-edges N] [--static-only] [--json-out FILE] [--work-dir DIR]` | probe verdict in `--json-out` |
| `index_watch.py` | `--project DIR [--once] [--interval N] [--stall-min M] [--json-out FILE] [--quiet]` | appends `… STALL_…` lines a supervisor greps |
| `disk_tripwire.sh` | `--pid <pid> --dir <db dir> --min-gib <5..500> [--interval <s>] --log <file>` | `0` indexer ended, no trip · `2` usage / refused to arm · `3` pid changed identity while watched (no signal) · `10` TRIPPED |
| `owed_report.py` | `[--root DIR] [--json] [--strict]` | `0` report produced · `1` `--strict` and ≥1 tool owes something · `3` REFUSED (root unreadable or **no tool discovered** — a blind scan must never read as "nothing owed") · `2` usage |
| `codegraph_safe_helper.py` | sub-commands `identity`, `scan`, `pending`, `dbinfo`, `verify`, `scope`, `receipt` (plus `verify … [--expected N --tolerance-pct P]`) | `2` on any sub-command usage error; `1` on a probe that could not decide |

The preflight's check ids, which you will see in its output:

| Id | Asserts |
| --- | --- |
| `P1` | `.mcp.json` declares a `codegraph` server whose command is the sanctioned wrapper, with only `serve --mcp [--project DIR]` args — the **stock** `codegraph` is not read-only and is refused |
| `P2` | no OTHER server entry launches the stock codegraph — judged by what the entry **launches** (`node codegraph.js`, `bash -c`, `npx @colbymchenry/codegraph`, env/exec wrappers, shim scripts), never by command basename or substring |
| `P3` | optional settings files carry no stock-codegraph hook or server (hook commands and `mcpServers` classified by launch target, as P2) |
| `P4` | the wrapper resolves a receipt-valid `mcpro1` runner (builds it into the cache if missing) |
| `P5` | a **fixture** query answers end-to-end through the wrapper and the server holds the DB read-only (fd modes read from `/proc`) |
| `P6` | the real project has an index; a live writer is a WARN (the wrapper will refuse to start until it finishes — by design); any other refusal is FAIL |
| `P7` | user-scope configs (`$HOME/.claude.json`, `$CLAUDE_CONFIG_DIR/.claude.json`) launch no stock codegraph, and any server named `codegraph` there is the sanctioned wrapper; a present file that is not valid JSON is a FAIL — it cannot be shown clean |

The real project is only ever **STAT-ed** and passed to `codegraph_mcp.sh --dry-run`, which reads
`/proc` and the lock file and never opens the database. Verified run on this repository:

```
$ bash scripts/codegraph/codegraph_mcp_preflight.sh --project "$PWD" ; echo $?
PREFLIGHT P1 FAIL no .mcp.json at <project>/.mcp.json
PREFLIGHT P2 FAIL no .mcp.json to inspect
PREFLIGHT P7 FAIL /home/milosvasic/.claude.json: mcpServers server 'codegraph' launches the stock codegraph, which opens the index for writing (command word 'codegraph')
PREFLIGHT P4 PASS wrapper resolves a receipt-valid mcpro1 runner (1.6.4-mcpro1)
PREFLIGHT P5 PASS fixture query answered through the wrapper; server holds the database read-only
PREFLIGHT P6 PASS index present, no live writer, runner valid — the server would start
SUMMARY fail=3 warn=0
1
```

## 8. Exit-code reference

### `codegraph_safe.sh`

| Code | Meaning |
| --- | --- |
| `0` | success / verified |
| `1` | indexer failed or verification FAILED (verification includes `pending_zero` — no `status='pending'` refs may remain — and `index_state` complete) |
| `2` | usage error / unknown op |
| `3` | live writer (lock holder via `/proc` scan) or the wrapper flock held by another launcher |
| `4` | stale lock present, not reaped (re-run with `--reap-dead-lock`) |
| `5` | safe runner unavailable (patch REFUSED / probe not SAFE / receipt or version mismatch) — **stock is never used as a fallback** |
| `6` | host preflight failed (disk / memory / thread headroom) |
| `7` | STALL detected by `index_watch.py` (indexer left running for inspection) |
| `8` | disk tripwire tripped (indexer SIGSTOPped; resume with `kill -CONT <pid>`) |

### `codegraph_mcp.sh`

| Code | Meaning |
| --- | --- |
| `0` | serving (or `--dry-run` plan printed) |
| `2` | usage / refused argument |
| `3` | no index at `<project>/.codegraph/codegraph.db` — the read-only server never creates one |
| `4` | live writer |
| `5` | runner missing or not a valid `mcpro1` runner |

### Others

`codegraph_guard.sh` `0` / `1` / `2`; `codegraph_mcp_preflight.sh` `0` / `1` / `2`;
`disk_tripwire.sh` `0` / `2` / `3` / `10`; `owed_report.py` `0` / `1` / `3` / `2`;
`codegraph_safe_helper.py` `2` usage, `1` undecidable probe. `codegraph_update.sh` uses `0`
(already latest or updated), `1` (update attempted, new version did not take — the bluff caught),
`2` (environment problem).

## 9. Data and state files

| Path | Written by | Holds |
| --- | --- | --- |
| `<project>/.codegraph/codegraph.db` | the runner | the index (plus `-wal` / `-shm`) |
| `<project>/.codegraph/codegraph.lock` | stock codegraph | the lock file whose **holder identity**, not age, is decisive |
| `<project>/.codegraph/.helix_index.flock` | `codegraph_safe.sh` | the wrapper's own flock |
| `<project>/.codegraph/index_runs/index_<UTC>.log` | the supervisor | the verbose indexer log |
| `<project>/.codegraph/index_runs/run_<id>.pids` | the supervisor | `supervisor=`, `indexer_launch=`, `indexer=`, `watcher=`, `tripwire=` |
| `<project>/.codegraph/index_runs/run_<id>.result` | the supervisor | the run's final code and one-line summary |
| `<project>/.codegraph/index_runs/watch_<id>.log`, `tripwire_<id>.log`, `supervisor_<id>.log`, `lock_reap.log` | watcher / tripwire / supervisor | progress samples, trip markers (`<log>.TRIPPED`), lock-reap decisions |
| `${HELIX_CODEGRAPH_RUNNER_DIR:-$HOME/.cache/helix/codegraph_runner}/<runner key>/` | `fk_index_patch.py` | the private runner + `RUNNER_RECEIPT.json` |
| `scripts/codegraph/scope.example.yaml` | template | the scope DATA shape; the effective scope is **generated** from it |
| `scripts/codegraph/scope_baseline.txt`, `scope_exceptions.txt` | data | the scope classes and the narrow exceptions — **data**, not scope |
| `docs/codegraph/Status.md` | `codegraph_update.sh`, `codegraph_safe.sh` | the append-only ledger (when the file exists; absent → SKIP-with-reason) |
| `~/.claude.json`, `$CLAUDE_CONFIG_DIR/.claude.json` | the agent platform | the user-scope MCP server registrations the preflight's P7 reads |

## 10. Honest limits

- **This layer is not the index.** It wraps a third-party CLI whose internals are not ours. When
  stock changes its database layout, the patches must be re-derived; `--print-bin` and the receipt
  are how you tell which runner you are actually running.
- **The memory floor refuses almost everything on a small host.** The default floor is 32 GiB of
  MemAvailable, lowerable only by a limits file (`CG_SAFE_LIMITS_FILE` /
  `config/index/writer_limits.yaml`) whose grammar is **strict line-based, not YAML**: a space before
  the colon, a quoted key, a flow mapping or a UTF-8 BOM are all silently **not recognised**, which
  leaves the 32 GiB default in force. That fails in the safe direction; write the key as
  `min_mem_avail_gib: <integer>` at the start of a line. Documented, with the refused spellings, in
  `docs/scripts/codegraph_safe.md`.
- **`codegraph_guard.sh` is a static scan.** It reads `*.sh *.bash *.py *.js *.mjs *.ts *.yml
  *.yaml *.md` and extension-less files with a shebang; markdown is scanned **only inside fences**,
  and full-line comments are carriers. It sees text, not intent. A legitimate probe that invokes
  stock `codegraph index` must carry `codegraph-guard: allow <reason>` with a non-empty reason.
- **The preflight's P2/P3/P7 are static.** They see what `codegraph_launch_class.py` can resolve.
  They do not look at managed/enterprise settings, plugin-provided servers, or
  `~/.claude/settings.json` hooks other than files passed with `--settings`. The runtime proof that
  the project's own server is read-only is P5.
- **The MCP health tool has no tests of its own.** Measured with the tree's own reporter:
  `python3 scripts/codegraph/owed_report.py` → `owed: 1 of 24 tool(s)`, and the one is
  `codegraph_mcp_health.py` (`TESTS NO`, `GUIDE yes`). It is gated by
  `scripts/gates/cm_codegraph_mcp_health.sh`, which is not the same thing as a behavioural test.
- **`--list-patches` does not list every selectable patch.** It lists the default set only; use the
  registry source.
- **The `codegraph_safe.sh` header cross-references `tests/run_all.sh`, which does not exist.**
  Measured 2026-12-04: `find scripts/codegraph -name 'run_all*'` returns nothing. The real one-shot
  suites are individual files (`tests/run_scope_tests.sh`, `tests/test_unit_safe.sh`,
  `tests/test_guard.sh`, …). This manual states the broken reference rather than repeating it.
- **A green `verify` proves the index is complete and in scope, not that it is useful.** Scope is a
  count-and-class assertion; retrieval quality is a separate question with its own benchmark.
- **`codegraph_safe.sh` does not run `codegraph upgrade`.** `codegraph_update.sh` does, and after
  an upgrade the runner must be re-derived (that is incident 5).

## 11. Reference tables

### 11.1 Every entry point in one place

| Command | Purpose | Exit codes |
| --- | --- | --- |
| `codegraph_safe.sh <op> [opts]` | writers `init`/`index`/`sync`, readers `status`/`verify`, utils `preflight`/`unlock` | `0`–`8` (§8) |
| `codegraph_mcp.sh [--project DIR] [--dry-run] [serve] [--mcp]` | the read-only MCP server | `0` · `2` · `3` · `4` · `5` |
| `codegraph_mcp_preflight.sh [--project DIR] [--mcp-json F] [--settings F]…` | prove the MCP path is wired and working | `0` · `1` · `2` |
| `codegraph_mcp_health.py [--project DIR] …` | runtime health of a running server | see its `--help` |
| `codegraph_guard.sh [--root DIR]… [--self-test]` | mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH` | `0` · `1` · `2` |
| `codegraph_scope_guard.py --scope F --root D […]` | scope assertion | `3` FAIL-CLOSED; `SCOPE_GUARD_REPORT` JSON |
| `scope_render.py --scope F --root D [--write\|--check]` | render `codegraph.json` + `.gitignore` block | see `--check` semantics |
| `fk_index_patch.py [--patches IDS] [--print-bin] [--list-patches] [--force]` | build the private runner | `0` · `3` NOT_NEEDED |
| `fk_cascade_probe.py [--dist D] [--static-only] [--json-out F]` | is stock safe for the bulk window | probe verdict |
| `index_watch.py --project D [--once] [--stall-min M]` | progress-proven monitor | appends `STALL_` lines |
| `disk_tripwire.sh --pid P --dir D --min-gib N --log F` | SIGSTOP before the volume fills | `0` · `2` · `3` · `10` |
| `owed_report.py [--root DIR] [--strict] [--json]` | which tooling owes tests or a guide | `0` · `1` · `3` · `2` |
| `scripts/codegraph_update.sh` | npm version check + update | `0` · `1` · `2` |
| `scripts/codegraph_update_and_resync.sh` | pull → refresh index (`--wait`) → commit → push | the writer's exit status |

### 11.2 The two runner kinds at a glance

| | writer runner | read-only runner |
| --- | --- | --- |
| patch set | `fkidx1,resolve1,resolve2` (registry default) | `mcpro1` alone (EXCLUSIVE) |
| runner key | `<ver>-fkidx1-resolve1-resolve2` | `<ver>-mcpro1` |
| built by | `fk_index_patch.py --print-bin` | `fk_index_patch.py --patches mcpro1 --print-bin` |
| consumed by | `codegraph_safe.sh` | `codegraph_mcp.sh`, `codegraph_mcp_preflight.sh` |
| verified by | receipt gate in `codegraph_safe.sh` (must include `fkidx1`, else exit 5) | receipt gate in `codegraph_mcp.sh` (`patch_set == ["mcpro1"]`, key ends `-mcpro1`, marker in five dist files) |
| can write the DB | yes, deliberately | no — that is the property being pinned |
