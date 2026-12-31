# Full-suite verdict-cache adapter (`--cache shadow` / `--cache verify`)

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-24 |
| Last modified | 2026-12-31T20:35:00Z (revision 9: round-2 review follow-ups R2-1..R2-5: symlink hops and root-escaping links, unit script covered like an input, changed set read with `-c core.fileMode=true` and `--ignore-submodules=none`, absent or empty inputs would-run, limits stated; revision 8: review F187 fixes: rename, whole-repo input, ancestor path, root escape, string mutants, refusals at argument parsing, `--snapshot` refused with `--affected-base`; revision 7: S12 `--affected-base` affected-set shadow, release path refuses cache and affected-base; revision 6: review r1 follow-up, forged-batch limit stated, lock timeout bounded, head hash always compared; revision 5: crash-consistent batch append, a batch of N entries stopped in the window is a recoverable partial append (review r4 Q1-Q5); revision 4: seal writes one batch under one lock and stops cleanly on an interrupt, restored-file limit stated; revision 3: merged with #136 main 604eb9e0, hooks landed on the parent-side seams, `abandon` for tainted windows) |
| Status | draft; independent review owed (section 11.4.142); Roadmap-Item CON-PENDING-CACHE-ADAPTER |
| Module | `scripts/full_suite/verdict_cache_adapter.py` |
| Hook | `scripts/full_suite/run_full_suite.py` (marked `CACHE-ADAPTER hook`) |
| Input map | `config/gate_inputs_map.json` |
| Tests | `tests/test_verdict_cache_adapter.py`, `tests/test_verdict_cache_adapter_mutation.sh`, `tests/test_run_full_suite_cache_adapter.sh` |

## Table of contents

- [What it is, and what it is not](#what-it-is-and-what-it-is-not)
- [Modes](#modes)
- [How the key is built](#how-the-key-is-built)
- [The input map](#the-input-map)
- [The store and tamper detection](#the-store-and-tamper-detection)
- [Reading the output](#reading-the-output)
- [Where the hook sits (merge point)](#where-the-hook-sits-merge-point)
- [What is not verified](#what-is-not-verified)
- [Related](#related)

## What it is, and what it is not

The speed-up audit (`gates.md`, 2026-12-24) found that a content-addressed verdict cache, an affected-set selector and a mutation-reuse
engine already exist under `scripts/fastcycle/gates/` but are wired into neither full-suite runner. This change wires the key formula
(`verdict_cache.compute_key`, VC-001) into the engine as an **observer**. It measures how often a unit's result could have been
predicted from its inputs, and whether any prediction would have been wrong.

It reuses **no verdict as a result**. Section 11.4.40 requires a complete, fresh retest of the release candidate; every unit still runs,
every result is the fresh one, and the RESULT line and exit status are the ones the unit results produce. There is no `use` mode and no
`CACHED` verdict class (`--cache use` is refused with exit 2).

## Modes

| Mode | What it does | Can it change the exit status? |
| --- | --- | --- |
| `--cache off` (default) | Nothing is imported, written or read. | No |
| `--cache shadow` | Computes each unit's key before it runs; records would-hit / would-miss next to the fresh result; stores fresh PASS and FAIL results. A fault in the adapter is recorded, never raised. | **Never** |
| `--cache verify` | As shadow, and on a would-hit compares the fresh result with the cached one. | Yes: exit 1 on a disagreement, on a tampered store, or on an adapter error |

`--cache-dir DIR` sets the store (default `$HELIX_FULL_SUITE_CACHE_DIR`, else `${XDG_CACHE_HOME:-~/.cache}/helix/full_suite/verdict_cache`).
The store must lie outside the repository: a directory inside (or containing) the root is refused with exit 2 before any unit runs, because
a store inside the tree would change the tree under test.

A fresh result of SKIP, ERROR, TIMEOUT or another non-PASS/FAIL class on a would-hit is recorded as `agree: null` (incomparable), not as a
disagreement, and is never stored (VC-003).

## How the key is built

`sha256` over (unit script bytes, unit id and arguments, the declared inputs as (path, sha256), tool identity, mutant set), by
`verdict_cache.compute_key`. A directory input is hashed as its recursive listing (names and contents), so a new or renamed file changes the
key. File content includes the exec bit; a symlink contributes its text and the content of its target (which must lie inside the root);
a missing or unreadable input, a dangling or escaping or cyclic link, and an unreadable subdirectory make the key UNKNOWN. Git history
(HEAD) and non-runner tools a unit calls are not part of the key. Tool identity is the resolved executable's real path and content hash, not a `--version` string (dash has none).

| Situation | Basis | Result |
| --- | --- | --- |
| Unit has a map entry with an `inputs` list | `declared` | keyed on those inputs only |
| Unit has no map entry | `fallback-whole-repo` | keyed on every file of the repository (git's view): any change anywhere is a miss |
| Entry with `"inputs": null`, an `"uncacheable"` reason, an input or mutant path outside the root | `unknown:*` | **always a miss** (fail-safe) |
| Unit script missing, tool not resolvable, map file unreadable | `unknown:*` | **always a miss** |

An unknown input is never guessed.

## The input map

`config/gate_inputs_map.json`: `{"schema": 1, "units": {"<unit path>": {"inputs": ["rel/path", "rel/dir/"], "mutants": ["rel/path"]}}}`.
It ships **empty**: every unit therefore uses the whole-repository fallback. Entries must come from a measured trace (`scripts/fastcycle/gates/io_trace.sh`),
never from reading a script; populating the map is the next step, not part of this change. An absent file is the empty map; a present but
malformed file makes every unit unknown.

## The store and tamper detection

`<cache dir>/chain.jsonl` is append-only: one JSON entry per line with `seq`, `prev`, `key`, `unit`, `verdict`, `log_sha256`, `run_id`, `batch` (`[batch id, index from 1, batch size]`) and
`hash = sha256(prev + canonical body)`. `chain.head` holds the last `seq hash`. Verification (`verify_chain`) detects a modified entry, a
deleted or reordered entry, a forged or garbage line, and a truncated tail. A stop between the chain append and the head replace is a *recoverable partial write*: the entries past the head are a valid, linked
prefix of ONE batch (same batch id and size, indices 1..k, k at most the size; a batch of N entries is written in one chain write, so a stop can
leave 1..N of them past the head). Readers accept it and the next writer repairs the head. A stray entry, entries of two batches, a tail that
starts mid-batch (a rolled-back head) or a tail longer than its batch is still tampering. Unlocked readers re-read a few times, so a reader
that overlaps a writer in its chain-write window sees a valid partial append and a concurrent append is never reported as tampering. A
store that fails verification answers **no** lookups, is
reported (`store=TAMPERED: ...`) and fails a `verify` run; a `shadow` run records it and carries on. A disagreement does not overwrite the
cached entry (the evidence stays). Appends take an exclusive file lock with a bounded wait (`HELIX_CACHE_LOCK_TIMEOUT_S`, default 10 s; a value that is not a finite number of at least 0, such as `nan`, `inf` or a negative one, is replaced by the default); a timeout is a recorded fault
(`store-write-fault=...`), never a hang. A key whose latest entry already holds the same verdict is not appended again, so agreeing
re-runs do not grow the store, and an append is O(1). Deleting BOTH `chain.jsonl` and `chain.head` reads as an empty, valid store.
**When entries are written (round 2, N1; round 4, P1).** The adapter does not append while the run is in progress: each fresh PASS or FAIL waits in memory and
`seal(clean)` writes the whole batch once, after the end-of-run identity comparison, and only when the run was not interrupted, the identity
did not change and the tree did not change. An unclean run discards the batch (`stored=0 discarded=N` in the summary line and a `seal` line in
`cache_adapter.jsonl`), so a verdict from a tree that moved, or from a unit whose finish was committed by the interrupt path, never reaches the
store in the cases listed here. The batch is written under **one** `chain.lock` acquisition with **one** fsync of the chain and one of the head
(300 new entries cost two fsyncs, not 600). A held `chain.lock` costs one timeout per run, not one per unit: after a timeout, or an unreadable store,
the whole batch counts as `discarded` (so `stored + discarded` covers every buffered entry, except an entry whose key already holds the same verdict, which is
in neither). A SIGTERM or interrupt while the store is being written stops the seal at once: the rest of the batch is `discarded`, a
`seal: interrupted` line is written, and the run still prints its RESULT line with the status and exit code an interrupted run has without the
cache (`PARTIAL-NOT-RUN`, exit 4). The entries of that batch are then "not confirmed stored": any already in `chain.jsonl` are completed by the next writer (the head catches up), so the
`discarded=N` of an interrupted seal means "not confirmed", not "removed". Any write fault (not only a lock timeout) counts the unwritten
entries as `discarded` (the same deduplication exception applies). A stop between the chain write and the head write is the
recoverable partial append described above, for a batch of any size (round 4, Q1).
**Known limit (review r1, R4): a forged but well-formed batch.** The hash chain has no secret. Anyone who can append to `chain.jsonl` can write
a correctly linked batch (a whole batch, or a prefix of one) without touching `chain.head`; the store reads it as a recoverable partial append and
serves its entries as would-hits, including a PASS written over a committed FAIL. This holds for any length of such a batch. It is not detected by
this layer; it needs write access to `chain.jsonl` (the cache directory is outside the root and the engine refuses one inside it). The limit
stated earlier, an actor who rewrites both files, is a different and larger one. Impact today: `shadow` and `verify` never use a cached verdict
as a result (the engine only compares it with the fresh one and fails a `verify` run on a difference), so the cost is a wrong measurement, never a
wrong result. A `use` mode stays refused, and this limit is a precondition of any future `use` mode next to the restored-file limit below: it needs
a keyed or separately anchored head (section 11.4.268) first.
**Known limit (round 4, P4): a restored file.** The end-of-run check compares the tree at the start with the tree at the end. If the root was
dirty at the start, and one unit changes the content of an already modified file, a later unit reads it, and a third unit restores the original
content, the start and end states are equal and that run is sealed; the verdict of the middle unit is stored under the key of the original content.
The statement "a verdict from a moved tree never reaches the store" therefore holds for a change that is still visible at the end of the run, not for
one that is undone before the end. Impact today: `shadow` and `verify` reuse nothing, so the cost is a wrong measurement, never a wrong result. Before
any `use` mode exists this must be closed (do not seal when the root was dirty at the start, or compare the tree state per unit window); tracked as
follow-up `CON-PENDING-CACHE-SEAL-RESTORED-FILE`.

A `shadow` run never changes the result or the exit status whatever happens in the adapter (unreadable store, unwritable report,
held lock, adapter that fails to load); a `verify` run turns each of these into `RESULT: FAIL` and exit 1 *before* the RESULT line is printed,
so the line and the status always agree (and `release_all --record-retest-evidence` cannot record it as a pass).

## Reading the output

Each run prints one line after the summary and writes one record per unit to `<out>/cache_adapter.jsonl`:

```
cache[shadow]: units=2 would-hit=2 would-miss=0 (unknown inputs=0) disagreements=0 adapter-errors=0 store=ok -- no verdict was reused; ...
{"unit": "...", "key": "...", "basis": "declared", "prediction": "would-hit", "cached_verdict": "PASS", "fresh_verdict": "PASS", "agree": true}
```

A shadow run with `disagreements>0` is the finding that matters: the key missed an input (an undeclared file, the environment, time), so a
future `use` mode would have produced a wrong PASS. Such a unit must be declared `uncacheable` or have its map entry fixed first.

## Where the hook sits (merge point)

Tagged `CACHE-ADAPTER hook` in `run_full_suite.py`: the `--cache` / `--cache-dir` option branches in `main`; `load_cache_adapter` and the
`CACHE_AD` global above `main`; one `CACHE_AD.before_unit(u)` in `start_unit(k)` just before `pool.start(...)`; one `CACHE_AD.after_unit(...)` just after the
`emit(...)` of that unit in `commit(k)`; one `CACHE_AD.abandon(u)` for a unit whose window was tainted; `CACHE_AD.seal(clean)` (inside a `try` that turns an
interrupt into `interrupted`), `CACHE_AD.finish(out)` and the `verify_failure()` check (which prints `RESULT: FAIL (verdict-cache verify: ...)`
and returns 1) between the summary and the RESULT line.

**With the worker-pool PR (#136, `task/v74-parallel-retest`).** Units there run in *forked* pool workers (no threads); only the parent
process emits results. The two unit hooks therefore go in the parent: `before_unit(u)` at the top of its `start_unit(k)` (before
`pool.start(...)`), and `after_unit(...)` in its `commit(k)` straight after `emit(...)` in the `kind == "run"` branch. They must **not** go
into `pool_child` (the forked child's memory, including the adapter's pending table, is lost when it exits). The adapter keeps all state
in the parent, so no cross-process state is needed. Consequence of parallel starts: a unit's key is taken when it is *started*, while
sibling units may still be running and changing the tree; a unit that reads another unit's output is therefore a would-hit candidate
that `verify` is expected to expose as a disagreement. Trial merge (2026-12-24, scratch `git clone --no-local`, PR #136 head `ae3b8ffe`): git reports conflicts in exactly two files:
`scripts/full_suite/run_full_suite.py` (four hunks: the option branches next to `--jobs`; the `CACHE_AD` load line next to the pool set-up;
the two unit-loop bodies the pool rewrites, resolved by taking #136's side and re-adding the two parent-side hook lines) and
`docs/guides/full_suite_runner_guide.md` (the revision header and the census line, resolved by taking #136's header, bumping the revision
and re-running `--sync-guide`). `scripts/run_full_suite.sh` and the manifest merge cleanly. After that resolution the adapter test passes
24/24 on the merged engine and a `--jobs 2 --cache shadow` run of three synthetic units gives would-miss=3, then would-hit=3, no
disagreement, RESULT PASS-FULL. The units of that run were all in the serial lane, so a unit that really runs in a parallel worker is not
exercised. Whichever PR lands second performs this resolution.

**Landed (revision 3, merged with #136 at main 604eb9e0).** The hooks are on the parent-side seams: `before_unit(u)` in `start_unit(k)`,
`after_unit(...)` in `commit(k)` (manifest order, after `emit`), and `abandon(u)` in the `commit(k)` branch of a unit whose window was
tainted (the tree moved while it ran; #136 shows it `NOT-RUN` and stores no verdict). `abandon` drops the pending key; such a unit has no
cache record and nothing is appended to the store. A forked worker never touches the cache. Shadow stays observation-only under
`--jobs`: no verdict is reused and PASS/FAIL, the RESULT line and the exit status are those of the same run without `--cache`.
Tests: `tests/test_run_full_suite_cache_adapter.sh` (shadow and verify under `--jobs 2` and serial on synthetic roots with a lane table,
and a tainted window). Reuse of a verdict stays unbuilt and needs an operator decision.

## Affected-set shadow (`--affected-base REF`, S12)

Needs `--cache shadow` or `--cache verify` (alone it is refused, exit 2); an unresolvable REF is refused, exit 2. The engine reads the changed
paths (`git diff --name-only REF` read with `-c core.fileMode=true` and `--ignore-submodules=none`, plus untracked files) and, per unit, records `affected` = `would-run` or `would-skip` with `affected_basis`
in `cache_adapter.jsonl` (changed paths are read with `--no-renames`, so a rename lists both its old and new path), and one extra summary line `affected[mode]: units=N would-run=A would-skip=B affected-disagreements=D -- nothing was skipped`.

| Basis | Prediction |
| --- | --- |
| no base, unreadable map | would-run |
| the unit's own script, or a symlink hop on the way to it, equals, lies under, or is an ANCESTOR of a changed path (`self-change`; a submodule pointer bump over the script counts) | would-run |
| the unit script is absent or dangling (`inputs-unknown`) | would-run |
| no map entry, `uncacheable`, or no `inputs` list (`inputs-unknown`) | would-run |
| a changed path equals, lies under, or is an ANCESTOR of a declared input or mutant path or of any symlink hop on its way to the real target (a submodule pointer bump, an edited link target), or an input is the whole repository (`.`, `./`) (`input-changed`) | would-run |
| an input or mutant is not a root-relative string, escapes the root (`../out`, absolute), or `mutants` is not a list (`inputs-unknown`) | would-run |
| a declared input or mutant is absent, dangling, wrongly cased on a case-sensitive file system, or a symlink that leaves the root (`input-missing`) | would-run |
| `inputs` is an empty list (`inputs-empty`) | would-run |
| the prediction itself faults (`prediction-fault`; the unit's record is still written) | would-run |
| otherwise (`declared-inputs-unchanged`) | would-skip |

Anything the predictor cannot classify runs, but the observation is NOT proof of safety: git-ignored files inside a declared input are INVISIBLE (the untracked listing uses `--exclude-standard`), so an ignored file that changes will not make a unit would-run. With the shipped empty map every unit is `would-run`, so the observation is only informative once the map is
populated. Further limits (round-2 review, R2-2), stated so nobody reads would-skip as proof: (1) the changed set is `git diff REF` and untracked files, so an edit that git does not report (an ignored file, a file changed and changed back, a change under a path git does not track, the content of a submodule that is not checked out) is invisible; a modified or untracked file INSIDE a submodule is reported only as the submodule path, which is why an ANCESTOR of a declared path counts as a change; (2) a symlink is resolved by its hops inside the root only: a link that leaves the root, is dangling, or loops is would-run, and a file created in a directory that a link points at is seen only through that directory's own path; (3) an input that does not exist now is would-run, so a map that declares a file the unit creates itself never predicts would-skip; (4) the exec bit counts only because the engine passes `-c core.fileMode=true`; a file system that cannot hold the bit shows no change; (5) a unit's undeclared inputs (the interpreter, the environment, files the script reads without the map knowing) are invisible, which is exactly what the owed traced input map is for. The traced input map does not exist and is not invented here; it is owed as `CON-PENDING-SPEED-S12-INPUTMAP`.
A would-skip unit is presumed PASS: a fresh PASS is `affected_agree: true`, a fresh FAIL is `false` and counts as a disagreement (the finding that
a real selector would have hidden a failure); SKIP, ERROR and the like are incomparable (`null`). In `verify` mode a disagreement fails the run
(exit 1, RESULT line FAIL); in `shadow` it never changes the result.

`--affected-base` together with the wrapper's `--snapshot` is refused with exit 2: the ref would resolve inside the fresh one-commit snapshot repository, not the source repository, so the comparison would be meaningless. Run the observation on the live tree.

**The release path refuses it.** `--include-heavy` (the section 11.4.40 retest that `release_all.sh` launches) together with `--cache` or
`--affected-base` is refused with exit 2 before any unit runs. A poisoned store entry (a cached FAIL rewritten to PASS) breaks the hash chain: the
store answers no lookups, is reported `store=TAMPERED`, and fails a `verify` run.

Tests: `tests/test_verdict_cache_adapter.py` (class `Affected`), `tests/test_run_full_suite_cache_adapter.sh` (S12 block), mutants in
`tests/test_verdict_cache_adapter_mutation.sh`.

## What is not verified

- No run of the real full suite was made: all evidence is on synthetic units under a temporary root.
- The hit rate on the real suite is **unmeasured**; the empty map means the first real shadow run reports mostly whole-repository keys.
- Undeclared inputs of real units are not yet traced; `verify` against the real suite is the way to find them.
- The head file sits beside the chain: an actor who rewrites both consistently is not caught here (anchoring in a separate append-only
  location is the section 11.4.268 pattern, owed).
- Not a `CACHED` verdict class, not a `use` mode, not affected-set SELECTION (only its shadow observation), not mutation reuse, not per-anchor-block inputs.

## Related

- `docs/scripts/verdict_cache.md`: the key formula and the SQLite store this reuses the formula of.
- `docs/guides/full_suite_runner_guide.md`: the runner.
- `docs/scripts/verdict_cache_adapter.md`: reference card for the module.
