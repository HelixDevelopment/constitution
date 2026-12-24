# test_precheck_slicer_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T13:00:00Z |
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

T061 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C11; **FR-023, SC-009,
SC-002**) for three tools that did not exist when it was written: `review/slicer.py`, `review/precheck_pack.sh`
and `review/review_record.py`'s `gate` subcommand (implemented later in T078).

Three-sided, in the established pattern:

- **(A)** all three are genuinely **absent/unregistered** today — control needles *measured by real
  invocation*, not assumed (§11.4.6);
- **(B)** the mechanism the real `precheck_pack.sh` will rely on for its `parse` and `shellcheck` **DEC-33**
  checks — `sh -n` / `bash -n` and `shellcheck` — genuinely detects **two REAL, planted defects** on this
  host, proven by real invocations against real toy scripts in Section B (§11.4.273: *"the path is part of
  the instrument"*);
- **(C)** once T-C11 lands, the real tools driven through `fixtures/precheck_slicer/` produce the outcome each
  scenario's documented expectation predicts, for the **4 cases named verbatim in tasks.md T061**.

## Prerequisites

- `sh`, `python3`, `shellcheck`.
- `fixtures/precheck_slicer/` with its documented per-scenario expectations.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_slicer_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Every check held — explicit `if … exit 1; fi` then `exit 0`. |
| `1` | suite | Any FAIL. |
| `1` | **the gate**, asserted | `review_record.py gate` **refuses** records: `C3a` refuses a `sonnet`-tier record, `C3b` refuses a below-`xhigh`-effort record — "real exit 1, nothing written". |

Clean `0`/`1`. The `exit 1` at lines 569/585/608 is about the **gate's** refusal semantics, and it matters
that "nothing written" accompanies it: a refusal that leaves a document behind is the stale-output defect other
suites in this family pin (`R9b-I1`, `I3`).

## Internal behaviour

- **Case C2a is the discriminating one.** It asserts a *real* shellcheck finding, and it is itself guarded by
  a dedicated mutant-kill suite (`test_precheck_slicer_c2a_mutants.sh`) which proves the assertion is
  load-bearing — including that a `SC2086` token appearing only in the pack's **config echo** (a carrier) does
  not satisfy it, and that a missing `shellcheck` yields an honest `SKIP`, not a silent pass.
- **Case 3 is the tier/effort gate.** `C3a`/`C3b` assert `review_record.py gate` refuses a `sonnet`-tier
  record and a below-`xhigh`-effort record — the §11.4.209/§11.4.231 substrate discipline enforced at the
  record layer. The file's own commentary stresses the refusal writes **nothing**.
- Section B's planted defects are two *different* kinds (a parse error and a shellcheck finding), so the
  mechanism probe cannot pass by detecting one class twice.
- Section A's absence checks are done by real invocation, so "the tool is missing" is an observation rather
  than a filesystem guess.

## Edge cases

- **`shellcheck` absent.** Section B's mechanism claim cannot be established; C2a's leg skips honestly (as
  its mutant suite asserts with `M3`).
- **`sh -n` vs `bash -n`.** Both are named; a script that only bash parses is still a `parse` finding under
  the wrong interpreter choice, which is why both are exercised.
- **The tools do not exist yet.** A green run pre-T-C11 means the mechanism probes and fixture expectations
  are sound.
- **Consumer-record scope.** `C3a`/`C3b` depend on the tier/effort fields being present and well-formed in
  the record; a record missing them is a different (usage) case.

## Related scripts

- `docs/scripts/test_precheck_slicer_c2a_mutants.sh` — the mutant-kill suite for `C2a`; read them together.
- `docs/scripts/slicer.md`, `docs/scripts/precheck_pack.md`, `docs/scripts/review_record.md` — the three
  tools.
- `docs/scripts/test_precheck_pack_build_red.sh`, `docs/scripts/test_precheck_shellcheck_red.sh` — the
  sibling pre-check suites.

## Honest SKIP without a memory cap (triage B10)

When `systemd-run --user --scope` cannot give a hard memory cap (no user bus in a stripped unit environment), `precheck_pack.sh` is BLIND by design. The probe `fixtures/memory_cap_probe.sh` makes this test end in an honest SKIP (exit `77`, `reason=topology_unsupported`) for the legs that need the capped linter, instead of a FAIL; see [test_environment_skips_b10_red](test_environment_skips_b10_red.md).
