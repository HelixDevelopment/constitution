# test_custody_sweep_r11_regression.sh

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

T140 Round 11 regression guard for `orchestration/custody_sweep.py` — findings **B1** (data safety: destructive
verdicts on backups that cannot restore the work), **B2** (no real test reached the safety checks at all) and
**I6** (a single non-UTF-8 byte crashed `inventory`).

B2 is the finding that defines this file's method. Before round 11 the safety checks were, in effect, untested:
the suite could be green while every refusal path was dead code. So the file's whole construction is built around
*reaching* the checks:

> Every case builds REAL, throwaway git repositories under a temp dir (never this project's own repo, worktrees or
> stashes), creates the backup INDEPENDENTLY with plain git using the documented canonical option set
> (`CANONICAL_PATCH_OPTS` in `custody_sweep.py`'s docstring — the contract an operator follows), and runs the REAL
> tool's `verify-proposal` with **ABSOLUTE** backup paths, so every case genuinely reaches the check it names.

And the round-10 reviewer's finding is recorded as the reason for the REFUSED-side assertion:

> the old golden-bad fixture was refused for an **unrelated reason** (a path that does not exist on this host),
> proving nothing about the hash comparison.

That is the canonical mutation-testing trap: a red for the wrong reason. Hence — "the REFUSED cases assert the
verdict DETAIL names the intended check".

## Prerequisites

- `bash`, real `git`, `python3`, `mktemp`.
- The tool at `orchestration/custody_sweep.py`, and the canonical option set taken from its own docstring rather
  than guessed.
- **Writable temp space for several small throwaway repositories**, plus `git apply` usable on a fresh checkout of
  `HEAD` for the restorability proof.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r11_regression.sh
```

No flags, no documented environment variables. Every path passed to the tool is absolute, which is a deliberate
property of the fixtures (a relative path would let a case pass without reaching the hash comparison).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R11 REGRESSION GUARD (custody_sweep.py): … every case and proven load-bearing by a paired mutation. ===` |
| `1` | `=== R11 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

What a caller must understand about this file's statuses:

- Only `0`/`1` are emitted. The **tool** verdict vocabulary is `ALLOWED` / `REFUSED`, and the assertion is on the
  verdict's **detail text naming the intended check**, not on a numeric code. A status-only reading of a run tells
  you nothing about which check fired; only the emitted documents do.
- The paired mutations mean a `1` can mean either "the tool is wrong" or "a guard-viability mutant failed to give
  the wrong answer" — i.e. the check has become decorative. Both are failures; the `NOT ok` text distinguishes
  them.

## Internal behaviour

- **The backup is created by plain `git` using the canonical option set**, independently of the tool. That is the
  oracle's independence: if the tool generated the backup with its own options, verifying that backup would test
  nothing but self-consistency.
- `REFUSED` cases assert the detail names the intended check (`CANONICAL_PATCH_OPTS`, hash comparison, etc.) —
  the direct fix for the round-10 wrong-reason refusal.
- `ALLOWED` cases additionally prove **RESTORABILITY**, which is the property B1 was really about: the backup is
  applied with `git apply` onto a fresh checkout of `HEAD` and the result is **byte-compared against the live
  files**. "ALLOWED" must mean "this backup can bring the work back", not merely "the hash matched".
- **Guard viability**: each safety check is deleted or weakened in a throwaway copy of the tool and the *same* case
  is re-run — the mutant must give the wrong answer where the real tool gives the right one.
- `I6` (a non-UTF-8 byte crashing `inventory`) is exercised on a real repository containing such a byte, so the
  crash class is reproduced rather than described.

## Edge cases

- **Restorability proof depends on `git apply` succeeding in a fresh checkout**, which is exactly the operator's
  recovery path — so a case failing here is a genuine data-safety failure, not a test artifact. It also means a
  host whose `git` lacks the canonical options fails loudly.
- The byte-compare is against **live files**, so a case that modifies the checkout between backup and verify would
  fail for a legitimate reason; the suite builds each repository throwaway to avoid that.
- **Not covered:** the round-12 positive restorability oracle's exotic shapes (assume-unchanged, skip-worktree,
  lossy clean filters) — those are `test_custody_sweep_r13_regression.sh`'s subject, and this file's oracle is the
  plain byte-compare that r13 then had to strengthen.
- Nothing here exercises the stash-patch derivation (CON-146/r22), so a header-mangling git version can still make
  stash `land` refusals look like this file's subject.

## Related scripts

- `test_custody_sweep_r13_regression.sh` — replaces this round's plain byte-compare oracle with a positive
  restorability oracle covering the round-12 bypass classes.
- `test_custody_sweep_r6_regression.sh` … `r9` — the crash/coverage rounds that preceded the data-safety rounds.
- `test_custody_sweep_stash_patch_r22_regression.sh` — the CON-146 guard for `git stash show -p` header mangling,
  which produced exactly the "refused as a stale backup" symptom this file's REFUSED assertions are about
  (r11 B2 is named as one of its RED hosts).
