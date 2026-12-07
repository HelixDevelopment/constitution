# cm_bridge_layer_presence_mutation_test.sh — the §1.1 proof that `CM-BRIDGE-LAYER-PRESENCE` decides correctly, case by case

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-07T08:47:04Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What this test does and does not prove](#what-this-test-does-and-does-not-prove)
- [The eleven case groups](#the-eleven-case-groups)
- [Why every fixture report is BUILT, never borrowed](#why-every-fixture-report-is-built-never-borrowed)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_bridge_layer_presence.sh` (HXC-159 T-B1.02.3). The gate cross-checks a
DATA declaration (`scripts/extensions/bridge_phase_layer_deps.json`) against a probe REPORT
(`qa-results/hxc159/bridge_layers/<run-id>/report.json`) and refuses a phase that declares a
dependency on a Bridge layer whose measured verdict is not exactly `WIRED`.

## What this test does and does not prove

It proves the gate **decides correctly given a report**. It proves nothing about whether any real
Bridge layer exists (§11.4.289(C)(2)): every report used here is a labelled gate-logic fixture, and
the layer-presence measurement is `probe_bridge_layers.sh`'s contract, not this gate's. The gate
never observes a Bridge layer — it reads two JSON documents and writes nothing — so it is
`artefact`-class by construction and this test cannot change that.

## The eleven case groups

| Case | Fixture | Required verdict |
| --- | --- | --- |
| `G1` | every layer the deps-file declares, `WIRED` | PASS |
| `G2` | the REAL latest probe report | the gate's rc must EQUAL the rc independently recomputed from that report (honest SKIP when no report exists) |
| `M1` ×5 | one DECLARED layer set to `PARTIAL`, `DESIGNED-ONLY`, `NONEXISTENT`, `wired`, `WIRED-ish` | FAIL, naming the phase, the layer and the verdict |
| `M2` | a phase declaring a non-vocabulary id the report cannot resolve | FAIL |
| `M3` | a DECLARED layer absent from the report entirely | FAIL (silence must not read as `WIRED`) |
| `M4` | a `PARTIAL`-backed phase beside a `WIRED`-backed phase in the SAME run | FAIL overall, and the `WIRED`-backed phase must still PASS |
| `NC` | all-`WIRED` report plus an EXTRA declared phase | PASS |
| `R1`–`R4` | deps-file missing / invalid JSON / `phases` not an object; report-file missing | REFUSE (rc ≠ 0, never PASS) |

`M4` and `NC` are the anti-"fail everything" guards: a gate that reddened on *any* edit would satisfy
`M1`–`M3` while being useless. `R1`–`R4` cover the conservative-default refusals (§11.4.201(4)): an
unresolvable precondition must refuse, because a PASS there would assert every layer is wired from no
evidence at all.

Every mutation additionally asserts the gate **names the mutated phase id** (and, for `M1`, the
offending verdict string), so a gate failing for an unrelated reason cannot satisfy a case.

## Why every fixture report is BUILT, never borrowed

An earlier revision took `G1` and `NC` from the REAL latest report and assumed the declared layers
were `WIRED` there. `L1` measures `PARTIAL` in every probe run on this host, so those two cases ran
RED (2/4) while proving nothing. Worse, measured 2026-12-07: mutating the gate so it accepted
`PARTIAL`/`DESIGNED-ONLY` as `WIRED` turned that suite from RED (2 failing) to GREEN (4/4) — the pair
**rewarded** the exact defect it existed to catch. The fixtures are now built from the declared layer
set with explicit verdicts, so no case depends on host state.

## Prerequisites

`bash`, `python3`, `mktemp`, `cp`. The real deps-file must be present; it is copied into a
`mktemp -d` sandbox before any mutation, so the repository is never written to (§11.4.14 /
§11.4.84). The real latest probe report is read only by `G2`, and only when it exists.

## Usage examples

```bash
bash scripts/gates/cm_bridge_layer_presence_mutation_test.sh
bash scripts/gates/cm_bridge_layer_presence_mutation_test.sh --quiet
```

`--quiet` suppresses the per-case lines; the verdict line still prints.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the gate is proven non-bluff on all 15 cases (any honest SKIP is counted and printed) |
| `1` | a case did not behave as required — a mutation did not make the gate fail, or a golden-good / negative-control / refusal case misbehaved |
| `2` | the harness could not run (gate script or deps-file missing, sandbox creation failed). This is NOT the same finding as `1` (§11.4.273: never report "the gate is defective" for "the harness could not start") |

## What a FAIL means, and the top three causes

1. **`M1` fails** — the gate accepts a non-`WIRED` verdict as if it were `WIRED`. Either the verdict
   comparison was loosened (a set membership, a case normalisation, a substring match) or the report
   lookup now defaults to `WIRED` on a miss.
2. **`NC` or `M4` fails** — the gate reddens on any file mutation, or collateral-fails a correctly
   wired phase. A FAIL-bluff that blocks healthy work (§11.4.201(1)).
3. **`R2`/`R3`/`R4` fails** — an unresolvable input is being treated as evidence. A gate that PASSes
   with no report at all asserts every layer is wired from nothing.

## Related scripts

- `scripts/gates/cm_bridge_layer_presence.sh` — the gate.
- `scripts/extensions/probe_bridge_layers.sh` — the probe that produces the report; where the
  layer-presence contract actually lives (it currently has NO paired mutation test — owed).
- `scripts/extensions/bridge_phase_layer_deps.json` — the phase→layer declaration.
- `scripts/gates/gate_mutation_class_coverage.tsv` — the declared mutation class (`artefact`) and its
  measured evidence.
- `Constitution.md` §1.1, §11.4.201, §11.4.289(C)(2).

## Last verified

2026-12-07 — executed: `bash scripts/gates/cm_bridge_layer_presence_mutation_test.sh` → 15/15 PASS,
rc=0. Two gate mutants were also run against it and both were killed (see the coverage-table row).
