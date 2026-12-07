# review_record_genuine.sh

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

`review_record_genuine.sh` is a **sourced** helper for the `review_record.py` gate regression suites (T048
restart round-1, R7 findings B1/B2/I1–I3 remediation). Its purpose is narrow and deliberate: build a
**genuine** live `ReviewVerdictRecord` the only way a real one is ever produced — by running the **real**
`review_record.py record` CLI over a real `batch.json`, a real `precheck/v1` `precheck.json`, a
reviewer-authored `verdict.json` carrying the reviewer's own identity block, and a dispatch-ledger row for
that reviewer's dispatch.

Nothing here re-implements or text-extracts gate logic (§11.4.276(D)): every assertion a caller makes is made
against the real tool's real stdout, `rc` and output files. This is the "drive the real artifact through its
real invocation path" discipline (§11.4.224(A)) applied to a gate that would otherwise be tested with a
hand-built JSON fixture no real reviewer could ever have produced.

## Prerequisites

- `bash`, the real `review_record.py` at `$RR_TOOL` (required), a scratch directory at `$RR_WORK` (required),
  and a dispatch-ledger JSONL at `$RR_LEDGER` (required).
- The consuming project's `agent_registry_writer.sh` / settings, since the dispatch-ledger row is what proves a
  reviewer was actually dispatched.
- `jq` or `python3` for JSON assembly (`UNCONFIRMED:` which the helper uses; the header lists only the knobs).

## Usage examples

```bash
. scripts/fastcycle/tests/lib/review_record_genuine.sh
RR_TOOL=scripts/review/review_record.py RR_WORK=/tmp/rr RR_LEDGER=/tmp/rr/ledger.jsonl

rr_ledger_row DISPATCH-1 opus xhigh
rr_genuine out.json batch.json CHANGE-1 2 GO '[]' DISPATCH-1
echo "record rc=$RR_RC"
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | This file's own last statement is `return 0`; it never exits, so it contributes no status. |
| (tool rc) | The only code that matters is `review_record.py record`'s own exit status, published as **`$RR_RC`**. |

Any assertion about pass/fail is therefore the caller's, made against `$RR_RC`, stdout and the output file —
which is the point: a helper that decided pass/fail itself would be a second gate, and the whole discipline of
this file is that the real tool decides.

## Internal behaviour

- **The dispatch-ledger row is a precondition, not a decoration.** `rr_genuine` appends a ledger row for
  `DISPATCH` (opus/xhigh) unless `RR_SKIP_LEDGER=1`, because the gate's own contract keys reviewer identity off
  the dispatch that produced it. Skipping the row is how a suite proves the gate refuses an unattributed
  record.
- **Inputs are written under `$RR_WORK/<basename OUT_JSON>/`**, so two concurrent `rr_genuine` calls with
  different output names cannot collide.
- **`--producer-id` defaults to `PRODUCER-MAIN`** (`RR_PRODUCER`), and the header notes that a set-but-**empty**
  `RR_PRODUCER` passes an empty producer id — the deliberate shape for testing the empty-producer refusal.
- **Optional knobs turn a fixture into a mutant input without editing the helper**: `RR_PRECHECK_ALL_PASS`
  (default `true`), `RR_PRECHECK_SCHEMA` (default `precheck/v1`), `RR_SLICES` (default `[]`),
  `RR_SLICE_VERDICTS` (default unset), `RR_REVIEWER_MODEL`/`RR_REVIEWER_EFFORT` (default `opus`/`xhigh`).
  Setting `RR_PRECHECK_SCHEMA` away from `precheck/v1` is the cleanest way to prove the schema check fires.
- **`rr_ledger_row DISPATCH_ID MODEL EFFORT`** appends a row whose §11.4.182 label names the model and effort,
  so the ledger the gate reads is the same shape a real dispatch writes.

## Edge cases

- **`$RR_TOOL` / `$RR_WORK` / `$RR_LEDGER` unset** is not checked by the helper; the failure surfaces inside
  `review_record.py` rather than as a clear setup error.
- **`RR_SKIP_LEDGER=1`** produces a record with no attributable dispatch — the negative control.
- **A caller that ignores `$RR_RC`** and only checks that a file appeared will pass even when `record` refused,
  since a partial output file is possible.
- **Not covered:** the helper never asserts the *content* of the resulting record; that is each suite's own
  business, and the reason this file exports knobs instead of expectations.

## Related scripts

- `review_record_guard_analyzer.py` — the mechanical guard inventory for the same gate; that one inspects
  `review_record.py`'s source, this one drives its CLI.
- `scripts/review/review_record.py` — the gate under test (`$RR_TOOL`).
- `sweep_review_record_subclauses.sh` — the sweep that walks every sub-clause the analyzer enumerates.
