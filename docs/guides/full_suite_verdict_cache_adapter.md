# Full-suite verdict-cache adapter (`--cache shadow` / `--cache verify`)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T00:00:00Z |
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
The store is never inside the repository, so it cannot trip the "tree changed during the run" check.

A fresh result of SKIP, ERROR, TIMEOUT or another non-PASS/FAIL class on a would-hit is recorded as `agree: null` (incomparable), not as a
disagreement, and is never stored (VC-003).

## How the key is built

`sha256` over (unit script bytes, unit id and arguments, the declared inputs as (path, sha256), tool identity, mutant set), by
`verdict_cache.compute_key`. A directory input is hashed as its recursive listing (names and contents), so a new or renamed file changes the
key. Tool identity is the resolved executable's real path and content hash, not a `--version` string (dash has none).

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

`<cache dir>/chain.jsonl` is append-only: one JSON entry per line with `seq`, `prev`, `key`, `unit`, `verdict`, `log_sha256`, `run_id` and
`hash = sha256(prev + canonical body)`. `chain.head` holds the last `seq hash`. Verification (`verify_chain`) detects a modified entry, a
deleted or reordered entry, a forged or garbage line, and a truncated tail. A store that fails verification answers **no** lookups, is
reported (`store=TAMPERED: ...`) and fails a `verify` run; a `shadow` run records it and carries on. A disagreement does not overwrite the
cached entry (the evidence stays). Appends take an exclusive file lock, so concurrent runs and the worker-pool branch do not interleave.

## Reading the output

Each run prints one line after the summary and writes one record per unit to `<out>/cache_adapter.jsonl`:

```
cache[shadow]: units=2 would-hit=2 would-miss=0 (unknown inputs=0) disagreements=0 adapter-errors=0 store=ok -- no verdict was reused; ...
{"unit": "...", "key": "...", "basis": "declared", "prediction": "would-hit", "cached_verdict": "PASS", "fresh_verdict": "PASS", "agree": true}
```

A shadow run with `disagreements>0` is the finding that matters: the key missed an input (an undeclared file, the environment, time), so a
future `use` mode would have produced a wrong PASS. Such a unit must be declared `uncacheable` or have its map entry fixed first.

## Where the hook sits (merge point)

Six small additions in `run_full_suite.py`, all tagged `CACHE-ADAPTER hook`: the `--cache` and `--cache-dir` option branches in `main`; the
`load_cache_adapter` function and the `CACHE_AD` global above `main`; one `CACHE_AD.before_unit(u)` just before `run_unit(...)`; one
`CACHE_AD.after_unit(...)` just after the `emit(...)` of that unit; one `CACHE_AD.finish(out)` after the summary lines; and the exit in the
`__main__` block. The worker-pool branch (`task/v74-parallel-retest`) rewrites the unit loop (`for n, u in enumerate(units, 1)` and the
`run_unit` call): the two `before_unit` / `after_unit` lines move with the call and the `emit`; the adapter is thread-safe (one lock per
store and per report) and keys by unit id.

## What is not verified

- No run of the real full suite was made: all evidence is on synthetic units under a temporary root.
- The hit rate on the real suite is **unmeasured**; the empty map means the first real shadow run reports mostly whole-repository keys.
- Undeclared inputs of real units are not yet traced; `verify` against the real suite is the way to find them.
- The head file sits beside the chain: an actor who rewrites both consistently is not caught here (anchoring in a separate append-only
  location is the section 11.4.268 pattern, owed).
- Not a `CACHED` verdict class, not a `use` mode, not affected-set selection, not mutation reuse, not per-anchor-block inputs.

## Related

- `docs/scripts/verdict_cache.md`: the key formula and the SQLite store this reuses the formula of.
- `docs/guides/full_suite_runner_guide.md`: the runner.
- `docs/scripts/verdict_cache_adapter.md`: reference card for the module.
