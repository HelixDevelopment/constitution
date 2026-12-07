# test_metatest_per_mutant_r4_regression.sh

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

T048 Round 4 (independent Opus-xhigh review of SpecKit-004 "fast-dev-cycles" User Story 1's round-3
remediation trail) finding **R4-I1** regression guard. It is the largest file in this family (1101 lines)
because it extracts and re-runs the real meta-test machinery.

The finding, quoted verbatim in the header (2026-09-30):

> R3-I5's fix (RUN_COMPLETE sentinel) has no regression test. The reviewer proved this via their own
> reviewer-authored mutation: deleting the `[ -f "$_mt_cand_dir/RUN_COMPLETE" ] || continue` line leaves the
> suite still exiting 1 (only the message text changes) — meaning **NOTHING currently catches this
> regression**.

That is the §11.4.194(6)(d) reviewer-authored-mutation class: the author's own mutation set was caught, the
reviewer's first different mutation sailed through.

## Prerequisites

- `bash`, `python3`.
- `scripts/testing/meta_test_false_positive_proof.sh` (the 28813-line target) and
  `scripts/fastcycle/tests/test_metatest_per_mutant_red.sh` (the reader side).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_metatest_per_mutant_r4_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Zero failures. |
| `N` | **The status is the failure count** — the file ends `exit "$fail"`. |

**Flagged as a contract deviation.** With `exit "$fail"`, two failures exit `2` (C-001: usage/config),
three exit `3` (C-001: self-test failed, no document written), four exit `4` (C-001: `BLIND`). A caller
mapping statuses through C-001 mis-reads a broken run as a tool verdict. Only `0` is unambiguous. Same shape
as `test_limit_class_red.sh`, `test_limit_class_place_r5i3_regression.sh` and
`test_metatest_per_mutant_red.sh`.

The `exit 0` / `exit 1` strings at lines 481/490 are **generated payload** written into extracted fixture
code, not this suite's own verdict — do not attribute them to the harness.

## Internal behaviour

- **Context the guard rests on (R3-I5).** The meta-test picked the lexically-newest `*.tsv` across a *shared*
  metatest archive directory. A genuinely partial or interrupted run's fragment could therefore be selected
  whenever it happened to sort last — a silently truncated evidence set read as a complete one.
- **The fix, in two halves.** A run that reaches its **own literal final line** sets `_fc_mut_run_complete=1`
  (never on an early or abnormal exit), and the exit-trap-driven `_fc_mut_write_completion_marker()` writes
  the `RUN_COMPLETE` sentinel **only** when that flag is set. The reader side
  (`test_metatest_per_mutant_red.sh`) was updated in lockstep to *require* the sentinel.
- **What this suite does.** It extracts the payload from the real files, then asserts the sentinel's
  placement is **structurally** verified — never merely a driver-simulated flag — and that it is
  **load-bearing** by applying the reviewer's own R5-I1/R4-I1 mutation and confirming the guard now fails.
  Line 710-style assertions match the exact generated code shape
  (`if [ "$FAIL_COUNT" -gt 0 ]; then exit 1; fi`), which is why the extraction is so long.
- Both halves of a two-sided mechanism are checked: write-side flag + marker, and read-side requirement. A
  fix to only one side leaves the silent-truncation hole open.

## Edge cases

- **Early/abnormal exit.** The sentinel must NOT be written; a flag set on *any* exit would make every
  partial run look complete — the original defect wearing the fix's clothes.
- **Extraction fragility.** Because the assertions match generated line shapes, an unrelated reformat of the
  target file can break the extraction. That is a real maintenance cost of structural assertions, stated
  here rather than discovered later.
- **Shared archive concurrency.** The archive is shared across concurrent metatest runs, which is exactly why
  lexical-newest selection was unsafe; the sentinel makes completeness observable but does not serialise
  writers.
- **Two findings in one file.** The file name says R4 but the closing summary names R4-I1 **and** R5-I1 —
  read both, the guard covers the pair.

## Related scripts

- `docs/scripts/test_metatest_per_mutant_red.md` — T017, the RED baseline that describes the same machinery
  from the "no per-mutant reporting exists" side.
- `scripts/testing/meta_test_false_positive_proof.sh` — the target script (no companion guide exists for
  it).
- `docs/scripts/mutation_harness.md`, `docs/scripts/test_mutation_harness.md` — the mutation harness family.
