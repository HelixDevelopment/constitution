# cm_continuum_resume_engine_present_mutation_test.sh — the §1.1 proof for the §11.4.207 resume engine's four structural invariants

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Scope — and why it is honest](#scope-and-why-it-is-honest)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_continuum_resume_engine_present.sh` (§11.4.207). The gate asserts
that the Continuum resume engine is present at the §11.4.28(C) depth-1 carve-out
(`constitution/submodules/continuum/`) and that it is a *project-literal-free* engine, not a fork.

The test builds a **clean disposable fixture** — engine directory, `go.mod`, a
`helix-deps.yaml` carrying `deps: []`, and a literal-free `.go` file — which MUST PASS, then
applies four independent mutations, each on a **fresh copy** of that fixture, each of which MUST
individually fail the gate:

| # | Mutation | Invariant |
| --- | --- | --- |
| 1 | engine directory entirely absent | presence |
| 2 | `go.mod` missing its `module` declaration | buildable module |
| 3 | `helix-deps.yaml` missing, or not declaring `deps: []` | §11.4.31 manifest schema / depth-1 carve-out |
| 4 | a project-specific literal from the gate's own denylist planted inside a tracked `.go` file | §11.4.28(B) decoupling |

The pair only holds if the gate FAILs on **all four** and PASSes on the clean fixture. That
conjunction is the §1.1 discriminator: any one of the four failing alone would be satisfied by a
gate that refuses everything, which is a §11.4.201(1) FAIL-bluff.

## Scope — and why it is honest

The gate's own runtime checks (`2e`/`2f` — `*_test.go` and `cmd/continuum` presence) naturally
**SKIP** against these fixtures, because the fixture has neither. So this meta-test exercises
**only** the structural invariants `1a`–`1d`, by design. The header says so rather than implying
full coverage; treat a green run as proof of the four structural checks and nothing else.

## Prerequisites

`bash` and the sibling gate `cm_continuum_resume_engine_present.sh`. Parses clean under `bash -n`.
A temp fixture dir under `$TMPDIR` is created and removed on `EXIT` (trap-cleaned). No network, no
commit, no mutation of the real tree.

## Usage examples

```bash
bash scripts/gates/cm_continuum_resume_engine_present_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the gate FAILs on all four mutations AND PASSes on the clean fixture |
| `1` | at least one expectation was violated |
| `2` | environment error — the gate script is missing |

House convention, including `2`. One extra check runs alongside the four: a large-output stub
whose output is under 300 000 bytes is a FAIL, so the gate cannot be satisfied by a truncated
self-check.

## What a FAIL means, and the top three causes

1. **A literal planted in a `.go` file was not caught** — the denylist and the consumer's own
   names have diverged. §11.4.28(B) decoupling is then unenforced and the engine starts carrying
   project context into every consumer.
2. **The clean fixture did not PASS** — the gate demands something the mandated layout does not
   provide (for example a `cmd/` directory the carve-out explicitly does not require). That blocks
   a correct consumer.
3. **The `deps: []` mutation passed** — a manifest without the explicit empty list is accepted,
   so the "this engine nests no own-org repository" statement is not actually required to be
   stated.

## Related scripts

- `scripts/gates/cm_continuum_resume_engine_present.sh` — the gate.
- `constitution/submodules/continuum/` — the engine (hub engine, `helix-deps.yaml`, `deps: []`).
- `Constitution.md` §1.1, §11.4.207, §11.4.28(C), §11.4.31.

## Last verified

2026-12-05T03:29:00Z — read directly from
`scripts/gates/cm_continuum_resume_engine_present_mutation_test.sh` (lines 1–45). Not executed here.
