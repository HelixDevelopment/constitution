# lumen_stdio_eof_wrapper.sh — run `lumen stdio`, map one shutdown shape to exit 0

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Signals](#signals)
- [Edge cases](#edge-cases)
- [Known residuals](#known-residuals)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

ory/lumen v0.0.42 (go-sdk v1.3.1) exits 1 with `Error: server is closing: EOF` when the client sends
a request and closes stdin before the response is written. The SDK drops that response (stdout is 0
bytes). The wrapper reports exit 0 for that one shape and passes everything else through. It does
not recover the dropped response. Upstream draft: `docs/upstream/ory_lumen_stdio_eof_exit_status.md`
(not posted). Retire the wrapper when lumen ships go-sdk >= v1.8.0.

## Usage

```bash
LUMEN_BIN=/path/to/lumen scripts/lumen/lumen_stdio_eof_wrapper.sh [lumen-stdio-args...]
```

`LUMEN_BIN` is required. The wrapper never looks for `lumen` on PATH, because a different program
named `lumen` exists on real hosts. `scripts/lumen/lumen_mcp.sh` resolves the binary, exports
`LUMEN_BIN` and execs the wrapper. stdin and stdout are passed through directly; stderr is passed
through live and also captured (unbounded, in an unlinked file) to decide the mapping.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | lumen exited 1 and its stderr holds the exact line `Error: server is closing: EOF`; also lumen's own 0 |
| 4 | `LUMEN_BIN` unset, or it does not name an executable regular file |
| 6 | scratch dir, capture file or fifo could not be created (`lumen_mcp.sh` exit 5 is a different thing) |
| 128+n | a forwarded signal n arrived before lumen was started; lumen never runs |
| other | lumen's own status unchanged, including 128+n for a signal |

## Signals

SIGHUP, SIGINT and SIGTERM are forwarded. The traps are installed before anything is forked, so
the rule holds in every phase:

| Phase | What happens |
| --- | --- |
| Before lumen is forked | The wrapper exits 128+n itself and lumen is never started. |
| Just after the fork, or lumen ignores the first signal | The signal is re-sent every 0.2 s, at most 5 times, while lumen lives. |
| Steady state | Forwarded; the wrapper returns lumen's real status (for real lumen 143, 129, 130). |
| During lumen's own shutdown | Forwarded; the wrapper waits and returns lumen's real status. |

An interrupted `wait` returns 128+n, which is not lumen's status, so the wrapper only takes a status
from a `wait` that no signal interrupted, and otherwise reads lumen's saved status once lumen is gone
(this relies on bash keeping a reaped child's status for `wait PID`, measured on bash 5.3.9). lumen
is started with SIGINT/SIGQUIT reset, because a background child of a non-interactive bash inherits
them as ignored.

Every other signal is not forwarded. It acts on the wrapper by its default action; SIGKILL cannot be
trapped at all. With `setpriv` available lumen runs under `--pdeathsig TERM`, so when the wrapper
dies lumen receives TERM (not the original signal); without `setpriv` lumen keeps running until its
stdin closes.

A signal that is already ignored when the wrapper starts stays ignored: bash can neither trap nor
reset it, so the wrapper does not react to it and lumen inherits it ignored. A script that starts
the wrapper as `cmd &` passes SIGINT and SIGQUIT ignored; start it with
`env --default-signal=HUP,INT,QUIT,TERM` when INT must work.

## Edge cases

* The mapping fires when ANY stderr line equals the EOF line and lumen exited 1 (two `Error:` lines
  with the EOF one first still map to 0; real lumen prints one).
* When lumen dies of a signal, bash may print its job-status line on stderr.
* The scratch dir lives for a few milliseconds: the capture file and fifo are opened and unlinked,
  and the dir removed, before `tee` or lumen starts, so no data is ever written there. A SIGKILL
  inside that first window leaves the empty 0700 `lumen_eof.*` dir behind; it can hold a 0-byte
  `err` and an empty `fifo`. Round 4 measured this in 119 of 200 SIGKILLs sent 0-19 ms after spawn
  at a load of about 28. A SIGKILL after the window leaves nothing (test T18 pins the first case,
  test T12 the second). Nothing sweeps such a dir; remove it by hand if it appears.

## Known residuals

Recorded here so none is lost until each is registered as a tracked item on `main` (the item ids
are minted there by `scripts/reporting/report_item.sh`, never invented on this branch).

| Residual | Where |
| --- | --- |
| The plugin-cache binary is not identity-checked (only the `PATH` fallback is) | `scripts/lumen/lumen_mcp.sh` |
| Same plugin-choice defect class as the one fixed in `lumen_mcp.sh`: `sort -V` over whole paths | `scripts/lumen/lumen_verify.sh` line 34 |
| Same class: last glob entry taken, no version sort, one config dir only | `scripts/lumen/tests/test_gen_lumenignore.sh` line 23 |
| bash may print its job-status line on stderr when lumen dies of a signal | this wrapper |
| The stderr capture is unbounded (held in an unlinked file until exit) | this wrapper |
| The status read after an interrupted `wait` is measured on bash 5.3.9 only | this wrapper |
| A SIGKILL in the first few milliseconds leaves an empty dir that nothing sweeps | this wrapper |
| Live case T06 assumes lumen answers `initialize` within 1 s | the test suite |
| The signal cases need `env --default-signal` when the suite itself is started with SIGINT ignored; without it T19 fails (never a pass) | the test suite |
| The upstream report draft is not posted | `docs/upstream/ory_lumen_stdio_eof_exit_status.md` |

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the caller.
* `scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh` — the tests and the paired mutation check.

## Last verified

2026-12-08: the suite and the mutation check pass (see the commit message for the exact output).
