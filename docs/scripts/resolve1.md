# resolve1 (runner patch) — guide

**Revision:** 13
**Last modified:** 2026-12-04T23:58:54Z

Source: `constitution/scripts/codegraph/runner_patches/resolve1.py` (116 lines). A **module driven by
`fk_index_patch.py`**, not a command. Citations are `resolve1.py:<line>` unless another file is named. Machinery guide:
[fk_index_patch](fk_index_patch.md).

## Overview

Stock CodeGraph 1.6.0 `ReferenceResolver.createContext().getAllFiles` (`lib/dist/resolution/index.js`) runs
`SELECT path FROM files ORDER BY path` and maps the rows on **every call**. Several per-reference paths call it, most
importantly the vue framework's `resolveComponent`, reached for every `calls` reference with a PascalCase name in any
language once vue is detected (one `.vue` file anywhere suffices). On a 584,603-file index the source records ~350 ms per
call and 93.4% of resolve wall time (real-repository profile), i.e. O(#refs x #files) (docstring lines 3-11).

Fix (docstring lines 13-27; five anchors in two files):

- `getAllFiles` returns `this.helixAllFilesMemo`, filled on first use with the unchanged query result (same `ORDER BY
  path` order) and `Object.freeze()`d, so callers see one stable array and any in-place mutation throws instead of
  corrupting the memo (source states no stock caller mutates it, audited 2026-09-24).
- The memo is dropped in `clearCaches()`, the same invalidation point stock uses for `knownFiles` and other caches.
- The memo is also dropped immediately before `initialize()` reads it for `detectFrameworks()`, but ONLY on an
  upstream that needs it: 1.6.0 ran `detectFrameworks()` before its `clearCaches()` (so `detect()` could read a stale
  memo); the installed 1.6.4 calls `clearCaches()` first and then `detectFrameworks()`, which makes the reset dead
  code there. `plan()` reads the upstream's actual order and inserts the reset only in the first case, recording the
  outcome in `detail["initialize_reset"]`.
- In `frameworks/vue.js` a `WeakMap` keyed on the (identity-stable) file list caches the `.vue` subset, so `resolveComponent`
  no longer walks every file per reference; `filter` preserves order, so matches and tie-breaks are element-for-element
  what stock computed (lines 62-99).

Honest boundary (source lines 29-33): between two `clearCaches()` calls the list is a snapshot; stock re-queried. Every stock
path that changes the `files` table reaches `clearCaches()`/`initialize()` before resolving, and the resolver never writes
the `files` table.

## Prerequisites

Reads `lib/dist/resolution/index.js` and `lib/dist/resolution/frameworks/vue.js`. Python stdlib plus
`runner_patches/common.py`. Default-set patch (`runner_patches/__init__.py:17`), applied fourth. It is one of the three
patches `codegraph_safe.sh` uses by default (the registry default `fkidx1,resolve1,resolve2` since 2026-11-06, CON-211).

## Usage

Only through `fk_index_patch.py`:

```sh
python3 scripts/codegraph/fk_index_patch.py --patches resolve1 --dst <scratch dir>
```

- `VERIFIED (ran: tests/test_resolve1.sh (drives fk_index_patch.py) with TMPDIR set to a scratch directory; saw:
  SUMMARY cases=7 failed=0, exit 0)`. The test builds a `--patches resolve1` runner under its own workdir from the
  installed stock package (~282 MB copy) and never touches the real cache (`HELIX_CODEGRAPH_RUNNER_DIR` is set to its
  workdir, `test_resolve1.sh:45`).
- `VERIFIED (ran: resolve1.plan against stock 1.6.0 via fk_index_patch.plan_all; saw: APPLIED, files
  lib/dist/resolution/index.js and lib/dist/resolution/frameworks/vue.js, five anchors, detail memo_field
  helixAllFilesMemo, frozen true)`.

## Behaviour (source-traced)

`plan(view)` (line 124) plus `init_reset_needed(text)` (line 64):

1. Refuse `resolve1: source is ALREADY patched — --src must be the pristine package` if `helixAllFilesMemo` occurs in
   `resolution/index.js` or `helixVueSubsetCache` in `vue.js`.
2. `replace_once` edits (lines 129-135): `getAllFiles` (memoized and frozen), `clearCaches` reset, the vue helper
   `helixVueFiles`, and the vue loop `for (const file of helixVueFiles(context.getAllFiles()))` (which drops the
   per-file `endsWith('.vue')` check because the subset is already filtered — that check cost one `.endsWith` per
   subset element on EVERY resolve and, worse, made the test's `vue_scan_2nd == 0` assertion unsatisfiable, so R5
   could never pass; measured 2026-12-05: with the redundant check 2nd=1, without it 2nd=0, stock 2nd=335).
3. The FOURTH edit, `initialize()` entry reset, is CONDITIONAL: `init_reset_needed()` reads `initialize()`'s real body
   and returns True only when `detectFrameworks` is reached before any `this.clearCaches()` call. On the installed
   1.6.4 it returns False and the reset is not inserted (dead code otherwise); on a 1.6.0-shaped upstream it is
   inserted. An `initialize()` whose shape cannot be read is a Refuse, never a guess. Measured 2026-12-05 against the
   installed stock: `init_reset_needed → False`.
4. Any anchor that does not occur exactly once raises Refuse (`common.py`), exit 2, no runner.
There is no NOT_NEEDED path for the whole patch (the conditional applies to one anchor only).

## What the test proves (`tests/test_resolve1.sh`, header lines 3-20)

R1 `getAllFiles()` returns one frozen array per generation equal to the query result; R2 `clearCaches()` invalidates it;
R3 `initialize()` invalidates it before `detectFrameworks()`; R3o the reset is inserted only when the upstream
detects before it clears — proved on a golden pair plus a refusal (the function under test is real, the two
`initialize()` shapes are fixtures); R4 real `getAllFilePaths()` queries during a full index do
not grow with the number of references (bounded by `R4_MAX`, default 12); R5 the `.vue` subset is derived once per
file-list identity (the probe's reference is `language: 'javascript'`: from CodeGraph 1.6.2 the vue resolver returns null
for any language outside `VUE_SCRIPT_LANGUAGES` before it scans, so the earlier `cpp` probe never reached the code under
test; R5 also requires `vue_scan_1st > 0`; measured 2026-11-05: patched runner 1st=335 2nd=0 PASS, stock 1.6.2 1st=335
2nd=335 FAIL); R5b a `.vue` file added after the first resolve, then `clearCaches()`, is found (the subset is
never served stale from an older list; added 2026-11-06 after review finding I2-1: the reviewer mutant that keys the
subset on one global key passed R2, R5 and R6, and fails R5b); R6 and R7 resolution output (sorted edge dump sha256) is byte-identical to the stock package on a
mixed-language fixture with vue and on a vue-free fixture. Companion files: `test_resolve1_probe.js`, `_drive.js`,
`_count_hook.js`, `_dump.py`, `_fixture.py`, `_equiv_real.js`; `test_resolve1_mutations.sh` applies single-edit mutants of
the patch (table in `test_resolve1_mutate.py`) and requires the named tests to turn red.

## Edge cases

- Already-patched input: `VERIFIED (ran: plan on the patched text; saw: Refuse "source is ALREADY patched")` (parent guide,
  Edge cases).
- Any anchor absent or duplicated: `VERIFIED (parent guide: for every anchor of resolve1, removing or duplicating it in a
  copy of the real 1.6.0 files produced Refuse "anchor '<label>' occurs 0x|2x ... expected exactly 1")`.
- A code path that mutates the returned array now throws (`Object.freeze`); the docstring says no stock caller does.
- Files added to the `files` table between two `clearCaches()` calls are not seen by `getAllFiles`; this is the snapshot
  boundary above.

## Related scripts

[fk_index_patch](fk_index_patch.md), siblings [fkidx1](fkidx1.md), [lockfix1](lockfix1.md), [datafrag1](datafrag1.md),
[resolve2](resolve2.md) (reads the same `resolution/index.js`), [mcpro1](mcpro1.md), [codegraph_safe](codegraph_safe.md).

## Last verified

2026-12-05: `tests/test_resolve1.sh` 9/9 PASS (`SUMMARY cases=9 failed=0`) and `tests/test_resolve1_mutations.sh`
`SUMMARY cases=5 failed=0` (golden-false plus M1, M2, M3, M5 all KILLED) on the installed stock 1.6.4, node
v26.8.1. R5 measured patched 1st=335 2nd=0 vs stock 2nd=335. M4 ("initialize() no longer drops the memo before
detectFrameworks()") is WITHDRAWN, not excused: on 1.6.4 the reset is not inserted (see step 3), so the mutant
edited a line that is not in the built runner; while both resets existed they were independently sufficient and
NO single-edit mutant could turn R3 red — measured: M3 left R3 PASSING before the change and turns it RED after
it. R3 now has a live killer (M3, expected-red `R2,R3`).

2026-09-26: `tests/test_resolve1.sh` 7/7 PASS with a scratch `TMPDIR`; the real runner cache directory listing was unchanged
(`1.6.0-fkidx1`, `1.6.0-fkidx1-resolve1`, `1.6.0-mcpro1`).
