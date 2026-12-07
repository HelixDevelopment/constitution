# covenant_propagation_engine_compact_mutation_test.sh — the §1.1 proof that the compact-index PASS path cannot be widened

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The five steps](#the-five-steps)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for the **compact-index equivalence** and **H2 block-boundary** branches of
`scripts/gates/lib/covenant_propagation_engine.sh` — the shared engine behind all 111
`CM-COVENANT-114-N-PROPAGATION` gates.

The engine change of 2026-10-14 added a PASS path (a one-line compact index entry
`- §N … [full → <path>]` standing in for the full block) and a new block boundary (a level-two heading). **A new PASS path
in a gate is a relaxation**, so it needs a test that FAILS when the relaxation is widened — which is exactly
what this file is.

The round-2 independent review of the 2026-10-14 remedy batch wrote five engine mutants (`ME1`–`ME5`) that
**all survived** the committed fixtures. The fix added fixtures 9–18 to
`lib/covenant_propagation_mutation_engine.sh` plus a sixth guard (`ME6`). Each mutant is applied **verbatim**
(exact old → new text) to an out-of-repo copy of the engine, and the **named** fixture must flip from
`META OK` to `META FAIL`.

| Mutant | Edit | Must flip |
| --- | --- | --- |
| `ME1` | duplicated target accepted (`-eq 1` → `-ge 1`) | `COMPACT-DUP-TARGET` |
| `ME2` | `..` / absolute pointer allowed | `COMPACT-DOTDOT` |
| `ME3` | mirror trailer dropped from the compared text | `COMPACT-TRAILER-BAD` + `-OK` |
| `ME4` | H2 block boundary reverted | `H2-BOUNDARY` |
| `ME5` | `[full → …]` honoured on ANY first line, not only `- §N` | `COMPACT-NOT-BULLET` |
| `ME6` | carrier-basename target restriction removed | `COMPACT-AT-CARRIER` |
| `ME7` | the carrier-discovery `find` status ignored | must give **BLIND `rc 2`**, not a silent `rc 1` |

### The five steps

`BASELINE` (every fixture `META OK`, rc `0`) → each mutant (named flip, rc ≠ 0, the mutant text applied
**exactly once** and still parsing) → `NEGATIVE CONTROL` (a comment-only edit flips **nothing**) →
`RESTORED` (baseline again) → `UNTOUCHED` (the tracked engine byte-identical before and after).

The negative control is what stops "the mutant was caught" from meaning "any edit trips the suite". `ME7` is
the BLIND case: an ignored `find` status means the carrier set is unknown, and `rc 2` is the only honest
answer.

## Prerequisites

`bash`, the engine and its mutation engine, the compact self-test, and a `mktemp` sandbox under `$TMPDIR`
removed on exit. **The real tree is never edited**; the tracked engine's `sha256` is compared at the end.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_engine_compact_mutation_test.sh
```

Wired: `covenant_propagation_suite.sh` in `gates` mode runs it as the **ENGINE-SELFTEST** entry.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID: 7 engine mutants killed (ME1-ME7), negative control clean ===` |
| `1` | `=== MUTATION PAIR NOT DEMONSTRATED: <n> failure(s) ===` |
| `2` | environment error |

## What a FAIL means, and the top three causes

1. **`ME5` survived** — `[full → …]` is honoured on any first line, so a carrier can satisfy the anchor
   without the required `- §N` bullet. That is the compact-index relaxation widened into a general escape.
2. **`ME7` produced `rc 1` instead of `rc 2`** — a failed carrier discovery is reported as a content
   failure rather than BLIND, so an unread corpus looks like a divergent one.
3. **The negative control flipped something** — the fixtures are not isolating the branches they name, so no
   mutant conclusion in the run is trustworthy.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the engine under test; `lib/covenant_propagation_mutation_engine.sh` — the shared fixture harness.
- `covenant_propagation_suite.sh`, `covenant_propagation_suite_accounting_mutation_test.sh`, `suite_verdict_set_check_mutation_test.sh` — the suite that consumes this result and its accounting proofs.
- `scripts/gates/cm_covenant_114_236_propagation_mutation_test.sh` — one of the 111 wrappers whose gates this engine drives.
- `Constitution.md` §1.1, §11.4.227(B), §11.4.157, §11.4.201(1).

## Last verified

2026-12-05T05:25:00Z — read directly from
`scripts/gates/covenant_propagation_engine_compact_mutation_test.sh` (lines 1–30 and the tail). Not executed here.
