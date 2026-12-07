# cm_anchor_seam_coverage_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:46:02Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases](#cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Paired §1.1 mutation test for `CM-ANCHOR-SEAM-COVERAGE`.

## Overview

§1.1 requires every gate to be paired with a mutation that mutates the asserted
condition and proves the gate now FAILs. This harness mutates a **copy** of
`scripts/gates/anchor_seam_coverage.tsv` (and, where a case needs it, an
ancillary input) and asserts the gate's real exit code for each mutant, so a gate
that silently stopped checking anything is caught here rather than by reading it.

Nothing in the repository is modified: every fixture lives in a `mktemp -d`
sandbox that is removed on exit.

## Prerequisites

* `bash` 4+, `sed` (GNU `-E`), `awk`, `cmp`, `mktemp`.
* The gate `scripts/gates/cm_anchor_seam_coverage.sh` and its map.

## Usage examples

```bash
bash scripts/gates/cm_anchor_seam_coverage_mutation_test.sh
# → one MUTANT line per case, then SUMMARY: cases=15 mismatched=0 verdict=PASS
```

Exit `0` when every case matched its expected code, `1` otherwise.

## Cases

| id | mutation | expected exit |
| --- | --- | --- |
| A0 | golden-good: the real map | 0 |
| A1 | verdict outside `{a,b,c}` | 1 |
| A2 | class (a) citing a FABRICATED token | 1 |
| A3 | class (a) citing a FABRICATED path | 1 |
| A4 | class (b) citing a token with no gate file | 1 |
| A5 | class (c) citing an `OWED-GATE-NNN` absent from the registry | 1 |
| A6 | duplicate anchor row | 1 |
| A7 | anchor with no block-start heading in the canonical file | 1 |
| A8 | empty seam field | 1 |
| A9 | row with no evidence note | 1 |
| A10 | map that parses to zero rows | 2 (BLIND) |
| A11 | fabricated `--needle-token` | 2 (BLIND) |
| A12 | `--selftest` on the live tree | 0 |
| A13 | class (b) with gate **and** §1.1 sibling present (fixture `--gates-dir`) | 0 |
| A14 | class (b) whose §1.1 sibling is MISSING (same fixture) | 1 |

## Edge cases

* **A no-op mutant is refused by the harness itself.** `mutate()` compares the
  mutant to its source with `cmp`; a sed expression that changed nothing is
  reported as a harness failure, because a mutant that changed nothing proves
  nothing (§11.4.273(6)).
* **The dialect footgun, measured.** The A6 fixture was first written as
  `grep -E '^11\.4\.32\t'` — GNU `grep -E` has **no `\t` escape** (it searched for
  a literal `t`, matched nothing, appended nothing) while GNU `sed -E` **does**.
  The case then "passed" as a false mutant. It now uses an ANSI-C `$'\t'` and
  certifies the fixture actually grew before asserting the verdict.
* **The real tree has no tracked gate lacking its §1.1 sibling** (checked
  2026-12-05), so the pairing branch is exercised on a fixture `--gates-dir`
  instead — a documented test seam that the gate reports as
  `tracking=waived-fixture`.

## Internal behaviour

Each case calls the real gate with `--map <fixture>` (plus any extra flags) and
compares the exit code against the expected value; `expect()` counts mismatches
and the summary line reports them. `trap … EXIT` removes the sandbox on every
exit path, including a failure (§11.4.14).

## Related scripts

* `scripts/gates/cm_anchor_seam_coverage.sh` — the gate under test.
* `scripts/gates/cm_qa_evidence_present_nonempty_mutation_test.sh` — the sibling
  harness landed by the same pass.

## Last verified

2026-12-05 — `SUMMARY: cases=15 mismatched=0 verdict=PASS`.
