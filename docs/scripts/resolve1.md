# resolve1 (runner patch) — guide

| Field | Value |
| --- | --- |
| Revision | 14 |
| Created | 2026-09-28 |
| Last modified | 2026-12-05T08:12:55Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Behaviour (source-traced)](#behaviour-source-traced)
- [What the test proves (`tests/test_resolve1.sh`, header lines 3-20)](#what-the-test-proves-teststest_resolve1sh-header-lines-3-20)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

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
- The memo is also dropped at the top of `initialize()`, because stock `initialize()` runs `detectFrameworks()` before its
  `clearCaches()`, and `detect()` reads `getAllFiles()`.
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

`plan(view)` (lines 102-116):

1. Refuse `resolve1: source is ALREADY patched — --src must be the pristine package` if `helixAllFilesMemo` occurs in
   `resolution/index.js` or `helixVueSubsetCache` in `vue.js` (lines 103-105).
2. `replace_once` edits (lines 107-111): `getAllFiles` (memoized and frozen), `clearCaches` reset, the vue helper
   `helixVueFiles`, and the vue loop `for (const file of helixVueFiles(context.getAllFiles()))` (which drops the
   per-file `endsWith('.vue')` test because the subset is already filtered). The FIFTH edit — a memo reset at
   `initialize()` entry — is CONDITIONAL: `plan()` reads initialize()'s actual order and inserts it only when
   `detectFrameworks()` is reached before a `clearCaches()` call, recording the case in
   `detail["initialize_reset"]`. On the installed 1.6.4 that condition is false (initialize() calls `clearCaches()`
   at `resolution/index.js:416`, before `detectFrameworks()` at `:419`), so the built runner carries FOUR anchors and
   no entry reset; a 1.6.0-shaped upstream gets all five (CON-667).
3. Any anchor that does not occur exactly once raises Refuse (`common.py`), exit 2, no runner.
There is no NOT_NEEDED path in this patch (no such branch in the source).

## What the test proves (`tests/test_resolve1.sh`, header lines 3-20)

R1 `getAllFiles()` returns one frozen array per generation equal to the query result; R2 `clearCaches()` invalidates it;
R3 re-initializing AFTER a new `.vue` row is indexed makes `detectFrameworks()` see it (the memo cannot survive
`initialize()`; on 1.6.4 the reset arrives via `initialize() -> clearCaches()`); R3o the order-aware predicate
`init_reset_needed()` — true for a detect-before-clear upstream, false for the installed clear-before-detect one, and a
`Refuse` (never a guess) on an unreadable `initialize()`; R3i the INSERTION the predicate gates — the real `plan()`,
run on a synthetic upstream of each shape, must EMIT the reset inside `initialize()` and BEFORE `detectFrameworks()` for
the 1.6.0 shape, emit none for the installed 1.6.4 shape, and refuse an unreadable one (CON-667: R3o alone left the
insertion unobserved, so deleting it from `plan()` kept every case green); R4 real `getAllFilePaths()` queries during a full index do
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

2026-12-05 (CON-667): the initialize() anchor is now OBSERVED rather than assumed. Measured, not argued: the installed
stock 1.6.4 `initialize()` calls `clearCaches()` at `resolution/index.js:416` before `detectFrameworks()` at `:419`, so
`init_reset_needed(stock)` is False and the built patched runner contains the entry-reset line **0 times** — the
withdrawn M4 could never have applied to it, and R3's own driver (arm the memo, insert a `.vue` row after indexing,
re-initialize) is satisfied by the `clearCaches()` reset that `initialize()` reaches first. New case **R3i** drives the
real `plan()` against both upstream shapes and asserts the EMITTED text (the insertion R3o's predicate-only check could
not see); new mutant **M7** deletes that insertion and is KILLED by R3i while the unmutated patch stays GREEN.
`tests/test_resolve1_mutations.sh`: `SUMMARY cases=7 failed=0` (golden + M1, M2, M3, M5, M6, M7 — M4 retired: it named
no effect to remove). `tests/test_resolve1.sh` R1-R5 + R3o + R3i + R5b all PASS (N=1 run each of GOLD and the mutant
sweep; the golden-false run now covers R3o and R3i too).

2026-12-05: CON-661 fixed the loop back to the documented shape (the per-file `endsWith('.vue')` test was
reintroduced by the upstream 1.6.4 rework of this patch, so `vue_scan_2nd` measured 1 instead of 0 on every
resolve — R5 caught it and M6 now pins it). `tests/test_resolve1.sh` R1-R5 5/5 PASS and the full case set PASS;
`tests/test_resolve1_mutations.sh` covers M1-M6, each required red and killed (M6 is the loop-guard regression).

2026-09-26: `tests/test_resolve1.sh` 7/7 PASS with a scratch `TMPDIR`; the real runner cache directory listing was unchanged
(`1.6.0-fkidx1`, `1.6.0-fkidx1-resolve1`, `1.6.0-mcpro1`). `tests/test_resolve1_mutations.sh`: SUMMARY cases=6 failed=0 (golden plus 5 mutants, each
required red and killed).
