# test_lumen_mcp_writer_wait.sh — hermetic writer/wait tests for the Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Fixtures](#fixtures)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Hermetic tests of how `scripts/lumen/lumen_mcp.sh` decides that a Lumen writer is running (Lumen's
own advisory flock, read from `/proc/locks`), the bounded wait, the one-line stderr notice, stdout
purity, numeric validation, signal handling and the bypass. No real Lumen index, no embedder and no
network are used; the real wrapper runs against the real `/proc`.

## Cases

| Case | Asserts |
| --- | --- |
| W01 | no writer: serves at once, stderr empty, stdout exactly the server output (positive control) |
| W02 | a lumen-named process `lumen index <root>` holding no lock, and a python3 carrier quoting the same words, are not writers (control needle: exe and argv are what they claim) |
| W03 | an unlocked (stale) project lock file is not a writer |
| W04 | an exclusive holder of the project lock that outlives `WAIT=3`: waits 3 s or more, serves, one `WARNING` line naming its pid |
| W05 | an exclusive holder that releases inside the wait: one `finished` line, no warning |
| W06 | `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1`: serves at once with one notice |
| W07 | `WAIT` values `abc -1 1.5 " 3" "3 " 08 010 007 00 <20 digits> 3601` and `POLL` values `0 abc 01 61 <20 digits>` exit 2; `WAIT` `0 "" 3600 10` and `POLL` `1 60` are accepted |
| W08 | a shared holder of the project lock is not a writer |
| W09 | an exclusive holder of another project's lock in the same collection is not a writer |
| W10 | an exclusive holder of the collection lock of this project's collection (`lumen clean`) is a writer |
| W11 | an exclusive holder of the collection lock of an unrelated collection is not a writer |
| W12 | an exclusive holder of this project's lock in a second collection is a writer |
| W13 | a shared holder plus a blocked exclusive waiter (`->` line) is not a writer (control needle: the waiter line is in `/proc/locks`) |
| W14 | with a writer present, stdout is exactly the server output |
| W15 | `--dry-run` JSON reports `writer_wait_s` 2 / `writer_poll_s` 1 by default and honours overrides |
| W16 | `WAIT=2 POLL=5`: the last sleep is clamped, served in under 4 s |
| W17 | SIGTERM during the wait leaves no orphan child (control needle: the waiting wrapper has a child) |
| W18 | the default wait with a never-ending writer is served under a 5 s client timeout |
| W19 | the wrapper has no `die 5` path |
| W20 | a lock named after a registered symlink spelling of the root is a writer |
| W21 | the lock table cannot be read at the first scan: served at once, one "cannot read" line, `--dry-run` writer `unknown` |
| W22 | the lock table becomes unreadable during the wait: served before the wait ends, one "then could not read" line naming the holder pid |

## Fixtures

* Lock holders are python3 processes calling `flock(2)` on the exact file names Lumen v0.0.42 uses.
  Every holder case first checks, as a control needle, that `/proc/locks` shows that file with the
  expected mode and pid.
* The registry is a SQLite `projects` table in three scratch collections (`c1` holds the project, a
  second project and a symlink spelling; `c2` and `c3` do not hold the project).
* The served "lumen" is a copy of bash named `lumen` that runs the file `stdio` in the project root.

These are logic tests of the wrapper with fixture processes. They are not live evidence about the
real Lumen indexer (§11.4.289(C)).

## Prerequisites

bash, python3 (stdlib), coreutils, procps (`pkill -P`, `pgrep -P`), a Linux `/proc`.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
WRAP=/path/to/mutated/lumen_mcp.sh bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
```

Output: one `Wnn PASS|FAIL` line per case, then `cases=N failed=M`; exit 0 only when all pass.
Runtime about 40 s. Everything is written under one `mktemp -d` directory (honours `TMPDIR`),
removed on exit. Every fixture process is a direct child of the suite and is killed by its exact
pid (validated `> 1`); the one fixture with a child (W02) has that child killed by parent pid
(`pkill -P`). `HOME` is never set.

## Edge cases

* Timing assertions are coarse, whole seconds from bash `SECONDS`.
* The unreadable-lock-table branches (writer state `unknown`) are reached through the wrapper's
  test seam `LUMEN_MCP_PROC_LOCKS`: W21 points it at a missing path; W22 points it at a symlink to
  `/proc/locks` that a fixture removes 1.5 s into the wait.
* Every `--dry-run` call is bounded by `timeout $DRY_T` (20 s). `--dry-run` runs the real wait, so
  without the bound a writer that never ends plus an accepted large WAIT (W07 accepts `3600`) would
  wait that long. This unbounded wait was found when mutant M12 ran past a 900 s timeout.
* Another collection (for example another profile's) that holds a lock named after this project is
  counted as a writer, whether or not it registers the project. W12 pins this conservative choice;
  it can give a false positive and is documented in the wrapper guide.
* The lock-key device format (`%02x:%02x:<inode>`) is only distinguished from a decimal one when the
  scratch filesystem's device minor is 10 or more; the mutation run is done with `TMPDIR` on such a
  filesystem (see the mutation guide).

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test; guide `docs/scripts/lumen_mcp.md`.
* `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` — paired mutation run.
* `scripts/lumen/tests/test_lumen_mcp.sh` — resolution and refusal tests against a real index.

## Last verified

2026-12-08 (round 2) — `cases=20 failed=0`, three runs with identical normalised output. The same
suite against the round-1 wrapper (commit `5bcc9623`): see the round-2 commit message.
