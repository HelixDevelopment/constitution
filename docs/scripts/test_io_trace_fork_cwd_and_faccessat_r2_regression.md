# test_io_trace_fork_cwd_and_faccessat_r2_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T085 US2 Round 2 remediation regression for two IMPORTANT findings, **I-R2-4** and **I-R2-5**
(2026-09-30), against the real `gates/io_trace.sh`.

**I-R2-4 — fork inherits the parent's tracked cwd.** A forked child's cwd must be seeded from its *parent's*
tracked cwd at fork time, never unconditionally from `io_trace_parse.py`'s own process `start_cwd`.
Reproduced live before the fix: `cd sub; sh -c 'cat data.txt'` recorded a **non-existent**
`<start>/data.txt`, missing the real `<start>/sub/data.txt`. Any gate-input attribution built on that trace
would point at a path that never existed.

**I-R2-5 — `faccessat`/`faccessat2` traced.** Previously only existence checks (`stat`/`newfstatat`, e.g.
`[ -e marker ]`) were covered. A *permission-probe absence branch* such as `[ -r marker ]` uses
`faccessat`, so those reads were invisible — a gate whose entire behaviour turns on readability would
produce an empty input set.

The header is explicit that §11.4.199 applies: every check is a **real `strace` + parse invocation** through
the real `io_trace.sh` against scratch gate scripts the file constructs. No unit-level function calls.

## Prerequisites

- `sh`, `python3`, and **`strace` with `-f`** on the host.
- `scripts/fastcycle/gates/io_trace.sh` (and the parser it drives).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_fork_cwd_and_faccessat_r2_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Both findings' checks held — `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Any FAIL. |

No `2`/`3`/`4`. The `exit 0` at line 33 is inside the scratch fixture gate scripts this file writes, not
the suite's own verdict — the suite's verdict is the trailing
`if [ "$FAIL" -gt 0 ]; then exit 1; fi; exit 0`.

## Internal behaviour

- **R1-style fixtures** build a scratch tree, `cd` into a subdirectory and run a child process that reads a
  relative path; the assertion is that the recorded path resolves under the *subdirectory*, not under the
  trace's start cwd.
- **`R3` fixture** creates `absent_marker.txt` and drives a permission probe (`[ -r absent_marker.txt ]`)
  rather than an existence probe. The check asserts the `faccessat` record appears at all — the point being
  that a permission-probe *absence* branch is still a real read of gate-input state and must be attributed.
- Both halves assert on the parser's output structure (recorded read set), not on stderr from `strace`.
- Scratch gates and their data live under `mktemp`-style scratch paths the file itself creates; nothing in
  the real corpus is executed.

## Edge cases

- **No `strace`.** The mechanism is unavailable and the suite cannot honestly pass; it fails rather than
  skipping. That is a deliberate difference from `test_io_trace_red.sh`, which probes mechanism availability
  as a Section and is written to run *before* the tool exists.
- **Kernel without `faccessat2`.** The syscall set differs; a libc that emits `faccessat` only is still
  covered because both names are asserted, but a libc using `newfstatat` for `[ -r ]` would fall back into
  the I-R2-5 blind spot undetected.
- **Not covered.** Nested forks (a grandchild forking again) and threads other than the traced child.
- **Recorded-path existence.** Only the R1 case asserts the recorded path is real on disk; the absence
  branch by definition has no path to exist.

## Related scripts

- `docs/scripts/io_trace.md` — the tracing entry point under test.
- `docs/scripts/io_trace_parse.md` — the parser whose `start_cwd` seeding I-R2-4 corrects.
- `docs/scripts/test_io_trace_red.md` — T052, the RED suite that first pinned the tool's contract.
- `docs/scripts/io_trace_build_map.md` — the downstream consumer of the recorded read set.
