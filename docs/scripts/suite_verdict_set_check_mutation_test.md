# suite_verdict_set_check_mutation_test.sh — the §1.1 proof of the rule table: no rule without a fixture, no fixture without a mutant

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:29:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Part A — the rule table](#part-a-the-rule-table)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `suite_verdict_set_check.sh` — the **consumer-side reader** of the
covenant-propagation suite's output and the credential-scan suite's output (round-4 review `N6`/`N7`,
rebuilt as a rule table in round 6 after round-5 review `N16`/`N17`).

The governing principle is stated in the header and is worth adopting elsewhere: **a rule must not exist
without a fixture and a mutant of its own**, and the test FAILs when the checker grows a rule id the table
does not list. That last clause is what stops the checker from accumulating rules nobody proves.

### Part A — the rule table

For **every row**: the fixture is INVALID under the real checker with **exactly** the listed rule id(s) and
**no other** (so the fixture isolates the rule), and each listed checker mutant — applied to a copy, the
rule line's test replaced by `true` or the exact edit named — turns that fixture **VALID** (so the rule line
is load-bearing). A real checker carrying any of these mutants therefore FAILs this test.

| Rule | Fixture (invalid because) |
| --- | --- |
| `R-RC` | a suite log read with `--rc 1` (`cov` and `cs` variants) |
| `R-INNER` | an `INNER-MODE:` line present (three variants: covenant, `CORE_LITERAL_CD_INNER`, `CREDSCAN_SUBSUITE_META_INNER`, the last relayed by another rule) |
| `C-SUM` | the summary line missing, or printed twice |
| `C-B0` | summary says `4 entries, 3 exit-0, 1 non-zero` while the gate row rc is `1` |
| `C-ENB` | summary says `4 entries, 3 exit-0, 0 non-zero` |
| `C-RULES` | the header underline printed twice |
| `C-INT` | a row's rc printed as `0.0` |
| `C-ROWS` | summary counts 5 entries while 4 rows printed |
| `C-NZ` | a gate row rc `1` with summary `0 non-zero` — an **uncounted failure** |
| `C-DUP` | the gate row printed twice, summary counts 5 |
| `C-NAMED` | `ENGINE-SELFTEST`, `SUITE-ACCOUNTING` or `VERDICT-SET-CHECK` row missing |
| `S-RES` | a credential-scan log's `RESULT` line missing or doubled |
| `S-F0` | `RESULT … 1 failed` with one `FAIL` line printed |
| `S-NP` | one `PASS` line more than `RESULT` counts |

`C-NZ` and `C-ROWS`/`C-DUP` are the arithmetic-consistency rules: the summary must agree with the rows
actually printed. `C-NAMED` is the meta-rule — a named entry missing from the output is a failure even when
everything printed is self-consistent, which is how a silently dropped self-test is caught (the `RX1` shape
and reviewer `RV5`).

## Prerequisites

`bash`, `python3`, the checker, both suites, the engine, the library and the core-literal test. A `mktemp`
sandbox; all tracked inputs are `sha256`-compared at the end and a change is reported as a failure.

## Usage examples

```bash
bash scripts/gates/suite_verdict_set_check_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== VERDICT-SET CHECK PAIR VALID: <n> rule-table rows, <n> checker mutants seen, RX1 / RX1+SA1+ME1 / RV5 / IN1 / RX3 / RX3c / IN2 (RV2) / IN2r / IN2m / IN3 demonstrated end to end ===` |
| `1` | `=== VERDICT-SET CHECK PAIR NOT DEMONSTRATED: <n> failure(s) ===` |
| `2` | environment error |

## What a FAIL means, and the top three causes

1. **A fixture reads VALID** — a rule line is no longer load-bearing, so a malformed suite log passes the
   consumer gate. Every downstream "the suite is green" claim inherits it.
2. **The checker grew a rule id the table does not list** — the table and the checker have diverged. Add the
   row (with a fixture and a mutant) rather than silencing the test.
3. **A tracked input changed** — something edited the checker, a suite, the engine or the library during the
   run. That is a working-tree violation, not a test result.

## Related scripts

- `scripts/gates/suite_verdict_set_check.sh` — the checker under test.
- `scripts/gates/covenant_propagation_suite.sh`, `covenant_propagation_suite_accounting_mutation_test.sh` — the suite whose output the rules read.
- `scripts/gates/covenant_propagation_engine_compact_mutation_test.sh` — the engine self-test whose result `C-NAMED` requires.
- `Constitution.md` §1.1, §11.4.227(B), §11.4.201(6), §11.4.115(F).

## Last verified

2026-12-05T05:29:00Z — read directly from `scripts/gates/suite_verdict_set_check_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
