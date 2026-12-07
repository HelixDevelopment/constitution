# probe_bridge_layers.sh — HXC-159 Bridge layer-presence probe (7 layers, four-value verdicts)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:09:59Z |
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

Measures, on this host and at this moment, which of the seven Bridge layers are actually present, and
emits a **four-value** verdict per layer — `WIRED` / `PARTIAL` / `DESIGNED-ONLY` / `NONEXISTENT` —
never a binary present/absent. The remedies differ per class, and a binary flattens that distinction
away. The design corpus being complete is not evidence that any layer is installed.

The probe exists because of a measured trap (R-30): a system-scope-only `systemctl` probe produced a
confident **false negative** on L6, because every Helix unit on this host is **user**-scope. The
probe therefore always queries both scopes and records which scopes were checked, so the trap is
encoded in the instrument instead of being remembered.

Layers: L1 developer workstation · L2 Spec-Kit core · L3 SuperSpec · L4 SuperB · L5 SuperBridge MCP
(design-only, and recorded as DELETED from the architecture — still probed honestly rather than
assumed) · L6 Helix LLM services · L7 llama.cpp RPC cluster.

## Prerequisites

`bash`, `python3` (report assembly — no `jq` dependency), `systemctl`, `git`. `ss` and `curl` are used
opportunistically for the L6 listening-port probe; their absence degrades that one sub-probe and says
so, rather than guessing.

## Usage examples

```bash
bash scripts/extensions/probe_bridge_layers.sh                  # root = two levels above this script
bash scripts/extensions/probe_bridge_layers.sh --root /path/to/project
bash scripts/extensions/probe_bridge_layers.sh --quiet           # suppress narration, keep evidence
```

Re-runnable at any time; layer state decays across phases. Every run writes a **new** run-id
directory and overwrites nothing.

## Edge cases

**The default root is a PROJECT, never a guess at the layout.** With no `--root` the probe takes its
root from `scripts/lib/default_scan_root.sh` — the consumer superproject when this canon is a
submodule, else this canon repository — the same contract `validate_bridge.sh` uses. Deriving it as a
literal "three levels up" made a standalone canon checkout probe the workspace directory holding the
repository, which contains no project at all; every layer then reads as absent for the wrong reason.

**Every verdict traces to a captured raw file.** Each sub-probe writes three siblings under `raw/`:
`L<N>_<probe>.cmd` (the exact command string), `.out` (full stdout+stderr) and `.exit` (its exit
code). The verdict rules read those files only — the probe never re-runs a command to "double-check"
a verdict it already has.

**Two self-caught instrument bugs are fixed in the probe itself, and the fixes are load-bearing.**
The L5 `grep … | head` shape would have read the exit status of `head` (0 on zero matches), so the
`||` fallback could never fire and an ambiguous empty string would have to be interpreted by a
reader; the checks now capture into a variable and branch explicitly. And the L5/L7 searches exclude
`qa-results/`, because this probe's own earlier `report.json` files legitimately quote the words they
search for — an observer contaminating its own census. A report from an earlier run of this very
probe matched before the exclusion was added.

**L7 distinguishes a source file from a build.** A name match on `rpc-server*` also matches the
`.cpp` source that ships in the submodule unconditionally, which is not evidence of a build; the
check is restricted to an executable file named exactly `rpc-server` under a `build*/` directory.

## Internal behaviour

1. Resolves `--root` (default: two levels above the script) and `$SPECIFY_BIN`, resolving a relative
   binary path against the caller's cwd before any `cd`.
2. Creates `<root>/qa-results/hxc159/bridge_layers/<UTC run-id>/raw/`.
3. Runs each sub-probe through `run_probe`, which records the command, output and exit code as the
   three sibling files above — no verdict is ever derived from memory.
4. Assembles `report.json` in one `python3` pass that reads only those raw files and records the
   verdict basis per layer.

## Related scripts

`install_speckit_superpowers_bridge.sh` and `validate_bridge.sh` (both consume this report, and both
extract its path from this probe's own stdout) · `bridge_supply_chain_check.sh` (the registry that
classifies the dependencies this probe looks for).

## Last verified

2026-12-05.
