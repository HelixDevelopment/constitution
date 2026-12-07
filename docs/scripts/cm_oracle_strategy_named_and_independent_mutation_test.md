# cm_oracle_strategy_named_and_independent_mutation_test.sh — the §1.1 proof, with a regression fixture for a real cross-function contamination bug

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:51:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The regression fixture — the part worth reading](#the-regression-fixture-the-part-worth-reading)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_oracle_strategy_named_and_independent.sh`
(`CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT`, §11.4.245). The gate asserts every test names its oracle
strategy from the closed set and that the oracle is structurally independent of the code under test.

It plants deliberate violations (a missing annotation; an unknown or invalid strategy value) and requires
a FAIL, then requires PASS on clean fixtures covering the legitimate forms a reviewer would not expect a
gate to accept: a **trailing** comment, a **preceding** comment, a **docstring** form, and a
**hyphen-alias** closed-set member (`golden-master` for `GOLDEN_MASTER`).

## The regression fixture — the part worth reading

The header records a real bug found and fixed *while authoring the gate*: an earlier version of the
backward-looking preceding-comment scan could **bleed into a prior test function's body** and pick up
*that* function's oracle annotation as if it satisfied the current one. That is a false-negative — a
§11.4.201 PASS-bluff — and it is exactly the kind of defect that survives every ordinary fixture, because
each fixture is a single function.

The dedicated regression fixture must keep catching that class on every future edit. A reviewer reading
this file should treat it as the model for "a bug I found while writing the detector gets its own
permanent fixture".

Behavioural mutants of the gate are also killed, including a hardcoded help line (`1,150p`) and a
`require-basis` variant, with the harness checking the mutant actually applied before scoring it.

## Prerequisites

`bash`, `mktemp -d`, and the gate. Creates and removes a temp fixture dir under `$TMPDIR`
(trap-cleaned). No network, no commit, no mutation of the real tree. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_oracle_strategy_named_and_independent_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case behaves correctly — FAIL-on-mutation AND PASS-on-clean, including the cross-contamination regression |
| `1` | the gate is a bluff (did not FAIL on a mutation, or false-positive-refused a clean/negative-control fixture) |
| `2` | environment error — the gate script is missing |

House convention including `2`.

## What a FAIL means, and the top three causes

1. **The cross-contamination regression case passed a contaminated fixture** — the backward scan reaches
   into the previous function again, so a test can satisfy the rule with its neighbour's annotation.
   Every "oracle named" claim then depends on file ordering.
2. **A clean form (trailing comment, docstring, hyphen alias) failed** — the gate over-refuses legitimate
   annotation styles, which is a §11.4.201(1) FAIL-bluff and will make teams add dummy annotations.
3. **A gate mutant survived** — e.g. the hardcoded help line was not caught, so the mutant check is
   itself unvalidated.

## Related scripts

- `scripts/gates/cm_oracle_strategy_named_and_independent.sh` — the gate.
- `scripts/gates/cm_control_needle_required_mutation_test.sh` — the needle rule the oracle strategy set composes with.
- `Constitution.md` §1.1, §11.4.245, §11.4.201(1), §11.4.6.

## Last verified

2026-12-05T04:51:00Z — read directly from
`scripts/gates/cm_oracle_strategy_named_and_independent_mutation_test.sh` (lines 1–40 and the mutant
lines). Not executed here.
