# mcp/label-mcp.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [stdout is the protocol channel](#stdout-is-the-protocol-channel)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Side effects](#side-effects)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`label-mcp.sh` is the **launcher for the label-sync MCP server** (`label-mcp`).

It builds the Go binary when it is missing **or stale**, then `exec`s it so that stdin/stdout remain the
MCP stdio channel. After a constitution pull every consumer therefore runs the current server with no
manual build step.

"Stale" here is specific: any `*.go` or `go.mod` in the label-sync module newer than the binary. (Note this
is a *timestamp* comparison, whereas `labelctl.sh` uses `bincache.sh`'s source-digest rule — see
`docs/scripts/bincache.md`. The two launchers differ on this point.)

### stdout is the protocol channel

Every diagnostic this launcher emits goes to **stderr**. That is not tidiness: an MCP server communicates
over stdout as JSON-RPC 2.0, and a single stray `echo` on stdout corrupts the protocol stream and breaks
the client. So the launcher keeps its own output off stdout entirely.

## Prerequisites

- `bash`.
- A Go toolchain **or** a prebuilt binary. Neither ⇒ exit `2`.
- `flock` for build serialisation (the build is `flock`-serialised, `nice`d, and runs with `GOPROXY=off` —
  the module is stdlib-only, so no network is needed or attempted).
- Environment variables (names only):

| Variable | Meaning |
| --- | --- |
| `LABEL_SYNC_DIR` | State dir (default `$HOME/.local/state/constitution-label-sync`). |
| `LABEL_SYNC_BIN` | Binary cache dir (default per checkout — see `bincache.sh`). |

## Usage examples

```bash
# run the server: stdio JSON-RPC 2.0, stdout is the protocol channel
bash scripts/label-sync/mcp/label-mcp.sh

# build only, then print the binary path
bash scripts/label-sync/mcp/label-mcp.sh --build

# print the binary path without building
bash scripts/label-sync/mcp/label-mcp.sh --bin
```

Typical MCP client configuration points at the absolute path of this script as the command, so the client
gets a freshly built server every time it connects.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The server exited cleanly (clean EOF). |
| server exit code | When the server itself fails, its status is propagated (the `exec` makes this the launcher's status). |
| `2` | **Cannot determine**: no Go toolchain *and* no prebuilt binary, or the build failed. **`2` is never a pass.** |

`2` is deliberately distinct from a server error: "I could not produce a server" and "the server ran and
reported a problem" are different facts, and a client that treats them as one will misdiagnose a missing
toolchain as a protocol fault.

## Side effects

Writes only under the binary cache dir, and only when a build is needed. The build is `flock`-serialised
so two concurrent MCP client connections cannot race on the same binary.

## Edge cases

- **No Go toolchain and no prebuilt binary.** `2` — never a silent no-op.
- **A failed build.** `2`, with the build diagnostics on stderr.
- **Binary present and not stale.** No build; straight to `exec`. The common path.
- **A stale binary** (`*.go` or `go.mod` newer). Rebuilt before exec.
- **Two clients connecting at once.** The `flock` serialises the build; one builds, the other waits.
- **A `nice`/`GOPROXY=off` build.** Intended: the module is stdlib-only, so no network fetch is attempted.
  If you add a dependency, that assumption breaks and the build will fail rather than silently fetching.
- **A diagnostic accidentally written to stdout.** Would corrupt the JSON-RPC stream — this is the specific
  failure mode the stderr-only rule exists to prevent.

## Internal behaviour

1. Parses the optional `--build` / `--bin` flags.
2. Resolves the binary cache dir from `LABEL_SYNC_BIN` (default via `bincache.sh`).
3. Checks whether the binary is missing or older than any `*.go` / `go.mod` in the module.
4. If a build is needed: take the `flock`, run the build `nice`d with `GOPROXY=off`, then release.
5. `--build` prints the binary path and exits; `--bin` prints it without building.
6. Otherwise `exec` the server so stdin/stdout stay the MCP stdio channel, and inherit its exit status.

## Related scripts

**Sibling launcher**: `scripts/label-sync/labelctl.sh` (the `labelctl` / `label-busd` binaries; uses
`bincache.sh`'s source-digest staleness rule).

**Related**: `scripts/label-sync/bincache.sh` (the per-checkout binary cache).

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/labelctl.md`, `docs/scripts/bincache.md` and `docs/scripts/label-sync-lib.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/mcp/label-mcp.sh` → exit `0`. `bash
scripts/label-sync/mcp/label-mcp.sh --bin` prints the binary path on stdout and exits `0` without building
anything.
