# mutate_lumen_mcp_writer_wait.sh — paired mutation run for the Lumen MCP writer-lock tests

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:30:00Z |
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
`failed=0 skipped=0`; without a passing, skip-free baseline the run is refused and no kill is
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
```

Output: first the `TMPDIR` used, the filesystem type and device of the scratch directory and the log
directory; `control-before PASS|FAIL`, one `<id> KILLED|SURVIVED|FLAKY|NOT-APPLIED|N/A <description>`
line per mutant (killed lines list the cases that failed in both runs), `control-after PASS|FAIL`,
then `control=… killed=K survived=S flaky=F not_applied=X na=N logs=<dir>`. Exit 0 only when both
baselines pass, nothing survives, nothing is flaky and every mutant applied. Every suite run's log is
kept in the log directory (`control-before.log`, `<id>.1.log`, `<id>.2.log`, `control-after.log`),
default a new `mktemp -d` directory whose path is printed. Runtime: one suite run is about 75 s
(measured 2026-12-08, 40 cases); a full run is two baselines plus one or two runs per mutant, about
two hours. Mutant copies are written under one `mktemp -d` directory, removed on exit.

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
