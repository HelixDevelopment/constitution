# cm_doc_reachability_mutation_test.sh — paired §1.1 mutation test guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T15:42:31Z |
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

Proves `CM-DOC-REACHABILITY` is load-bearing in both directions, plus the direction usually forgotten:
the blind one. §1.1 forbids a gate that cannot fail; this test supplies the evidence that this gate can.

## Prerequisites

`bash`, `python3`, `mktemp`, the gate under test, and the reachability instrument. No network, no
external service, no ambient credentials.

## Usage examples

```bash
bash scripts/gates/cm_doc_reachability_mutation_test.sh
```

Prints one `ok` / `NOT ok` line per assertion, then `RESULT: PASS n passed, m failed`. Exit `0` when all
assertions pass, `1` otherwise. Runtime is under two seconds (measured 1558–1738 ms across three runs),
which is why its manifest row is tier `default` with a recorded `override:` note rather than `heavy` —
the manifest's HEAVY_NAME heuristic matches `mutation_test`, but the unit is not heavy.

## Edge cases

Each case mutates exactly one condition in a throwaway fixture built under `mktemp -d`. The fixture is
**consumer-shaped**: it has `README.md` and `docs/a.md` and deliberately ships **no** `scripts/testing/`,
because that is what a consumer of this constitution looks like and it is the shape that exposed the
defect below.

| Case | Mutation | Required verdict |
| --- | --- | --- |
| G0 | the real repository, unmodified | PASS — proves the gate is not always-fail |
| M1 | an unreferenced document is planted | FAIL |
| M2 | that document is removed | PASS |
| M3 | the corpus is emptied | BLIND (exit 2), never PASS |
| M4 | the start document is deleted | BLIND (exit 2), never PASS |
| M5 | the **gate itself** is mutated to always-pass | returns 0 where M1 requires 1 |
| M5b | the real gate on the same corpus | still FAILs — the pair discriminates |
| M6 | the gate's instrument is moved back under `--root` | mutant USAGE(3) on a consumer fixture while the real gate FAILs(1) |
| M7a | a `--root` run | names the absolute tree it measured |
| M7b | a default run | names the tree it measured AND says it was chosen by default |
| M8 | a consumer with zero reachable documents | BLIND(2) and the message names the measured tree |

M3 and M4 are the §11.4.201(6) FALSE-NULL guards. M5 is the one that matters most: it mutates the gate
under test rather than its input, which is the difference between testing the instrument and testing the
mechanism. M6 pins the 2026-11-26 defect (instrument resolved under `--root`): it proves the suite can
TELL the mutated gate from the real one, so reinstating the defect cannot pass quietly. M7 pins the
anti-silent-substitution contract — a verdict must name the tree it measured — and M8 pins the control
needle on an empty consumer corpus.

## Internal behaviour

Each mutant gate is built in a **shadow gate-repo** of its own (`<shadow>/scripts/gates/<gate>` plus
`<shadow>/scripts/testing/<instrument>`), because the gate resolves its instrument relative to ITSELF.
A mutant dropped anywhere else fails with exit 3 for the wrong reason — which is exactly how a mutation
test lies. M6 therefore proved the discrimination only after this layout was introduced; before it, the
mutant and the real gate both returned 3 and the assertion passed vacuously.

Cleanup runs through an EXIT trap and removes only the `mktemp` directory; the real corpus is only ever
read, never written.

If M5 or M6 cannot construct its mutation — because the gate's FAIL-branch text or its `tool=` line
changed — the test reports `NOT ok` rather than silently skipping. A mutation test that quietly stops
mutating is the decoration §1.1 exists to forbid.

## Related scripts

- `scripts/gates/cm_doc_reachability.sh` — the gate under test.
- `docs/scripts/cm_doc_reachability.md` — its guide.
- `scripts/gates/cm_escape_ratchet_mutation_test.sh` — a sibling paired test for another ratchet gate.

## Last verified

2026-11-26 — `RESULT: PASS 11 passed, 0 failed` on this repository, and `RESULT: FAIL 2 passed, 9 failed`
when the instrument-under-`--root` defect was reintroduced in the real gate (the paired §1.1 proof).
