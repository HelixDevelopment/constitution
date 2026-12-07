# test_custody_sweep_stash_patch_r22_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

CON-146 regression guard for `orchestration/custody_sweep.py`: the **stash patch** — both the inventory hash and the
`verify-proposal` live hash — must be derived with

```text
git diff <CANONICAL_PATCH_OPTS> <ref>^1 <ref>
```

and **never** with `git stash show -p`. Every `diff --git` header (each side bare or C-quoted, carrying the `a/` `b/`
prefixes) is checked, and a patch with **one bad header** is reported as **UNMEASURED** — never hashed — naming the
real cause. CON-157 covers the display-only file list: both paths of a rename, plus C-quoted, spaced and non-ASCII
paths.

The forensic reason is specific and worth keeping verbatim in mind: measured on **git 2.53.0**,
`git stash show -p --src-prefix=a/ --dst-prefix=b/` printed `diff --git f sf` and `diff --git f |f` — **different on
every run** — so every stash `land` was **REFUSED as a stale backup** (r11 B2, r13 G7, r15 G3 all RED on that host).
A host-dependent git bug was manufacturing false refusals in three earlier rounds that could not see the cause.

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- **`fastcycle-timeout-s: 1200`** is declared — the matrix and CLI axes mean a full run takes about seven minutes
  (the header states "Run time is about 7 minutes"), so the default 240 s budget would kill it.
- PATH shims for `git` (`stashshow` mangling `git stash show` headers to model the 2.53.0 bug; `diffpos` rewriting or
  failing one chosen `diff --git` header) — these are what make the result identical on **any** git version rather
  than only on a buggy one.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh
```

No flags and no documented environment variables; the suite sets its own `TMPDIR` so its scratch stays inside its
own temp root.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed: `=== stash patch regression guard (CON-146): pass=N fail=0 ===` and the last line is the summary. |
| `1` | Any `notok`, including the whole-run hygiene check below. |

Points a caller should know:

- The file's terminal statement is `[ "$fail" = 0 ]`, so the exit status is that test's result — the
  `=== stash patch regression guard (CON-146): pass=… fail=… ===` line above it is the summary.
- **`check TD` is a whole-run hygiene assertion with its own exit consequence**: "TD: nothing this run started is
  left in its TMPDIR (F2, whole-run check)". Round 5's F2 finding was that the matrix repositories were made by
  `mkdtemp` under `$TMPDIR` and **never removed** — measured at **35 directories, 168 MB per run**. The suite now
  runs with its own `TMPDIR` and `TD` fails when anything is left there. A green run therefore asserts disk hygiene,
  not only correctness.
- A mutation that only breaks an anchor is reported as an **anchor failure, never as caught** — the same
  no-vacuous-kill rule as the other mutation harnesses, and the reason a drifted anchor cannot be mistaken for a
  kill.
- The tool-side outcomes are `UNMEASURED` with a named cause, not numeric codes; a status-only reading loses which
  header position or quoting shape failed.

## Internal behaviour

- Real throwaway repositories plus the real tool's `inventory` and `verify-proposal` CLIs. `diffpos` rewrites **one
  chosen** header (or all, or makes the diff fail) so a partial implementation cannot pass by luck — the CON-146
  review round 2 finding **R2-F1-A** states the principle: "a fixture on which a partial implementation gives the
  same answer as the correct one proves nothing".
- **Fixture axes**: header POSITION (first, middle, last of a three-header stash); garble QUOTING (bare `f xf`,
  quoted with no prefixes `"f" "xf"`); git diff FAILURE (with cause text); a correct MIXED-quoting header (bare `a/`
  side, quoted `b/` side); and file-list SHAPES (rename, spaces, `x b/y.txt`, quotes, non-ASCII, binary, mode change,
  delete, add).
- **Round 4 turned the hand-picked fixtures into a matrix** (review round 3, class recurrence #3 — hand-picked
  fixtures let partial implementations through): check **MX** crosses header count 1..7 × both section orders ×
  three git configs × every header position × garbled `a` half / `b` half / both halves / bare / quoted, over section
  types text, binary, new, empty-new, deleted, mode-only, rename, copy and non-UTF-8 name. **The expected header
  count and file list are taken from git's own `diff -z --name-status`, never from the tool** — that independence is
  what keeps the oracle honest.
- **CLI axes**: `XS` (one half of one header), `XC` (each header of five), `XB`/`XB1` (after / at a binary section),
  `XM` (deleted, new, mode-only), `XG` (header-like body lines, a CR), `XQ` (`core.quotePath=false`, Latin-1 name).
- **Reviewer mutants** `NM1..NM13` (header tripwire) and `FL1/3..10` (file list) run as self-tests, each against the
  named checks — so the matrix itself is validated, not just the tool.

## Edge cases

- **Seven minutes of wall clock** and a large matrix; the 1200 s annotation is load-bearing, and a runner that
  ignores it reports a timeout as a failure.
- **`TMPDIR` ownership is an assertion.** A caller that pre-populates the suite's `TMPDIR` semantics, or runs two
  copies concurrently, can fail `TD` for reasons that are not the tool's.
- The PATH shims deliberately model **one** git version's bug; a future `git` that mangles headers differently is not
  covered by `stashshow`, and the header does not claim it is.
- **Not covered:** `stash_index_unpatched()`'s three-valued answer (CON-160, r23) and any non-stash custody path.
- Producer ≠ verifier is structurally present: the oracle reads `git diff -z --name-status`, a separate git
  invocation from the one producing the patch.

## Related scripts

- `test_custody_sweep_stash_index_unpatched_r23_regression.sh` — the CON-160 sequel pinning
  `stash_index_unpatched()`'s `True`/`False`/`None` returns; the r22 test's `EP2V` only checks that the refusal
  message names the index content, which is why r23 exists.
- `test_custody_sweep_r11_regression.sh`, `_r13_`, `_r15_` — the three suites that were RED on the buggy host for a
  reason they could not see (r11 B2, r13 G7, r15 G3).
- `orchestration/custody_sweep.py` — `CANONICAL_PATCH_OPTS`, the documented canonical option set both this file and
  the operator contract follow.
