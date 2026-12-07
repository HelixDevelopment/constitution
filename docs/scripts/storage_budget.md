# storage_budget.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T15:40:17Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Arguments and environment](#arguments-and-environment)
- [Exit-code contract](#exit-code-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Tests](#tests)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `constitution/scripts/lib/storage_budget.sh` (384 lines). Companion to
`Constitution.md` §12.9 (free-space floor, scratch byte budget, no clones in
scratch, one wait). Every statement below cites
`storage_budget.sh:<line>` or the test that proves it.

## Overview

§12 bounds four independent exhaustion axes. §12.6 bounds memory, §12.11 bounds
build parallelism across the container boundary, §12.12 bounds
threads/processes — and §12.9 bounds **disk**. Before this library, nothing in
the §12 family measured free space before writing; the 2026-12-03 incident (the
host root filesystem at 100%, 893 MB free, because agent scratch defaulted to
`/`) was discovered mid-write, after the damage.

`storage_budget.sh` is the **pre-flight seam**, not a watcher. It measures free
space, scratch usage and clone presence and *refuses before the write starts*
(header, lines 17–20). A long-running writer is guarded at run time by the
existing pause-on-low-space watcher `scripts/codegraph/disk_tripwire.sh`, which
this library composes with and neither duplicates nor replaces (lines 17–20,
71; `docs/scripts/disk_tripwire.md`).

It is a *library*, not a command: source it and call the functions.

## Prerequisites

- `bash` ≥ 4.
- `df` (GNU coreutils preferred for exact bytes, POSIX `-Pk` accepted) and `du`
  (lines 115–128, 160–206), plus `find` for the clone scan (line 305).
- **A declared floor.** The library invents no threshold: with neither
  `STORAGE_FLOOR_MIN_BYTES` nor `STORAGE_FLOOR_PCT` set, every floor check
  answers "configuration error" (lines 208–231, diagnostic at line 228).
- Nothing is created, written or deleted by this library — every check is
  read-only (header, "Side-effects", line 67).

## Usage examples

```sh
. "<repo>/scripts/lib/storage_budget.sh"

# The consuming project declares its own numbers (§11.4.35) — never the library.
export STORAGE_FLOOR_MIN_BYTES=21474836480       # 20 GiB free before writing
export STORAGE_SCRATCH_MAX_BYTES=107374182400    # 100 GiB per scratch area

# The single seam a build/export calls BEFORE it writes:
storage_preflight /var/lib/build "$PWD/.work/scratch" "$STORAGE_SCRATCH_MAX_BYTES"
case $? in
    0) : ;;                                     # satisfied -> proceed
    1) echo "refusing to write: storage floor or budget violated" >&2; exit 1 ;;
    2) echo "storage pre-flight misconfigured" >&2; exit 1 ;;
    3) echo "cannot measure storage: refusing (never assume enough)" >&2; exit 1 ;;
esac

# Individual checks
storage_check_floor /var/lib/build              # floor only
storage_check_budget "$SCRATCH" 10737418240     # budget only
storage_check_no_clone "$SCRATCH"               # no clone/worktree in scratch
storage_check_no_clone "$SCRATCH" "$CANDIDATE"  # judge one explicit path

# Queries (one integer on stdout, nothing else)
storage_free_bytes /var/lib/build               # free bytes of that volume
storage_volume_total_bytes /var/lib/build       # total bytes of that volume
storage_dir_bytes  "$SCRATCH"                   # bytes used by the scratch area
storage_floor_bytes /var/lib/build              # the resolved floor in bytes

# A percent floor is derived from the volume total MEASURED on this host:
STORAGE_FLOOR_PCT=5 storage_floor_bytes /var/lib/build
```

A `storage_preflight` run prints a report on stdout — the captured evidence
§11.4.6 requires that the check ran and on what numbers:

```text
volume        = /var/lib/build
free_bytes    = 471332007936
floor_bytes   = 21474836480
scratch       = /home/x/.work/scratch
scratch_bytes = 2101248
budget_bytes  = 107374182400
result        = OK
```

## Arguments and environment

| Name | Kind | Meaning |
| --- | --- | --- |
| `STORAGE_FLOOR_MIN_BYTES` | env, consumer DATA | Absolute free-space floor in bytes. Wins when set (lines 208–213). |
| `STORAGE_FLOOR_PCT` | env, consumer DATA | Floor as an integer percentage, 1..99, of the volume total measured on this host. Used only when the byte floor is unset (lines 214–226). `0` declares no floor and `100` is unsatisfiable, so both are configuration errors (line 219). |
| `STORAGE_SCRATCH_SCAN_DEPTH` | env, consumer DATA | `storage_check_no_clone` scan depth under a scratch root; default `2` (line 286). Must be a non-negative integer (line 288). |
| `STORAGE_SCRATCH_MAX_BYTES` | env, consumer DATA | Optional default budget for `storage_preflight` when no third argument is given (line 344). |
| `STORAGE_VERBOSE=1` | env | Per-check explanatory lines on stderr (line 88). |
| *path* arguments | call site | The volume, the scratch area and the budget arrive as arguments. There is no hardcoded path, no home directory and no project name anywhere in the library (§11.4.28 / §11.4.177). |

## Exit-code contract

Stable; callers MAY rely on the numbers (header, lines 53–66; the constants are
defined at lines 82–85 and the "treat 2 and 3 as not satisfied" rule is line 64):

| Code | Name | Meaning |
| --- | --- | --- |
| `0` | `STORAGE_OK` | requirement satisfied |
| `1` | `STORAGE_FAIL` | requirement **violated** — floor short, budget over, or a clone/worktree in scratch |
| `2` | `STORAGE_USAGE` | usage / configuration error — missing argument, no floor declared, non-integer or out-of-range value |
| `3` | `STORAGE_UNKNOWN` | **cannot determine** — no measurable volume, `df`/`du` failed, `du` saw only **part** of the tree, or the clone scan could not complete |

A caller MUST treat `2` and `3` as "not satisfied". Collapsing `3` into `0`, or
downgrading a violation to a warning, is the §11.4.201 FALSE-NULL bluff the
contract exists to prevent.

## Edge cases

- **A path that does not exist yet** (the normal case for a build target) is
  measured at its nearest existing ancestor, symlink-resolved (lines 103–113,
  `pwd -P` at line 108). A path under a nonexistent top-level directory
  therefore resolves to the root volume — which is correct, because that is
  where the bytes would land.
- **Nothing up the chain exists**, or `df` fails → `3`, one diagnostic on
  stderr, nothing on stdout (lines 130–144, diagnostics at 134 and 138). Never a
  crash, never a `0`; test cases `T6` prove it with a `df` that exits non-zero.
- **A scratch directory that does not exist holds 0 bytes** → `0` usage and a
  satisfied budget (line 176). This is a fact, not a missing measurement;
  refusing here would be a §11.4.201(1) false positive.
- **A PARTIAL `du` is not a measurement.** `du` exits non-zero when it could not
  read part of the tree (a mode-000 subdirectory, a file that vanished mid-scan)
  and still prints an integer for what it did read. Taking stdout alone turned
  "could not measure 20 MiB of this scratch area" into "this scratch area is
  2 MiB", so a tree **5.5× over its budget read as within budget**. The exit
  status is therefore captured from `du` itself (line 181, in the GNU form and
  again in the `-sk` fallback at 194) and any non-zero status with output →
  `3`; `storage_check_budget` propagates it (lines 253–254). Test cases `T7b` (a fake
  `du` that prints a total and exits 1) and `T7c` (a real mode-000 subtree) prove
  it.
- **A single file** passed to `storage_dir_bytes` measures that file.
- **Three `df`/`du` dialects**: GNU `-B1 --output=…` gives exact bytes; POSIX
  `df -Pk` / `du -sk` (1024-byte blocks) is the fallback (lines 115–128,
  173–206). A value that is not a canonical non-negative integer is never
  accepted (lines 91–99). A non-zero status with **no** output means the GNU
  option form is unsupported (dialect fallback, line 194); a non-zero status
  **with** output is a partial measurement (refusal, line 181).
- **A percent floor** multiplies the *measured* total (line 225), so it adapts to
  the real volume instead of embedding a size assumption.
- **A clone is either shape**: a full clone carries a `.git` *directory*, a
  `git worktree` carries a `.git` *file*; both are refused (lines 267–273).
  The offending paths are printed on stdout so the refusal is actionable
  (line 294).
- **"Could not look" is not "clean".** A `find` that exits non-zero could not
  walk part of the tree, so its silence about the part it never saw proves
  nothing → `3`, never `0` (scan status captured at line 305, refused at 306).
  An explicit CANDIDATE that exists but cannot be inspected (not readable and
  searchable) is likewise `3` (lines 298–301). Test cases `T8b`, `T8c`, `T8d`
  prove both the failing-instrument and the real mode-000 shapes.
- **A missing scratch root holds no clone** → `0` (line 304).
- **A scratch root that IS the project checkout** is not a "clone in scratch" —
  the rule is about clones *inside* a scratch area, so pass the scratch area,
  not the repository.

## Internal behaviour

1. `storage_free_bytes` / `storage_volume_total_bytes` resolve the nearest
   existing ancestor, then read `avail` / `size` from `df` (lines 130–158).
2. `storage_dir_bytes` sums disk usage with `du -s --block-size=1`, falling back
   to `du -sk × 1024` only when the GNU form is unsupported (empty output), and
   returns `3` on any non-zero `du` status (lines 173–206).
3. `storage_floor_bytes` resolves the DECLARED floor: absolute bytes first
   (lines 208–213), else `total × pct / 100` from the measured total
   (lines 214–226), else a configuration error (line 228).
4. `storage_check_floor` compares `free < floor` (line 239) — a floor equal to
   free space is satisfied.
5. `storage_check_budget` compares `used > cap` (line 255) — usage exactly at the
   budget is satisfied — and propagates `3` from `storage_dir_bytes` (line 254).
6. `storage_check_no_clone` either judges the CANDIDATEs given, or scans the root
   for `.git` entries up to `STORAGE_SCRATCH_SCAN_DEPTH` and prints the directory
   of each (lines 285–325). A scan that could not complete, or a candidate that
   could not be inspected, yields `3`.
7. `storage_preflight` runs 3, then 4, then 5 and 6 when a scratch area is given,
   prints the `key = value` report and returns the first violated code
   (lines 331–385).

## Tests

`tests/lib/test_storage_budget.sh` — 65 assertions, run with
`bash tests/lib/test_storage_budget.sh`:

- the free-space oracle is an independent `df` read, not the library's own
  measurement (§11.4.245 oracle independence);
- `T2` a floor one byte over what the volume can free → `1`; `T3` a satisfied
  floor → `0`;
- `T4` the percent floor equals 5% of the *measured* total;
- `T5` six configuration errors → `2` (including "no floor declared", so a
  missing declaration can never be a silent default);
- `T6` missing directory, missing top-level directory, and a failing `df`
  → `3` with no stdout and no crash;
- `T7` budget over / under / exactly-at / non-integer / missing directory;
- `T7b` a `du` that prints a total and exits non-zero (the partial shape) → `3`,
  and `storage_check_budget` propagates it instead of reporting "within budget";
- `T7c` the real shape: a mode-000 subtree → `3`; readable again → the full
  total (2 MiB + 20 MiB) and `0`. Honest SKIP under euid 0, which ignores
  permissions;
- `T8` clean scratch, `.git` directory, `.git` file (worktree), explicit
  candidate;
- `T8b` a failing `find` (scan could not complete) → `3`, never `0`;
- `T8c` a real unreadable subtree → `3` (SKIP under euid 0);
- `T8d` an unreadable CANDIDATE → `3`, and an absent candidate → `0`;
- `T9` the four documented codes and their exported constants;
- `T10` the `storage_preflight` seam itself: satisfied, over-cap, violated
  floor, clone-in-scratch, and no-floor-declared.

Paired mutation (§1.1): replacing the whole library with a no-op that answers
`0` everywhere makes the suite fail (`RESULT: test_storage_budget pass=24
fail=41`, exit 1), so the assertions are load-bearing rather than decorative.

## Related scripts

- `scripts/lib/helix_work_dir.sh` — where work data SHOULD live so nothing large
  lands on `/`; §12.9 rule 3 names it as the sanctioned destination for an
  isolated checkout.
- `scripts/codegraph/disk_tripwire.sh` — the runtime watcher that SIGSTOPs a
  long-running writer when free space drops; the run-time complement of this
  pre-flight.
- `scripts/lib/safe_rm.sh` — the guarded removal helper for cleaning a scratch
  area up afterwards (§11.4.287).
- `Constitution.md` §12.9 / §12.6 / §12.11 / §12.12.

## Last verified

2026-12-04 — `bash -n scripts/lib/storage_budget.sh` clean;
`bash tests/lib/test_storage_budget.sh` → `RESULT: test_storage_budget
pass=65 fail=0`, exit 0; no-op mutation → `pass=24 fail=41`, exit 1; the same
suite run against the pre-fix library (partial `du` accepted, incomplete scan
folded into "clean") → `pass=56 fail=9`, exit 1.
