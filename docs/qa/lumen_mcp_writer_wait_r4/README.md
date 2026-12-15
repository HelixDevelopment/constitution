# Lumen MCP writer wait — round 4 evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T01:20:00Z |
| Status | active |

Host: kernel 7.0.0-44-generic, bwrap 0.11.1, python3 from PATH. No real Lumen index, model or network was used.

| File | What it is |
| --- | --- |
| `probe_kernel.sh`, `probe_kernel.out` | kernel probe of `/proc/locks` behaviour (Q0 flock WRITE, Q1 READ, Q2 POSIX, Q3 OFD pid -1, Q4 unlinked and re-created lock file, Q5 fork, Q6 tmpfs device hex vs decimal, Q7 child pid namespace sees 0 lines, Q8 overlay inode equal and device different). Lines Q0 to Q4 appear twice in the output; the cause was not established (UNCONFIRMED), and both copies give the same values. |
| `probe_ov.sh` | earlier overlay-only probe |
| `green_run{1,2,3}_*.txt` | three runs of `test_lumen_mcp_writer_wait.sh`, each `cases=40 failed=0 skipped=0`; the case-id and verdict sequence is identical across the three |
| `red_suite_on_f9f8bd95_wrapper.txt` | the same suite against the round-3 wrapper (`git show f9f8bd95:scripts/lumen/lumen_mcp.sh`, sha256 `b3749a5b…4a5b`): 8 FAIL (W21 W22 W26 W29 W35 W37 W38 W39) |
| `mutation_run.out`, `mut_logs/` | `mutate_lumen_mcp_writer_wait.sh` with `KEEP=` set: `control=PASS killed=50 survived=0 flaky=0 not_applied=0 na=12`; every suite run's log is kept |

Honest notes:

* After the mutation run had started (after `control-before`), the wrapper's `--help` line was changed
  from `sed -n '2,52p'` (which cut off the last header line) to an `awk` that prints the whole header.
  So `control-before` ran on the wrapper before that change, while every mutant and `control-after`
  ran on the committed wrapper. No test asserts on `--help`.
* After the mutation run, one comment line in the suite header (W04 wording, R3-7) was changed. The
  three green runs above are on the committed suite.
* The kills are evidence about the wrapper's decision logic, tested against fixture lock holders and
  fixture lock tables. They are not live evidence about a real Lumen indexer (§11.4.289(C)).
