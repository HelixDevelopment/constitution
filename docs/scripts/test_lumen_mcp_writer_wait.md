# test_lumen_mcp_writer_wait.sh — hermetic writer/wait tests for the Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Timing discipline](#timing-discipline)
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

## Timing discipline

Round 6 removed every absolute wall-clock bound (the round-5 review found 13 of them plus the
`--dry-run` timeout constant; under a host load of 60 to 90 on 16 CPUs they failed correct code). A
timing assertion now has one of four kinds, and every one goes through `tchk`, which records it:

* `count` - the wrapper's own whole-second count from its warning (`after Ns`) or notice (`waited Ns`).
  The wrapper stops waiting at the first check with `SECONDS - t0 >= WAIT`, so a count is at least
  WAIT; the upper bound is WAIT + 15 (contrast).
* `ledger` - a count from a hit recorder: the sleep ledger (every `sleep` the wrapper runs, through a
  shim first on its PATH that logs its argument and logs a TERM it receives), or the registry log (a
  python hook that logs every registry open and every retry pause). The wait loop clamps each sleep to
  the time left, so the ledger sum is at most WAIT and each sleep at most POLL.
* `contrast` - "served at once": the case runs with `WAIT=30`; a wrongful wait costs 30 s, and the
  bound is `WAIT/2`. No host-speed constant enters it. W04 uses `(WAIT+1) s + 30/2 s` on the clock and
  `WAIT + 15` on the count, W24 runs with `POLL=30` and is bounded by `POLL/2`.

There is no `baseline` kind any more. Round 6 first bounded W04 and W24 by 3x a no-writer start
measured next to the case (first a `--dry-run` start, then a full serve). At load 54 to 68 on 16 CPUs a
single start varied about 5x between adjacent samples, and the unmutated suite failed W24 both ways
(500 ms against B=158 ms; 1147 ms against Bs=227 ms; `docs/qa/lumen_mcp_writer_wait_r6/superseded/`).
A ratio of two noisy samples is not host-independent; the exact oracles (count, ledger) carry the
wait, and the clock only has to catch a 30-s-class wrongful wait.

Waiting for a fixture event (a holder took its lock, the wrapper started waiting, the watcher
acknowledged an open) is not an assertion: it polls and gives up after SAFETY seconds,
SAFETY = max(30, ceil(60 B0 / 1000)) with B0 measured at suite start (the floor was 10 s until a run whose
load rose from 43 to 68 after B0 was measured timed out two `--dry-run` calls; B0 is one measurement, so
the floor covers a load that rises later; a real hang still stops at SAFETY). A case whose fixture event
never came reports `PRECONDITION-NOT-BUILT`: never PASS and never FAIL. W51 checks the whole class
statically and checks that every declared timing site was hit.

## Cases

