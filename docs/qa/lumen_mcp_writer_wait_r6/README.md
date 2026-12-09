# Lumen MCP writer wait — round 6 evidence (structural replacement of the proof)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T23:30:00Z |
| Status | active |

Host: kernel 7.0.0-44-generic, bwrap 0.11.1, 16 CPUs. Every run used `env -i`
(`PATH=/usr/local/bin:/usr/bin:/bin`, a fresh `TMPDIR`, `LANG=C.UTF-8`), `nice -n 10`, one heavy job
at a time. No outer bwrap: a nested bwrap is refused on this host, so the suite ran directly and its
own [bwrap] cases made their namespaces. `HOME` was never set. No real Lumen index, no model and no
network were used: these are logic tests with fixture processes and files, not live evidence about
a real Lumen indexer (§11.4.289(C)). Scratch paths in the files below are written as `<scratch>/`.

Committed files under test (sha256):

* `scripts/lumen/lumen_mcp.sh` `483ea6be9ccdea29b90fb1b9d557c1a85f7d7acee3e4e69afa0c1f8de6e1c744`
* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` `b075b5dc556f965a8ad9030031fdf1db0651afcd6f3ff1cff0ada75df9e2df7c`
* `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` `657aa314a6ce9381a7df6c4d14aa20dcdaa8a129756f6be09c3d9f3ed994953b`
* round-5 wrapper for the RED run (`git show f580cd97:scripts/lumen/lumen_mcp.sh`)
  `2e36433ffb0f7c4e1087d034f1696e9ad83dd491f867cbc77e8bbd4e6a3b20ec`

| File | What it is |
| --- | --- |
| `green_run{1,2,3,4}.txt` | four runs of the committed suite on the committed wrapper (resumed after a host reset; run with `env -i`, `nice -n 10`, one at a time): each `cases=53 failed=0 skipped=0 pnb=0`, rc 0. The case-id and verdict sequences are identical (sha256 `65513a14…0313`, the same sequence as every earlier green batch). Each file starts with the load average and the sha256 of the wrapper and suite, and prints the calibration (`B0`, `SAFETY`). Load average (1-minute) 24 to 41 at the run boundaries, with the 15-minute average falling from 72 to 50 during the batch. |
| `red_run_on_r5_wrapper.txt` | the committed suite on the round-5 wrapper: `cases=53 failed=3`, W46 (F6: a failed enumeration and an unreadable registry are both reported "project is not indexed"), W50 (F4: a data path with `?`/`#` makes a stray file at the prefix and reads no registry; `%41` reads another path) and W53 (the early-exit pipeline, see below). |
| `w53_scan_suite_red_green.out` | the final W53 scanner run as a standalone instrument: on the suite before its own pipeline conversion it finds 26 lines (RED); on the committed wrapper and suite, none (GREEN); planted controls `[2, 3, 11]` both times. |
| `probe_pipefail_grep_q.sh`, `.out` | the measurement behind W53: `printf '%s\n' "$R" \| grep -Fxq -- X` under `set -o pipefail` returned 141 (printf got SIGPIPE) 3 times in 3000; 0 in 3000 without pipefail (bash 5.3.9). |
| `mutation_rv.out` | the mutation run for the round-5 reviewer's mutants RV5R-01..10 and RV6-01, with both baselines (see the result line in the file). |
| `superseded/` | runs on earlier versions of the suite or wrapper in this round, kept as the record of the defects below (batches 1 to 5 and the refused mutation run). Not evidence for the committed files. |
| `SHA256SUMS` | sha256 of every file in this directory and in `superseded/`. |

## What replaced what (F1/F2)

Every absolute wall-clock bound the round-5 review listed (13, plus the `DRY_T` constant) is gone.
A timing assertion is now one of four kinds, each recorded by `tchk` (see the suite guide,
"Timing discipline"): the wrapper's own whole-second `count`; a `ledger` count from a hit recorder (a
`sleep` shim that logs every sleep and a TERM it receives; a python hook that logs every registry open
and retry pause); and the `contrast` "served at once" bound, half of a deliberately long interval (`WAIT/2`
with `WAIT=30`; W04 `(WAIT+1) s + 30/2 s`; W24 `POLL/2` with `POLL=30`). A fourth kind, `baseline`
(3x a no-writer start measured next to the case), was tried and removed; see below. Fixture events (holder took its lock, first sleep
logged, watcher acknowledged an open) are waited for up to SAFETY seconds, `max(10, ceil(60·B0/1000))`;
a fixture event that never came is PRECONDITION-NOT-BUILT, never PASS or FAIL. SAFETY is now
`max(30, ceil(60·B0/1000))` (it was `max(10, …)`; see below). The torn-read cases
(W44, W45, W47, W48) no longer race: each registry open waits for the watcher's acknowledgement of the
previous one, and the verdict is the exact event log plus the pause list. W51 is the class census:
static rules (no raw time comparison, no literal `timeout N`, no `DRY_T`, no untagged fixture `sleep N`)
plus a hit check (45 timing sites declared, 45 hit in each green run), with planted negative controls.

## Defects found and fixed during this round

* **A hook that crashed silently (test defect).** The first RED run
  (`superseded/red_run_hook_crash_on_r5_wrapper.txt`) failed W37, W44, W45, W47, W48 and W49 with an
  empty registry log. Cause, reproduced: the hook wrapped `sqlite3.connect` as `_hk_connect(uri, ...)`
  and the wrapper calls `connect(path, uri=True)`, so Python raised `TypeError: got multiple values for
  argument 'uri'`. The round-5 wrapper swallowed the crash as "not indexed" (the F6 defect itself), so
  nothing showed it. Fixed by renaming the parameter, and a control needle now runs a `uri=True`
  connect through the hook before any case and stops the suite if the open or the pause is not logged.
