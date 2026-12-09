# mutate_lumen_mcp_writer_wait.sh — paired mutation run for the Lumen MCP writer-lock tests

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Mutants](#mutants)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` applies each mutant to a scratch copy of
`scripts/lumen/lumen_mcp.sh`, runs `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` against the
copy (`WRAP=<copy>`), and reports `KILLED` (the suite failed) or `SURVIVED`. The unmutated wrapper
is the baseline: it runs before the mutants and again after them, and both runs must report
`failed=0 skipped=0 pnb=0`; without a passing, skip-free baseline in which every precondition was built the run is refused and no kill is
counted. Each mutant must apply exactly once and change the file; otherwise it is reported
`NOT-APPLIED` and the run fails, so a mutant that did nothing can never count as killed (§1.1,
§11.4.273). Each kill is confirmed by running the same mutant a second time: it counts as `KILLED`
only when the second run fails on at least one of the same cases, otherwise it is `FLAKY` and the
run fails.

## Mutants

* `RM04`, `RM05`, `RM06` — the independent reviewer's round-1 mutants, adopted verbatim in intent
  (stdout write before `exec`, changed default wait, no clamp of the last sleep), re-expressed for
  the round-2 code.
* `RM01`–`RM03`, `RM07`–`RM10` — reported `N/A`: they targeted the argv/exe detection that round 2
  removed. Their concerns (other project's writer, root scoping, carriers) are covered by `M03`,
  `M07`, `M17` and by cases W02/W09.
* `RV01`–`RV08` — the independent reviewer's round-2 mutants, copied verbatim (same id, description,
  old and new strings) from the reviewer's mutation script: INT trap removed, wait bound `-lt` →
  `-le`, TERM exits 0, warning names the first-seen pid, only scan exit 3 counts as unknown,
  collection registration by exact string, bypass on any value other than `0`, scan stderr and exit
  status discarded.
* `RV09` — reported `N/A` as an equivalent mutant: it removes the waiter (`->`) skip, but a waiter
  line has `ADVISORY` in the field the scan compares with `WRITE`, so it can never match.
* `RV3-01`–`RV3-13` — the independent reviewer's round-3 mutants, copied verbatim (same id,
  description, old and new strings). `RV3-04` is reported `N/A`: it targets the shell fence of the
  test switch, which round 4 removed together with the switch, so its old string no longer exists;
  the FIFO and symlink-to-FIFO class is the Python `fstat` check, mutated by `RV3-02` and killed by
  W35.
* `RV4-01`–`RV4-11` — the independent reviewer's round-4 mutants, copied verbatim (same id,
  description, old and new strings) from the reviewer's `rv4_mutants.tsv`: the lock-table seam re-added
  under an unlisted shell name (RV4-01) and through `os.environ` in the scan (RV4-02), an unreadable
  registry read as `none` when no lock file exists (RV4-03), a dangling-symlink `index.db` treated as
  absent (RV4-04), an inode-only writer not counted (RV4-05), the `--dry-run` JSON python without `-I`
  (RV4-06), the inode-only label looking at the first holder line only (RV4-07), `--help` truncated
  (RV4-08), the `--dry-run` writer field `none` after a first-scan failure (RV4-09) or a scan failure
  during the wait (RV4-10), and a failed scan not ending the wait (RV4-11).
* `RV5-01`–`RV5-05` — the round-5 fixer's mutants of the code added in round 5: no retry of the
  registry read (RV5-01), a registry that keeps failing read as empty (RV5-02), the root enumeration
  without `-I` (RV5-03), and the lock scan (RV5-04) or the root enumeration (RV5-05) reading the
  registry without the retrying reader.
* `RV5R-01`–`RV5R-10` — the round-5 reviewer's mutants, adopted verbatim in round 6 (strings from the
  reviewer's `mkmut.py`; the descriptions are ours): only `OperationalError` retried (RV5R-01), one
  retry only (RV5R-02), 1/2/4 s pauses (RV5R-03), the registry read with a lock (RV5R-04) or in
  read-write-create mode (RV5R-05), the root enumeration aborting on the first unreadable registry
  (RV5R-06), an extra sleep after the warning (RV5R-07) or the bypass notice (RV5R-08), the raw root
  printed without `abspath` (RV5R-09), and a read that succeeds on a retry returning no roots
  (RV5R-10). Each is killed by a causal assertion that does not depend on wall-clock time: the
  watcher's event log and the pause log (W44, W47, W48, W37), the locked-registry read (W49), the
  served-with-a-corrupt-neighbour case (W46), the sleep ledger (W18, W06) and the normalised root
  (W52).
