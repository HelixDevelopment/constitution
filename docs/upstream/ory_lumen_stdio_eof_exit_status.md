# Upstream issue draft: ory/lumen exits 1 when stdin closes before a request is answered (DRAFT, NOT POSTED)

| Field | Value |
| --- | --- |
| Status | draft, NOT posted |
| Target | https://github.com/ory/lumen (issue), cross-reference modelcontextprotocol/go-sdk |
| Observed | `~/go/bin/lumen` = ory/lumen v0.0.42 (`lumen version` prints `dev`), built with go-sdk v1.3.1; the plugin-cache binary (also 0.0.42, go-sdk v1.3.1) shows the same |
| Measured | 2026-12-07 by an independent review: 90 of 90 immediate-close runs fired the error here (bare, wrapper and plugin binary), stdout 0 bytes in every one |
| Local workaround | `scripts/lumen/lumen_stdio_eof_wrapper.sh` (maps this one shape to exit 0) |

## Title
`lumen stdio` exits 1 with "server is closing: EOF" and prints the usage block when the client closes stdin before the response is written

## Observed
Send `initialize`, close stdin at once:

    $ printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}' | lumen stdio; echo rc=$?
    Error: server is closing: EOF
    Usage:
      lumen stdio [flags]
    ...
    rc=1

stdout is 0 bytes: the response to the accepted request is never written. With nothing in flight
(or when the answer is written before EOF) the same binary exits 0 with empty stderr.

## Cause (read from the go-sdk v1.3.1 source)
In `internal/jsonrpc2/conn.go` the read loop sees `io.EOF` after enqueueing the request; the
response's `write()` then fails via `shuttingDown(ErrServerClosing)`, which formats
`"%w: %v"` (the EOF is not wrapped). `wait()` discards a `readErr` that is `io.EOF` but returns
that write error, so `Server.Run` returns "server is closing: EOF", and lumen's cobra command
(`cmd/stdio.go`, no `SilenceUsage`) prints it with usage and `os.Exit(1)`.

## Verified fix (measured by the round-1 reviewer in a scratch build; not re-measured by the author of this draft)
Rebuilding lumen v0.0.42 against go-sdk v1.8.0 (which wraps with `%w: %w`): 40 of 40
immediate-close runs exit 0 with empty stderr; the answered-session control still exits 0 and
returns its result.

## Asks
1. Bump `github.com/modelcontextprotocol/go-sdk` to >= v1.8.0.
2. Set `SilenceUsage` on the `stdio` command so a runtime error does not print the usage block.

## Remaining upstream problem (not fixed by the bump)
The dropped response itself persists in v1.8.0 (stdout still 0 bytes): modelcontextprotocol/go-sdk
#1061 "stdio: responses to already-received requests are dropped when stdin EOF arrives first
(one-shot pipes get no output)" (open) and PR #1067 "internal/jsonrpc2: allow EOF-side responses to drain" (open). A client that hangs up immediately gets no answer; that is the SDK's
behaviour, not lumen's.

## Not claimed
The statement that hosts report "lumen exited with status 1" for this case is UNCONFIRMED: no
host log is cited here. The issue/PR numbers and titles were re-fetched with `gh` by the round-2 independent reviewer (both #1061 and #1067 open on 2026-12-07); the author of this draft did not fetch them.
