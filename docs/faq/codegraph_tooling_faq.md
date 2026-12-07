# CodeGraph Tooling FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T00:53:36Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about `scripts/codegraph/`, each tied to the script or registry that settles it. |
| Authority | The scripts govern. §11.4.78 / §11.4.80 (indexing), §11.4.201 (guard honesty), §11.4.232 (liveness), §11.4.263 (signal safety), §11.4.273 (instrument honesty), §12.6 / §12.12 (host budgets). |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Why this layer exists at all](#why-this-layer-exists-at-all)
  - [Why can't I just run `codegraph index`?](#why-cant-i-just-run-codegraph-index)
  - [What is actually patched?](#what-is-actually-patched)
  - [Which patches run by default?](#which-patches-run-by-default)
  - [Does `--list-patches` list all six?](#does---list-patches-list-all-six)
  - [Is this layer the index, or a wrapper?](#is-this-layer-the-index-or-a-wrapper)
- [The writer entry](#the-writer-entry)
  - [`codegraph_safe.sh` returned 0 but nothing happened?](#codegraph_safesh-returned-0-but-nothing-happened)
  - [When is a `sync` incremental and when is it bulk?](#when-is-a-sync-incremental-and-when-is-it-bulk)
  - [Is the pending count a `COUNT(*)`?](#is-the-pending-count-a-count)
  - [Why does `preflight` refuse on my machine?](#why-does-preflight-refuse-on-my-machine)
  - [How do I lower the memory floor?](#how-do-i-lower-the-memory-floor)
  - [What are `CG_SAFE_TEST_*` and can I use them to get past the check?](#what-are-cg_safe_test_-and-can-i-use-them-to-get-past-the-check)
  - [May a second script `sync` the same index?](#may-a-second-script-sync-the-same-index)
- [The read-only MCP server](#the-read-only-mcp-server)
  - [Why not `codegraph serve --mcp` directly?](#why-not-codegraph-serve---mcp-directly)
  - [How does it decide a writer is live?](#how-does-it-decide-a-writer-is-live)
  - [My host config still registers `codegraph serve --mcp`. How do I fix it?](#my-host-config-still-registers-codegraph-serve---mcp-how-do-i-fix-it)
  - [`--dry-run` returned `"ok": true`. Is the server safe to leave running?](#--dry-run-returned-ok-true-is-the-server-safe-to-leave-running)
  - [Why does it refuse `index`/`sync`/`init`?](#why-does-it-refuse-indexsyncinit)
  - [Exit 3 says there is no index. Can't the server create one?](#exit-3-says-there-is-no-index-cant-the-server-create-one)
  - [The preflight says P7 FAIL about `~/.claude.json`. What is that?](#the-preflight-says-p7-fail-about-claudejson-what-is-that)
  - [Do P2/P3/P7 look at everything?](#do-p2p3p7-look-at-everything)
- [The patches and the runner](#the-patches-and-the-runner)
  - [What is a "runner key"?](#what-is-a-runner-key)
  - [Where do runners live?](#where-do-runners-live)
  - [Why is `mcpro1` exclusive?](#why-is-mcpro1-exclusive)
  - [`fk_index_patch.py` exited 3. Is that a failure?](#fk_index_patchpy-exited-3-is-that-a-failure)
  - [`--print-bin` printed nothing but exited 0?](#--print-bin-printed-nothing-but-exited-0)
  - [Can I point the tooling at a specific runner?](#can-i-point-the-tooling-at-a-specific-runner)
  - [How do I add a patch?](#how-do-i-add-a-patch)
- [Stalls, tripping and locks](#stalls-tripping-and-locks)
  - [A "STALL" was detected. Is my indexer killed?](#a-stall-was-detected-is-my-indexer-killed)
  - [The tripwire fired. Did I lose the run?](#the-tripwire-fired-did-i-lose-the-run)
  - [Can the tripwire signal the wrong process?](#can-the-tripwire-signal-the-wrong-process)
  - [Should I delete `codegraph.lock`?](#should-i-delete-codegraphlock)
  - [Why was my second invocation refused with exit 3?](#why-was-my-second-invocation-refused-with-exit-3)
- [Scope and verification](#scope-and-verification)
  - [`verify` failed with `SCOPE FAIL`. What now?](#verify-failed-with-scope-fail-what-now)
  - [Does an absent `scope_exceptions.txt` widen or narrow scope?](#does-an-absent-scope_exceptionstxt-widen-or-narrow-scope)
  - [Can I hand-edit the generated `codegraph.json`?](#can-i-hand-edit-the-generated-codegraphjson)
  - [`verify` failed on `pending_zero` but I did not touch refs.](#verify-failed-on-pending_zero-but-i-did-not-touch-refs)
  - [Does a green `verify` mean the index is good?](#does-a-green-verify-mean-the-index-is-good)
  - [`--expected-count` — why zero tolerance by default?](#--expected-count-why-zero-tolerance-by-default)
- [What this tooling does *not* do](#what-this-tooling-does-not-do)
  - [Does it prevent a slow-but-progressing index from taking hours?](#does-it-prevent-a-slow-but-progressing-index-from-taking-hours)
  - [Does `codegraph_guard.sh` understand intent?](#does-codegraph_guardsh-understand-intent)
  - [`codegraph_guard.sh` is red on a test file I did not touch. Is the guard broken?](#codegraph_guardsh-is-red-on-a-test-file-i-did-not-touch-is-the-guard-broken)
  - [Does the manual's `tests/run_all.sh` exist?](#does-the-manuals-testsrun_allsh-exist)
  - [Is every tool here tested?](#is-every-tool-here-tested)
  - [Does the tooling run `codegraph upgrade` for me?](#does-the-tooling-run-codegraph-upgrade-for-me)
  - [Does anything here index the index (metadata about the index)?](#does-anything-here-index-the-index-metadata-about-the-index)
  - [Is the read-only server actually proven read-only, permanently?](#is-the-read-only-server-actually-proven-read-only-permanently)


Related: [codegraph manual](../manuals/codegraph_tooling_manual.md) · [codegraph guide](../guides/codegraph_tooling_guide.md)

## Contents

- [Why this layer exists at all](#why-this-layer-exists-at-all)
- [The writer entry](#the-writer-entry)
- [The read-only MCP server](#the-read-only-mcp-server)
- [The patches and the runner](#the-patches-and-the-runner)
- [Stalls, tripping and locks](#stalls-tripping-and-locks)
- [Scope and verification](#scope-and-verification)
- [What this tooling does *not* do](#what-this-tooling-does-not-do)

## Why this layer exists at all

### Why can't I just run `codegraph index`?

Because stock `codegraph init` / `index` on a fresh database **drops the FK child-key indexes during
the bulk window**, so `INSERT OR REPLACE` becomes a cascade into full scans of very large tables. The
patched runner (`fkidx1`) keeps those indexes. A direct stock invocation is also the exact shape the
mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH` refuses, and `codegraph … || true` masking is the
second half of the same incident.

### What is actually patched?

Six named, composable patches, each with a `PATCH_ID`, a `SUMMARY` and a `plan(view)`:

| Id | Summary (verbatim from `--list-patches` / the registry) |
| --- | --- |
| `fkidx1` | keep FK child-key indexes during bulk windows (no cascade full scans) |
| `resolve1` | memoize resolution-context `getAllFiles` per cache generation (no `O(#files)` query per ref) |
| `resolve2` | swift-objc bridge: stream method nodes (no 3.5M-row `getNodesByKind` materialization → heap OOM) |
| `lockfix1` | the stale-lock fix — **UNTESTED, opt-in by name only** |
| `datafrag1` | data-fragmentation fix — **UNTESTED, opt-in by name only** |
| `mcpro1` | the read-only runner (neutralises startup sync, heal-on-open DDL, stale-lock theft, detached daemon) — **OPT_IN and EXCLUSIVE** |

`lockfix1` is largely redundant in this layer because the wrapper already refuses to start while a
live codegraph holds the lock.

### Which patches run by default?

`fkidx1`, `resolve1`, `resolve2` — the **tested** set. `--patches default` (and `all`) passes no
`--patches` at all to the patch tool, so the set is the registry default: one source of truth. The
untested patches are selectable by name and are deliberately excluded from the default, because a
multi-hour bulk job must not silently run a patch that has no behavioural test of its own.

### Does `--list-patches` list all six?

**No**, and this catches people. Measured 2026-12-04:

```
$ python3 scripts/codegraph/fk_index_patch.py --list-patches
fkidx1	…
resolve1	…
resolve2	…
```

Three lines. `lockfix1`, `datafrag1` and `mcpro1` are absent because the listing calls the registry
loader with **no ids**, which returns the default set. The `--patches` help text does list all six.
The registry source is the authority:

```bash
sed -n '1,45p' scripts/codegraph/runner_patches/__init__.py
```

### Is this layer the index, or a wrapper?

A wrapper with teeth. It does not implement indexing; it makes a specific set of named failures
impossible and makes every refusal legible as an exit code.

## The writer entry

### `codegraph_safe.sh` returned 0 but nothing happened?

You ran a `BULK` op without `--wait`. A detached bulk run returns **as soon as the indexer starts**.
Check the classification line:

```
codegraph_safe: sync classification: BULK (reason=pending>=threshold; …)
```

Then either re-run with `--wait`, or read `.codegraph/index_runs/run_<id>.result`. This is exactly
the defect `codegraph_update_and_resync.sh` exists to avoid — it always passes `--wait`.

### When is a `sync` incremental and when is it bulk?

Bulk when any of: the DB is missing/empty/unreadable; `--bulk` was given; pending unresolved refs ≥
the threshold (default 150000); or that number **cannot be evaluated cheaply**. The last one matters:
`UNKNOWN` is never read as "small". Every `sync` prints which branch it took and why.

### Is the pending count a `COUNT(*)`?

No — a **bounded probe**: an index range read of at most `threshold+1` entries, so it cannot become
a full scan on a table with tens of millions of rows. The probe has its own wall-clock budget
(`CG_SAFE_PENDING_PROBE_BUDGET_S`, default 30 s); exceeding it yields `UNKNOWN`, which routes to the
supervised bulk path.

### Why does `preflight` refuse on my machine?

Because there is not enough headroom. The defaults are deliberately conservative (§12.6): 32 GiB
MemAvailable floor, a free-disk requirement scaled to the DB, and 1024 free thread slots. Measured
on a host with ~6.1 GiB available:

```
PREFLIGHT FAIL memory: MemAvailable 6427616 kB < 32 GiB
```

Three ways forward, in order: free memory; raise thread headroom; or **lower the floor
deliberately** with a tracked limits file.

### How do I lower the memory floor?

`config/index/writer_limits.yaml` (or any path via `CG_SAFE_LIMITS_FILE`) containing:

```yaml
min_mem_avail_gib: 20
```

That file is the **only** mechanism that can lower the 32 GiB default. `CG_SAFE_MIN_MEM_AVAIL_KB`
can only **raise** it — a value below the file/default is refused with exit 6.

The grammar is strict and line-based, **not YAML**:

| Spelling | Result |
| --- | --- |
| `min_mem_avail_gib: 20` at the start of a line | recognised |
| `min_mem_avail_gib : 20` (space before colon) | **not recognised** — 32 GiB default stays |
| `"min_mem_avail_gib": 20` (quoted key) | **not recognised** |
| `{min_mem_avail_gib: 20}` (flow mapping) | **not recognised** |
| UTF-8 BOM before the key | **not recognised** |
| value on the following line | **refused**, exit 6 |
| indented / nested key | **refused**, exit 6 |
| empty file, or > 64 KiB | **refused**, exit 6 (exactly 65536 bytes is accepted) |

Every unrecognised-spelling case fails in the *safe* direction (a higher floor), which is why they
are silent rather than errors. The resolved path is printed as `min_mem_avail_source=` on every run.

### What are `CG_SAFE_TEST_*` and can I use them to get past the check?

They are test-only, and they can only make a resource look **scarcer**: free bytes and MemAvailable
become `min(measured, override)`, threads used becomes `max(measured, override)`. You cannot fake
headroom with them. That asymmetry is deliberate.

### May a second script `sync` the same index?

No. **Exactly one writer exists** — `scripts/codegraph/codegraph_safe.sh` — and
`CM-CODEGRAPH-SINGLE-WRITER` (`scripts/gates/cm_codegraph_single_writer.sh`) keeps that set closed.
`scripts/codegraph_sync.sh` used to run stock `codegraph sync .` beside it (through a variable, so a
literal-only scanner never saw it); it was **deleted 2026-12-05 (CON-654)**. Two concurrent syncs of one
database is exactly the shape that produced `database is locked` and lost ~85 minutes of indexing.
The gate censuses every shape of a write invocation — literal, `npx`, indirect `${CG} sync .`, and the
python argv list — and prints `writers_observed=1 writers_allowed=1` as its closed-set proof.

## The read-only MCP server

### Why not `codegraph serve --mcp` directly?

Because stock's server is **not** read-only: it runs a startup catch-up sync, heal-on-open DDL,
steals a lock older than two minutes regardless of liveness, and detaches a daemon. `codegraph_mcp.sh`
serves only the `mcpro1` runner, from a verified receipt, and refuses to start while a live writer
exists.

### How does it decide a writer is live?

By **evidence, never by lock age**: a process holding `codegraph.db` open for writing, or the lock
file's PID alive with a codegraph command line read from `/proc`. The stock two-minute rule is
precisely the bug this replaces.

### My host config still registers `codegraph serve --mcp`. How do I fix it?

Run the audit, which never modifies anything and names each offending entry:

```bash
bash scripts/gates/cm_codegraph_single_writer.sh --host-configs
```

The fix per platform is the same shape — point the entry at the wrapper instead of the stock binary:

```json
{"command": "bash", "args": ["<repo>/scripts/codegraph/codegraph_mcp.sh", "serve", "--mcp", "--no-watch"]}
```

On this repository both inheritable declarations already do that: the project `.mcp.json` and the
installable `mcp/codegraph-mcp.json` template. `--no-watch` **without** the wrapper is not a fix — the
gate reports it as `stock-binary-not-wrapper`, because the flag buys none of the wrapper's live-writer
refusal, receipt-pinned runner verification or environment pinning.

### `--dry-run` returned `"ok": true`. Is the server safe to leave running?

`"ok": true` with `"writers": []` means every check passed and the server *would* start. What that
proves is the read-only pinning path, not that a long-running daemon is free of side effects — the
wrapper's guarantee is that it never writes inside the project's `.codegraph/`, and `--no-watch` is
always passed so the server does not auto-sync.

### Why does it refuse `index`/`sync`/`init`?

By design, with exit `2`. Those belong to the writer runner. The wrapper accepts only `serve`,
`--mcp`, `--project DIR`, `--dry-run` (plus `-h`/`--help`), so an MCP client that mis-declares the
server gets a loud refusal rather than a write path.

### Exit 3 says there is no index. Can't the server create one?

No. `codegraph_mcp.sh` refuses when `<project>/.codegraph/codegraph.db` is absent — the read-only
server never creates one. Run the writer entry first.

### The preflight says P7 FAIL about `~/.claude.json`. What is that?

A **user-scope** MCP config registers a server named `codegraph` that launches the **stock**
binary. Stock opens the index for writing, so that registration defeats the whole point. Edit
`~/.claude.json` (and `$CLAUDE_CONFIG_DIR/.claude.json` if present) so the `codegraph` entry points
at `codegraph_mcp.sh`, or remove the entry.

Measured on this host 2026-12-04 — this is a real state, not a hypothetical:

```
PREFLIGHT P7 FAIL /home/milosvasic/.claude.json: mcpServers server 'codegraph' launches the stock codegraph, which opens the index for writing (command word 'codegraph')
```

### Do P2/P3/P7 look at everything?

No, and the preflight says so itself. They are **static**: they see what
`codegraph_launch_class.py` can resolve. They do not look at managed/enterprise settings,
plugin-provided servers, or `~/.claude/settings.json` hooks except files you pass with `--settings`.
The runtime proof that the project's own server is read-only is **P5**, which runs a real fixture
query through the wrapper and reads the server's fd modes from `/proc`.

## The patches and the runner

### What is a "runner key"?

`<stock version>-<applied patch ids joined by '-'>`. So
`1.6.4-fkidx1-resolve1-resolve2` is the default writer runner on stock 1.6.4, and `1.6.4-mcpro1` is
the read-only runner. The key is how every consumer tells which runner it is actually running.

### Where do runners live?

`${HELIX_CODEGRAPH_RUNNER_DIR:-$HOME/.cache/helix/codegraph_runner}/<runner key>/`, each with a
`RUNNER_RECEIPT.json`.

### Why is `mcpro1` exclusive?

Because it defines a **different kind** of runner, not an extra fix. Combining it with a writer
patch is refused, so `…-mcpro1` identifies the read-only runner exactly. A read-only patch must not
be able to end up in the bulk writer by omission.

### `fk_index_patch.py` exited 3. Is that a failure?

No. Exit `3` is `NOT_NEEDED`: the source needs none of the requested patches, so no runner is
created and no receipt is written. Exit `0` means a runner path was produced (`--print-bin` prints
it) or an existing valid runner was reused.

### `--print-bin` printed nothing but exited 0?

Re-check with `echo $?` on its own line — a pipe or a compound command can mask the status. If the
status really is `0`, `--print-bin` should have printed a path; capture stdout and stderr separately:

```bash
python3 scripts/codegraph/fk_index_patch.py --print-bin >/tmp/o 2>/tmp/e; echo "rc=$?"; cat /tmp/o /tmp/e
```

### Can I point the tooling at a specific runner?

`HELIX_CODEGRAPH_MCP_RUNNER` pins the MCP runner — and **its receipt is still verified**: it must be
exactly `mcpro1`. There is no unverified pin. `HELIX_CODEGRAPH_SRC` chooses the pristine package to
build from.

### How do I add a patch?

Add a module exposing `PATCH_ID` / `SUMMARY` / `plan(view)` (see `runner_patches/common.py`) and
append its name to `REGISTRY` in `runner_patches/__init__.py`. Order matters: patches plan against a
shared `FileView`, so a later patch sees earlier edits. Do **not** add it to the default set until
it has a behavioural test and a paired mutation — an untested patch in the default set is exactly
what the `UNTESTED` frozenset exists to prevent.

## Stalls, tripping and locks

### A "STALL" was detected. Is my indexer killed?

No — it is **left running for inspection**, and the run exits `7`. A live process and a progressing
process must not look alike, so the watcher samples the indexer's own counters and only a lack of
**advance** after `--stall-min` minutes counts as a stall.

### The tripwire fired. Did I lose the run?

No, unless you SIGKILL it. The tripwire sends **SIGSTOP** (reversible) and writes `<log>.TRIPPED`.
Free disk, then `kill -CONT <pid>` with the exact pid the message named. The run is recorded as
tripped (exit `8`), so re-run after freeing space if you want a clean record.

### Can the tripwire signal the wrong process?

It validates before arming: the pid must be an int > 1 (§11.4.263 — never signal a pgid of 1) **and**
a live `node …/lib/dist/bin/codegraph.js` by its real `/proc` argv (§11.4.174). A shell that merely
mentions `codegraph.js` is refused (exit `2`), and a pid that changes identity while watched is never
signalled (exit `3`).

### Should I delete `codegraph.lock`?

**No.** A live holder means a writer. Read the real command line first:

```bash
ps -o pid,args -p <pid>
```

If the holder is provably dead, the wrapper will reap it only when you ask, and it logs the decision:

```bash
codegraph_safe.sh --project "$PWD" --reap-dead-lock index
```

Exit `4` without `--reap-dead-lock` is the wrapper telling you a stale lock is present and it will
not break it unasked.

### Why was my second invocation refused with exit 3?

The wrapper holds an flock for the whole bulk op (inherited by the detached supervisor). A second
launcher gets a refusal, not a queue. Use `--wait` on the first one, or read the first one's
`run_<id>.result`.

## Scope and verification

### `verify` failed with `SCOPE FAIL`. What now?

The scope guard found files your scope data did not sanction — typically files whose **names** match
the `secret_named` or `secrets_dir` classes. Measured real output:

```
SCOPE_HIT secret_named docs/qa/…/tools/secret_class_census.py
SCOPE FAIL rows=709 classes=16
VERDICT FAIL
```

Either rename/move them, or add a **narrow per-exact-path** exception to a copy of
`scope_exceptions.txt` and pass it with `--scope-exceptions`. Only those two heuristic classes
accept exceptions, and only by exact path.

### Does an absent `scope_exceptions.txt` widen or narrow scope?

**Narrows** it to nothing: an absent file means **no exceptions**, which is the strictest posture,
and it is never an error. A missing file must not silently widen scope.

### Can I hand-edit the generated `codegraph.json`?

No. The effective scope is **generated** from the scope data by `scope_render.py`; a hand edit is
refused or overwritten by the next render. Edit the scope YAML and re-render.

### `verify` failed on `pending_zero` but I did not touch refs.

`pending_zero` fails in two different ways, and the message distinguishes them: pending refs really
exist, or the probe could **not** be evaluated (`cannot prove pending==0`). The second is
fail-closed on purpose — an unresolvable probe is never read as zero.

### Does a green `verify` mean the index is good?

It means the index is **complete** (`index_state=complete`), has no pending unresolved refs, and is
**in scope** (count within tolerance, no third-party files, no secret-class files). It says nothing
about retrieval quality — that is a separate benchmark with its own golden answers.

### `--expected-count` — why zero tolerance by default?

`--expected-count N --tolerance-pct P` asserts the file count is within P% of N, and `P` defaults to
**0** — exact. Pass a tolerance when a project legitimately gains and loses files between runs.

## What this tooling does *not* do

### Does it prevent a slow-but-progressing index from taking hours?

No. It prevents *silent* hours: a stall is named, a trip is named, a tripped indexer keeps its pid
visible. Speed is not a property this layer claims.

### Does `codegraph_guard.sh` understand intent?

No. It is a static text scan over `*.sh *.bash *.py *.js *.mjs *.ts *.yml *.yaml *.md` and
extension-less files with a shebang; markdown only inside fences, and full-line comments are
carriers. A legitimate probe needs an explicit marker with a non-empty reason. It also returns
**`2` = BLIND** when it scans zero files under a root — a wrong `--root` gives you blindness, not a
pass.

### `codegraph_guard.sh` is red on a test file I did not touch. Is the guard broken?

Measured 2026-12-04: the real run reports one offender,
`scripts/codegraph/tests/test_mcpro1_shape.sh:159`, which invokes the built read-only runner with
`index` **on purpose** to assert it refuses with exit 78. The line lacks a
`codegraph-guard: allow <reason>` marker, so the guard flags it correctly by its own rules. The
fix is the marker — the line is testing the very property the guard protects. Until then the guard's
own run on this checkout is red, and anyone reading its exit code should know why.

### Does the manual's `tests/run_all.sh` exist?

No. `codegraph_safe.sh`'s header cross-references `tests/run_all.sh`, and measured 2026-12-04
`find scripts/codegraph -name 'run_all*'` returns nothing. The one-shot suites are individual files
(`tests/run_scope_tests.sh`, `tests/test_unit_safe.sh`, `tests/test_guard.sh`, …). The cross-reference
is stale; this FAQ says so rather than repeating it as if it were a command.

### Is every tool here tested?

No — and the tree tells you which. `python3 scripts/codegraph/owed_report.py` reports 24 tools and
`owed: 1 of 24 tool(s)`: `codegraph_mcp_health.py` has a guide but **no tests of its own**. It is
covered by `scripts/gates/cm_codegraph_mcp_health.sh`, which is a gate, not a behavioural test.

### Does the tooling run `codegraph upgrade` for me?

No. `codegraph_update.sh` does the upgrade (and proves the new version actually took, exit `1` when
it did not). After an upgrade you must re-derive the runner and re-prove the read-only path.

### Does anything here index the index (metadata about the index)?

No. `docs/codegraph/Status.md` is an append-only ledger of update/sync/validate events, written by
the wrapper scripts. It is a log, not a second database, and it is never a source of truth about the
index's contents.

### Is the read-only server actually proven read-only, permanently?

It is proven **per invocation**: `codegraph_mcp_preflight.sh` P5 runs a real fixture query through
the wrapper and reads the server's fd modes from `/proc`. That is evidence for that run against that
runner. Re-run it after any upgrade or runner rebuild — that is the cheap way to keep the claim
true.
