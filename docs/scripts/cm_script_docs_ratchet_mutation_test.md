# gates / cm_script_docs_ratchet_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:37:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Sub-cases](#sub-cases)
- [Inputs and outputs](#inputs-and-outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_script_docs_ratchet_mutation_test.sh` is the paired §1.1
mutation test for `CM-SCRIPT-DOCS-RATCHET` (the §11.4.18 script-documentation
debt ratchet). Its job is to prove the ratchet is genuinely LOAD-BEARING rather
than decorative — a gate that can never FAIL satisfies nothing, and a gate that
FAILs on correct work is worse than no gate.

It proves both directions plus the blindness duty:

* adding an undocumented script raises the measured §11.4.18 debt above the
  checked-in ceiling and MUST FAIL the gate;
* adding a FULLY DOCUMENTED script MUST NOT fail it (the §11.4.201(1)
  false-positive guard — a ratchet that punishes properly documented new work
  makes the repository's own documentation discipline unprofitable);
* PAYING the debt (documenting a script) MUST PASS and report the count as DOWN,
  so the gain can be locked in by lowering the ceiling;
* a census that cannot run MUST report BLIND (exit 2) and never a clean
  PASS — a missing tree, an empty tree, an unreadable root, and a control needle
  the enumeration never saw are each exercised;
* a missing, malformed or internally inconsistent baseline MUST NOT read as
  PASS.

Every case runs against a disposable `mktemp -d` scratch project, through the
gate's real command-line interface. Nothing is mocked (§11.4.289) and the real
repository tree is never touched (§11.4.84).

## Prerequisites

* `bash`, coreutils (`mktemp`, `sed`, `cp`, `grep`).
* `cm_script_docs_ratchet.sh` beside this script — the gate under test. Its
  absence is reported as BLIND, not as a pass.

## Usage examples

```bash
# the whole suite (14 sub-cases, ~a few seconds, hermetic)
bash scripts/gates/cm_script_docs_ratchet_mutation_test.sh

# in a pre-build sweep, next to its gate
bash scripts/gates/cm_script_docs_ratchet.sh \
  && bash scripts/gates/cm_script_docs_ratchet_mutation_test.sh
```

## Sub-cases

| Case | Mutation applied | Required behaviour |
| --- | --- | --- |
| T1 | none (golden-good) | PASS, rc 0 — live debt equals the checked-in ceiling |
| T2 | an undocumented script lands in a ratcheted directory | FAIL rc 1 citing `reason=RATCHET_EXCEEDED` |
| T3 | T2 reverted | PASS again — the gate is not stuck after a failure |
| T4 | a new script carrying BOTH its header block and its guide | PASS — documented work is never punished |
| T5 | an undocumented script in a directory the baseline never ratcheted | FAIL citing `class='dir:<new>'` (implicit ceiling 0) |
| T6 | the pre-existing debt is documented (guide + header) | PASS and the summary says DOWN from the ceiling |
| T7 | scratch project rebuilt to the golden-good shape | PASS |
| T8 | `scripts/` renamed away | BLIND rc 2 |
| T9 | `scripts/` present but EMPTY | BLIND rc 2 citing `enumerated ZERO` |
| T10 | the project root itself removed | BLIND rc 2 citing `project root not found` |
| T11 | a control needle that exists under the root but is not a script | BLIND rc 2 citing `control needle` |
| T12 | the baseline file deleted | FAIL rc 1 citing `RATCHET_BASELINE_MISSING` |
| T13 | the baseline carries a non-numeric ceiling | BLIND rc 2 |
| T14 | the `dir:` rows no longer sum to `TOTAL` | FAIL rc 1 citing `BASELINE_DIR_SUM_MISMATCH` |

The scratch project deliberately includes a copy of the gate under
`scripts/gates/` so the gate's DEFAULT control needle resolves on every case:
the needle check is exercised by every sub-case, not only by T11.

## Inputs and outputs

Inputs: the gate under test. Outputs: one `MUTATION-TEST:` line per sub-case
naming what was mutated and how the gate responded, then a final verdict line.
Nothing is written outside the scratch directory, which is removed on exit.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every sub-case behaved as required — the ratchet is load-bearing |
| 1 | at least one sub-case misbehaved, or the gate under test is missing |

## Edge cases

* **The gate under test is absent.** The suite reports BLIND and exits 1 — it
  never passes by having nothing to test.
* **A scratch directory cannot be created.** BLIND, exit 1.
* **Non-vacuity.** The suite was itself checked against deliberately broken
  gates: with the `live > ceiling` comparison forced false, T2 and T5 fail the
  suite; with the zero-population guard and the control-needle guard forced
  false, T9 and T11 fail it. A suite that cannot fail is the same decoration it
  exists to detect.

## Honest boundary (§11.4.6)

This suite proves the gate's CONTROL FLOW: that growth FAILs, that documentation
never FAILs, that payment PASSes, and that blind or inconsistent inputs are
BLIND. It does not prove the census COUNT is correct on the real tree — that is
what the gate's own control needle, the join assertion against `find`, and the
checked-in baseline provenance header are for. It also does not test the guide
floors' calibration; the floors are calibrated in the gate's own header and
re-measured when guides change.

## Related scripts

* `scripts/gates/cm_script_docs_ratchet.sh` — the gate under test.
* `docs/scripts/cm_script_docs_ratchet.md` — its guide, including the exclusion
  fence and the measured baseline.
* `scripts/gates/cm_zero_findings_monotone_ratchet_mutation_test.sh` — the
  sibling ratchet's mutation test, whose case shape this one follows.

## Last verified

2026-12-04: `bash scripts/gates/cm_script_docs_ratchet_mutation_test.sh` → PASS,
14/14 sub-cases; parse-clean under `bash -n`.
