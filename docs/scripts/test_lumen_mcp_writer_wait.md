# test_lumen_mcp_writer_wait.sh — hermetic writer/wait tests for the Lumen MCP entry point

| Field | Value |
| --- | --- |
| Revision | 1 |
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

Hermetic tests of how `scripts/lumen/lumen_mcp.sh` handles a concurrent `lumen index` writer: who
counts as a writer, the bounded wait, the one-line stderr notice, and the bypass. No real Lumen
index, no embedder and no network are used; the real wrapper runs against the real `/proc`.

## Cases

| Case | Asserts |
| --- | --- |
| W01 | no writer: serves, rc 0, stderr empty (positive control) |
| W02 | a python3 process quoting `<lumen binary> index <root>` is not a writer (control needle: its argv holds the triple) |
| W03 | a python3 process quoting `lumen-x index <root>` is not a writer |
| W04 | a real writer that outlives `LUMEN_MCP_WRITER_WAIT=3`: waits 3 s or more, serves, one `WARNING` line naming its pid (control needle: the writer's exe is the lumen-named fixture binary) |
| W05 | a real writer that ends inside the bound: serves after it ends, one `finished` line, no warning |
| W06 | `LUMEN_MCP_ALLOW_CONCURRENT_INDEX=1`: serves at once with one notice line |
| W07 | invalid `LUMEN_MCP_WRITER_WAIT` (`abc`, `-1`, `1.5`, ` 3`) and `LUMEN_MCP_WRITER_POLL` (`0`, `abc`) exit 2; `WAIT=0` and empty are accepted |
| W08 | `lumen index .` started in the project root is detected (root resolved against the writer's cwd) |
| W09 | a non-dumpable process with a matching argv (its `/proc/<pid>/exe` cannot be read) counts as a writer (control needle: the exe really is unreadable) |
| W10 | the wrapper has no `die 5` path |

## Fixtures

* The lumen binary is a **copy of bash named `lumen`**; bash runs the file `index` (writer) or
  `stdio` (server) from its cwd as its script, so `/proc/<pid>/exe` is a lumen-named binary.
* Carriers are python3 processes; the W09 carrier calls `prctl(PR_SET_DUMPABLE, 0)`.
* The index registry is a one-row SQLite `projects` table in a scratch `XDG_DATA_HOME`.

These are logic tests of the wrapper with fixture processes. They are not live evidence about the
real Lumen indexer (§11.4.289(C)).

## Prerequisites

bash, python3 (stdlib), coreutils, a Linux `/proc`.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
WRAP=/path/to/mutated/lumen_mcp.sh bash scripts/lumen/tests/test_lumen_mcp_writer_wait.sh
```

Output: one `Wnn PASS|FAIL` line per case, then `cases=N failed=M`; exit 0 only when all pass.
Runtime about 15 s. Everything is written under one `mktemp -d` directory (honours `TMPDIR`),
removed on exit; every fixture process is killed by its exact pid. `HOME` is never set.

## Edge cases

* Timing assertions are coarse (`>= bound` and `< 15 s`), whole seconds from bash `SECONDS`.
* There is no case for an unreadable writer **cwd** with a relative root (counted as a writer by the
  wrapper); a mutation that skips such processes survives this suite.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the wrapper under test; guide `docs/scripts/lumen_mcp.md`.
* `scripts/lumen/tests/test_lumen_mcp.sh` — resolution and refusal tests against a real index.

## Last verified

2026-12-08 — `cases=10 failed=0`, three runs with identical normalised output. Against the wrapper
before this change: `cases=10 failed=9` (W01 passed).
