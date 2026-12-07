# scope_enumerate.js

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-09-28 |
| Last modified | 2026-12-05T04:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A **read-only bridge into an installed CodeGraph runner's own file-discovery code**. It asks the
runner itself which files it *would* index, instead of re-implementing the discovery rules.

Why this exists: the effective CodeGraph scope is the config the **installed CLI version actually
loads**. A hand-written enumeration can disagree with the runner — different default ignores, different
config filename, different class handling — and then "we scoped it correctly" is a claim about our
guess rather than about the runner. This bridge removes the guess: the answer comes from
`scanDirectory` and the config loader *of the runner being used*.

The companion gate is [`cm_codegraph_scope_guard`](cm_codegraph_scope_guard.md); the scope DATA lives
in `scripts/codegraph/scope.example.yaml` (template), `scope_baseline.txt` (accepted count) and
`scope_exceptions.txt` (reasoned exclusions).

## Prerequisites

- `node` (the version the installed CodeGraph runner requires)
- an installed CodeGraph runner whose `scanDirectory` + config loader can be reached
- a scope config to load (`--config`, or the runner's own default)

## Usage examples

```bash
# which files would the runner index, given this config?
node scripts/codegraph/scope_enumerate.js --config scripts/codegraph/scope.yaml

# machine-readable, for a gate to consume
node scripts/codegraph/scope_enumerate.js --config scripts/codegraph/scope.yaml --json
```

## Edge cases

- **It never writes and never indexes.** It loads the runner's discovery code and enumerates; the
  index is not touched. That is what makes it safe to run beside a live writer.
- **A runner whose internal API moved is a BLIND result, not an empty one.** If `scanDirectory` cannot
  be located the script refuses loudly rather than reporting zero files — a blind enumerator and a
  genuinely-empty scope both produce a zero, and only the refusal tells them apart (§11.4.201(7)).
- **The count is not the proof.** The companion guard asserts the enumerated count is within tolerance
  of `scope_baseline.txt`, that zero third-party files appear, that zero secret-class files appear, and
  that every own-org root contributes at least one file. Each of those is control-needled.
- **Version-pinning matters.** Upgrade the CodeGraph runner and the enumeration can change; re-render
  the scope rather than hand-editing the baseline.

## Internal behaviour

The script locates the installed runner package, requires its discovery module, and invokes
`scanDirectory` with the same config the runner would load for the target root. It then classifies every
path against the own-org/third-party rule derived from `.gitmodules` (§11.4.79(6)) and emits either a
human table or JSON. Because it calls the runner's code rather than copying it, an upstream change in
discovery semantics is picked up automatically — which is the entire point, and also why the guide's
"Last verified date" matters.

## Related scripts

- [`codegraph_scope_guard`](codegraph_scope_guard.md) — asserts the enumerated scope is correct (count,
  third-party, secrets, per-org coverage)
- [`gen_lumenignore`](gen_lumenignore.md) — renders the semantic-index scope from the same class source
- [`codegraph_safe`](codegraph_safe.md) — the ONE index writer; enumeration never writes

## Last verified date

2026-12-05
