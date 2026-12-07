# cm_request_history_doc_present_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The paired §1.1 meta-test for `cm_request_history_doc_present.sh`
(`CM-REQUEST-HISTORY-DOC-PRESENT`, §11.4.208). §11.4.208 mandates a document with a fixed
field set and a per-entry timezone rule, so the ledger document IS the condition
(config-validity class, `docs/research/root_cause_mistake_pattern.md` §3.2). Each case
builds a scratch project root with its own `docs/requests/history.md` and git index.

## Prerequisites
`bash`, `git`, `python3`, `mktemp`.

## Usage examples
```bash
scripts/gates/cm_request_history_doc_present_mutation_test.sh
# exits 0 only when every case holds AND every mutant is caught
```

## Edge cases
- `G6` plants the exact §11.4.208(A) fabrication — an `Accepted` cell reading
  `` `2026-01-01` evening `` with no zone — and must FAIL; an honest `UNKNOWN` row in `G1`
  must PASS, so the gate never punishes the reconstruction boundary.
- `G5` drops the `Alias` column: a ledger without the column cannot record that field at
  all, so the omission is permanent and must FAIL.
- `G3` is present-but-untracked (§11.4.215).
- `CM_REQHIST_GATE_UNDER_TEST` overrides the gate path for the mutants.

## Internal behaviour
1. Six cases run against the real gate: complete, absent, untracked, no revision header,
   header missing `Alias`, and a bare-local-time row.
2. Five mutants must each be caught: `GM0` identity, `GM1` the column-set check disabled,
   `GM2` the timezone check disabled, `GM3` absence returning PASS, `GM4` the tracked-ness
   check bypassed.
3. Output is `PASS:`/`FAIL:` lines plus `SUMMARY pass=N fail=M`. Measured 2026-12-06:
   `SUMMARY pass=11 fail=0`.

## Related scripts
- `scripts/gates/cm_request_history_doc_present.sh` — the gate under test.
- `docs/requests/history.md` — the live ledger the gate judges.
- `docs/scripts/cm_request_history_doc_present.md` — the gate's guide.

## Honest boundary
The harness proves the gate can see a missing ledger, a missing field column and a
zone-less row. It does not prove the ledger complete or any row true (§11.4.208(B)).

**Last verified:** 2026-12-06 (`pass=11 fail=0`).