* `RV6-01` — the round-6 fixer's mutant: root membership checked again with `printf | grep -Fxq`
  under pipefail (the defect fixed in round 6); W53 kills it statically.
* A mutant run whose output has no `FAIL` line (for example a suite that stopped early, or one that
  only reported PRECONDITION-NOT-BUILT) is reported `INCONCLUSIVE` and counted as a failure of the
  run, never as a kill.
* `M01`–`M30` — the author's own mutants of the lock logic, validation, signal trap, bypass, output
  channel, inode-only fallback and its label, the scan-failure wording, the unreadable-registry
  handling (M26, M27), the one-line crash report (M28), the JSON escaping (M29) and the label keyed
  on the path text instead of the match-kind field (M30). `M20`, `M21`, `M24` are `N/A`: they
  targeted the test switch and its `lock_table` field, removed in round 4. Where a round rewrote the
  code an `Mnn` targets, its strings were rewritten to keep the same fault (git history shows each
  change); the table is in the script.

## Prerequisites

The test suite's own dependencies (bash, python3, coreutils, procps, Linux `/proc`, bwrap). Without
bwrap the suite SKIPs its [bwrap] cases, the baseline is not skip-free, and the run is refused.

## Usage

```bash
bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh
KEEP=/path/for/logs bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh   # keep logs there
ONLY=M03 bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh             # one mutant
ONLY="RV5R-01 RV5R-02" bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh   # several, space-separated
```

Output: first the `TMPDIR` used, the filesystem type and device of the scratch directory, the log
directory and the sha256 of the source wrapper and of the suite; `control-before PASS|FAIL`, one `<id> KILLED|SURVIVED|FLAKY|NOT-APPLIED|N/A <description>`
line per mutant (killed lines list the cases that failed in both runs; every mutant that was run ends
in `sha256=<the mutated copy's sha256>`), `control-after PASS|FAIL`,
then `control=… killed=K survived=S flaky=F not_applied=X na=N logs=<dir>`. Exit 0 only when both
baselines pass, nothing survives, nothing is flaky and every mutant applied. Every suite run's log is
kept in the log directory (`control-before.log`, `<id>.1.log`, `<id>.2.log`, `control-after.log`),
default a new `mktemp -d` directory whose path is printed. Runtime: one suite run is about 90 s
(measured 2026-12-09, 45 cases); a full run is two baselines plus one or two runs per mutant, about
three hours. Mutant copies are written under one `mktemp -d` directory, removed on exit.

## Edge cases

* `M16` (decimal instead of hex device numbers in the `/proc/locks` key) cannot be told apart on a
  device whose numbers are below 10 (for example `8:1`), where both formats print the same. Since
  round 4 W40 mounts a fresh tmpfs inside bwrap (device `00:8d` measured) and asserts, as a control
  needle, that the hex and decimal spellings differ, so the kill no longer depends on `TMPDIR`.
  Because a device mismatch still matches by inode, the mutant shows up as a wrong
  "matched by inode only" label on an exact match.
* The Python `fstat` regular-file check is now the only guard against a non-regular lock table (the
  shell fence went with the test switch); `RV3-02` removes it and `RV3-03` removes `O_NONBLOCK`, and
  W35 (a FIFO bound over `/proc/locks`) kills both.

## Related scripts

* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — the suite; guide `docs/scripts/test_lumen_mcp_writer_wait.md`.
* `scripts/lumen/lumen_mcp.sh` — the wrapper; guide `docs/scripts/lumen_mcp.md`.

## Last verified

2026-12-08 — full run on the 30-case suite: `control=PASS killed=36 survived=0 na=8` (rc=0)
(evidence `docs/qa/lumen_mcp_writer_wait_r3/mut_full.txt`).

2026-12-08 (round 4) — full run on the 40-case suite: `control=PASS killed=50 survived=0 flaky=0 not_applied=0 na=12`
(rc=0; both baselines `cases=40 failed=0 skipped=0`; TMPDIR on ext4, device 8:1, so M16 was killed by
W40 alone) (evidence
`docs/qa/lumen_mcp_writer_wait_r4/mutation_run.out`, per-mutant logs in `mut_logs/`).

2026-12-09 (round 5) — full run on the 45-case suite: `control=FAIL killed=66 survived=0 flaky=0 not_applied=0 na=12`
(rc=1). `control-before` passed. `control-after` failed W04 and W06 on wall-clock bounds at load average
68 to 80 on 16 CPUs, so by this script's rule the run is not accepted. A re-run of the unmutated suite right
after passed (load 71). Evidence: `docs/qa/lumen_mcp_writer_wait_r5/mutation_run.out`, `mut_logs/` and the
control re-run file next to them.
