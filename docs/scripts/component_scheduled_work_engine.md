# scripts/scheduled-work-engine — scheduled-work tracking service component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/scheduled-work-engine/` is a Go service that records background-queue work items and lets an agent,
when a reminder fires, re-verify items that are blocked, uncertain or overdue before reporting them done
(§11.4.6, §11.4.108). It backs the `REMINDER` and `BACKGROUND` action prefixes (§11.4.140). The module is
`github.com/HelixDevelopment/HelixConstitution/scripts/scheduled-work-engine`. Its own `README.md` and
`DESIGN.md` are the detailed references; this guide is the index into them.

## Entry points

| Path | Role |
| --- | --- |
| `cmd/scheduled-work/main.go` | the binary, with subcommands `serve`, `mcp-stdio`, `acp-stdio` |
| `internal/store` | JSON file store and item model |
| `internal/server` | REST over gin, HTTP/3 (quic-go), brotli middleware, TLS, MCP over HTTP |
| `internal/mcp`, `internal/acp` | MCP and ACP-equivalent JSON-RPC over stdio |
| `test/` | integration test, `live_smoke.sh`, `meta_mutation.sh` |

## Usage

```bash
go build -o bin/scheduled-work ./cmd/scheduled-work
SWQ_ADDR=127.0.0.1:8787 ./bin/scheduled-work serve
./bin/scheduled-work mcp-stdio
./bin/scheduled-work version     # also -v / --version; `acp-stdio` is the third stdio mode
```

Configuration is by environment: `SWQ_ADDR`, `SWQ_DB`, `SWQ_TLS_CERT` / `SWQ_TLS_KEY`, `SWQ_BROTLI`, `SWQ_H3`,
`SWQ_MAX_BODY_BYTES` (request body cap, default 1 MiB, larger gives 413) and `SWQ_AUTH_TOKEN` (optional
bearer token required on every REST and `/mcp` request, `/healthz` stays open; a non-loopback bind should set
it). The last two are documented in `cmd/scheduled-work/main.go`, not in the README; the other defaults are in
the README. Statuses are `scheduled`, `in-progress`, `blocked`, `uncertain`, `done`, `cancelled`,
plus `overdue`, which is derived on read and never stored. The REST routes are under `/api/v1/items` and
`/healthz`; the MCP tool list is in the README and in `skills/scheduled-work-queue/SKILL.md`.

## Inputs and outputs

Input is REST or MCP requests; the state is one JSON file (`SWQ_DB`, default `./scheduled_work.json`). The
build output is a derivative that is gitignored (§11.4.30).

## Tests

- `go test ./...` for unit tests and `go test -race ./test/` for the integration test over a real HTTP/3 and
  brotli round trip. The full-suite manifest runs the module as one `go-test` entry (default tier).
- `test/meta_mutation.sh` breaks the mark-done handler in `internal/store/store.go`, expects the tests to fail,
  and restores the file on every exit path. `test/live_smoke.sh` boots the real binary and exercises REST over
  TLS and MCP over stdio. Both are heavy tier in the manifest.

## Honest limits

- `live_smoke.sh` uses `curl`, which does not speak HTTP/3, so its REST leg uses the h1/h2 fallback of the same
  engine; HTTP/3 is proven by the Go integration test only.
- `DESIGN.md` carries an ACP honesty note; read it before relying on the ACP-equivalent surface.
- `UNCONFIRMED:` a production deployment; the shipped TLS default is a self-signed development certificate.

## Related guides

- [Script guides index](README.md); the module's `README.md` and `DESIGN.md` in `scripts/scheduled-work-engine/`.
