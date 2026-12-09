# Lumen MCP writer wait — round 5 evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T14:21:07Z |
| Status | active |

Host: kernel 7.0.0-44-generic, bwrap 0.11.1, 16 CPUs; load average 26 to 31 during most runs.
No real Lumen index, no model and no network were used. Every result here comes from fixture
processes and fixture files, so none of it is live evidence about a real Lumen indexer (§11.4.289(C)).

Committed files under test (sha256):

* `scripts/lumen/lumen_mcp.sh` `2e36433ffb0f7c4e1087d034f1696e9ad83dd491f867cbc77e8bbd4e6a3b20ec`
* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` `71e07e19f575046114c4a99fba131a26261200a2125161e413eec0939a46b051`
* `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` `2fddcb9c39ae6169698e1319fa686358496ff9e8c465235cba0eb84971fb6a59`
* round-4 wrapper for the RED runs (`git show c214a98b:scripts/lumen/lumen_mcp.sh`)
  `55d141ea3b626356b10876ef2bbe79a2ec464c6aefa5bd630ac8ed69377bdbae`

| File | What it is |
| --- | --- |
| `green_run{1,2,3}_*.txt`, `green_rc.txt` | three runs of the committed suite on the committed wrapper. Each run reports `cases=45 failed=0 skipped=0` (rc 0). The case-id and verdict sequences are identical across the three runs (sha256 `53415126…9c15`). |
| `red_run{1,2}_on_c214a98b_wrapper.txt`, `red_rc.txt` | the committed suite on the round-4 wrapper, two runs. Both report `cases=45 failed=3` and fail the same three cases: W36 (a planted `glob.py`, `sqlite3.py` and `json.py` are imported, because `indexed_roots` runs without `-I`), W44 (a torn first registry read gives exit 3) and W45 (a torn first scan read gives writer `unknown`). The two runs have identical sequences. |
| `probe_kernel.sh`, `probe_kernel.out` | the round-4 kernel probe re-run with `python3 -I -u`. Each Q0–Q4 line now appears once (twice in the round-4 output). |
| `probe_wal_immutable.py`, `probe_wal_immutable.out` | on a scratch WAL database, a `mode=ro` reader sees a row that is only in the WAL; an `immutable=1` reader does not. |
| `mutation_run.out`, `mut_logs/` | full mutation run (`KEEP=` set), with every suite log kept: `control=FAIL killed=66 survived=0 flaky=0 not_applied=0 na=12`, rc 1. `control-before` passed. `control-after` failed W04 (6995 ms against the 5499 ms bound; the wrapper's own count, `after 3s`, was correct) and W06 (the bypass took 3 whole seconds to serve) at load average 68 to 80 on 16 CPUs. By the script's own rule the run is therefore NOT accepted, and its kill count is recorded, not claimed. `control_rerun_20261209T141725Z.txt` re-ran the unmutated suite right after, at load 71: `cases=45 failed=0 skipped=0`. All 16 mutants added this round (RV4-01..11, RV5-01..05) are among the kills. |
| `superseded/` | runs on earlier versions of the suite in this round, kept as the record of the defects below. They are not evidence for the committed suite. |

## The two causes left UNCONFIRMED in round 4 (R4-8)

* Duplicated lines in the round-4 kernel probe come from an inherited stdout buffer. `p.py`'s stdout
  was a pipe, so it was block-buffered. The Q0–Q4 lines were still in the buffer when Q5 called
  `os.fork()`, and both the child and the parent flushed them. With `python3 -u` (`probe_kernel.out`
  here) each line appears once. The wrapper never forks inside Python, so this was a probe artifact,
  not a wrapper defect.
* The registry row that only the WAL holds. Lumen v0.0.42 opens `index.db` in WAL mode
  (`internal/store/shared.go:65-66`) and checkpoints PASSIVE only after an incremental vacuum
  (`:968-970`). It inserts the `projects` row when an index starts (around `:253`). The wrapper reads
  with `immutable=1`, and `probe_wal_immutable.out` measures that such a reader does not see a
  WAL-only row. The cause is confirmed from the source plus this measurement. Whether a real Lumen
  registry is ever caught in that state is UNCONFIRMED, because no live index was used. This is a
  known miss, listed as (7) in the wrapper guide, and part of the tracked class CON-132.

## Defects found and fixed during this round (suite versions in `superseded/`)

* `superseded/green_run3_W37_wholesecond_bound_*.txt`: W37 failed once at load 31, with
  `el=2` against the bound `EL < 2`. Cause, measured: the new retrying reader costs 0.35 s on each
  read of a registry that stays unreadable, and W37's no-writer start reads it twice. A `--dry-run`
  start with one corrupt registry took 839–861 ms, against 123–147 ms on the round-4 wrapper (five
  runs each). That bound cannot detect any wait, because no writer exists in that run. It was changed
  to `MS < 2500` on a millisecond clock (§11.4.248 load slack, as in W24). The cost is documented in
  the wrapper guide.
* `superseded/red_suite_on_c214a98b_wrapper.txt` vs `superseded/suite_v2/red_suite_on_c214a98b_wrapper.txt`:
  the round-4 wrapper failed W45 in one run and passed it in another, with the same watcher log.
  Cause: the precondition was raced. A trace of the opens showed the root enumeration and the scan
  open the registry 41 ms apart, and under load the watcher renamed after the scan's open. Fix in two
  parts:
  * The watcher now proves the precondition from its own inotify event order: an `IN_OPEN` queued
    before the `IN_MOVED_TO` of its rename is logged `raced`, and the attempt is not counted (suite
    v3: the race was then visible, lost in 7 of 9 attempts, with one SKIP).
  * A `python3` shim on the wrapper's PATH holds the scan's interpreter start until the rename is
    confirmed (suite v4/v5). The shim changes only when the scan starts, never what runs.

  In the committed suite, both RED runs fail W45 and all three green runs pass it on attempt 1.

## Notes

* The output of agent `a782c9c8f75afd3dc` (the exit-5 race reproduction named in the brief) was not
  found in the scratch directories this run can read, so it was not used. UNCONFIRMED.
* No bwrap deviation: every [bwrap] case ran; no run skipped one.
* How often a real Lumen index tears an `immutable=1` read is UNKNOWN. W44 and W45 prove that the
  retry works on a fixture tear only.
* Load-sensitive wall-clock bounds remain: W04 (5499 ms) and W06 (whole seconds) failed once at load 80 (`mut_logs/control-after.log`). R4-5 is therefore only partly met. Owed: a bound taken from a measured start-up time, or the wrapper's own reported wait only. Not fixed in this round.
