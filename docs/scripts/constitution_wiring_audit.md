# `constitution_wiring_audit.py` — the per-anchor wiring-gap report

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Caller contract](#caller-contract)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [The control needles](#the-control-needles)
- [Side-effects, and the performance decision](#side-effects-and-the-performance-decision)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/constitution_wiring_audit.py` asks, for every anchor that names a propagation gate, whether
that gate name actually appears somewhere in the consumer tree. It reports three buckets — `IMPLEMENTED`,
`NAMED-BUT-UNIMPLEMENTED` and `NOT-APPLICABLE` — so "the corpus names a gate nobody implements" is a measured
list rather than a suspicion.

It consumes the ALREADY-GENERATED `constitution_index.yaml`; it does not re-parse the constitution. That is
deliberate: one parser (`anchor_lib`), one index, many readers.

## Caller contract

```
python3 scripts/anchors/constitution_wiring_audit.py --index PATH --consumer-root DIR --report FILE [--selftest]
```

All three of `--index`, `--consumer-root` and `--report` are required. `--selftest` runs the standing control
needles first and exits `1` if they do not hold. Prints `wiring-gap report written to <path>` on success.

## Inputs

The generated index and a consumer root to search for gate names.

## Outputs

A Markdown report with the bucket counts, a `## Known Pre-Existing Drift` section that names drift which is
NOT a wiring gap (so it is not re-reported as one every run), a `## Gaps` section naming each unrealised gate
with its evidence, and an `## Implemented` section with one evidence hit per realised gate.

## The control needles

`POSITIVE_CONTROL_ID` must classify as wired and `NEGATIVE_CONTROL_ID` must be reported missing. Both are
real, already-measured facts about this corpus, not fabricated fixtures, and they are what makes a report of
"nothing missing" meaningful: a report that cannot name a known gap is a blind instrument (§11.4.201(6)).

## Side-effects, and the performance decision

Writes the `--report` file. It builds a ONE-PASS gate index over the consumer root rather than issuing a
recursive traversal per anchor: a naive per-anchor `grep -rIl` was directly measured never completing on a
real AOSP-sized checkout, and that is I/O-bound cost, not a grep-engine problem.

## Exit codes

- `0` — the report was written.
- `1` — `--selftest` was requested and a control needle failed.

## Edge cases

- The module clears the caller's repository-locating git environment variables at import time, so the
  consumer root it searches is the one it was given.
- A gate name that appears only in the index itself is not evidence of implementation; the index is excluded.

## BLIND vs PASS

`0` means the report was written, not that the corpus is wired. The bucket counts are the verdict; a caller
that treats the exit code as "all implemented" is misreading the tool.

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/test_wiring_audit_us4.md`,
`docs/scripts/anchor_lib.md`, `specs/003-reorganize-constitution-yaml/contracts/wiring-gap-checker-cli.md`,
`Constitution.md` §11.4.201(6).
