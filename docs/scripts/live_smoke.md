# live_smoke.sh — live captured-evidence smoke run for scheduled-work-engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Boots the **real built binary** and drives the full work-item lifecycle end to end, capturing the
transcript as evidence. Two independent surfaces are exercised:

- **(A) REST over TLS** (HTTP/1.1 and HTTP/2 via `curl`): create → list → mark-done → verify.
- **(B) MCP over stdio** (JSON-RPC 2.0): `initialize` → `tools/call create` → `list`.

Both go through the same engine, which is the point — a client library's success is not evidence the
server works, and a server's unit tests are not evidence the wire protocol works.

## Prerequisites

`go` (to build the binary), `curl`, `python3` for JSON assertions without `jq`. A port the engine can
bind on the loopback interface.

## Usage examples

```bash
bash scripts/scheduled-work-engine/test/live_smoke.sh
```

Exit `0` when every step is confirmed, `1` on any failure. The transcript goes to stdout **and** to
`qa-results/<ts>/live_smoke.log`.

## Edge cases

**The HTTP/3 + brotli surface is NOT exercised here, and the script says so.** `curl` on this host does
not speak h3; that surface is proven by `test/integration_test.go`, which uses a real h3 client. The
honest boundary is stated in the header rather than left for a reader to infer from an absent leg.

**A create that returns no id fails immediately.** `[ -n "$ID" ] || …exit 1` — a lifecycle walk that
proceeds without an id would be asserting against a phantom item.

**The evidence file is written even on failure.** The log is opened before the steps run, so a failing
run leaves the same artefact a passing one would, and the diagnosis starts from captured output rather
than from a re-run.

**The transcript is the evidence, not the exit code.** The assertions are made on parsed JSON fields at
each step, and each step's verdict is printed, so the log records what was observed.

## Internal behaviour

The script changes into the engine directory, builds the binary, starts it on a loopback port,
and then walks surface A with `curl` plus `python3` field extraction (jq-free), and surface B by piping
JSON-RPC frames over stdio and asserting the responses. `log()` tees every line to stdout and the
evidence file. On completion it stops the server and reports the aggregate verdict.

## Related scripts

`meta_mutation.sh` (the paired §1.1 mutation proving the engine suite can fail) · the engine's Go tests
and `test/integration_test.go` (the h3 surface) · the `scheduled-work` MCP server definition.

## Last verified

2026-07-02.
