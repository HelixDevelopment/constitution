# test_resume_revalidate_red.sh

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

T126 (SpecKit-004, User Story 5) is the RED baseline for `orchestration/handoff.py resume-check`, per
plan.md T-B05 and `contracts/agent-registry-and-handoff.md` HO-003: *"Before the resumed agent acts,
resume-check re-hashes every external_dep; mismatches list the verified facts that must be re-verified …
and the effects_performed that must not be repeated."*

The five failure classes the fixtures target come from research.md DEC-34's citation of *"Safe to
Resume?"* (arXiv 2608.29381): inconsistent internal state, stale external dependency, nondeterministic
replay, unrecorded external effect, and inconsistent transition. That paper gives **no** prescriptive fix
— research.md says so explicitly — so the derived oracle embedded here is this project's own original
interim contract, following the same "UNCONFIRMED … DEFINED here" convention as
`fixtures/evidence_ref/README.md`.

At authoring time `orchestration/` held exactly one file, `completion_probe.sh` (T122, already landed);
there was no `handoff.py` of any kind, so the suite's job was to document the contract executably and flip
to a real check when T134 lands.

## Prerequisites

- `bash`, `python3`.
- The embedded `derive_resume_check` oracle is a DERIVED oracle (§11.4.245) written from
  `data-model.md` §9.2, the HO-003 contract, and the five cited failure modes, over this test's own
  fixture tree — never T134's eventual production code, and never imported by it (§11.4.240).
- Reuse, not reinvention (§11.4.227): the merkle-over-sorted-`(path, content_address)` convention it uses
  to detect a stale dependency is the same one `test_evidence_ref_red.sh`'s `merkle_root()` established,
  extending `fc_common.py`'s C-002 `canon()` / body-hash.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_resume_revalidate_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All five class fixtures caught, the negative control passed, and every paired mutation was discriminated. |
| `1` | Any check FAILed (the script ends with `exit $fail`). |

No numeric `exit N` literals occur in this file apart from the final `exit $fail`; the suite therefore
emits only `0` or `1` and has no BLIND or SKIP path. A missing `python3` surfaces as a FAIL.

## Internal behaviour

- Each of the five fixtures is a small on-disk state tree plus a recorded dependency/effect set; the
  resume-check under test must name the specific failure rather than returning a bare boolean.
- The suite additionally contains a **discrimination check**: it must show that its own fixtures can tell
  the five classes apart, otherwise "all five caught" would prove nothing (§11.4.201 false-positive /
  false-negative pairing).
- **Negative control (CT-5 addition):** a resume in which every dependency is unchanged must proceed
  without re-verification — the case a "refuse everything" implementation would fail.
- **Five paired mutations** are re-derived and self-validated; a mutant that the fixtures cannot
  distinguish is recorded as a coverage gap, not treated as a pass.

## Edge cases

- The dependency staleness detection is content-addressed (merkle over sorted path/address pairs), so a
  file whose content changes without changing size is caught, but a change in *metadata* (mode, mtime)
  alone is not — the oracle's scope is content.
- "Nondeterministic replay" is detected by replaying the recorded transition sequence; a
  genuinely nondeterministic external system that happens to agree twice would not be caught here.
  UNCONFIRMED: whether any fixture seeds that exact case.
- The contract text fixes no exact CLI argv shape; the invocation this suite uses is binding on T134 only
  if T134 does not record an evidenced deviation (§11.4.6).

## Related scripts

- `lib/triple_harness.sh` — the shared self-validation harness several of these suites use.
- `test_evidence_ref_red.sh` — the sibling whose `merkle_root()` convention this file reuses.
- `test_reopen_rate_red.sh`, `test_sibling_search_check_red.sh` — the same "derived oracle at the RED
  step, flip unedited when the tool lands" pattern.
