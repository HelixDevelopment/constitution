# cm_bridge_layer_presence.sh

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
The `CM-BRIDGE-LAYER-PRESENCE` gate (HXC-159 T-B1.02). It closes the **§11.4.108 SOURCE-vs-RUNTIME gap** for
Bridge-layer dependencies.

Any project phase that *declares* a dependency on a Bridge layer (the `L1..L7` vocabulary defined by
`constitution/scripts/extensions/probe_bridge_layers.sh`) must fail **here and loudly** if that layer's **live
measured** verdict is not `WIRED` — rather than silently proceeding against an absent, partial, or
designed-only layer and discovering the gap deep inside the phase's own work.

Per-phase dependencies are DATA, never hardcoded in the gate: they live in
`constitution/scripts/extensions/bridge_phase_layer_deps.json`. The gate reads that file, then reads the most
recent `qa-results/hxc159/bridge_layers/<run-id>/report.json` produced by the probe (a cross-check against the
live report — never a cached assumption), and FAILs on any declared layer whose verdict is not exactly
`WIRED`.

## Prerequisites
- `bash`, plus a JSON reader (`jq` or `python3`) for the deps file and the probe report.
- The deps data file — at its default path or via `--deps-file`.
- A probe report — at the latest run under `qa-results/hxc159/bridge_layers/`, or via `--report-file`.
  Run-ids are UTC timestamps, so lexicographic order is chronological order.

## Usage examples
```bash
# the normal pre-build invocation, default paths resolved from the repo root
bash constitution/scripts/gates/cm_bridge_layer_presence.sh

# explicit repo root
bash constitution/scripts/gates/cm_bridge_layer_presence.sh --root /path/to/repo

# check against a specific probe run rather than the latest
bash constitution/scripts/gates/cm_bridge_layer_presence.sh \
  --report-file qa-results/hxc159/bridge_layers/20261204T180000Z/report.json

# a mutated deps file (how the paired mutation test isolates itself)
bash constitution/scripts/gates/cm_bridge_layer_presence.sh --deps-file /tmp/mutant/deps.json
```
Flags: `--root <dir>`, `--deps-file <path>`, `--report-file <path>`, `--standalone-canon`, `--quiet`,
`-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared phase→layer dependency resolves to `WIRED`. |
| `1` | One or more does not, **or** the deps-file / report-file is missing, unreadable, or the root cannot be resolved. |
| `2` | Usage error — unknown argument, or no default root could be resolved from the gate's own location. |
| `3` | Recorded for the not-yet-run run-id guard inside the report walk. |

**There is no separate BLIND code here, and that is deliberate (§11.4.201).** An unresolvable precondition —
no deps file, no probe report, no readable verdict — is reported as **FAIL (1)** with a message saying the
conservative default refused. The gate's authors chose "refuse, never silently PASS". So unlike most gates in
this directory, do not look for exit 2 to mean BLIND: **exit 2 here means you passed a bad flag.** Exit 3 is
not a pass either.

## Edge cases
- **A missing probe report is not "no dependencies".** It is a refusal. If a phase declares a Bridge-layer
  dependency and no probe has ever run, the gate cannot certify `WIRED` and says so.
- **`--standalone-canon`** declares that the project *is* the canon repository. It changes the default path
  resolution; it does not relax the verdict comparison.
- **Latest-run default.** The gate picks the lexicographically-latest run directory, which is correct only
  because run-ids are UTC timestamps. A renamed run directory silently changes which report is checked —
  pin `--report-file` in CI if run-id shape is ever changed.
- **Only exactly `WIRED` passes.** `PARTIAL`, `DESIGNED_ONLY`, an empty verdict, or any other string is a
  FAIL. This is the whole point: a layer that is 80% there is not a layer you can build on.
- **Honest scope (§11.4.6).** The gate proves that the *probe's* report says `WIRED` and that the declared
  phases match real layer names. It cannot prove the probe itself probed the right thing — that is
  `probe_bridge_layers.sh`'s own contract.

## Internal behaviour
Argument parse → resolve `ROOT` (default: two levels above the gate) → resolve deps file and report file →
read both → for each declared `(phase, layer)` pair, look the layer up in the report's verdict map and compare
to the literal `WIRED` → print one `PASS`/`FAIL` line per pair → summarise. Strictly read-only against both
inputs; the mutation test never mutates the real tree (§11.4.84), it passes a sandboxed copy.

## Related scripts
- `constitution/scripts/extensions/probe_bridge_layers.sh` — produces the live verdicts this gate consumes.
- `constitution/scripts/extensions/bridge_phase_layer_deps.json` — the phase→layer dependency DATA.
- `scripts/gates/cm_bridge_layer_presence_mutation_test.sh` — the paired §1.1 mutation test. It feeds the gate
  a mutated deps file / report and proves the gate refuses.

## Last verified
2026-12-04 — condition, flags and exit-code contract read from
`scripts/gates/cm_bridge_layer_presence.sh` (187 lines) in this worktree.
