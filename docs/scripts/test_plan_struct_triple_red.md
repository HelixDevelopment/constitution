# test_plan_struct_triple_red.sh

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

RED/regression test for the `triple` subcommand of `plan_struct_check.py`, implementing **CT-5** —
`plan.md`'s own Constitution-Check table, Post-Design Principle IV: *"Every oracle, analyzer, judge and guard
ships the self-validation triple."* It covers T179's own remaining gap, tracked separately as **ATM-1109**
(Task/Medium/Queued).

The scope is **derived, not invented** (§11.4.6, and the file says so): "analyzer/oracle/judge/guard" comes
from `common-conventions.md`'s own "Tool map (contract → plan file → plan task)" table, cross-checked per
contract against that same contract's own text — *a contract is in CT-5 scope iff its OWN text genuinely
demonstrates all three self-validation-triple classes* (**C-005**). Verified live against the real corpus
(2026-10-01), that yields exactly **12 real tool contracts** and **43 of the 68 real plan tasks** — a strict
superset of CT-5's own 13 named examples (all 13 land inside the 43).

## Prerequisites

- `bash`, `python3`.
- The real `specs/004-fast-dev-cycles/` corpus: `plan.md`, `tasks.md`, `contracts/`. The file declares
  `fc_require_consumer specs/004-fast-dev-cycles/plan.md` — outside a consumer layout it SKIPs.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_plan_struct_triple_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Zero failures. |
| `N` | suite | **The status is the failure count** — `exit $fail`. |
| `2` | suite | `mktemp -d` failed (`exit 2`). |
| `3` | **the tool**, asserted | A `violation` caught at the **self-check** layer must exit `3`, never be silently swallowed. |
| `0` | **the tool**, asserted | The all-good fixture must real-exit `0` with zero violations. |

**Flagged as a contract deviation** on the suite side: `exit $fail` makes `2`/`3`/`4` ambiguous with the
tool's own vocabulary — and this file is the worst case for it, because the tool genuinely emits `3` for a
self-check failure. A CI caller reading `3` cannot tell "the tool's self-check failed" from "the harness found
three problems".

## Internal behaviour

Four separated concerns, and each is a different kind of evidence:

1. **A synthetic "mixed" fixture set** exercising **every** violation code `compute_triple_violations` can
   emit — including the **scope-exclusion negative control**: a contract *missing* negative-control in its own
   text must not flag its own task, even though that task has **zero RED-test coverage at all**. That control
   is what stops the checker from failing a task for a defect the task is not responsible for.
2. **A synthetic "all-good" fixture set** proving a genuinely complete run exits `0` with zero violations —
   the false-positive guard: a checker that flags everything would satisfy (1) easily.
3. **A real-corpus check** — the actual ground truth the task exists to confirm: `T-C02` / `T-B04` / `T-B05` /
   `T-D04`-family tasks (`T052`, `T091`, `T125`, `T126` — the tasks that added their own negative-control
   fixtures) are **not named in any violation** when `triple` runs against the real `plan.md` / `tasks.md` /
   `contracts` today.
4. **A paired mutation** disabling the negative-control detection regex, proving the check is load-bearing
   rather than a rubber stamp (§11.4.201(1) / §1.1).

**Producer ≠ verifier:** the fixture documents are plain, self-contained Markdown/shell text — never generated
by, nor imported from, `plan_struct_check.py`. And **CON-097:** the canon root is resolved from this test's own
location three levels up, never as `<consumer root>/constitution`.

## Edge cases

- **No consumer layout.** `fc_require_consumer` skips the file outside a consumer checkout, so the real-corpus
  section cannot run there.
- **Zero-coverage tasks.** A task with no RED test at all is deliberately **not** flagged by the
  scope-exclusion control — coverage is a different check's job.
- **Real-corpus drift.** Adding a new contract changes the derived 12 contracts / 43 tasks scope; the file
  asserts against the live corpus, so a legitimate scope change requires a test update (by design).
- **Exit status.** See the Exit-codes warning.

## Related scripts

- `docs/scripts/plan_struct_check.md` — the tool; the `triple` section of its docstring carries the full
  derivation.
- `docs/scripts/test_plan_struct_causes_red.md`, `docs/scripts/test_plan_struct_full_red.md`,
  `docs/scripts/test_plan_struct_landing_rulediff_red.md` — the sibling subcommand baselines.
- `docs/scripts/consumer_section.md` — `fc_require_consumer`.
