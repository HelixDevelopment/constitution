# test_plan_struct_full_red.sh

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

T178 RED baseline (SpecKit-004 "fast-dev-cycles", Phase H / plan T-H08) for the `research` and `plan`
subcommands of `scripts/fastcycle/verify/plan_struct_check.py`, per contract
`contracts/plan-research-structural-check.md` (**SC-C-002/FR-003, SC-C-003/FR-004**).

The eight golden-bad conditions come verbatim from tasks.md's T178 line:

- a task with **no rollback**;
- an **orphan RC**;
- an **FR with no task**;
- a **recommendation with no source** and no "original work" statement;
- a research pass log with **< 3 passes**;
- documentation **below 30 pages-equivalent**;
- a **CONFIRMED row still UNMEASURED** after the T-A11 checkpoint without a named permanent gap;
- plus the negative control: **the current documents PASS**.

## Prerequisites

- `bash`, `python3`.
- The real, live documents under `specs/004-fast-dev-cycles/` (the negative control) and the golden-bad
  fixtures.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_plan_struct_full_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Zero failures. |
| `N` | suite | **The status is the failure count** — `exit $fail`. |
| `1` | **the tool**, asserted | Each golden-bad fixture must exit `1` **with its own specific, named violation-code substring in stderr** — never merely "some `rc=1` fired". |
| `4` | **the tool**, asserted | `BLIND` — the blind-case fixtures (`14b` and its sibling) must report blindness rather than a false PASS. |

**Flagged as a contract deviation** on the suite side: `exit $fail` means two failures exit `2` (C-001:
usage/config), three exit `3`, four exit `4` (C-001: `BLIND`). Only `0` is unambiguous. The `4` above is the
tool's and is correct C-001 usage; the suite's own `4` would mean something entirely different.

## Internal behaviour

- **A re-pointed baseline, documented as such.** T179 has since **landed**, implementing both `research` and
  `plan`. Every original "expect `rc=2`, tool/subcommand absent" assertion is **retained for its historical
  narrative value** — the file records, unchanged, the real gap it found on 2026-09-30 — but each fixture's
  actual **runtime assertion is re-pointed** at the tool's now-real per-fixture verdict. That is the §11.4.1
  / §11.4.6 discipline applied to a test's own history: the evidence of the gap is preserved, the assertion
  tracks reality.
- **Named-substring assertions per fixture.** Seven golden-bad → exit `1` plus that fixture's own violation
  code in stderr. Two blind-case fixtures → exit `4`. Three negative-control calls (`causes` / `research` /
  `plan`) → exit `0` against the real, live documents.
- The summary line names the population explicitly: `control_needles=2 golden_bad_fixtures=15
  blind_case_fixtures=2 negative_control_calls=3`.
- One judgement call is recorded inline: fixture `14b`'s expected `4` is labelled as such (`judgment call,
  constitution 11.4.6`) rather than presented as forced by the contract.

## Edge cases

- **"Some rc=1 fired" is not a pass.** The named-substring requirement is what stops one violation code from
  masking another; a fixture that trips the wrong check fails.
- **Negative control depends on live documents.** Editing `specs/004-fast-dev-cycles/` into a violation fails
  fixture 4 for reasons unrelated to the tool.
- **Historical assertions retained.** A reader skimming for "expect rc=2" will find text that no longer
  describes the current assertion — read the surrounding remediation note before filing a bug.
- **Suite exit status.** See the Exit-codes warning; the count-as-status shape makes `2`/`3`/`4` ambiguous
  with the tool's own vocabulary.

## Related scripts

- `docs/scripts/plan_struct_check.md` — the tool and its per-subcommand contract.
- `docs/scripts/test_plan_struct_causes_red.md` — T025, the `causes` subcommand.
- `docs/scripts/test_plan_struct_landing_rulediff_red.md` — T156, `landing` and `rule-diff`.
- `docs/scripts/test_plan_struct_triple_red.md` — the `triple` subcommand.