* **A false "project is not indexed" on about one start in a thousand (wrapper defect, present since
  before round 6).** `superseded/green_batch1_run2.txt` failed W37 (a holder sub-run: "cannot tell
  whether ... is indexed") and `superseded/green_batch2_run1.txt` failed W07 (`POLL=abc` gave exit 3,
  not 2). Root cause, measured (`probe_pipefail_grep_q.out`): the membership test
  `printf '%s\n' "$ROOTS" | grep -Fxq -- "$PROJECT"` runs under `set -o pipefail`, and when `grep -q`
  exits first, `printf` gets SIGPIPE and the pipeline returns 141. Fixed with a pure-bash `case`
  (`in_roots`); W53 forbids the class (a pipeline ending in `grep -q`/`-l`/`-m`/`--quiet` or `head`
  while pipefail is set), with planted controls; RV6-01 restores the old line and W53 kills it.
  `superseded/red_run_before_W53_on_r5_wrapper.txt` also failed W21 once with `--dry-run` output not
  JSON on the round-5 wrapper; the most likely cause is the same race (a dry run that exits 3 prints
  no JSON), but its stderr was not captured, so this is UNCONFIRMED. `dry_writer` now reports the exit
  status and stderr when the output is not JSON.
* **W50 judged the second data path with the first one's stray file.** Each path is now cleaned and
  judged on its own.

* **The `baseline` timing kind was not host-independent (test defect, found after the host reset).**
  The mutation run for the reviewer's mutants was refused because the unmutated control failed W24
  (`superseded/control_before_W24_B_dryrun.log`, `superseded/mutation_rv_refused_W24.out`): 500 ms
  against `3B` with B=158 ms. First cause found: B measured a `--dry-run` start while W24 times a full
  serve (scan, notice, server exec, one request). Calibrating on a serve instead (`Bs`) still failed:
  1147 ms against Bs=227 ms at load 54 (`superseded/green_batch5_run1.txt`); in the batch before it, Bs
  itself ranged 238 to 1230 ms between runs (`superseded/green_batch4_run*.txt`). A bound that is a ratio
  of two single noisy samples is not host-independent. W04 and W24 now use `contrast` bounds; the
  exact oracles (the wrapper's own count and the sleep ledger) carry the wait. The census (W51) still
  declares and hits 45 timing sites; the `baseline` kind no longer exists.
* **SAFETY floor 10 s was too low (test defect).** `superseded/green_batch4_run4.txt` failed W50 and
  W52 with rc 124 (the hang guard) while the load rose from 43 to 68 after B0 had been measured at 43.
  B0 is one measurement at the start. The floor is now 30 s; a real hang still stops there. Whether
  those two `--dry-run` calls were only slow, and not stuck, is UNCONFIRMED: no stack was captured,
  and the same cases passed in every other run.
* **The suite's own oracle had the W53 defect (test defect, §11.4.302 spotted issue).** The suite runs
  under `set -uo pipefail` and tested its output with `printf … | grep -q` (17 places, 4 of them
  negated) and `| head`; a SIGPIPE there gives a false FAIL, or a false PASS when negated. It now uses
  a pure-bash `contains` and `sed -n 1p`, and W53 scans the suite as well as the wrapper. Two false
  matches of the W53 scanner were fixed with planted negative controls: `||` (not a pipe) and an
  option of a later command (`-eq` after `grep -c .)`). `w53_scan_suite_red_green.out` is the RED/GREEN.
* **Doc drift in the suite header (test defect).** The header still described the round-5 absolute
  bounds (W04 "at most 5499 ms", W24 "within 2500 ms", W37 "bounded at 2500 ms") and listed no case
  after W45 and no exit 5; corrected.

## F3, F4, F6, F7

* F3: RV5R-01..10 are in the driver verbatim (strings from the reviewer's `mkmut.py`). Each has a
  causal killer that does not depend on wall-clock time; the kill per mutant is in `mutation_rv.out`.
* F4: the registry path is quoted with `urllib.parse.quote` before it goes into the `file:` URI; W50
  (RED on the round-5 wrapper) puts `?`, `#` and `%41` in the data path.
* F6: `indexed_roots` reports an unreadable registry (`#UNREADABLE`) and its own crash (`#CRASH`,
  exit 1); the wrapper says "cannot tell whether ... is indexed" and names the cause, never the false
  "not indexed"; W46 (RED on the round-5 wrapper).
* F7, erratum for `docs/qa/lumen_mcp_writer_wait_r5/README.md`: its sentence "checkpoints PASSIVE only
  after an incremental vacuum" is wrong in the word "only". Lumen's explicit PASSIVE checkpoint
  (`internal/store/shared.go:968-970`) follows an incremental vacuum, but SQLite's default
  auto-checkpoint (every 1000 WAL pages by default) also applies, as the round-5 review noted. This
  round did not re-read the Lumen source to confirm that Lumen leaves it on (UNCONFIRMED). The round-5
  file is left unchanged as evidence.

## Not claimed

* No GO is claimed. The independent review of this round is owed.
* `scripts/lumen/tests/test_lumen_mcp.sh` (needs a real Lumen index and embedder) was not run.
* Whether a real Lumen index ever tears a read, or leaves a root only in the WAL, is UNKNOWN (no live
  index was used).
