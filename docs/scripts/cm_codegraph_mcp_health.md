# cm_codegraph_mcp_health.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-CODEGRAPH-MCP-HEALTH` gate for **§11.4.80(4)**, **§11.4.201** and **§11.4.273**; it closes the class
behind `OWED-GATE-102`'s "no upgrade-compatibility-probe harness" blocker for the MCP surface.

It asserts — **from a real round trip, never from config-reading** — that the project's declared `codegraph`
MCP server answers `initialize` → `tools/list` → `codegraph_status` *right now*, and, when `--probe-symbol` is
given, a known-symbol search plus a fabricated-symbol negative control.

Every measurement is delegated to `scripts/codegraph/codegraph_mcp_health.py`, which runs checks `H1..H9`:
declared server, version pin + duplicate installs, runner-patch applicability for the *installed* version,
stale state files, WAL growth, watchdog/OOM evidence, user-scope stock servers, the round trip itself, and
index schema/state. The gate maps that tool's verdict onto its own exit codes.

**The incident this closes** (2026-10-27, `/mcp`: "Failed to reconnect to codegraph: -32000"): an upstream
version bump changed the code shape the read-only runner patch anchors on, the sanctioned wrapper exited 5
with an **empty** stdout, and nothing noticed.

The gate is itself a guard (§11.4.201):
- a PASS requires **both** tool exit 0 **and** explicit `HEALTH H1 PASS` + `HEALTH H8 PASS` lines — a tool
  that exits 0 without having round-tripped is **BLIND**, not healthy;
- a live writer holding the index is **BUSY** → SKIP (a legitimate `sync` is never a false-positive FAIL,
  §11.4.201(1));
- nothing declared and nothing indexed → SKIP, never PASS.

## Prerequisites
- `bash`, `python3`, `scripts/codegraph/codegraph_mcp_health.py`, and (for `H3`) the sanctioned wrapper plus
  `fk_index_patch.py`.
- A `.mcp.json` declaring the `codegraph` server — or `--standalone-canon` for the canon repository itself.
- The gate **spawns** the declared MCP server for one read-only round trip. It never writes the index.

## Usage examples
```bash
# normal use: project = $PWD
bash scripts/gates/cm_codegraph_mcp_health.sh

# explicit project, and prove a known symbol is findable
bash scripts/gates/cm_codegraph_mcp_health.sh --project /path/to/repo --probe-symbol parse_config

# pin the expected version explicitly, or via a pin file
bash scripts/gates/cm_codegraph_mcp_health.sh --expect-version 1.4.2
bash scripts/gates/cm_codegraph_mcp_health.sh --pin config/codegraph_version.txt

# the canon repository, which declares no agent-facing MCP server of its own
bash scripts/gates/cm_codegraph_mcp_health.sh --standalone-canon
```
Flags: `--project DIR`, `--probe-symbol NAME`, `--expect-version V` / `--pin FILE`, `--mcp-json FILE`,
`--timeout-init S`, `--timeout-list S`, `--timeout-call S`, `--wal-warn-mb N`, `--wal-fail-gib N`,
`--standalone-canon`, `-h|--help`. Env: `CG_HEALTH_TOOL` overrides the tool path (the mutation test points it
at a mutated copy).

`--no-roundtrip` and `--heal` are **refused** with exit 2: a gate must measure, never repair or skip itself.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — tool exit 0 **and** explicit `H1 PASS` + `H8 PASS` round-trip evidence. |
| `1` | **FAIL** — the tool reported a health failure. |
| `2` | **BLIND** — usage error, cannot determine, tool unreadable, `python3` missing, or the tool exited 0 **without** the round-trip evidence lines. |
| `3` | **SKIP** — nothing declared and nothing indexed; or a live writer holds the index (BUSY). Not a pass, not a fail. |

The BLIND line is the one this gate exists to teach: **a tool that exits 0 without having round-tripped is
BLIND (2), never PASS.** If you see exit 2 with a message about missing `H1`/`H8` lines, the health tool ran
but did not actually talk to the server — read the tool's own output before assuming the server is fine.

## Edge cases
- **`--standalone-canon` is a declaration, not a bypass.** Only when it is passed *and* no `codegraph` MCP
  surface exists (no `.mcp.json` at `--mcp-json` or `<project>/.mcp.json`) does the gate record SKIP (3) with
  `reason=topology_unsupported`. A project that *has* a `.mcp.json` is audited exactly as before. Without the
  flag, a missing surface stays a **FAIL** — fail closed, no environment opt-in (same precedent as
  `CM-CANONICAL-ROOT-CLARITY`).
- **BUSY is not a failure.** A concurrent `sync` legitimately holds the index; reporting FAIL there would be
  the §11.4.201(1) false-positive refusal. Re-run after the sync.
- **`--probe-symbol` runs a negative control too** — a fabricated symbol must *not* be found. A search that
  "finds" the invented symbol means the instrument is match-everything and the positive leg proves nothing.
- **WAL thresholds are per-project DATA.** `--wal-warn-mb` / `--wal-fail-gib` default per the project's
  configuration; they are not universal constants.
- **Honest scope (§11.4.6).** A PASS proves the server answered a read-only round trip on this host right now.
  It does not prove the index is semantically correct (that is
  `docs/scripts/codegraph_scope_guard.md` and the Lumen benchmark's territory) and it does not repair a broken
  MCP surface — `--heal` is refused precisely so the gate cannot become a repair tool that hides the defect.

## Internal behaviour
Parses args, resolves the project and the tool path, refuses `--no-roundtrip` / `--heal` outright, and hard-
guards the tool's readability plus `python3` presence as BLIND (2). Then it shells out to the tool and switches
on its exit code, re-checking the output for the `H1` and `H8` PASS lines before allowing exit 0. The BUSY
signal comes back as the tool's rc 4 and maps to SKIP (3). No verdict is ever emitted from the tool's exit
code alone.

## Related scripts
- `scripts/codegraph/codegraph_mcp_health.py` — the measurement tool (H1..H9).
- `scripts/codegraph/codegraph_mcp_serve.sh` — the read-only, `--no-watch` MCP wrapper whose incident this gate
  monitors.
- `scripts/gates/cm_codegraph_mcp_health_mutation_test.sh` — the paired §1.1 mutation test; it sets
  `CG_HEALTH_TOOL` to a mutated copy and proves the gate can refuse.

## Last verified
2026-12-04 — condition, delegation, flag set and the four-value exit contract read from
`scripts/gates/cm_codegraph_mcp_health.sh` (95 lines) in this worktree.
