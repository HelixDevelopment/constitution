# Upstream issue draft: ory/lumen `lumen stdio` exits 1 on stdin EOF (DRAFT, not posted)

| Field | Value |
| --- | --- |
| Status | draft, NOT posted |
| Target | https://github.com/ory/lumen (issue) |
| Observed | binary `~/go/bin/lumen`, version string "dev"; plugin 0.0.42 (2026-12-07) |
| Local workaround | `scripts/lumen/lumen_stdio_eof_wrapper.sh` |

## Title
`lumen stdio` exits with status 1 and prints usage when the client closes stdin

## Observed
An MCP client that sends `initialize` and then closes stdin right away gets:

    $ printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}' | lumen stdio; echo rc=$?
    Error: server is closing: EOF
    Usage:
      lumen stdio [flags]
    ...
    rc=1

Hosts then report "lumen exited with status 1" / a closed connection.

## Measured detail
It is a race: when the server has time to answer before EOF (`sleep 1` after the request), the
same input exits 0 with empty stderr. Only an EOF that arrives before the response gives rc=1
(reproduced on about half of immediate-close runs here).

## Expected
Stdin EOF is the normal way a stdio MCP client ends a session; the server should exit 0 and not
print the cobra usage block (a runtime error after flag parsing should set `SilenceUsage`).

## Not claimed
Root cause in the Go source was not read; the cause above is inferred from the message text.
