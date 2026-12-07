# lumen_stdio_eof_wrapper.sh — run `lumen stdio`, map one shutdown shape to exit 0

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Signals](#signals)
- [Edge cases](#edge-cases)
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

`scripts/lumen/lumen_mcp.sh` execs it. stdin and stdout are passed through directly; stderr is passed
through live and also captured (unbounded, in an unlinked file) to decide the mapping.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | lumen exited 1 and its stderr holds the exact line `Error: server is closing: EOF`; also lumen's own 0 |
| 4 | lumen binary missing, not a regular file, or not executable |
| 6 | scratch dir, capture file or fifo could not be created (`lumen_mcp.sh` exit 5 is a different thing) |
| other | lumen's own status unchanged, including 128+n for a signal |

## Signals

SIGTERM, SIGHUP and SIGINT are forwarded to lumen (also during start-up: the traps are installed
before anything is forked) and the wrapper returns lumen's real status (143, 129, 130). lumen is
started with SIGINT/SIGQUIT reset, because a background child of a non-interactive bash inherits them
as ignored. SIGKILL of the wrapper cannot be trapped: with `setpriv` available lumen runs under
`--pdeathsig TERM` and stops too; without `setpriv` lumen keeps running until its stdin closes.

## Edge cases

* The mapping fires when ANY stderr line equals the EOF line and lumen exited 1 (two `Error:` lines
  with the EOF one first still map to 0; real lumen prints one).
* When lumen dies of a signal, bash may print its job-status line on stderr.
* The scratch dir lives for milliseconds: the capture file and fifo are opened and unlinked before
  lumen starts, so nothing is left behind even after SIGKILL.

## Related scripts

* `scripts/lumen/lumen_mcp.sh` — the caller.
* `scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh` — the tests and the paired mutation check.

## Last verified

2026-12-07: the suite and the mutation check pass (see the commit message for the exact output).
