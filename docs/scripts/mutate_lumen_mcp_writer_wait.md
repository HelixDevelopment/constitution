# mutate_lumen_mcp_writer_wait.sh — paired mutation run for the Lumen MCP writer-lock tests

| Field | Value |
| --- | --- |
| Revision | 2 |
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
* `M01`–`M19` — the author's own mutants of the lock logic, validation, signal trap, bypass and
  output channel; the table is in the script.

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
about 2.5 to 3 minutes per run, so the full set of 23 runs takes over one hour (a 3000 s outer
`timeout` cut the first measured run at M12). Use `ONLY=<id>` to run one mutant, or allow at least 5000 s.
Writes only under one `mktemp -d` directory, removed on exit.

## Edge cases

* `M16` (decimal instead of hex device numbers in the `/proc/locks` key) cannot be told apart on a
  filesystem whose device numbers are below 10 (for example `8:1`), where both formats print the
  same; run with `TMPDIR` on a tmpfs such as `/run/user/<uid>` (device `0:70` on the authoring host).

## Related scripts

* `scripts/lumen/tests/test_lumen_mcp_writer_wait.sh` — the suite; guide `docs/scripts/test_lumen_mcp_writer_wait.md`.
* `scripts/lumen/lumen_mcp.sh` — the wrapper; guide `docs/scripts/lumen_mcp.md`.

## Last verified

2026-12-08 — full run on the 22-case suite: `control=PASS killed=22 survived=0 not_applied=0 na=7`
(evidence `docs/qa/lumen_mcp_writer_wait_r2/mut_r3.txt`).
