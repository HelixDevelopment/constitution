# cm_dependency_pointer_preflight_fail_closed_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why this gate needed a seam before it could be wired](#why-this-gate-needed-a-seam-before-it-could-be-wired)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What is asserted](#what-is-asserted)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)
- [Last verified](#last-verified)


## Overview

Paired §1.1 mutation test for
`scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh` (§11.4.233(G)).

Every case builds a **real scratch project tree** and mutates the **condition**
the gate asserts — a declared submodule pointer that is absent, uninitialised,
drifted or unfetchable. It never edits an artefact the gate reads, because a
mutation that only rewrites a ledger proves nothing (D43).

## Why this gate needed a seam before it could be wired

Measured 2026-12-06: **27 of 29** declared submodules in this repository carried
content but were **not git checkouts**, so their recorded gitlinks were
unverifiable. The gate correctly FAILED — which is why the agent implementing it
refused to wire a red gate (wiring it would have been a symptom fix and a sweep
regression). The submodules were then initialised in place, the gate went
`checked=29 fail=0`, and only then was it wired.

A gate that is correct but unwired protects nothing; a gate wired while red
breaks the sweep. This test is the middle step that makes wiring honest.

## Prerequisites

- `bash` 4+, `git`
- `git config user.name` / `user.email` are set by the test itself for scratch
  commits, so no global identity is required

## Usage

```bash
bash scripts/gates/cm_dependency_pointer_preflight_fail_closed_mutation_test.sh
```

Exit `0` iff all assertions pass, printing `MUTATION PAIR VALID`.

## What is asserted

| Case | Class | Expectation |
| --- | --- | --- |
| golden-good: real initialised aligned pointer | baseline | gate **PASSES** |
| MUTATION A: submodule content present, `.git` removed | **condition** | gate **FAILS** |
| MUTATION B: checkout HEAD drifted from the recorded gitlink | **condition** | gate **FAILS** |
| MUTATION C: declared submodule absent from the tree | **condition** | gate **FAILS** |
| CONTROL NEEDLE: a correct tree still passes | control | gate **PASSES** |

The control needle matters: without it, a gate that rejects *everything* would
score a perfect 3/3 on the mutations and be worthless (§11.4.201(7)(b)).

## Edge cases

- Each case gets its own scratch tree, so one mutation cannot contaminate another.
- The scratch repos set author identity inline, so the test does not depend on
  the host's git config and does not touch it.
- Mutation A deletes only `.git`, leaving the content — this reproduces the exact
  27-of-29 condition without deleting any files.

## Internal behaviour

`mk_good_tree` builds a project, a real submodule repo with one commit, and pins
it, printing the pinned sha. Mutations then perturb one property of that tree.

## Related scripts

- `scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh` — the gate
- `docs/scripts/cm_dependency_pointer_preflight_fail_closed.md` — its guide
- `scripts/gates/cm_gate_mutation_class.sh` — classifies the mutation

## Cross-references

§1.1, §11.4.233(G), §11.4.201(1) and (7)(b), §11.4.224, §11.4.227.

## Last verified

2026-12-06 — `TOTALS: assertions=5 failures=0`,
`CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED: MUTATION PAIR VALID`.
