# test_dispatch_stamp_r7_matrix.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`test_dispatch_stamp_r7_matrix.sh` is the T048 restart **round-3 STRUCTURAL** response (§11.4.276 round 3) to
review finding R3V1-I1: in three consecutive rounds, reviewer mutants survived inside the very branches the
previous fix had added, because *each round tested only the mutants it was handed*. This file replaces the
hand-picked list with two **generated** checks.

1. **Failure-path matrix + meta-check.** Every failure branch of `dispatch_stamp.sh` is *enumerated from the
   file itself* by a fixed classifier: a non-zero `exit`/`return` in bash, a `|| PARSE_OK=0` fallback, and —
   inside the embedded awk reader — every `exit N`, every failure `return 0` of `parse_string`, and every
   `return -1` of `hexval`. Every enumerated branch must be **named** by a table row, and that row must be
   proven to **reach** it: the branch is neutralised in a scratch copy, the naming rows are re-run, and at
   least one must change verdict.
2. **Parity matrix.** The reviewer's 46-payload adversarial corpus plus 500 payloads from a seeded generator
   run through the real tool in GUARD and EXTRACT mode, once with `jq` on PATH and once with a PATH holding
   only `awk` + `cat`.

This is the same *mechanism family* as `test_dispatch_stamp_r6_mutations.sh` (plant a defect, prove a guard
notices) but the two are complements, not duplicates: R6 covers *documented historical* defects, R7 covers
*structural completeness* — every branch, including ones nobody wrote a mutant for.

## Prerequisites

- `bash`, `python3` (classifier, mutation application, payload generation).
- `dispatch_stamp.sh` beside this file.
- A PATH able to be restricted to `awk` + `cat` for the no-jq pass.

## Usage examples

```bash
bash scripts/fastcycle/tokens/test_dispatch_stamp_r7_matrix.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every enumerated branch is named *and* provably reachable, and allow/block plus extracted id matched across all 546 payloads in both reader paths. |
| `1` | An unnamed branch, a named branch whose rows did not notice its removal, or a parity divergence. |

Only `0`/`1` are emitted (`exit 1` at 780, `exit 0` at 783). No C-001 `2`/`3`/`4`, so a caller cannot
distinguish "matrix incomplete" from "parity broken" by exit code — only by the report text.

## Internal behaviour

- **The classifier is itself control-needled.** A control needle proves it **sees** a known branch, and a
  second needle proves it reports a branch **planted into a scratch copy** as unnamed. Without both, a
  classifier that silently saw nothing would look like a clean matrix.
- **`EQUIVALENT` is the escape hatch with a stated reason.** A branch that genuinely cannot be observed may
  be listed with why — this is the sole way to satisfy the matrix without a row, and it is an explicit
  authoring decision rather than a silent omission.
- **Neutralisation, not deletion.** Rows are run against a copy where the exit/return is removed or made a
  success (`exit 0`), so the check is "did any row change verdict", not "does the text still contain the
  branch".
- **Parity includes EXTRACT's own contract**: EXTRACT must exit `0` with an **empty stderr** in both reader
  paths, so a jq/awk divergence in noise alone is a failure, not just a divergence in the answer.
- **Seeded generator** (500 payloads) makes the corpus larger than reviewer attention while staying
  reproducible.

## Edge cases

- **A branch added by a future fix with no table row FAILs the matrix** — this is the designed behaviour and
  the reason the file needs maintenance whenever `dispatch_stamp.sh` grows a branch.
- **`dispatch_stamp.sh` line 24's `exit 2 # FAIL CLOSED`** is explicitly named in the table, so that
  critical path cannot be lost by a refactor without a named failure.
- **Not covered:** the generated payloads are syntactically adversarial JSON, not semantically adversarial
  labels; a plain-text attack on the label grammar still depends on the hand-written rows.
- **UNCONFIRMED:** the header does not state a bound on classifier heuristics being exhaustive for bash
  branch syntax; the `EQUIVALENT` list is where any known blind spot must be recorded.

## Related scripts

- `test_dispatch_stamp_r6_mutations.sh` — the historical-defect mutation catalogue; complementary to this
  file's structural completeness check.
- `test_dispatch_stamp.sh` — the broad functional suite whose sections this file generalises.
- `dispatch_stamp.sh` — the tool under test.
