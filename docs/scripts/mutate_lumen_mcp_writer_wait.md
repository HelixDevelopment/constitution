# mutate_lumen_mcp_writer_wait.sh — paired mutation run for the Lumen MCP writer-lock tests

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T00:00:00Z |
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
runs first as the control and must pass. Each mutant must apply exactly once and change the file;
otherwise it is reported `NOT-APPLIED` and the run fails, so a mutant that did nothing can never
count as killed (§1.1, §11.4.273).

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
* `M01`–`M25` — the author's own mutants of the lock logic, validation, signal trap, bypass, output
  channel, test-seam fence and label (M20, M21, M24), inode-only fallback and its label (M22, M23)
  and the scan-failure wording (M25); the table is in the script.

## Prerequisites

The test suite's own dependencies (bash, python3, coreutils, procps, Linux `/proc`).

## Usage

```bash
TMPDIR=<dir on a filesystem whose device minor is >= 10> \
  bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh
ONLY=M03 bash scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh   # one mutant
```

Output: `control PASS|FAIL`, one `<id> KILLED|SURVIVED|NOT-APPLIED|N/A <description>` line per
mutant (killed lines list the failing cases), then
`control=… killed=K survived=S not_applied=X na=N`. Exit 0 only when the control passes, nothing
survives and every mutant applied. Runtime: the suite runs once for the control and once per mutant; measured 2026-12-08 on one host at
about 2.5 to 3 minutes per run with the 22-case suite (round 2); the 30-case suite (round 3) and 37
runs (control plus 36 mutants) take about two hours. Use `ONLY=<id>` to run one mutant, or allow at
least 10000 s.
Writes only under one `mktemp -d` directory, removed on exit.

## Edge cases

* `M16` (decimal instead of hex device numbers in the `/proc/locks` key) cannot be told apart on a
  filesystem whose device numbers are below 10 (for example `8:1`), where both formats print the
  same; run with `TMPDIR` on a tmpfs such as `/run/user/<uid>` (device `0:70` on the authoring host).
  Since round 3 a device mismatch still matches by inode, so `M16` no longer turns a writer into
  "none"; it is killed by W04, which asserts that a normal (exact) match carries no
  "matched by inode only" note.
* There is no mutant for the Python `fstat` regular-file check inside the scan: the shell refuses a
  non-regular seam first, and reaching the Python check needs the seam to be swapped between the two
  checks. That line is defence in depth and is untested.

## Related scripts

* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — the suite; guide `docs/scripts/test_lumen_mcp_writer_wait.md`.
* `scripts/lumen/lumen_mcp.sh` — the wrapper; guide `docs/scripts/lumen_mcp.md`.

## Last verified

2026-12-08 — full run on the 22-case suite: `control=PASS killed=22 survived=0 not_applied=0 na=7`
(evidence `docs/qa/lumen_mcp_writer_wait_r2/mut_r3.txt`).
