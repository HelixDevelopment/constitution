# cm_gate_mutation_class_mutation_test.sh — §1.1 proof that the classifier cannot be fooled

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Sub-cases](#sub-cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §1.1 (a gate without a paired mutation is decoration) · §11.4.201(1) (a false-positive refusal is a FAIL-bluff) · §11.4.249 · §11.4.84 (disposable scratch tree) · §11.4.287 (no recursive delete outside a sandbox)
**Classification:** universal (§11.4.17)

## Overview

Proves `cm_gate_mutation_class.sh` is load-bearing: that it detects a mutation
test which never leaves the artefact, **and that such a pair cannot be smuggled
in by declaring it `condition`**. Fifteen sub-cases run against a fabricated
scratch gate population; the real repository's coverage table and ratchet are
never touched.

## Prerequisites

`bash`, `python3`, `mktemp`, `grep`, `awk`, `sed`. No network, no credentials.

## Usage

```sh
scripts/gates/cm_gate_mutation_class_mutation_test.sh
```

Exit 0 = every sub-case behaved as required. Exit 1 = at least one did not.

## Sub-cases

| # | What it proves |
| --- | --- |
| T1 | golden-good: a `condition` pair whose mutation really writes a gate-named tree document PASSes |
| **T2** | **the load-bearing one** — declare `condition` for a pair whose mutation writes ONLY a proxy record; the gate MUST FAIL `CONTRADICTION` |
| T3 | restore PASSes (the gate is not stuck after a finding) |
| T4 | delete a `condition` pair's mutation test ⇒ `STALE-DECLARATION` |
| T5 | add a mutation test to a `none` row ⇒ `STALE-DECLARATION` |
| T6 | **false-positive guard (§11.4.201(1))** — an UNDECLARED gate is held `unknown`, never counted `condition` |
| T7 | `artefact` ceiling below the measured count ⇒ `RATCHET_EXCEEDED` |
| T8 | ratchet false-positive guard — ceiling exactly equal to measured PASSes (the invariant is `<=`, not `<`) |
| T9 | `unknown` ceiling below measured ⇒ `RATCHET_EXCEEDED` |
| T10 | **the instrument's own blindness** — with the vocabulary made unusable, T2's `CONTRADICTION` can no longer fire; the gate MUST FAIL `HINT-DEGRADED`, and MUST NOT emit `CONTRADICTION` (proving the vocabulary, not luck, produced T2's FAIL) |
| T11 | a coverage class outside the closed set ⇒ `COVERAGE_CLASS_INVALID` |
| T12 | two rows for one gate ⇒ `COVERAGE_DUPLICATE_ROW` |
| T13 | a row naming a gate absent from the tree ⇒ `COVERAGE_ROW_GATE_MISSING` |
| T14 | a declared row with no evidence ⇒ `COVERAGE_EVIDENCE_MISSING` |
| T15 | the required `unknown` ceiling removed ⇒ `RATCHET_METRIC_MISSING` |

T2 and T10 together are the point of the whole exercise. T2 alone could be
passed by luck; T10 removes the mechanism and shows the fail disappears, so the
detection is *caused* by the vocabulary rather than coincidental. This is the
§11.4.201(6) control-needle discipline applied to the instrument's own
mechanism.

## Edge cases

- The scratch population is three gates (`cm_good`, `cm_fake`, `cm_undecl`), so
  a table declaring only one of them sees `unknown=2`. Sub-cases that assert a
  count use that figure; the ratchet ceilings are set per sub-case accordingly.
- `write_rat` emits all three required metrics (`artefact`, `unknown`, `none`).
  T15's ratchet deliberately omits one to test the missing-ceiling refusal.
- All work happens under `mktemp -d` with a `trap 'rm -rf "$D"' EXIT`, and the
  scratch tree is never the real repository (§11.4.287).

## Internal behaviour

Each sub-case rewrites the scratch coverage/ratchet tables, invokes the real
gate with `--root`/`--coverage`/`--ratchet`/`--gates-dir` pointed at the
scratch, and asserts on the exit code **and** the cited reason string — a gate
that fails for the wrong reason is a failure of the sub-case (the
`expect_fail <label> <grep_for>` discipline).

## Related scripts

- `scripts/gates/cm_gate_mutation_class.sh` — the gate under test.
- `scripts/gates/gate_mutation_class_hint.py` — the hint engine T10 blinds.
- `scripts/gates/gate_mutation_class_coverage.tsv` — the declared classes.
- `scripts/gates/gate_mutation_class_ratchet.tsv` — the ceilings.

## Last verified

2026-12-06 — 15/15 sub-cases PASS.
