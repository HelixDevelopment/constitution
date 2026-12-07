# shell_mutation_engine.sh — original-work POSIX-shell mutation engine where "zero killed" must be earned

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:45:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it exists, honestly](#why-it-exists-honestly)
- [The load-bearing idea — a zero must be earned](#the-load-bearing-idea-a-zero-must-be-earned)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-shell **mutation engine** (`#!/bin/sh`) — original work under §11.4.8 — for feature
002-anti-slop-enforcement (task `T408b`).

## Why it exists, honestly

§11.4.224(C) sets the bar at a **measured mutation score** over the changed lines. The project previously
shipped one **authored** mutation per gate — a *guard-viability ratio*, which is **not** a mutation score.
`CT-4` recorded that gap honestly instead of relabelling the weaker metric, which is the behaviour §11.4.6
requires.

**Adoption was checked before building** (§11.4.8), and the check is a model for how to prove an absence:
`command -v` returns ABSENT for gremlins, mutmut, stryker, pitest, mull, cargo-mutants, universalmutator,
mutate, bats, shellspec, shunit2 and **kcov**, while the **same lookup returns a path** for `bash` and `go`.
The control needle matters: the same instrument that found the twelve absences found two presences, so the
absence was **seen**, not blind (§11.4.201(7)(b)). The project's prior research records the same fact at
`docs/research/mutation_testing_submodule/P0_research.md:48` ("Bash / shell | NONE dedicated (FACT — no shell
mutation engine surfaced)").

**Scope:** a feature-scoped shell engine. It is deliberately **not** the eleven-language polyglot submodule
described in `INITIATIVE_SEED.md` — `CT-4` rejected building that inside this feature, and this does not
build it.

## The load-bearing idea — a zero must be earned

"0 mutants killed" and "the kill command cannot detect anything" produce the **identical quiet number**.
Before this engine reports a low score it runs a **SENTINEL mutant** — a deliberately catastrophic edit any
working kill command must catch. If the sentinel **survives**, the engine reports `KILLER_BLIND` and
**refuses to emit a score at all**.

That is §11.4.201(7)(b)'s control needle applied to mutation scoring: an unproven instrument's zero is not a
measurement. Compare `cm_mutation_score_on_diff.sh`, whose `M2` mutant disarms exactly this sentinel guard and
must be caught.

## Consumed by

- `cm_mutation_score_on_diff.sh` — the gate that consumes a score and its sentinel result;
- `cm_mutation_score_on_diff_mutation_test.sh` — whose `M2` mutation sets the sentinel guard's `-eq 0` to
  `-eq 999` and requires `KILLER_BLIND` to stop being reported.

## What a wrong result means

1. **A score emitted while the sentinel survived** — a `0%` is reported as a real measurement. Every
   downstream "the tests are adequate" claim becomes unsupported.
2. **The sentinel being trivially killable** — a mutant any command detects does not certify sight, only that
   something ran.
3. **A relabelled guard-viability ratio presented as a mutation score** — the metric substitution `CT-4`
   explicitly refused.

## Related scripts

- `scripts/gates/cm_mutation_score_on_diff.sh`, `cm_mutation_score_on_diff_mutation_test.sh` — the gate and its `M1`/`M2` proof.
- `scripts/gates/mutation_score_kill_map.tsv`, `mutation_score_threshold.txt` — the checked-in data.
- `scripts/gates/lib/gate_mutation_harness.sh` — the authored-pair harness (a different, complementary job).
- `Constitution.md` §11.4.224(C), §11.4.201(7)(b), §11.4.8, §11.4.6.

## Last verified

2026-12-05T05:45:00Z — read directly from `scripts/gates/lib/shell_mutation_engine.sh` (lines 1–30). Not
executed here.
