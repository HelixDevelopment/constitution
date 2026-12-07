# test_metatest_per_mutant_red.sh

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

T017 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 1) proving that
`scripts/testing/meta_test_false_positive_proof.sh` has **no per-mutant TSV reporting mechanism** — every
mutation's verdict (`KILLED` / `SURVIVED` / `ERROR`-class) exists only as a transient scratch-directory
`.rc` file, or, for the meta-test file itself, only as three aggregate stdout counters
(`PASS_COUNT` / `FAIL_COUNT` / `SKIP_COUNT`) — never as a durable, structured, one-row-per-mutation record.

The root cause is **verified directly against the real source**, not assumed (2026-09-28):

- `pass()` / `fail()` / `skip()` (lines 33–35) only `printf` to stdout and increment a counter. A grep of
  the whole **28813-line** file for `.tsv` / "per-mutant" / `mutant.*report` turns up only unrelated
  references (`regression_guard/registry.tsv`, `.ws_state/streams.tsv`) — **zero** per-mutant reporting.
- `test_foundational_mutations.sh`'s own `mut_job()` (lines 116–129) *does* already classify each mutation
  into exactly the taxonomy T017 wants durable — `.rc` file contents `"1"`=KILLED, `"0"`=SURVIVED,
  `"NOCHANGE"`|`"MARKER_MISS"`=ERROR-class — but those `.rc` files live in a `mktemp -d` scratch workdir
  deleted by `trap cleanup EXIT` (line 100 of that file).

So the classification already exists; only its durability does not. That distinction is the whole point of
the RED test.

## Prerequisites

- `bash`, `python3`.
- `scripts/testing/meta_test_false_positive_proof.sh` present (checked at line 215; absence is an
  immediate `exit 1`).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_metatest_per_mutant_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Zero failures. |
| `N` | **The status is the failure count** — the file ends `exit $fail`. |
| `1` | The meta-test script itself is missing (early exit). |
| `2` | `mktemp -d` failed. |

**Flagged as a contract deviation.** Because the final status is a count, two failures exit `2` (C-001:
usage/config), three exit `3` (C-001: self-test failed), four exit `4` (C-001: `BLIND`). Only `0` is
unambiguous.

Line 514's `if [ "$DETECT_ENABLED" = "1" ]; then exit 1; else exit 0; fi` is a **deliberate inverted
detector** (it exits `1` when detection is *enabled*) inside the harness's own probe; do not read it as the
suite's verdict.

## Internal behaviour

- Proves absence of the mechanism by grepping the real source and asserting the grep's own control needle —
  the claim "zero per-mutant reporting exists" is measured, not asserted.
- Reads `mut_job()`'s `.rc` taxonomy out of `test_foundational_mutations.sh` and shows the classification is
  already correct; the gap is that the scratch workdir is deleted on exit.
- **Summary line placement is deliberate and load-bearing (CON-156 / review round 2 finding R2-F5-A):** the
  summary is printed **LAST**, after every explanatory line, because the full-suite runner reports a fail
  word with no summary after it as `ERROR unparsed_fail_signal`. A suite whose diagnostic prose follows its
  summary is therefore *silently mis-reported* by the runner — a failure mode that has nothing to do with
  the tool under test.

## Edge cases

- **A RED baseline that must never turn GREEN on its own.** The file states that the goal is a baseline the
  file itself is "unable to ever flip GREEN" — the implementation task, not this script, is what changes the
  outcome.
- **Aggregate counters are not evidence.** `PASS_COUNT` / `FAIL_COUNT` / `SKIP_COUNT` on stdout cannot
  identify *which* mutation survived; that is precisely the durability gap.
- **Unrelated `.tsv` hits.** `regression_guard/registry.tsv` and `.ws_state/streams.tsv` are real files named
  by the grep; mistaking them for a per-mutant report is the false-positive this suite's needle guards
  against.
- **Exit status.** See the Exit-codes warning: a nonzero count is not a C-001 code.

## Related scripts

- `docs/scripts/test_metatest_per_mutant_r4_regression.md` — R4-I1, the regression guard for the
  `RUN_COMPLETE` sentinel that this baseline's findings eventually produced.
- `docs/scripts/mutation_harness.md` / `docs/scripts/test_mutation_harness.md` — the mutation harness family.
- `docs/scripts/fc_common.md` — the C-001 vocabulary this file's exit shape departs from.
