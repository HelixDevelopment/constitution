# install_speckit_superpowers_bridge_test.sh — unit / integration / gate-logic / chaos coverage of the Bridge installer

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:18:00Z |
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

The test suite for `install_speckit_superpowers_bridge.sh`. Every case drives the **real installer**
through `bash`, never a re-implementation of its decision logic in the test — a test that re-derives
the logic proves the test author's model, not the artifact.

Covered, as named cases in the file:

- `UNIT-1` L1 not WIRED → the installer refuses (`rc≠0`) and mutates nothing.
- `UNIT-2` L2 not WIRED → refuses, and never calls the fake `specify init`-equivalent.
- `UNIT-3` `--superb-from` without `--superb-vetted-by` → refuses (a partial override authorises
  nothing).
- `UNIT-4` the default state (L3 WIRED and pin verified, L4 DESIGNED-ONLY, no vetting) → **passes**
  (`rc=0`) with L4 reported `skipped-not-vetted`, not installed.
- `INTEGRATION-1` a real end-to-end run against the real repo root — the only case that drives the
  real `specify` CLI and the real probe.
- `GATELOGIC-1F` the decision logic against a spec-kit-shaped fixture in `mktemp`, with `specify` and
  `claude` supplied as **PATH stubs**.

## Prerequisites

`bash`, `python3`, `git`, and a `mktemp`-capable filesystem. `INTEGRATION-1` additionally needs a
spec-kit-initialised root: when `$ROOT/.specify` is absent that case reports **SKIP** with reason
`topology_unsupported` rather than passing.

## Usage examples

```bash
bash scripts/extensions/install_speckit_superpowers_bridge_test.sh
```

Exit `0` when every case that could run passed, `1` on any failure, `2` when the suite itself cannot
proceed.

## Edge cases

**A SKIP is never counted as a PASS.** `INTEGRATION-1` reports `topology_unsupported` on a root with
no `.specify/`, and the tally keeps it out of the pass count. This matters more than it looks: it is
the difference between "live integration was proven" and "live integration was not attempted".

**The gate-logic case is explicitly not live evidence.** `GATELOGIC-1F` uses PATH stubs for `specify`
and `claude`, so it proves the installer and probe decide correctly given stub-reported inputs — and
nothing at all about the real CLI. The suite records that classification in the case name so the
distinction survives into any report that quotes it.

**A probe that reports "L2 not WIRED" must not trigger an installer-init.** `UNIT-2` asserts the fake
`specify` binary never receives an init-shaped invocation; a passing refusal that still mutated would
be the defect this case exists to catch.

**Chaos coverage is sandboxed.** The interrupted-install cases run in `mktemp` directories with a
synthetic report, so a mid-install interruption is exercised without touching the real `.specify/`
tree.

## Internal behaviour

The suite builds each fixture root under `mktemp -d`, writes a synthetic layer `report.json` in the
shape `probe_bridge_layers.sh` emits, and passes it via `--report-file` so the installer never probes
the host. Fake `specify`/`claude` binaries are written to a per-case `fakebin` directory placed ahead
of `PATH`, and several of them log their invocations so the "never called" assertions have evidence
rather than absence of output. Each case asserts on both the exit code and the presence or absence of
mutation in the fixture root.

## Related scripts

`install_speckit_superpowers_bridge.sh` (the artifact under test) · `probe_bridge_layers.sh` (the
report shape the fixtures imitate) · `bridge_supply_chain_check.sh` (the refusal path `UNIT-3` and
`UNIT-4` exercise).

## Last verified

2026-11-04 (with the installer's `abs_local_source` change).