| Case | Asserts |
| --- | --- |
| W01 | no writer: serves at once, stderr empty, stdout exactly the server output (positive control) |
| W02 | a lumen-named process `lumen index <root>` holding no lock, and a python3 carrier quoting the same words, are not writers (control needle: exe and argv are what they claim) |
| W03 | an unlocked (stale) project lock file is not a writer |
| W04 | an exclusive holder that outlives `WAIT=3 POLL=1`: the warning's count is at least 3 and under 18 (`count`, contrast); the sleep ledger has at least one sleep, each at most 1, sum at most 3 (`ledger`); served in under 4000 + 15000 ms (`contrast`); one `WARNING` line naming its pid, no "matched by inode only" note, `--dry-run` writer `alive` |
| W05 | an exclusive holder that releases inside the wait (released when the wrapper's first sleep is logged, `WAIT=30`): one `finished` line whose count is at least 1 and under 15, no warning; PRECONDITION-NOT-BUILT if the first sleep never comes |
| W06 | `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1`: one notice, served at once (`contrast`, `WAIT=30`, no sleep in the ledger) |
| W07 | `WAIT` values `abc -1 1.5 " 3" "3 " 08 010 007 00 <20 digits> 3601` and `POLL` values `0 abc 01 61 <20 digits>` exit 2; `WAIT` `0 "" 3600 10` and `POLL` `1 60` are accepted |
| W08 | a shared holder of the project lock is not a writer |
| W09 | an exclusive holder of another project's lock in the same collection is not a writer |
| W10 | an exclusive holder of the collection lock of this project's collection (`lumen clean`) is a writer |
| W11 | an exclusive holder of the collection lock of an unrelated collection is not a writer |
| W12 | an exclusive holder of this project's lock in a second collection is a writer |
| W13 | a shared holder plus a blocked exclusive waiter (`->` line) is not a writer (control needle: the waiter line is in `/proc/locks`) |
| W14 | with a writer present, stdout is exactly the server output |
| W15 | `--dry-run` JSON reports `writer_wait_s` 2 / `writer_poll_s` 1 by default and honours overrides |
| W16 | `WAIT=2 POLL=5`: the count is at least 2; every sleep is clamped to the time left, so the ledger has max at most 2 and sum at most 2 |
| W17 | SIGTERM during the wait (`WAIT=3600 POLL=60`, sent after the first sleep is logged): exit status 143, the sleep shim logs the TERM it received (the wrapper killed its sleep), and no child of the wrapper remains (a zombie counts as gone) |
| W18 | the default wait with a never-ending writer: the warning names `(LUMEN_MCP_WRITER_WAIT=2)`, the count is at least 2, and the ledger sum is at most 2 with every sleep at most 1 (the default poll) |
| W19 | the wrapper has no `die 5` path |
| W20 | a lock named after a registered symlink spelling of the root is a writer |
| W21 | [bwrap: a mode-0000 file over `/proc/locks`] the lock table cannot be read at the first scan: served at once, exactly one line `writer check unknown: the lock table /proc/locks could not be read (PermissionError`, `--dry-run` writer `unknown` |
| W22 | [bwrap: the holder's real `/proc/locks` line, made unreadable after the wrapper's first sleep is logged, `WAIT=30`] the lock table becomes unreadable during the wait: served with a count of at least 1 and under 15, one "then the writer check failed ... (PermissionError" line naming the holder pid and the measured wait; the same table made unreadable again during `--dry-run` gives writer `unknown`, never `none` |
| W23 | SIGINT during the wait (started with SIGINT at its default disposition, same build as W17): exit status 130, the sleep shim logs its TERM, no child remains |
| W24 | `WAIT=0` with a live writer: the warning says `after 0s (LUMEN_MCP_WRITER_WAIT=0)`, the sleep ledger is empty, the count is at most 1, and with `POLL=30` the serve takes under 15000 ms (`contrast`) |
| W25 | the holder changes during the wait (the first holder is killed when the wrapper's first sleep is logged, a blocked waiter then takes the lock): the warning names the current holder, not the first (control needle: the waiter is the holder afterwards); PRECONDITION-NOT-BUILT if the first sleep never comes |
| W26 | [bwrap: undecodable bytes over `/proc/locks`] the scan crashes (a decoding error, not an unreadable table): exactly one line `the lock scan itself failed (exit 1): scan crashed: UnicodeDecodeError`, no traceback, `--dry-run` writer `unknown`, served at once (`contrast`) |
| W27 | a collection that registers the project only under its symlink spelling: its collection lock is a writer |
| W28 | `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=true` does not bypass: it waits and warns |
| W29 | no environment variable changes which lock table is read: with a real holder, every variable name the wrapper itself uses (its locals), `LUMEN_LOCKS`, `LUMEN_LOCKS_PATH` and the former switches exported pointing at an empty file, the holder is still found and `--dry-run` says `alive`. Static census, class-wide, not a name list: every `$NAME` / `${NAME` the wrapper expands (comment lines excluded) is a documented input, a shell variable or one of its own locals; no `${!`, no `printenv`; the embedded Python contains no `environ` and no `getenv`; `LOCK_TABLE` is assigned once, to `/proc/locks` (control needles: planted shapes of reviewer mutants RV4-01 and RV4-02 are caught) |
| W30 | [bwrap: overlayfs over the data directory] a real holder on the overlay (device differs, inode equal): a writer, the warning says `matched by inode only`, `--dry-run` writer `alive` |
| W31 | [bwrap: overlayfs] the overlay holder releases inside the wait: one `finished and released` line with the inode-only label released after the wrapper's first sleep with `WAIT=30`: the count is at least 1 and under 15, `--dry-run` writer `finished` |
| W32 | [bwrap: overlayfs] bypass with an overlay holder: one notice with the inode-only label, `--dry-run` writer `bypass` |
| W33 | [bwrap: overlayfs] shared (READ) holders of the collection and the project locks on the overlay are not writers |
| W34 | [bwrap: overlayfs] an exclusive collection-lock holder (`lumen clean`) on the overlay is a writer, labelled inode only |
| W35 | [bwrap: a FIFO over `/proc/locks`] the wrapper never blocks: served at once (`contrast`), one `could not be read (OSError: lock table is not a regular file)` line, `--dry-run` writer `unknown` |
| W36 | modules planted in the client's launch directory (`hashlib.py`, `glob.py`, `sqlite3.py`, `json.py`, `urllib.py`) are not imported by any of the wrapper's `python3` calls, on a normal start and on `--dry-run` (control needle per module: a plain `python3 -` there does import it) |
| W37 | an existing but unreadable registry `index.db`: with no writer, one line `writer check unknown: no writer found, but a Lumen registry could not be read: <path>`, served at once (`contrast`), and the registry log shows every read of it paused exactly `0.05 0.1 0.2` (`ledger`; opens a multiple of 4); `--dry-run` writer `unknown`; a project-lock holder and a holder of that collection's `index.db.lock` are still writers; with no lock file anywhere still `unknown`; a dangling-symlink `index.db` is unreadable, not absent (control needle: the file really fails to open as SQLite) |
| W38 | `--dry-run` JSON stays valid for a project path holding a double quote and a backslash: exactly the keys `ok project lumen data_home writer writer_wait_s writer_poll_s`, `project` equal to the path |
| W39 | an exact match under a collection path containing the text ` inode `: a writer, and no `matched by inode only` label (the label follows the match-kind field, not the path text) |
| W40 | [bwrap: a fresh tmpfs over a collection directory] an exact match on a device whose numbers differ in hex and decimal: a writer, no inode-only label (kills a decimal device key on any host) ; SKIP (never FAIL, §11.4.3) when the tmpfs device prints the same in hex and decimal |
| W41 | [bwrap: overlayfs] an inode-only exclusive holder together with an unreadable registry: still a writer (`alive`, labelled inode only), never `unknown` or `none` |
| W42 | [bwrap: two fixture lines over `/proc/locks`] an exact holder line followed by an inode-only holder line, `WAIT=0`: the notice is labelled `matched by inode only` (every holder line is looked at) |
| W43 | `--help` prints the whole header, from line 2 to the line before `set -uo pipefail` |
| W44 | [ordered torn read] `c10` starts torn and the watcher replaces it on open 1: the root enumeration retries once (`pause 0.05`) and serves; judged by the watcher's event log (`open1 renamed valid.stage open1 moved open2 kept open3 kept`) |
| W45 | [ordered torn read] `c11` starts valid, the watcher makes it torn on open 1 and valid on open 2: the enumeration retries once and the scan finds no writer (`none`, no `unknown` line); judged by the watcher's event log |
| W46 | a failing root enumeration is not reported as "not indexed" (F6): (a) the enumeration program exits 1 - exit 3 with `the registry enumeration failed (exit 1`; (b) the only registry is corrupt and the project is unregistered - exit 3 naming the registry and saying it may be registered there; (c) a corrupt registry next to the one that holds the project - served at once with one `unknown` line; (d) control: an unregistered project with readable registries still says `project is not indexed by Lumen` |
| W47 | [ordered torn read] `c10` stays torn for opens 1 and 2 and is valid at open 3: the enumeration pauses `0.05 0.1 0.2` and serves |
| W48 | [ordered torn read] `c11` is torn from open 1 on: four opens, pauses `0.05 0.1 0.2`, then the root is unknown (no false `none`) |
| W49 | a registry held under `BEGIN EXCLUSIVE` in rollback mode: the immutable read returns its roots while `mode=ro` fails `database is locked` (control needles); the wrapper serves with empty stderr, no retry pause, `--dry-run` writer `none` |
| W50 | data paths holding `?`, `#` and `%41` (F4): served, writer `none`; no stray file is created at the prefix before the `?` or at the `%`-decoded path |
| W51 | census, class-wide: no raw comparison of a millisecond or elapsed value, no literal `timeout`, no `DRY_T`, no fixture `sleep` outside a hit recorder (lines tagged `# census:` excepted); every declared `tchk` site was hit unless its case is SKIP or PRECONDITION-NOT-BUILT; negative controls plant each forbidden shape and a fake unhit site and must be caught; positive control: the W01 contrast site was hit |
| W52 | a root registered as `<dir>/./projn/../projn` resolves to the normalised project directory |
| W53 | static, class-wide: no pipeline in the wrapper's shell code or in this suite ends in an early-exit reader (`grep -q`, `-l`, `-m`, `--quiet`, `head`) while `pipefail` is set; heredoc bodies and comments are skipped; control needles: planted `grep -Fxq`, `head` and a negated `grep -Fq` pipe are found; a comment, a heredoc body, a full reader, a `\|\|` and a later command's `-eq` are not. The suite's own oracle uses `contains` (a pure-bash `case`) instead of `printf \| grep -q`: before round 6's last change the scanner found 26 such lines in the suite (`docs/qa/lumen_mcp_writer_wait_r6/w53_scan_suite_red_green.out`), where a SIGPIPE gives a false FAIL, or a false PASS when negated. Why: measured `printf ... \| grep -Fxq` returned 141 in 3 of 3000 runs under pipefail, a false "not indexed" |

## Fixtures

* Lock holders are python3 processes calling `flock(2)` on the exact file names Lumen v0.0.42 uses.
  Every holder case first checks, as a control needle, that `/proc/locks` shows that file with the
  expected mode and pid.
* The registry is a SQLite `projects` table in scratch collections: `c1` holds the project, a
  second project and a symlink spelling; `c2` and `c3` do not hold the project; `c4` holds only the
  symlink spelling; `c5` holds a path with a double quote and a backslash; `c inode 6` holds the
  project under a directory name containing ` inode `; `c7-no-registry` has no `index.db` (normal);
  `ct` is an empty mount point for W40; W37 adds and removes a corrupt `c9` and a dangling-symlink
  `c8`; W44, W45, W47 and W48 use `c10` and `c11`; W49 uses `c12`.
* [bwrap] cases re-run this same script inside `bwrap --die-with-parent --dev-bind / /` plus the
  case's own mounts, in an inner mode (`__inner <function>`) that inherits the outer fixtures and
  prints exactly one verdict line, which the outer run re-emits. Before any of them a control needle
  checks that a file bound over `/proc/locks` reads back inside bwrap.
* W44, W45, W47 and W48 use ordered opens, not a race. A python hook, prepended by a `python3` shim
  first on the wrapper's PATH, wraps `sqlite3.connect`: each open of the watched collection's
  `index.db` waits until a watcher process has acknowledged the previous open, then counts itself. The
  watcher follows a plan `N:stage` (before open N, rename the staged file over `index.db`) and logs
  `openN renamed`, `openN moved`, `openN kept`. The hook also logs every retry pause. The verdict is the
  exact event log and pause list. An attempt whose log shows a `raced` open or a sync timeout is
  rebuilt (at most 3 attempts), then PRECONDITION-NOT-BUILT. The shim changes when a read happens, not
  what the wrapper runs.
* Before any case, a control needle runs one `sqlite3.connect(..., uri=True)` and one `time.sleep`
  through the hook and requires both to be logged; otherwise the suite stops (exit 1). Added after the
  hook itself crashed on `uri=True` and the round-5 wrapper hid the crash as "not indexed".
* The sleep shim runs the real `sleep` as a child, logs its argument to the sleep ledger and logs a
  TERM it receives; W17 and W23 use that event instead of timing how long a leftover process lived.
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

Output: one `Wnn PASS|FAIL|SKIP|PRECONDITION-NOT-BUILT` line per case, then
`cases=N failed=M skipped=K pnb=P`; exit 0 only when all pass, 1 when any failed, 5 when none failed
but a precondition was not built, 4 when only skips remain (neither a skip nor a missing precondition
is a pass). Before the cases it prints `calibration: B0=<ms> SAFETY=<s>` to stderr. Runtime depends on
load (about 4 to 8 minutes at load 60 to 90 on 16 CPUs). Everything is written under one `mktemp -d` directory (honours `TMPDIR`),
removed on exit. Every fixture process is a direct child of the suite and is killed by its exact
pid (validated `> 1`); the one fixture with a child (W02) has that child killed by parent pid
(`pkill -P`). `HOME` is never set.

## Edge cases

* See [Timing discipline](#timing-discipline). W24 (`WAIT=0`, `after 0s`, empty sleep ledger) is the
  exact discriminator for an overrun of the bound.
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
* Every `--dry-run` call is bounded by `timeout $SAFETY` (calibrated, not a constant). `--dry-run`
  runs the real wait, so without the bound a writer that never ends plus an accepted large WAIT (W07
  accepts `3600`) would wait that long. This unbounded wait was found when mutant M12 ran past a 900 s
  timeout.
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

2026-12-09 (round 6, structural replacement) — `cases=53 failed=0 skipped=0 pnb=0`, four runs with
identical verdict sequences (load 37 to 60 on 16 CPUs while they ran; two earlier batches at load 64 to
77 failed only on the wrapper's pipefail race, since fixed); the same suite against the round-5 wrapper
(`f580cd97`) fails 3 cases (W46 W50 W53); evidence and SHA256SUMS in `docs/qa/lumen_mcp_writer_wait_r6/`.
