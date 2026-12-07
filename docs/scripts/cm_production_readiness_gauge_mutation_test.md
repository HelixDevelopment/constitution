# cm_production_readiness_gauge_mutation_test.sh — §1.1 paired mutation test

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases (14)](#cases-14)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Proves `CM-PRODUCTION-READINESS-GAUGE` is load-bearing (§1.1). Every mutant
changes the **condition** §11.4.259 states — the gauge's colour, its word, its
presence, its uniqueness, or the row it is the composite of (D43) — never an
artefact the gate merely reads. The control needles make it impossible for a
gate that rejects every row to score here (§11.4.201(1)).

## Prerequisites

- `scripts/gates/cm_production_readiness_gauge.sh` present and executable.
- Nothing else: every fixture is built in a disposable `mktemp -d` tree and the
  real repository is never touched.

## Usage examples

```bash
scripts/gates/cm_production_readiness_gauge_mutation_test.sh
```

## Cases (14)

| # | Kind | Condition changed | Expected |
| --- | --- | --- | --- |
| 0 | BLIND | no README at all | exit 2 |
| 1 | control needle | all-green row + green `ready` gauge | PASS |
| 2 | control needle | hexadecimal static badge present | PASS (inert, listed) |
| 3 | golden-good | one RED sibling | PASS (composite `red`/`blocked`) |
| 4 | mutation | GREEN gauge while a sibling is RED | FAIL |
| 5 | mutation | GREEN gauge while a sibling is AMBER | FAIL |
| 6 | mutation | word/colour disagree (`blocked` painted green) | FAIL |
| 7 | mutation | gauge colour outside the closed vocabulary | FAIL |
| 8 | mutation | gauge absent from the row | FAIL |
| 9 | mutation | gauge stated twice | FAIL |
| 10 | control needle | `Readiness` in prose only | FAIL (no substring match) |
| 11 | restore | row corrected after the mutation | PASS again |
| 12 | consumer DATA | `CM_READINESS_BADGE_LABEL` selects the gauge | PASS |
| 13 | consumer DATA | a label the row does not carry | FAIL (missing gauge) |

Two control needles assert the gate is not a reject-everything instrument
(cases 1 and 2); case 10 asserts the opposite failure mode — that the gate does
not match the word `Readiness` in prose and pass on a document with no gauge.

## Edge cases

- The gate re-evaluates live (case 11): a verdict is never sticky.
- Case 12/13 prove the label is consumer DATA, not a hardcoded project literal,
  which is what lets the same gate run unchanged in a consumer project.
- Fixtures use `%2F` where a shield text segment contains a slash
  (`twins-6%2F7-green`), matching how shields.io encodes it; a raw `/` would
  split the URL path and hide the colour from any parser, which is a fixture
  defect, not a gate behaviour.

## Internal behaviour

Each case builds a fixture README, runs the gate with `--root`, and compares the
exit code; a mismatch prints the gate's own output indented under the failing
case. Final line: `mutation test: N passed, M failed`; exit 1 if any case
misbehaved.

## Related scripts

- `scripts/gates/cm_production_readiness_gauge.sh` — the gate under test.
- `docs/scripts/cm_production_readiness_gauge.md` — the gate's user guide.

## Last verified date

2026-12-06 — 14 passed, 0 failed.
