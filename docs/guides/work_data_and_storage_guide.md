# Work-data root and storage floor — task guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T12:00:00Z (revision 2: the section "Task: give a test its scratch directory" records the declare-or-BLIND rule of `scripts/lib/scratch_root.sh`); 2026-12-05T01:04:07Z |
| Status | active; the two libraries are proven by their own tests and by `CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET`, and BOTH have no production caller in this repository — read "Wire it into your entry point" before you rely on either |
| Status summary | Task-oriented guide for `scripts/lib/helix_work_dir.sh` (§12.9 work-data root) and `scripts/lib/storage_budget.sh` (§12.9 free-space floor, scratch byte budget, no-clone-in-scratch), plus the `disk_tripwire.sh` watcher that guards a writer at run time. Every command below was executed on 2026-12-05; the outputs shown are the real ones. |
| Authority | `scripts/lib/helix_work_dir.sh`, `scripts/lib/storage_budget.sh`, `scripts/codegraph/disk_tripwire.sh`, `scripts/gates/cm_storage_floor_and_scratch_budget.sh`, `Constitution.md` §12.9 (and §12.6, §12.11, §12.12 as the sibling axes), operator decision D17. No new anchor and no new CM-* token. |
| Scope | Universal (§11.4.17, §11.4.35): the floor, the byte budget and the work root are consumer DATA; nothing here names a project path, a user name or a vendor volume. |
| Issues | Two recorded gaps, both in "Wire it into your entry point": no production caller, and no consumer declares a floor. One recorded defect in `helix_work_report` ("The provenance report cannot report provenance"). |

## Table of contents

