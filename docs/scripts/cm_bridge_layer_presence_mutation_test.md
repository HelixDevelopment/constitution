# cm_bridge_layer_presence_mutation_test.sh — the §1.1 proof that `CM-BRIDGE-LAYER-PRESENCE` audits per layer, not per file

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:22:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_bridge_layer_presence.sh` (HXC-159 T-B1.02.3). The gate reads a
deps-file plus the latest probe `report.json` and refuses a phase that **declares a dependency on
a Bridge layer that is not WIRED**.

The mutation test's structure is the lesson here. It has three case kinds, and the third is what
makes the proof meaningful:

| Case | Fixture | Required verdict |
| --- | --- | --- |
| GOLDEN-GOOD | the real, committed deps-file + the real, latest probe report | PASS |
| `M1` | a phase injected declaring a dependency on **L5**, measured NONEXISTENT | FAIL |
| `M2` | a phase injected declaring an **UNKNOWN layer id** not present in the report | FAIL |
| NEGATIVE CONTROL | a phase whose declared layers are **all genuinely WIRED** per the report | **PASS** |

The negative control is the anti-"fail everything" guard: a gate that reddened on *any* mutation
of the file would satisfy `M1` and `M2` while being useless. Here, a correctly-wired phase inside
the **same mutated sandbox** must still pass, which proves the gate discriminates per entry.

Each mutation additionally asserts that the gate **names the mutated phase id** in its FAIL line,
so a gate failing for an unrelated reason cannot pass this test.

## Prerequisites

`bash`, `python3`, `mktemp`, `cp`. The real deps-file and the latest real
`report.json` must be present; both are copied into a `mktemp -d` sandbox before any mutation, so
the repository is never written to (§11.4.14 / §11.4.84).

## Usage examples

```bash
bash scripts/gates/cm_bridge_layer_presence_mutation_test.sh
bash scripts/gates/cm_bridge_layer_presence_mutation_test.sh --quiet
```

`--quiet` suppresses the per-case lines; the verdict line still prints.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the gate is proven non-bluff: golden-good passed, both mutations failed naming the mutated phase, and the negative control passed |
| `1` | a mutation did NOT make the gate fail (the gate itself is defective), or a golden-good / negative-control case did not pass |

**Finding — no environment/BLIND code.** The header defines only `0` and `1`. An absent deps-file
or probe report lands on `1`, which reads as "the gate is defective" rather than "the harness
could not run". Reported to the conductor.

Output shape: one `PASS`/`FAIL` line per case, then a verdict line. The test does not
`mktemp` without a trap — the sandbox is removed by the `EXIT` trap.

## What a FAIL means, and the top three causes

1. **A mutation did not make the gate fail** — either the layer lookup is not actually consulted
   (the gate reads a different field), or the report is being read from a stale path. Confirm the
   gate named the mutated phase id; if it did not, it failed for an unrelated reason.
2. **The negative control did not pass** — the gate reddens on any file mutation, i.e. it is
   comparing whole files rather than per-phase declarations. That is a FAIL-bluff and blocks
   healthy work.
3. **Golden-good did not pass on the committed inputs** — the committed deps-file and the latest
   probe report disagree. That is a real finding about the tree, not about the test: re-run the
   probe, then re-run this.

## Related scripts

- `scripts/gates/cm_bridge_layer_presence.sh` — the gate.
- `scripts/agent_stack/`, `scripts/catalog-engine/` — the deps-file and probe producers the gate consumes.
- `Constitution.md` §1.1, §11.4.201(1), §11.4.84.

## Last verified

2026-12-05T03:22:00Z — read directly from
`scripts/gates/cm_bridge_layer_presence_mutation_test.sh` (lines 1–60). Not executed here.
