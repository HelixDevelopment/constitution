# test_plan_struct_landing_rulediff_red.sh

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

T156 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 7) for the `landing` and `rule-diff`
subcommands of `plan_struct_check.py`, per contract `plan-research-structural-check.md` **SC-C-004 (FR-019)**
and **SC-C-005 (FR-022)**, plan T-G01/T-G02. At 2231 lines it is the largest file in this family, and its
summary block is effectively a verification ledger.

The task line names three cases:

- golden-bad: a rule naming a **gate with no seam and no ledger deferral** FAILs `landing`;
- golden-bad: a diff **changing an existing rule's substance** is classified non-structural and FAILs
  `rule-diff`;
- negative control: an **additive anchor extension** PASSes.

**The gap, verified directly (2026-09-30):** `plan_struct_check.py` exists (T046 landed, GO-reviewed) but
implements **only** `causes` — the module's own docstring says *"the `research`, `plan`, `landing` and
`rule-diff` subcommands land in T159 and T179"*. The header reproduces the live failure, never assumed
(§11.4.6):

```text
usage: plan_struct_check.py [-h] {causes} ...
plan_struct_check.py: error: argument cmd_name: invalid choice: 'landing'
```

## Prerequisites

- `bash`, `python3`.
- The constitution tree (for `landing`'s gate/anchor scan) and a diff range (for `rule-diff`).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_plan_struct_landing_rulediff_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Zero failures. |
| `N` | suite | **The status is the failure count** — `exit $fail`. |
| `77` | suite | A section was skipped as topology-unsupported (line 1516), the `fc_consumer_exit` convention. |
| `2` | **the tool**, asserted | A bare anchor number is a **usage error** (see Internal behaviour). |
| `1` | **the tool**, asserted | A structural / `rule-diff` violation. |
| `3` | **the tool**, asserted | `self-check` failure — used by one mutation expectation (`MUT_NI2_REWRAP_RC -eq 3`). |
| `4` | **the tool**, asserted | `BLIND` — e.g. `NI3(c)`: an anchor whose only propagation gate is blind produces overall exit `4`. |

Two deviations to flag: the suite's `exit $fail` makes its own status a failure count (so `2`/`3`/`4` are
ambiguous with the tool's vocabulary), and `77` is **outside C-001's `0..4`** closure.

## Internal behaviour

- The summary block is a machine-readable ledger of sub-verifications, not prose: `ni2_verified`,
  `ni3_verified`, `r4_verified`, `r5_verified`, each a compound boolean over multiple recorded return codes
  (for example `ni3_verified` requires `NOTFOUND_RC=1`, `DUP_RC=1` **and** `BLIND_RC=4`). A partially-working
  implementation therefore cannot satisfy the line by accident.
- `rule-diff`'s negative control is an **additive anchor extension**, which must PASS; the golden-bad is a
  diff that **changes an existing rule's substance**, which must be classified non-structural and FAIL.
  Mutations (`MUT_R4_IR42_OK`, `MUT_R41_RC`, `M41_RC`, …) re-run the same cases with a check weakened, and
  the expected codes flip — the guard-viability half.
- `landing` asserts both the plain case and the **exempt** case (`R41_PLAIN_RC -eq 1`, `R41_EXEMPT_RC -eq 0`):
  a gate with no seam fails, unless a **ledger deferral** names it. The exemption is the feature; a checker
  that failed every unreferenced gate would be as wrong as one that passed them.
- CLI-level blindness is exercised end-to-end: `NI3(c)` requires **overall** exit `4` when the only
  propagation gate for an anchor is blind.

## Edge cases

- **A bare anchor number is a usage error (`2`).** Passing `--anchors 11.4.201` instead of a range/form the
  tool expects is refused rather than interpreted.
- **`landing` scans the live constitution tree**, so a genuinely unreferenced new gate elsewhere can change
  its verdict for reasons unrelated to this file's fixtures.
- **Signal-derived `77`.** If a consumer-data section is skipped, a "passing" run still exits non-zero and
  says "not a full PASS".
- **Suite exit status.** See the Exit-codes warning: a nonzero count is not a C-001 code.

## Related scripts

- `docs/scripts/plan_struct_check.md` — the tool; the `landing` / `rule-diff` contract.
- `docs/scripts/test_plan_struct_causes_red.md` — T025, the subcommand that did land (T046).
- `docs/scripts/test_plan_struct_full_red.md` — T178, `research` and `plan` (landed in T179).
- `docs/scripts/test_plan_struct_triple_red.md` — the `triple` subcommand.
- `docs/scripts/consumer_section.md` — `fc_consumer_exit` and the `77` convention.
