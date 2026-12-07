# cm_label_sync_mcp.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [(1) Structural — always, fixture-mutation-tested](#1-structural-always-fixture-mutation-tested)
  - [(2) Runtime — skipped with `--structural-only`; honest SKIP when `go`/`jq` absent](#2-runtime-skipped-with---structural-only-honest-skip-when-gojq-absent)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-LABEL-SYNC-MCP` for the **§11.4.182** label-sync MCP server (`scripts/label-sync/mcp/label-mcp/`).

The gate asserts the server is present, documented and **genuinely speaks the protocol** — the last part by a
real stdio handshake, not by reading source.

### (1) Structural — always, fixture-mutation-tested

| Id | Asserts |
| --- | --- |
| (a) | `server.go`, `main.go`, `server_test.go` are present under `mcp/label-mcp/` |
| (b) | the launcher `scripts/label-sync/mcp/label-mcp.sh` is executable and carries a §11.4.18 header |
| (c) | `mcp/label-sync-mcp.json` is valid JSON, declares `mcpServers.label-sync` with a `command` that **exists**, and its `autoApprove` list contains **no mutating tool** (`label_switch_alias`, `label_register`, `label_heartbeat`, `label_done`) |
| (d) | `server.go` implements **all 7** tools and `docs/label-sync/MCP.md` names each |
| (e) | `server.go` pins protocol `2024-11-05` and answers `-32601` / `-32700` |
| (f) | `prove_mcp_mutations.sh` is present |

### (2) Runtime — skipped with `--structural-only`; honest SKIP when `go`/`jq` absent

| Id | Asserts |
| --- | --- |
| (g) | `go test -race ./mcp/...` exits 0 |
| (h) | a **stdio smoke** through the launcher against a **temp** state dir: `initialize` → `protocolVersion 2024-11-05`; `tools/list` → 7 tools; unknown method → `-32601`; malformed line → `-32700`; `label_register` + `label_switch_alias` + `label_get` → the follower's label shows the **NEW** alias; stdin EOF → exit 0 |

Check (c)'s autoApprove rule is the security-relevant one: an auto-approved **mutating** tool means an agent can
change the whole fleet's labels without any approval step.

## Prerequisites
- `bash`, `grep`.
- `jq` and `go` for the runtime checks (the smoke test reuses the launcher and a temp binary dir).

## Usage examples
```bash
# full run, including go test -race and the stdio smoke
bash scripts/gates/cm_label_sync_mcp.sh

# structural assertions only — no Go build
bash scripts/gates/cm_label_sync_mcp.sh --structural-only

# explicit root
bash scripts/gates/cm_label_sync_mcp.sh --root /path/to/constitution
```
Flags: `--root <dir>`, `--structural-only`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every structural check passed, and every runtime check that ran passed (honest SKIPs do not fail the gate). |
| `1` | At least one check FAILed. |
| `2` | Usage error — unknown argument, or the constitution root was not found. |

Unlike its sibling `cm_label_sync_hooks.sh` / `cm_label_sync_render.sh`, this gate has **no CANNOT-DETERMINE
branch**: the runtime checks **SKIP honestly** when `go`/`jq` are absent, and the gate still exits 0. That
asymmetry is real and worth knowing — **a green `cm_label_sync_mcp.sh` on a host without `go` means the
protocol was never exercised.** Read the per-check `SKIP` lines before quoting the verdict as protocol proof.

## Edge cases
- **The stdio smoke is the only real protocol evidence.** The structural checks (d) and (e) grep `server.go`;
  only (h) proves the handshake, the error codes and the relabel actually work.
- **`--structural-only` is explicit**, so an accidental narrowing is visible in the command line.
- **The smoke uses a TEMP state dir**, so it cannot disturb a live label bus or a real state directory.
- **The `command` in `mcp/label-sync-mcp.json` must exist**, which catches a moved launcher — a config pointing
  at a vanished path is the §11.4.196(F) configured-but-not-in-use failure.
- **Honest scope (§11.4.6).** A full PASS proves the server handles the protocol frames it is driven with. It
  does not prove every tool's semantics under concurrent multi-agent load — `go test -race` covers the
  concurrency the suite exercises, not all of it.

## Internal behaviour
Parses the three flags, guards `root` (exit 2), then runs structural checks (a)–(f) by file inspection, JSON
parsing and token greps against the server source and docs. Unless `--structural-only`, it runs
`go test -race ./mcp/...` and then the stdio smoke: it builds into a temp binary dir, starts the launcher with a
temp state dir, and drives the six frame exchanges listed under (h), asserting each response. Failures accumulate
into `fail`; exit 1 on any, else 0.

## Related scripts
- `scripts/label-sync/mcp/label-mcp.sh` — the launcher the smoke drives.
- `scripts/label-sync/mcp/label-mcp/prove_mcp_mutations.sh` — the in-tree mutation proof.
- `docs/label-sync/MCP.md` — the tool documentation asserted by (d).
- `scripts/gates/cm_label_sync_mcp_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_label_sync_adapters.sh`, `cm_label_sync_hooks.sh`, `cm_label_sync_render.sh` — the sibling
  label-sync gates.

## Last verified
2026-12-04 — the structural/runtime split, the autoApprove prohibition, the stdio smoke assertions, flags and
exit contract read from `scripts/gates/cm_label_sync_mcp.sh` (124 lines) in this worktree.
