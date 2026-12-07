# test_review_record_finding_layer_red.sh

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

RED test for constitution §11.4.235(D)'s **finding-layer classifier** as implemented in
`review/review_record.py`: an optional per-finding `finding_layer` field over the closed set
`source-defect | test-instrumentation | process-doc`, added 2026-10-03. Test-first discipline is recorded
on this file: it ran RED against the then-unpatched tool on 2026-10-03 (every assertion unmet, the field
did not exist) and GREEN once implemented.

The field is DISTINCT from `review_record.py`'s pre-existing `class` axis (T-A04's closed set
`mechanical | judgment | false-positive`, `classify_finding()`). Tests 5 and 6 prove the two axes are
independent: setting one must never move the other.

Revision note: tests 8–17 are B1-remediation cases added after an independent review found the original
suite did not exercise them — wrong-case and underscore near-misses (`Source-Defect`, `source_defect`),
empty-string and falsy-non-string values, and explicit-`null` round-trip. Each new case was itself
confirmed RED against the reviewer's two proposed mutations before being trusted GREEN.

## Prerequisites

- `sh`, `python3`, the real `review/review_record.py`, and a writable scratch dir.
- `tests/fixtures/review_record_finding_layer/pre_existing_real_record.json` — a REAL record produced by
  running the real, unpatched `record` subcommand on 2026-10-03, before the field existed. It is genuine
  captured output, not a hand-authored stand-in, and is what makes the backward-compatibility test
  meaningful.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_review_record_finding_layer_red.sh
```

Because the tool has **no per-finding CLI flags**, the field is set the only convention-matching way: an
optional `"finding_layer"` key on the raw finding object inside `--verdict-file`'s `findings` array
(`record`) or `--input`'s `findings` array (`backfill`).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All tests held. |
| `1` | Any test FAILed. |
| `2` | `mktemp -d` failed — scratch dir unusable. |

`2` inside this file's own assertions is the **tool's** refusal code for an invalid `finding_layer` value
(wrong case, underscore near-miss, empty string, non-string) — the suite asserts that, it does not emit
it except on scratch-dir failure. This suite emits no `77` and no `4`: it has no SKIP legs.

## Internal behaviour

- Test 1 feeds the genuine pre-existing record (which carries **no** `finding_layer` key at all) through
  the SAME code path `gate` uses (`_gate_collect_records`) and requires no parse or required-field error.
  Its honest gate outcome is `inadmissible: no reviewer evidence` (exit `4`), per V3 round 3 — absent
  field is legal, absent *reviewer evidence* is not.
- Tests 2–6 cover valid-value accept plus round-trip, closed-set rejection, additive
  absent-is-unaffected behaviour, and independence from the `class` axis in both directions.
- Test 7b covers backfill parity: an invalid `finding_layer` on a backfill `--input` finding is refused
  (`2`) and no file is written.
- Tests 8–17 cover the near-miss and falsy-value space, with an explicit `null` round-trip.

## Edge cases

- The suite pins behaviour for a *string* it does not accept; it does not exhaustively enumerate every
  Unicode-normalisation variant of the three legal values. A value differing only by a zero-width
  character is UNCONFIRMED here.
- Backfill parity is checked for refusal of an invalid value, not for the full round trip of a valid one.
- Because the field arrives embedded in a finding object, a caller that passes `finding_layer` as a CLI
  flag will silently get no validation at all.

## Related scripts

- `test_review_record_red.sh` — the T018 baseline that fixed the pre-existing `class` axis this field is
  independent of.
- `test_review_record_guard_table.sh` — binds every guard in the `cmd_gate`/`cmd_record` call graph,
  including the `finding_layer` validation, to an isolating case.
- `test_review_record_subclause_cases.sh` — the per-sub-clause isolating cases for that same call graph.
