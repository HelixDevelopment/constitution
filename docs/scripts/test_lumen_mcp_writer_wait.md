# test_lumen_mcp_writer_wait.sh — hermetic writer/wait tests for the Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T08:40:15Z |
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
network are used. The wrapper under test is never changed and has no test switch: every case runs
it against the real `/proc/locks`, and the cases that need a particular lock table (unreadable,
lost, undecodable, a FIFO) or a particular filesystem (overlayfs, a fresh tmpfs) run the same
wrapper inside a `bwrap` mount namespace that puts a fixture file over `/proc/locks` or mounts that
filesystem over the data directory. Those cases are marked [bwrap].

## Cases

| Case | Asserts |
| --- | --- |
| W01 | no writer: serves at once, stderr empty, stdout exactly the server output (positive control) |
| W02 | a lumen-named process `lumen index <root>` holding no lock, and a python3 carrier quoting the same words, are not writers (control needle: exe and argv are what they claim) |
| W03 | an unlocked (stale) project lock file is not a writer |
| W04 | an exclusive holder of the project lock that outlives `WAIT=3`: the warning's own measured wait says `after 2s` or `after 3s` (the wrapper counts whole `SECONDS`, so WAIT−1 to WAIT); on a millisecond clock 2000–5499 ms (WAIT plus 2.5 s start-up slack under load, §11.4.248); one `WARNING` line naming its pid, no "matched by inode only" note (exact device:inode match), `--dry-run` writer `alive` |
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
| W17 | SIGTERM during the wait: exit status 143 and no orphan child (control needle: the waiting wrapper has a child) |
| W18 | the default wait with a never-ending writer is served under a 5 s client timeout |
| W19 | the wrapper has no `die 5` path |
| W20 | a lock named after a registered symlink spelling of the root is a writer |
| W21 | [bwrap: a mode-0000 file over `/proc/locks`] the lock table cannot be read at the first scan: served at once, exactly one line `writer check unknown: the lock table /proc/locks could not be read (PermissionError`, `--dry-run` writer `unknown` |
| W22 | [bwrap: the holder's real `/proc/locks` line, made unreadable 1.5 s into the wait] the lock table becomes unreadable during the wait: served before the wait ends, one "then the writer check failed ... (PermissionError" line naming the holder pid and the measured wait; the same table made unreadable again during `--dry-run` gives writer `unknown`, never `none` |
| W23 | SIGINT during the wait (started with SIGINT at its default disposition): exit status 130 and no orphan child |
| W24 | `WAIT=0` with a live writer: the warning says `after 0s (LUMEN_MCP_WRITER_WAIT=0)` (exact, the wrapper's own count); served within 2500 ms on a millisecond clock (start-up slack under load, §11.4.248) |
| W25 | the holder changes during the wait (a blocked waiter takes the lock when the first holder dies): the warning names the current holder, not the first (control needle: the waiter is the holder afterwards) |
| W26 | [bwrap: undecodable bytes over `/proc/locks`] the scan crashes (a decoding error, not an unreadable table): exactly one line `the lock scan itself failed (exit 1): scan crashed: UnicodeDecodeError`, no traceback, `--dry-run` writer `unknown`, served at once |
| W27 | a collection that registers the project only under its symlink spelling: its collection lock is a writer |
| W28 | `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true` does not bypass: it waits and warns |
| W29 | no environment variable changes which lock table is read: with a real holder, every variable name the wrapper itself uses (its locals), `LUMEN_LOCKS`, `LUMEN_LOCKS_PATH` and the former switches exported pointing at an empty file, the holder is still found and `--dry-run` says `alive`. Static census, class-wide, not a name list: every `$NAME` / `${NAME` the wrapper expands (comment lines excluded) is a documented input, a shell variable or one of its own locals; no `${!`, no `printenv`; the embedded Python contains no `environ` and no `getenv`; `LOCK_TABLE` is assigned once, to `/proc/locks` (control needles: planted shapes of reviewer mutants RV4-01 and RV4-02 are caught) |
| W30 | [bwrap: overlayfs over the data directory] a real holder on the overlay (device differs, inode equal): a writer, the warning says `matched by inode only`, `--dry-run` writer `alive` |
| W31 | [bwrap: overlayfs] the overlay holder releases inside the wait: one `finished and released` line with the inode-only label and the measured wait (1–5 s), `--dry-run` writer `finished` |
| W32 | [bwrap: overlayfs] bypass with an overlay holder: one notice with the inode-only label, `--dry-run` writer `bypass` |
| W33 | [bwrap: overlayfs] shared (READ) holders of the collection and the project locks on the overlay are not writers |
| W34 | [bwrap: overlayfs] an exclusive collection-lock holder (`lumen clean`) on the overlay is a writer, labelled inode only |
| W35 | [bwrap: a FIFO over `/proc/locks`] the wrapper never blocks: served in under 3 s with one `could not be read (OSError: lock table is not a regular file)` line, `--dry-run` writer `unknown` |
| W36 | modules planted in the client's launch directory (`hashlib.py`, `glob.py`, `sqlite3.py`, `json.py`) are not imported by any of the wrapper's three `python3` calls (registry read, lock scan, `--dry-run` JSON line), on a normal start and on `--dry-run` (control needle per module: a plain `python3 -` there does import it) |
| W37 | an existing but unreadable registry `index.db`: with no writer, one line `writer check unknown: no writer found, but a Lumen registry could not be read: <path>` and `--dry-run` writer `unknown`; a project-lock holder and a holder of that collection's `index.db.lock` are still writers (control needle: the file really fails to open as SQLite); the no-writer start is served within 2500 ms on a millisecond clock (the registry retries cost about 0.7 s, plus load slack, §11.4.248); with no lock file anywhere under the data directory still `unknown`; an `index.db` that is a dangling symlink is unreadable, not absent (`unknown`) |
| W38 | `--dry-run` JSON stays valid for a project path holding a double quote and a backslash: exactly the keys `ok project lumen data_home writer writer_wait_s writer_poll_s`, `project` equal to the path |
| W39 | an exact match under a collection path containing the text ` inode `: a writer, and no `matched by inode only` label (the label follows the match-kind field, not the path text) |
| W40 | [bwrap: a fresh tmpfs over a collection directory] an exact match on a device whose numbers differ in hex and decimal: a writer, no inode-only label (kills a decimal device key on any host) ; SKIP (never FAIL, §11.4.3) when the tmpfs device prints the same in hex and decimal |
| W41 | [bwrap: overlayfs] an inode-only exclusive holder together with an unreadable registry: still a writer (`alive`, labelled inode only), never `unknown` or `none` |
| W42 | [bwrap: two fixture lines over `/proc/locks`] an exact holder line followed by an inode-only holder line, `WAIT=0`: the notice is labelled `matched by inode only` (every holder line is looked at) |
| W43 | `--help` prints the whole header, from line 2 to the line before `set -uo pipefail` |
| W44 | [inotify fixture] the only registry of a root is torn on its first read (replaced by a valid registry as soon as it is opened): the root enumeration retries and serves, not exit 3 (control needle: watcher log `open1 renamed valid.stage`) |
| W45 | [inotify fixture] a registry valid for the root enumeration and torn on the lock scan's first read: the scan retries, writer `none`, no `unknown` line. The precondition is proven per attempt from the watcher's own event order (control needle: torn on open 1, valid on open 2, no `raced` line on opens 1–2; a `raced` open 3 is the scan's own retry reading the torn file once more and is only reported); an attempt whose open 2 beat the rename is not counted and the fixture is rebuilt, at most 3 attempts, then SKIP (§11.4.3) |

## Fixtures

* Lock holders are python3 processes calling `flock(2)` on the exact file names Lumen v0.0.42 uses.
  Every holder case first checks, as a control needle, that `/proc/locks` shows that file with the
  expected mode and pid.
* The registry is a SQLite `projects` table in scratch collections: `c1` holds the project, a
  second project and a symlink spelling; `c2` and `c3` do not hold the project; `c4` holds only the
  symlink spelling; `c5` holds a path with a double quote and a backslash; `c inode 6` holds the
  project under a directory name containing ` inode `; `c7-no-registry` has no `index.db` (normal);
  `ct` is an empty mount point for W40; W37 adds and removes a corrupt `c9` and a dangling-symlink
  `c8`; W44 and W45 use `c10` and `c11`.
* [bwrap] cases re-run this same script inside `bwrap --die-with-parent --dev-bind / /` plus the
  case's own mounts, in an inner mode (`__inner <function>`) that inherits the outer fixtures and
  prints exactly one verdict line, which the outer run re-emits. Before any of them a control needle
  checks that a file bound over `/proc/locks` reads back inside bwrap.
* W44 and W45 use an inotify fixture: a python3 watcher on the collection directory renames staged
  files over `index.db` on its first (and second) `IN_OPEN`. Measured: one immutable SQLite connect
  opens `index.db` once. This is an unprivileged fixture input, not a test switch in the wrapper.
  After each rename the watcher waits for the `IN_MOVED_TO` of `index.db` that its own rename queues;
  an `IN_OPEN` queued before it happened before the rename in kernel order, so that open did not see
  the swapped file, and the watcher logs it `openN raced`. This was added after the round-4 wrapper
  passed W45 in one run and failed it in another with the same watcher log: under load the watcher
  renamed after the scan had already opened the valid file.
* W45 also puts a `python3` shim first on the wrapper's PATH (a timing fixture). The first interpreter
  start (the root enumeration) runs at once. Every later start (the lock scan) waits until the watcher
  has seen its own rename in event order, up to 10 s, then execs the real interpreter with the same
  arguments. Measured before the shim: the two opens of the registry are 41 ms apart, and the watcher
  lost that race in 7 of 9 attempts at load 31. The shim changes only when the scan starts, not what
  runs.
* The served "lumen" is a copy of bash named `lumen` that runs the file `stdio` in the project root.

These are logic tests of the wrapper with fixture processes. They are not live evidence about the
real Lumen indexer (§11.4.289(C)).

## Prerequisites

bash 5 (`EPOCHREALTIME`), python3 (stdlib), coreutils with `env --default-signal` (8.31 or later), procps (`pkill -P`, `pgrep -P`), a Linux `/proc`, and `bwrap` (bubblewrap; measured with 0.11.1 on kernel 7.0.0-44) able to create an unprivileged mount namespace with overlay and tmpfs mounts. Without bwrap, or when its control needle fails, the [bwrap] cases SKIP with the reason, and a run with any SKIP exits 4, never 0.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
WRAP=/path/to/mutated/lumen_mcp.sh bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
```

Output: one `Wnn PASS|FAIL|SKIP` line per case, then `cases=N failed=M skipped=K`; exit 0 only when
all pass and none skipped, 1 when any failed, 4 when none failed but some skipped (a skip is never a
pass). Runtime about 90 seconds. Everything is written under one `mktemp -d` directory (honours `TMPDIR`),
removed on exit. Every fixture process is a direct child of the suite and is killed by its exact
pid (validated `> 1`); the one fixture with a child (W02) has that child killed by parent pid
(`pkill -P`). `HOME` is never set.

## Edge cases

* Most timing assertions are whole seconds from bash `SECONDS`; W04, W24, W29, W37 and W44 use a millisecond
  clock (`EPOCHREALTIME`). The wrapper's own wait uses `SECONDS`, so its wait is WAIT−1 to WAIT
  seconds; W24 (`WAIT=0`, `after 0s`) is the exact discriminator for an overrun of the bound.
* The wrapper has no test switch (removed in round 4, §11.4.289(F)). Fixture lock tables are bind
  mounts over `/proc/locks` inside bwrap (W21, W22, W26, W35); the overlay and tmpfs cases (W30–W34,
  W40) use the real `/proc/locks` inside bwrap with a real holder on the mounted filesystem. Measured
  facts these cases rest on (kernel probe in `docs/qa/lumen_mcp_writer_wait_r4/probe_kernel.out`):
  a bound mode-0000 file gives `PermissionError`; a bound FIFO opened `O_NONBLOCK` reads empty and is
  `S_ISFIFO`, while a blocking open hangs; a flock on an overlay file keeps the inode number but the
  device in `/proc/locks` differs from `stat()`; a tmpfs mounted in bwrap had device `00:8d`, which
  prints differently in hex and decimal.
* W23 starts the wrapper with `env --default-signal=INT`: a non-interactive shell starts background
  jobs with SIGINT ignored, and bash cannot trap a signal ignored on entry.
* W26 relies on Python decoding the lock table as UTF-8 (or ASCII); bytes 0xFF 0xFE fail both. A
  locale whose encoding accepts every byte (Latin-1) would make W26 read the table instead.
* Every `--dry-run` call is bounded by `timeout $DRY_T` (20 s). `--dry-run` runs the real wait, so
  without the bound a writer that never ends plus an accepted large WAIT (W07 accepts `3600`) would
  wait that long. This unbounded wait was found when mutant M12 ran past a 900 s timeout.
* Another collection (for example another profile's) that holds a lock named after this project is
  counted as a writer, whether or not it registers the project. W12 pins this conservative choice;
  it can give a false positive and is documented in the wrapper guide.
* The lock-key device format (`%02x:%02x:<inode>`) is distinguished from a decimal one only when a
  device number is 10 or more. W40 makes that true on any host by mounting a fresh tmpfs inside bwrap
  and checks it as a control needle (hex and decimal spellings must differ), so the result no longer
  depends on the filesystem `TMPDIR` is on.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test; guide `docs/scripts/lumen_mcp.md`.
* `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` — paired mutation run.
* `scripts/lumen/tests/test_lumen_mcp.sh` — resolution and refusal tests against a real index.

## Last verified

2026-12-08 (round 2) — `cases=22 failed=0`, three runs with identical normalised output. The same
suite against the round-1 wrapper (commit `5bcc9623`): see the round-2 commit message.

2026-12-08 (round 3) — `cases=30 failed=0`, three runs; RED on the round-2 wrapper and the
mutation table in `docs/qa/lumen_mcp_writer_wait_r3/`.

2026-12-08 (round 4) — `cases=40 failed=0 skipped=0`, three runs; the same suite against the
round-3 wrapper (`f9f8bd95`) fails 8 cases (W21 W22 W26 W29 W35 W37 W38 W39); evidence and SHA256SUMS
in `docs/qa/lumen_mcp_writer_wait_r4/`.

2026-12-09 (round 5) — `cases=45 failed=0 skipped=0`, three runs; the same suite against the
round-4 wrapper (`c214a98b`) fails 3 cases (W36 W44 W45); evidence and SHA256SUMS in
`docs/qa/lumen_mcp_writer_wait_r5/`.
