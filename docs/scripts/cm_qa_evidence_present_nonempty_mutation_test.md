# cm_qa_evidence_present_nonempty_mutation_test.sh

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

Paired §1.1 mutation test for `CM-QA-EVIDENCE-PRESENT-NONEMPTY`.

## Overview

Each case builds a **fixture** `docs/qa` tree in a `mktemp -d` sandbox, runs the
real gate against it with `--dir`, and asserts the exit code. The repository's own
evidence tree is never touched.

## Prerequisites

* `bash` 4+, `mktemp`, `printf` (and the gate script).

## Usage examples

```bash
bash scripts/gates/cm_qa_evidence_present_nonempty_mutation_test.sh
# → MUTANT Q1..Q10, then SUMMARY: cases=10 mismatched=0 verdict=PASS
```

Exit `0` when every case matched, `1` otherwise.

## Cases

| id | fixture | expected exit |
| --- | --- | --- |
| Q1 | golden-good: two run directories with non-zero evidence | 0 |
| Q2 | a run directory with **no file** | 1 |
| Q3 | a run directory whose **every** file is zero bytes | 1 |
| Q4 | a **zero-byte companion** beside non-zero siblings | 0 (golden-FALSE) |
| Q5 | a run-id containing whitespace | 1 |
| Q6 | a tree holding only root-level files, no run directory | 2 (BLIND) |
| Q7 | an absent tree, absence **not** declared | 1 |
| Q8 | an absent tree, absence **declared** with `--allow-absent` | 3 (SKIP, never PASS) |
| Q9 | a second absent path | 1 (no accidental clean) |
| Q10 | `--selftest` on a populated fixture | 0 |

## Edge cases

* **Q4 is the false-positive guard.** It exists because the naive rule shipped 38
  false hits on the live tree (§11.4.201(1)) — a mutation suite that only proves
  the gate can FAIL would happily ratify a gate that also fails correct input.
* **A SKIP is not a PASS.** Q8 asserts exit `3`, distinct from both `0` and `1`, so
  no caller can read the declared-absence path as green.

## Internal behaviour

`expect()` compares the wanted and observed exit codes, counts mismatches, prints
one `MUTANT` line per case, and the harness exits non-zero if any case mismatched.
`trap … EXIT` removes the sandbox on every exit path (§11.4.14).

## Related scripts

* `scripts/gates/cm_qa_evidence_present_nonempty.sh` — the gate under test.
* `scripts/gates/cm_anchor_seam_coverage_mutation_test.sh` — sibling harness from
  the same pass.

## Last verified

2026-12-05 — `SUMMARY: cases=10 mismatched=0 verdict=PASS`.
