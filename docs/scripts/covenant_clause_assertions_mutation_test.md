# covenant_clause_assertions_mutation_test.sh — §1.1 paired test of the compact-vs-canonical clause assertions

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T20:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why the step exists](#why-the-step-exists)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/covenant_clause_assertions_mutation_test.sh` is the paired §1.1 test of the clause-assertion
step in `scripts/gates/lib/covenant_propagation_engine.sh`. That step reads the data pack
`scripts/gates/covenant_clause_assertions.tsv`: rows of `<anchor> <clause> <scope> <kind> <literal>`, where
scope is `canonical`, `compact` or `both` and kind is `require` or `forbid`. For the anchor a
`CM-COVENANT-114-<N>-PROPAGATION` gate checks, every row's literal must appear (require) or must not appear
(forbid) in the canonical `Constitution.md` block, in every compact carrier block, or both.

The test copies the governance files, the engine, the data packs and two gate wrappers into a `mktemp`
sandbox, plants known texts, runs the real gate there and checks its exit code and output. It never edits
the tracked tree, and it proves that with a sha256 check at the end.

## Why the step exists

The propagation engine proves the four carrier blocks of an anchor are byte-identical to EACH OTHER
(§11.4.227(B)). The independent review of §11.4.305 on 2026-12-07 found the compact carrier text
contradicting the canonical text in clauses (A) and (D) while every propagation gate stayed green: identical
copies of a wrong summary pass a lockstep check. Semantic equivalence of two texts is not decidable
(§11.4.227(C)); the step checks the decidable projection, a set of pinned normative phrases.

## The cases

| Case | What it plants | Expected |
| --- | --- | --- |
| C0 BASELINE | nothing | exit 0, `CLAUSE-CONSISTENT` |
| C1 OLD-A-COMPACT | the old clause (A) compact wording, identically in all four carriers | exit 1, `CLAUSE-DIVERGENT (A)`; the lockstep line stays clean, so only the clause step can catch it |
| C2 OLD-D-COMPACT | the old clause (D) compact wording | exit 1, `CLAUSE-DIVERGENT (D)` |
| C3 OLD-D-CANONICAL | the old canonical (D) narrowing | exit 1, `CLAUSE-DIVERGENT (D) canonical` |
| C4 NEGATIVE-CONTROL | a harmless identical edit in all four carriers | exit 0 (no false refusal, §11.4.201(1)) |
| C5 CANON-ABSENT | `Constitution.md` removed | exit 2 BLIND, never a pass |
| C6 BAD-ROW | a data-pack row with a scope outside the closed set | exit 2 BLIND |
| C7 OTHER-ANCHOR | nothing; the §11.4.304 gate is run | exit 0 and no CLAUSE line (an anchor with no rows is unaffected) |
| C8 ENGINE-MUTANT | the clause step disabled in the engine copy, then C1 | exit 0: proves the C1 FAIL comes from the step |
| C9 CANON-DUPLICATED | the canonical heading duplicated | exit 2 BLIND |
| C10 FOREIGN-ROOT | `--root` a tree that neither is nor vendors the canon | exit 0, `CLAUSE-ASSERTIONS-NOT-APPLICABLE` |

C10 exists because the per-anchor §1.1 tests run the real gate against synthetic fixture trees; comparing
their synthetic carriers with the real canon would be a false refusal.

RED first: run against the engine before the step existed, every case except C7 failed (exit 1).

## Prerequisites

`bash`, `python3` (used only to plant texts), coreutils, and in the repository: `Constitution.md`, the four
carriers, `scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`,
`scripts/lib/gate_env_override.sh`, both data packs and the §11.4.305 and §11.4.304 wrappers.

## Usage examples

```bash
bash scripts/gates/covenant_clause_assertions_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected |
| `1` | at least one case not as expected (the case and the gate's last output lines are printed) |
| `2` | environment error: a prerequisite file or `python3` missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. The engine's clause step was removed or bypassed: C1 to C3 report exit 0.
2. A pinned literal in the data pack no longer matches the current canonical or compact text: C0 fails
   with `CLAUSE-DIVERGENT`. Fix the text or the row so that both say the same thing; never delete a row to
   make the test pass.
3. A plant reports "found N times": the planted wording no longer occurs exactly once, usually because
   the anchor text changed. Re-anchor the case to the current text.

## Honest boundary

The step and this test prove only the pinned phrases. A contradiction worded with none of them passes; that
stays a review finding (§11.4.142). The step covers the repository the engine lives in and consumers that
vendor it as `constitution/`; a consumer vendoring it under another path is not checked by the step.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_clause_assertions`).
- `scripts/gates/covenant_clause_assertions.tsv` — the pinned literals.
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the gate with rows today.
- `scripts/gates/covenant_propagation_engine_compact_mutation_test.sh` — the engine's other self-test.

## Last verified

2026-12-07: all 11 cases and the untouched check passed (exit 0) on the review worktree.
