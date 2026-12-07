# CodeGraph Tooling Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T00:53:36Z |
| Status | active |
| Status summary | The jobs people actually do with `scripts/codegraph/`: refresh an index, understand a refusal, prove the MCP path, change the scope, read a stall, find out which tooling owes a test. |
| Authority | The scripts govern; this guide is organised by task. Read [the manual](../manuals/codegraph_tooling_manual.md) once for the model, then work from here. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Task 1 — Refresh the index (or create it)](#task-1-refresh-the-index-or-create-it)
  - [First time (no database yet)](#first-time-no-database-yet)
  - [Subsequent refreshes](#subsequent-refreshes)
  - [Verify it worked](#verify-it-worked)
- [Task 2 — The runner refuses to build](#task-2-the-runner-refuses-to-build)
- [Task 3 — The writer refuses before doing anything (exit 3, 4, 5 or 6)](#task-3-the-writer-refuses-before-doing-anything-exit-3-4-5-or-6)
  - [Exit 3 — a live writer](#exit-3-a-live-writer)
  - [Exit 4 — a stale lock](#exit-4-a-stale-lock)
  - [Exit 5 — no safe runner](#exit-5-no-safe-runner)
  - [Exit 6 — host preflight failed](#exit-6-host-preflight-failed)
- [Task 4 — The index is stale, or a sync seems to do nothing](#task-4-the-index-is-stale-or-a-sync-seems-to-do-nothing)
  - ["I synced and nothing changed"](#i-synced-and-nothing-changed)
  - ["The index does not contain a file I know exists"](#the-index-does-not-contain-a-file-i-know-exists)
  - ["verify says FAIL but the index looks fine"](#verify-says-fail-but-the-index-looks-fine)
- [Task 5 — A run stalls, or the disk tripwire fires](#task-5-a-run-stalls-or-the-disk-tripwire-fires)
  - [Exit 7 — STALL](#exit-7-stall)
  - [Exit 8 / tripwire TRIPPED](#exit-8-tripwire-tripped)
- [Task 6 — Let an agent query the index read-only](#task-6-let-an-agent-query-the-index-read-only)
  - [Check what you are about to start, without starting it](#check-what-you-are-about-to-start-without-starting-it)
  - [Register it with an MCP client](#register-it-with-an-mcp-client)
  - [Understand the refusals](#understand-the-refusals)
- [Task 7 — Prove the MCP path is wired and working](#task-7-prove-the-mcp-path-is-wired-and-working)
- [Task 8 — Change what gets indexed (scope)](#task-8-change-what-gets-indexed-scope)
  - [Adding a narrow exception for a secret-named file](#adding-a-narrow-exception-for-a-secret-named-file)
- [Task 9 — `codegraph_guard.sh` flags my script](#task-9-codegraph_guardsh-flags-my-script)
  - [If the invocation is genuinely legitimate](#if-the-invocation-is-genuinely-legitimate)
  - [If it is an oversight](#if-it-is-an-oversight)
  - [Check the guard itself first](#check-the-guard-itself-first)
- [Task 10 — Find out which tooling owes tests or a guide](#task-10-find-out-which-tooling-owes-tests-or-a-guide)
- [Task 11 — After a CodeGraph upgrade](#task-11-after-a-codegraph-upgrade)
- [Task 12 — A long refresh that must survive my shell](#task-12-a-long-refresh-that-must-survive-my-shell)


Related: [codegraph manual](../manuals/codegraph_tooling_manual.md) · [codegraph FAQ](../faq/codegraph_tooling_faq.md) · [CodeGraph status ledger](../codegraph/Status.md)

## Contents

- [Task 1 — Refresh the index (or create it)](#task-1--refresh-the-index-or-create-it)
- [Task 2 — The runner refuses to build](#task-2--the-runner-refuses-to-build)
- [Task 3 — The writer refuses before doing anything (exit 3, 4, 5 or 6)](#task-3--the-writer-refuses-before-doing-anything-exit-3-4-5-or-6)
- [Task 4 — The index is stale, or a sync seems to do nothing](#task-4--the-index-is-stale-or-a-sync-seems-to-do-nothing)
- [Task 5 — A run stalls, or the disk tripwire fires](#task-5--a-run-stalls-or-the-disk-tripwire-fires)
- [Task 6 — Let an agent query the index read-only](#task-6--let-an-agent-query-the-index-read-only)
- [Task 7 — Prove the MCP path is wired and working](#task-7--prove-the-mcp-path-is-wired-and-working)
- [Task 8 — Change what gets indexed (scope)](#task-8--change-what-gets-indexed-scope)
- [Task 9 — `codegraph_guard.sh` flags my script](#task-9--codegraph_guardsh-flags-my-script)
- [Task 10 — Find out which tooling owes tests or a guide](#task-10--find-out-which-tooling-owes-tests-or-a-guide)
- [Task 11 — After a CodeGraph upgrade](#task-11--after-a-codegraph-upgrade)
- [Task 12 — A long refresh that must survive my shell](#task-12--a-long-refresh-that-must-survive-my-shell)

---

## Task 1 — Refresh the index (or create it)

**Always go through `codegraph_safe.sh`. Never call stock `codegraph init|index` directly**: the
mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH` refuses tracked commands that do, and the failure it
prevents is real (incident 1 in the manual).

### First time (no database yet)

```bash
cd <project>
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" index
```

`index` is always a **bulk** op: patched runner, detached supervisor, progress watcher, disk
tripwire.

### Subsequent refreshes

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync
```

Read the classification line it prints **before** anything else:

```
codegraph_safe: sync classification: INCREMENTAL (reason=pending<threshold; …)
codegraph_safe: sync classification: BULK (reason=pending>=threshold; …)
codegraph_safe: sync classification: BULK (reason=pending-probe UNKNOWN — the backlog cannot be proven small, taking the supervised path; …)
```

`INCREMENTAL` runs stock in the foreground under the flock and returns when it is done. `BULK` is
detached and returns **as soon as the indexer starts** — so if you need the result, add `--wait`.

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync --wait
```

### Verify it worked

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" status
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" verify ; echo $?
```

`status` prints the index statistics — file count, node/edge counts, DB size, nodes by kind, files
by language. `verify` prints `VERDICT PASS` (`0`) or `VERDICT FAIL` (`1`). A synchronous `sync` and
`index` also end with `VERDICT PASS`/`VERDICT FAIL` when the run completes.

**The count is part of the claim.** Note the file count `status` reports and compare it with what
you expected; an index over 709 files proves nothing about a 5,000-file tree.

---

## Task 2 — The runner refuses to build

Symptom: a non-zero exit from the wrapper with `REFUSED: patch tool exited …`, or exit `5` with
`cannot provide the read-only runner`.

Reproduce it directly:

```bash
python3 <constitution>/scripts/codegraph/fk_index_patch.py --print-bin ; echo $?
```

Which side of the failure you are on:

| Observation | Meaning | Next |
| --- | --- | --- |
| `REFUSED: … patch '<id>' could not be planned …` | the stock package's layout differs from what a patch module expects | re-derive the patch against this stock version (`runner_patches/<id>.py`, read `common.py` for the contract). Do **not** drop the patch from the set to make the build pass |
| `NOT_NEEDED` / exit `3` | the source needs none of the requested patches | expected on some versions; the receipt is not created |
| `RECEIPT-MISMATCH` / version mismatch | a cached runner does not match the current stock version | rebuild with `--force` |
| exit `5` from `codegraph_mcp.sh` | no valid `mcpro1` runner | `python3 fk_index_patch.py --patches mcpro1 --print-bin` and read the error |

**Verify:** `fk_index_patch.py --print-bin` prints a path ending in `…/<version>-<ids>/bin/codegraph`
and exits `0`. Then re-run the operation that failed.

Never "fix" this by letting stock through. The wrapper treats a refused runner as a hard stop
precisely so that stock-with-a-dropped-patch can never silently become the path.

---

## Task 3 — The writer refuses before doing anything (exit 3, 4, 5 or 6)

Four different refusals, four different jobs. Read the message; the code narrows it.

### Exit 3 — a live writer

```
codegraph_safe: REFUSED: live codegraph index (pid=12345) holds <path>/codegraph.lock — the DB is being rewritten
```

Something is genuinely writing. **Do not** delete the lock.

```bash
ps -o pid,args -p 12345            # read the REAL command line
```

- If it is a real codegraph process: wait for it, then re-run.
- If it is your own bulk run: `--wait` rather than starting a second one, or attach to
  `run_<id>.result` under `.codegraph/index_runs/`.

### Exit 4 — a stale lock

The holder is provably not a live codegraph process, and the wrapper will not break the lock for
you by default.

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" --reap-dead-lock index
```

The decision is logged to `.codegraph/index_runs/lock_reap.log`. `unlock` takes the flock, checks,
and reports:

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" unlock
# codegraph_safe: no stale lock remains at <lock>
```

### Exit 5 — no safe runner

Covered in [Task 2](#task-2--the-runner-refuses-to-build).

### Exit 6 — host preflight failed

```
PREFLIGHT FAIL memory: MemAvailable 6427616 kB < 32 GiB
```

Disk, memory or thread headroom. Measured on a host with ~6.1 GiB MemAvailable:

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh preflight ; echo $?   # → 6
```

Your options, in order of preference:

1. **Free memory and re-run.** The check is the design working (§12.6 reserves host headroom).
2. **Raise thread headroom** if the failure is `thread_limit` vs `threads_used` — close something.
3. **Lower the memory floor deliberately** with a tracked limits file. That file is the **only**
   mechanism that can lower the 32 GiB default:

   ```yaml
   # <project>/config/index/writer_limits.yaml
   min_mem_avail_gib: 20
   ```

   The grammar is **strict and line-based, not YAML**: `min_mem_avail_gib: 20` at the start of a
   line, plain integer, no quotes, no space before the colon, no BOM. Any of those spellings is
   silently **not recognised**, which leaves the safe default in force. Refused spellings (exit 6):
   the value on a continuation line, an indented key, a nested key.

   Point at it explicitly if it is not at the convention path:

   ```bash
   CG_SAFE_LIMITS_FILE=/path/to/writer_limits.yaml \
     bash <constitution>/scripts/codegraph/codegraph_safe.sh index
   ```

   The resolved path is printed as `min_mem_avail_source=` on every run, bulk path included — read
   it. An untracked file outside the project also lowers the floor, and says so loudly by naming
   itself.

**Verify:** `preflight` prints `PREFLIGHT PASS` and exits `0`.

---

## Task 4 — The index is stale, or a sync seems to do nothing

### "I synced and nothing changed"

1. Read the classification line. If it says `INCREMENTAL`, stock ran in the foreground and did
   whatever it does; if `BULK`, it is detached and your shell returned early.
2. Wait properly:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync --wait
   ```

   or read `.codegraph/index_runs/run_<id>.result`.
3. Compare counts, not impressions:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" status | head -20
   ```

### "The index does not contain a file I know exists"

The file is probably outside the **scope**. That is a different failure from a stale index.

```bash
python3 <constitution>/scripts/codegraph/codegraph_scope_guard.py \
  --scope <constitution>/scripts/codegraph/scope.example.yaml --root "$PWD" --print-count --explain
```

`--explain` reports why each file class lands where it does. See
[Task 8](#task-8--change-what-gets-indexed-scope).

### "verify says FAIL but the index looks fine"

`verify` asserts three things, and its output says which failed:

| Line | Assertion |
| --- | --- |
| `index_state=complete` | the indexer finished; an interrupted-then-synced index has a known gap (the helper's `VERIFY_NOTE version_stamp`) |
| `pending_unresolved_refs=…` / `pending_zero` | no `status='pending'` unresolved refs may remain. A pending probe that **cannot** be evaluated fails this assertion — `cannot prove pending==0` |
| `files_vs_expected` | only when you pass `--expected-count N --tolerance-pct P` |
| `SCOPE_CLASS …` / `SCOPE FAIL rows=…` | the scope guard's classes |

Measured example (real):

```
$ bash scripts/codegraph/codegraph_safe.sh verify ; echo $?
… SCOPE_HIT secret_named docs/qa/…/tools/secret_class_census.py
SCOPE FAIL rows=709 classes=16
VERDICT FAIL
1
```

That is the scope guard doing its job: files whose **names** look like secrets are flagged. The fix
is either to rename/move them, or to add a narrow per-exact-path exception in
`scope_exceptions.txt` — see Task 8.

**Verify:** `verify` prints `VERDICT PASS` and exits `0`.

---

## Task 5 — A run stalls, or the disk tripwire fires

### Exit 7 — STALL

```
STALL: index_watch.py reports no progress for 10 min — indexer pid=… left running for inspection: …
```

The indexer is **left running deliberately** so you can look at it. A live process and a progressing
process must not look alike; the watcher samples the indexer's own counters and only a lack of
**advance** is a stall.

1. Read the last watcher lines: `.codegraph/index_runs/watch_<id>.log`.
2. Read the indexer log: `.codegraph/index_runs/index_<UTC>.log`.
3. Decide: is it working slowly (raise `--stall-min`), or wedged (inspect, then stop it yourself
   with a validated pid — never a bare `pkill`, and never a pgid of 1, §11.4.263).
4. Re-run with a longer window if it was merely slow:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync --stall-min 30 --wait
   ```

### Exit 8 / tripwire TRIPPED

```
TRIPPED: free disk below 20 GiB — indexer pid=… SIGSTOPped (resume: kill -CONT <pid>); see …
```

SIGSTOP is reversible and deliberate — never SIGKILL a tripped indexer, you lose the run.

1. Free disk.
2. Resume the **exact** pid the message named:

   ```bash
   kill -CONT <pid>
   ```

3. If the supervisor already wrote `run_<id>.result` with code 8, the run is recorded as tripped;
   re-run after freeing space.

The tripwire validates its target before arming: an int > 1, and a live `node …/lib/dist/bin/
codegraph.js` by its **real `/proc` argv**. A shell that merely mentions codegraph.js is refused
(exit 2), and a pid that changes identity is never signalled (exit 3).

**Verify:** the resumed run reaches `VERDICT PASS`, and `.codegraph/index_runs/*.TRIPPED` is gone or
superseded.

---

## Task 6 — Let an agent query the index read-only

Use `codegraph_mcp.sh`. Stock `codegraph serve --mcp` is **not** read-only: startup catch-up sync,
heal-on-open DDL, two-minute stale-lock theft and a detached daemon all write.

### Check what you are about to start, without starting it

```bash
bash <constitution>/scripts/codegraph/codegraph_mcp.sh --project "$PWD" --dry-run ; echo $?
```

Verified output:

```
{"ok": true, "project": "…", "runner": "…/1.6.4-mcpro1/bin/codegraph", "runner_key": "1.6.4-mcpro1", "writers": []}
ENV CODEGRAPH_NO_DAEMON=1
ENV CODEGRAPH_NO_WATCH=1
…
```

`"writers": []` means no live writer was seen, so the server would start.

### Register it with an MCP client

Declare the server as the wrapper, never the stock binary:

```json
{
  "mcpServers": {
    "codegraph": {
      "command": "<constitution>/scripts/codegraph/codegraph_mcp.sh",
      "args": ["serve", "--mcp", "--project", "<project>"]
    }
  }
}
```

The wrapper accepts only `serve`, `--mcp`, `--project DIR`, `--dry-run`. **Any other argument is
refused with exit 2** — `index`, `sync`, `init`, `uninit` belong to the writer runner.

### Understand the refusals

| Exit | Meaning | Next |
| --- | --- | --- |
| `3` | no index at `<project>/.codegraph/codegraph.db` | run `codegraph_safe.sh index` first; the read-only server never creates one |
| `4` | a live writer holds the DB | wait for it; by design the server will not start beside a writer |
| `5` | no valid `mcpro1` runner | see [Task 2](#task-2--the-runner-refuses-to-build) |

**Verify:** the `--dry-run` JSON has `"ok": true` and a `runner_key` ending `-mcpro1`. A writer
runner there would mean the read-only property is not pinned.

---

## Task 7 — Prove the MCP path is wired and working

```bash
bash <constitution>/scripts/codegraph/codegraph_mcp_preflight.sh --project "$PWD" ; echo $?
```

It answers "can an agent safely use the codegraph MCP here?" **with evidence and without touching
the index**: the real project is only STAT-ed and passed to `codegraph_mcp.sh --dry-run`.

Verified run on this repository (real, unedited):

```
PREFLIGHT P1 FAIL no .mcp.json at <project>/.mcp.json
PREFLIGHT P2 FAIL no .mcp.json to inspect
PREFLIGHT P7 FAIL /home/milosvasic/.claude.json: mcpServers server 'codegraph' launches the stock codegraph, which opens the index for writing (command word 'codegraph')
PREFLIGHT P4 PASS wrapper resolves a receipt-valid mcpro1 runner (1.6.4-mcpro1)
PREFLIGHT P5 PASS fixture query answered through the wrapper; server holds the database read-only
PREFLIGHT P6 PASS index present, no live writer, runner valid — the server would start
SUMMARY fail=3 warn=0
```

Work the failures in this order:

1. **P1/P2** — commit a `.mcp.json` that declares the wrapper (Task 6). If you already have one,
   re-run; the checker parses JSON, it does not grep.
2. **P7** — a **user-scope** config registers stock codegraph. Edit
   `~/.claude.json` (and `$CLAUDE_CONFIG_DIR/.claude.json` if present) so the `codegraph` server
   entry points at the wrapper, or remove that entry. This is a real finding on this host, not a
   hypothetical: measured 2026-12-04, the user-scope entry launches the stock binary.
3. **P3** — pass your settings files explicitly if a project-scope settings file may carry a hook:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_mcp_preflight.sh --project "$PWD" --settings .claude/settings.json
   ```

4. **P4/P5** — if either fails, the runner or the wrapper is broken; P5 is the runtime proof that
   the server holds the DB read-only (fd modes read from `/proc`).

**Verify:** `SUMMARY fail=0` and exit `0`. Re-run after every upgrade: the preflight is the cheap
way to know the read-only property still holds.

---

## Task 8 — Change what gets indexed (scope)

Scope is **generated**, not hand-edited. The scope file is DATA; the effective scope is the
generated `codegraph.json`, and hand edits to it are refused.

1. **Copy the template and edit your copy** (do not edit the shipped example in place):

   ```bash
   cp <constitution>/scripts/codegraph/scope.example.yaml <project>/config/index/scope.yaml
   ```

   The template carries the shape: own-org list, project rubbish, pathological inputs, re-include
   negations, reasoned class overrides, the accepted file count and its tolerance, and the
   efficiency thresholds.

2. **Render** the config and the `.gitignore` negation block:

   ```bash
   python3 <constitution>/scripts/codegraph/scope_render.py \
     --scope <project>/config/index/scope.yaml --root "$PWD" --write
   ```

   `--check` verifies instead of writing.

3. **Re-index**, because the scope changed:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" index --wait
   ```

4. **Assert the scope**:

   ```bash
   python3 <constitution>/scripts/codegraph/codegraph_scope_guard.py \
     --scope <project>/config/index/scope.yaml --root "$PWD"
   ```

   Both `--scope` and `--root` are required; missing either is FAIL-CLOSED with exit `3` and a
   `SCOPE_GUARD_REPORT` JSON line saying so.

### Adding a narrow exception for a secret-named file

Only the `secret_named` and `secrets_dir` heuristic classes accept exceptions, and only by **exact
path** — that is the point of the narrowness. Add the path to a copy of `scope_exceptions.txt` and
pass it:

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh verify \
  --scope-exceptions <project>/config/index/scope_exceptions.txt
```

An **absent** exceptions file means no exceptions at all — the strictest posture, never an error.
That is deliberate: a missing file must not silently widen scope.

**Verify:** the scope guard reports the file count within tolerance, zero third-party files, zero
secret-class files, and at least one file per own-org root. Database size is never evidence.

---

## Task 9 — `codegraph_guard.sh` flags my script

The guard is the mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH`. It refuses two shapes: a direct
stock `codegraph init|index` (including the `npx … @colbymchenry/codegraph index` and python
argv-list forms), and `codegraph … || true` masking.

```bash
bash <constitution>/scripts/codegraph/codegraph_guard.sh ; echo $?
# <relpath>:<line>: <rule>: <text>
# GUARD FAIL files=1564 offenders=1
```

### If the invocation is genuinely legitimate

Add a marker on that line, with a **non-empty reason**:

```bash
# codegraph-guard: allow this proves the read-only runner refuses index (exit 78)
```

A bare marker with no reason is itself flagged. Reasons matter because the next reader has to be
able to tell a probe from an oversight.

### If it is an oversight

Replace it with the writer entry:

```bash
# before (refused)
codegraph index . || true
# after
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" index
```

### Check the guard itself first

```bash
bash <constitution>/scripts/codegraph/codegraph_guard.sh --self-test
# SELFTEST PASS clean tree (launcher + carriers) -> exit 0
# SELFTEST PASS planted 'codegraph index' found at scripts/planted.sh:3
# SELFTEST PASS masking '|| true' found at scripts/mask.sh:2
# SELFTEST PASS codegraph_safe.sh not flagged
# SELFTEST PASS
```

**Verify:** exit `0`, `GUARD PASS … offenders=0`. Note `exit 2` means **BLIND** — zero files
scanned under a root, which proves nothing (§11.4.273); a wrong `--root` gives you that, not a pass.

Measured 2026-12-04 on this checkout the real run was **red**, with one offender:
`scripts/codegraph/tests/test_mcpro1_shape.sh:159`, an unmarked legitimate probe that asserts the
read-only runner refuses `index`. If you hit the same file, the correct fix is the marker with that
reason — the line is testing exactly the property the guard protects.

---

## Task 10 — Find out which tooling owes tests or a guide

Do not maintain a prose list; derive it from the tree.

```bash
python3 <constitution>/scripts/codegraph/owed_report.py
```

Verified output (24 tools scanned):

```
TOOL                                           KIND         TESTS  GUIDE
scripts/codegraph/codegraph_guard.sh           tool         yes    yes
…
scripts/codegraph/codegraph_mcp_health.py      tool         NO     yes     OWED: tests
…
owed: 1 of 24 tool(s)
```

`--strict` exits `1` when anything is owed, which makes it usable as a check. `--json` gives the
same data machine-readably.

Exit `3` is **REFUSED**, and it is the important one: an unreadable root, or **no tool discovered**,
is a refusal — a blind scan must never read as "nothing owed".

**Verify:** the tool list matches `ls scripts/codegraph/*.{sh,py,js}` plus `runner_patches/*.py`
(minus `__init__`/`common`) — the boundary is exact so a substring can never count.

---

## Task 11 — After a CodeGraph upgrade

An upgrade is where the fix silently vanishes (incident 5). Work in this order.

1. **Update** through the sanctioned script, which proves the new version actually took rather than
   trusting `npm`'s exit code:

   ```bash
   bash <constitution>/scripts/codegraph_update.sh ; echo $?
   # 0 already latest or updated · 1 update attempted but the new version did not take · 2 environment problem
   ```

2. **Re-derive the runner.** The runner key carries the stock version, so a new version needs a new
   runner:

   ```bash
   python3 <constitution>/scripts/codegraph/fk_index_patch.py --print-bin
   # …/codegraph_runner/1.6.4-fkidx1-resolve1-resolve2/bin/codegraph
   ```

   If a patch can no longer be planned, see [Task 2](#task-2--the-runner-refuses-to-build).

3. **Re-prove the read-only path** (a new stock layout can change what `mcpro1` must neutralise):

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_mcp_preflight.sh --project "$PWD" ; echo $?
   ```

4. **Refresh and verify the index**:

   ```bash
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync --wait
   bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" verify
   ```

5. **Append to the ledger.** `codegraph_update.sh` appends to `docs/codegraph/Status.md` itself.
   `codegraph_safe.sh` appends when the file exists and reports SKIP-with-reason when it does not — the
   run is not failed either way. (`scripts/codegraph_sync.sh` used to do this too; it was **deleted
   2026-12-05**, because it was a second writer of the index beside `codegraph_safe.sh`. See
   `docs/scripts/codegraph_sync.md`.)

**Verify:** all four commands green, and the ledger has a new dated entry.

---

## Task 12 — A long refresh that must survive my shell

The one-shot operator script does the right thing — it uses `--wait`, so a detached bulk run's
result becomes its exit status:

```bash
bash <constitution>/scripts/codegraph_update_and_resync.sh
```

The manual equivalent, if you are not using it:

```bash
bash <constitution>/scripts/codegraph/codegraph_safe.sh --project "$PWD" sync --wait 9>&-
```

Two things to know:

- **Without `--wait` a bulk run returns 0 as soon as the indexer starts.** Any script that commits
  or pushes after that line will do so before the index exists and will never see the failure. That
  is exactly the defect `codegraph_update_and_resync.sh`'s header records (review 2026-11-04 F-CG1).
- **The wrapper holds an flock for the whole bulk op**, inherited by the detached supervisor. So a
  second invocation while one runs gets exit `3`, not a queue. That is intended.

**Verify:** `.codegraph/index_runs/run_<id>.result` holds the final code, and your shell's exit
status equals it.