- [What this exists for](#what-this-exists-for)
- [Task: put large work data somewhere sane](#task-put-large-work-data-somewhere-sane)
  - [Recorded defect: the provenance report cannot report provenance](#recorded-defect-the-provenance-report-cannot-report-provenance)
- [Task: refuse a build before it fills the disk](#task-refuse-a-build-before-it-fills-the-disk)
- [Task: read the exit codes without fooling yourself](#task-read-the-exit-codes-without-fooling-yourself)
- [Task: budget one scratch area, and catch a clone in it](#task-budget-one-scratch-area-and-catch-a-clone-in-it)
- [Task: give a test its scratch directory](#task-give-a-test-its-scratch-directory)
- [Task: guard a writer that is already running](#task-guard-a-writer-that-is-already-running)
- [Task: prove the mechanism still refuses](#task-prove-the-mechanism-still-refuses)
- [Wire it into your entry point — two gaps you must close in your project](#wire-it-into-your-entry-point-two-gaps-you-must-close-in-your-project)
- [Honest boundaries (§11.4.6)](#honest-boundaries-1146)


Reference (manual class): [`../scripts/helix_work_dir.md`](../scripts/helix_work_dir.md) and
[`../scripts/storage_budget.md`](../scripts/storage_budget.md) are the §11.4.18 reference documents for
the two libraries — function-by-function, with the declaration table. This guide is the task side of the
same pair. Real questions: [`../faq/work_data_and_storage_faq.md`](../faq/work_data_and_storage_faq.md).
The gate that proves the mechanism refuses:
[`../scripts/cm_storage_floor_and_scratch_budget.md`](../scripts/cm_storage_floor_and_scratch_budget.md).

## What this exists for

§12 bounds memory (§12.6), dynamic build parallelism (§12.11) and thread headroom (§12.12). §12.9 adds the
fourth host-exhaustion axis — **disk** — after the 2026-12-03 incident in which the host root filesystem
reached 100% because agent scratch, logs, evidence and temp directories defaulted to `/` (D17). Two
libraries and one watcher exist for that axis:

| Piece | What it decides | When it runs |
| --- | --- | --- |
| `scripts/lib/helix_work_dir.sh` | WHERE large disposable work data goes | when a script asks for a work root |
| `scripts/lib/storage_budget.sh` | WHETHER a write may start (free-space floor, scratch byte budget, no clone in scratch) | **before** the write, by whoever calls it |
| `scripts/codegraph/disk_tripwire.sh` | pauses a writer that is already running and eating the volume | continuously, while that writer runs |

The split is deliberate: `storage_budget.sh` is a pre-flight seam, not a watcher, and it does not
duplicate `disk_tripwire.sh`. Read the two sections below in that order — decide where, then prove there is
room.

## Task: put large work data somewhere sane

```bash
cd /path/to/project
. scripts/lib/helix_work_dir.sh          # or: . "$(dirname "$0")/lib/helix_work_dir.sh"

helix_work_dir                            # prints the resolved absolute root, creating it 0700
helix_work_subdir evidence                # <root>/evidence         (created 0700)
helix_tmp_dir build                       # a fresh per-run dir     (created under <root>/tmp)
helix_work_report                         # resolution provenance (see the defect below)
```

Live on 2026-12-05 from a checkout under `/home/.../claude-tmp/...`:

```text
$ . scripts/lib/helix_work_dir.sh && helix_work_dir
/home/<user>/.cache/claude-tmp/<session>/constitution/.helix/work
$ helix_work_subdir evidence_smoke
/home/<user>/.cache/claude-tmp/<session>/constitution/.helix/work/evidence_smoke
```

Resolution order (first usable candidate wins; every step is recorded in `HELIX_WORK_TRIED`):

| # | Candidate | Notes |
| --- | --- | --- |
| 1 | `$HELIX_WORK_DIR` | explicit operator/project override; must be absolute and writable |
| 2 | `$HELIX_WORK_DIR_FILE` | first non-empty line of that file |
| 3 | `<project>/.helix/work` | project-local, git-ignored by convention |
| 4 | `/mnt/DATA7TB/helix-work` | the host's large volume from D17, when it exists |
| 5 | `/mnt/DATA1TB/helix-work` | second large volume, when it exists |
| 6 | `$TMPDIR` | whatever the caller's `TMPDIR` says, if writable |
| 7 | `<project>/.helix/work` | last resort, same filesystem as the project |

Steps 4 and 5 are the reference host's volume names — they are this repository's DATA, not a universal
claim. In a project on a different host, set `HELIX_WORK_DIR` (step 1) or a pointer file (step 2) rather
than editing the library (§11.4.28 decoupling).

`helix_tmp_dir` installs the cleanup traps once (`EXIT INT TERM HUP`) and `helix_tmp_cleanup` removes only
paths that still look like `<root>/tmp/*`, so a caller's own trap installed afterwards is not clobbered
and a mistyped variable cannot widen the removal (§11.4.287).

### Recorded defect: the provenance report cannot report provenance

`helix_work_report` prints `source : unknown` and an empty `tried` list on a fresh shell:

```text
$ helix_work_report
resolved : /home/<user>/.../constitution/.helix/work
source   : unknown
tried    :
  -
```

`helix_work_report` obtains the path through `$( helix_work_dir )`; the command substitution runs in a
subshell, so `HELIX_WORK_SOURCE` and `HELIX_WORK_TRIED` — set inside `helix_work_dir` — never reach the
caller. The path is right; the provenance that §11.4.6 wants beside it is lost. Until the library is fixed,
read provenance with `HELIX_WORK_VERBOSE=1`, which prints the per-candidate lines on stderr as they are
tried. This is recorded, not documented-as-intended: the report is supposed to name the step that won.

## Task: refuse a build before it fills the disk

The library invents no threshold. You declare one (§11.4.35), then call the single seam:

```bash
. scripts/lib/storage_budget.sh

# declare: absolute floor wins; otherwise a percentage of the MEASURED volume total
export STORAGE_FLOOR_MIN_BYTES=21474836480        # 20 GiB free required
#   or: export STORAGE_FLOOR_PCT=5                # 5% of the volume, integer 1..99
export STORAGE_SCRATCH_MAX_BYTES=107374182400     # 100 GiB per scratch area

storage_preflight /var/lib/build "$PWD/.helix/work/scratch" "$STORAGE_SCRATCH_MAX_BYTES"
```

Measured on 2026-12-05 with a hypothetical floor of 1024 bytes, and with an unsatisfiable one:

```text
$ STORAGE_FLOOR_MIN_BYTES=1024 bash -c '. scripts/lib/storage_budget.sh; storage_preflight /'
volume        = /
free_bytes    = 398184648704
floor_bytes   = 1024
result        = OK
$ echo $?
0

$ STORAGE_FLOOR_MIN_BYTES=99999999999999999 bash -c '. scripts/lib/storage_budget.sh; storage_preflight /'
volume        = /
free_bytes    = 398184710144
floor_bytes   = 99999999999999999
storage_budget: free-space floor VIOLATED for '/': free=398184710144 bytes, floor=99999999999999999 bytes
result        = VIOLATED-FLOOR
$ echo $?
1
```

The `key = value` block is the captured evidence that the check ran and what it measured (§11.4.6): it
carries `volume`, `free_bytes`, `floor_bytes`, and — when you passed a scratch area — `scratch`,
`scratch_bytes`, `budget_bytes`, `clone_paths`, then `result = OK | VIOLATED-FLOOR | VIOLATED-BUDGET |
VIOLATED-CLONE`. Keep it in the build log; a PASS without that block is a claim, not a measurement.

## Task: read the exit codes without fooling yourself

The exit-code contract is stable — callers may rely on the numbers:

| Code | Name | Meaning | May a caller treat it as satisfied? |
| --- | --- | --- | --- |
| 0 | `STORAGE_OK` | the requirement is satisfied | yes |
| 1 | `STORAGE_FAIL` | the requirement is VIOLATED (floor short, budget over, clone found) | no |
| 2 | `STORAGE_USAGE` | usage or configuration error (missing argument, no floor declared, bad integer, `PCT` out of 1..99) | no — fix the declaration |
| 3 | `STORAGE_UNKNOWN` | **cannot determine**: no existing ancestor to measure, `df`/`du` failed, `du` saw only part of the tree, the clone scan could not complete | no — a caller that cannot measure MUST refuse (§11.4.201(4)) |

Folding 3 into 0 is the FALSE-NULL bluff the contract exists to prevent: an unmeasurable volume and a
comfortably empty one produce the same quiet silence. Two places where that is enforced in code rather
than promised:

- `storage_dir_bytes` captures `du`'s own status (`raw="$( du ... )"; rc=$?`) because a
  `du | awk | tr` pipeline reports `tr`'s status. A partial `du` therefore returns 3 instead of a
  too-small integer.
- `storage_check_no_clone` captures `find`'s status; a scan that could not complete returns 3, because
  "could not look" is not "clean".

## Task: budget one scratch area, and catch a clone in it

```bash
# over/under budget
storage_check_budget "$SCRATCH" 10737418240 || echo "over budget or unmeasurable: rc=$?"

# no full clone and no git worktree inside disposable scratch
storage_check_no_clone "$SCRATCH"                  # scans to $STORAGE_SCRATCH_SCAN_DEPTH (default 2)
storage_check_no_clone "$SCRATCH" "$SCRATCH/a" "$SCRATCH/b"   # or judge named paths only
```

A clone carries a `.git` **directory**; a `git worktree` carries a `.git` **file**. Both count, because
both are a whole repository inside a disposable area. Offending paths are printed on stdout so the refusal
is actionable, and the reason goes to stderr.

Bare queries print one integer and nothing else on stdout, which makes them safe to capture:

```bash
free=$(storage_free_bytes /var/lib/build) || exit $?      # bytes, or 3
used=$(storage_dir_bytes "$SCRATCH")      || exit $?      # bytes, or 3; an absent dir is 0 (a fact, not a miss)
floor=$(storage_floor_bytes /var/lib/build)               # the declared floor; 2 when you declared none
```

## Task: give a test its scratch directory

Tests and runners do not choose their own scratch location; they ask `scripts/lib/scratch_root.sh` (Python: `scripts/lib/scratch_root.py`).
Reference: [`../scripts/scratch_root.md`](../scripts/scratch_root.md). The rule in one paragraph: a location that, after symlink
resolution, lies under `/tmp`, under the passwd home or inside the checkout is refused, with no fallback. The only exemption is a
location you DECLARE as the work-data location, and `/tmp` is never exempt. So on a host whose temp directory is under the home, you
must declare one, or the library stops with exit 2 (BLIND) and says what to set:

```bash
export HELIX_WORK_DIR=/path/on/a/big/volume      # or HELIX_WORK_DIR_FILE=<file whose first line is the path>, or HELIX_WORK_VOLUMES=a:b
export STORAGE_FLOOR_MIN_BYTES=21474836480       # already the committed default in config/scratch_work.conf
```

A checkout copy (a clone, a worktree) always goes to `<work>/copies` and never to TMPDIR (§12.9 rule 3). Under the full-suite runner
the three `HELIX_WORK_*` names are passed through to every unit by default (see the runner guide, "Isolation"); a unit that finds
nothing declared reports SKIP with reason `work_dir_undeclared` (exit 77), not FAIL.

## Task: guard a writer that is already running

The pre-flight seam cannot see a wildcard `du` growing mid-write. `disk_tripwire.sh` samples free space and
**pauses** the writer — reversibly — the moment the volume drops below a threshold:

```bash
scripts/codegraph/disk_tripwire.sh \
  --pid "$INDEX_PID" --dir "$DB_DIR" --min-gib 20 --interval 30 --log /var/log/tripwire.log
```

`--min-gib` is bounded to `[5,500]` and a non-integer or out-of-bound value exits 2; `--interval` must be a
positive integer. Pausing (`SIGSTOP`) is reversible: resume with `SIGCONT` once space is freed. Use the
tripwire for the writer, and `storage_preflight` before you start it — they are two layers of one rule, not
two opinions.

## Task: prove the mechanism still refuses

A library that exists and returns 0 for everything satisfies a presence check and enforces nothing
(§11.4.108 layer 3). The gate asserts the refusal, and its mutation test asserts the gate:

```bash
bash scripts/gates/cm_storage_floor_and_scratch_budget.sh            # PASS / FAIL, prints its rows
bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh   # paired §1.1 mutation
```

It checks: the §12.9 block exists in `Constitution.md` exactly once; the mechanism exists and parses; the
mechanism REFUSES an unsatisfiable floor with code 1 and ACCEPTS a satisfiable one; it REFUSES an
over-budget scratch area and ACCEPTS one within budget; and the percent floor it derives from the measured
total is asserted.

## Wire it into your entry point — two gaps you must close in your project

Neither gap is a documentation problem, and this guide does not describe them as intended behaviour.

1. **No production caller.** Measured 2026-12-05: the only files that source `storage_budget.sh` are the
   gate and its mutation test. No build, flash, index or scratch entry point in this repository calls
   `storage_preflight`, so in this repository §12.9's pre-flight seam never runs on a real write. A project
   adopting it calls it from its own build/deploy wrapper, before the first write.
2. **No consumer declares a floor.** `STORAGE_FLOOR_MIN_BYTES`, `STORAGE_FLOOR_PCT` and
   `STORAGE_SCRATCH_MAX_BYTES` appear in no `config/`, `.env.example` or `templates/` file here. Because the
   library refuses to invent a threshold, an undeclared project gets exit 2 (configuration error) — correct,
   and still "not enforced" until someone declares the numbers and calls the seam.

`helix_work_dir.sh` is in the same position at smaller scale: three files source it
(`scripts/lib/storage_budget.sh`, `scripts/testing/generate_summaries.sh`, `tests/lib/test_helix_work_dir.sh`).

## Honest boundaries (§11.4.6)

- The pre-flight measures and refuses **before** a write. It cannot stop a writer that is already past it;
  that is `disk_tripwire.sh`'s job, and the tripwire is a pause, not a quota.
- `df` reports the **filesystem** that holds the path, so a bind mount or an overlay answers for its
  underlying device. Measure the path your artifact will land on, not `/`.
- `du` is a point-in-time measurement of a tree that may be moving. A growing scratch area can pass a
  budget check and exceed it a minute later.
- The floor, the budget and the scan depth are consumer DATA. This repository ships no default value
  precisely so that a project cannot inherit a floor that says nothing about its own volumes.
- A PASS here proves there was room and no clone in scratch. It says nothing about whether the build
  succeeds, and nothing about the other three §12 axes.
